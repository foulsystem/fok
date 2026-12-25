# Two nodes, booted from their disk images, form a cluster from Cluster API's
# own user data, with Cilium in place of kube-proxy, and without reaching a
# registry.
{ lib, pkgs, ... }:

let
  fromImage = import ./from-image.nix;

  minor = "1.36";
  inherit (import ../kubernetes { inherit lib pkgs minor; }) release;
  cilium = lib.findFirst (image: image.name == "quay.io/cilium/cilium") null release.images;

  addresses = {
    control = "192.168.1.1";
    worker = "192.168.1.2";
  };

  # User data of each node, in the files `control` and `worker`.
  userData =
    pkgs.runCommand "user-data" { nativeBuildInputs = [ (pkgs.callPackage ./bootstrap-data { }) ]; }
      ''
        mkdir $out
        bootstrap-data $out ${release.version} ${addresses.control} ${addresses.worker}
      '';

  chart = pkgs.fetchurl {
    url = "https://helm.cilium.io/cilium-${lib.removePrefix "v" cilium.tag}.tgz";
    hash = "sha256-9wOQctxbeOA4qmMn3rN/bnT5oKZZuaIRPpYWqrdQ1Go=";
  };
  values = (pkgs.formats.json { }).generate "values.json" {
    kubeProxyReplacement = true;
    k8sServiceHost = addresses.control;
    k8sServicePort = 6443;
    devices = "eth1";
    ipam.operator.clusterPoolIPv4PodCIDRList = [ "10.244.0.0/16" ];
    cgroup = {
      autoMount.enabled = false;
      hostRoot = "/sys/fs/cgroup";
    };
    # The images imported from an archive have no repository digest.
    image.useDigest = false;
    operator = {
      image.useDigest = false;
      replicas = 1;
    };
    # Neither is in the system's images.
    envoy.enabled = false;
    l7Proxy = false;
    hubble.enabled = false;
  };
  manifest = pkgs.runCommand "cilium.yaml" { nativeBuildInputs = [ pkgs.kubernetes-helm ]; } ''
    helm template cilium ${chart} --namespace kube-system \
      --kube-version ${release.version} --values ${values} > $out
  '';

  # What OpenStack attaches to a virtual machine.
  configDrive =
    name:
    pkgs.runCommand "config-drive-${name}.iso" { nativeBuildInputs = [ pkgs.cdrkit ]; } ''
      mkdir -p drive/openstack/latest
      cp ${userData}/${name} drive/openstack/latest/user_data
      echo '${
        builtins.toJSON {
          uuid = name;
          hostname = name;
        }
      }' > drive/openstack/latest/meta_data.json
      genisoimage -volid config-2 -joliet -rock -o $out drive
    '';

  node = name: {
    imports = [
      fromImage.module
      ../modules/node.nix
      ../modules/kubernetes.nix
    ];
    fok.kubernetes = { inherit minor; };
    # The nodes see their own store only, not the host's.
    system.extraDependencies = [
      manifest
      pkgs.curl
    ];
    networking.interfaces.eth1.ipv4.addresses = lib.mkForce [
      {
        address = addresses.${name};
        prefixLength = 24;
      }
    ];
    virtualisation = {
      cores = 2;
      memorySize = 2048;
      qemu.options = [ "-cdrom ${configDrive name}" ];
    };
  };
in
{
  name = "cluster";
  # Without KVM, everything is emulated.
  globalTimeout = 3 * 60 * 60;

  nodes = lib.mapAttrs (name: _: node name) addresses;

  testScript = { nodes, ... }: ''
    import subprocess
    from datetime import timedelta

    ${fromImage.createDisk "control" nodes.control}
    ${fromImage.createDisk "worker" nodes.worker}

    SLOW = timedelta(hours=1)
    KUBECTL = "kubectl --kubeconfig /etc/kubernetes/admin.conf "

    def bootstrapped(machine):
        machine.wait_for_unit("multi-user.target", timeout=SLOW)
        machine.wait_for_unit("cloud-final.service", timeout=SLOW)
        machine.succeed("test -e /run/cluster-api/bootstrap-success.complete")

    with subtest("control plane"):
        control.start()
        bootstrapped(control)
        control.succeed(KUBECTL + "apply --server-side -f ${manifest}")

    with subtest("worker"):
        worker.start()
        bootstrapped(worker)

    def ready():
        for check in [
            "wait --for=condition=Ready node/control node/worker --timeout=60s",
            "--namespace kube-system rollout status daemonset/cilium --timeout=60s",
            "--namespace kube-system rollout status deployment/coredns --timeout=60s",
        ]:
            control.wait_until_succeeds(KUBECTL + check, timeout=SLOW)
        # CoreDNS runs on the control plane node only: the worker reaches it
        # through its Service, without kube-proxy.
        address = control.succeed(
            KUBECTL + "--namespace kube-system get service kube-dns --output jsonpath={.spec.clusterIP}"
        )
        nodes = control.succeed(
            KUBECTL + "--namespace kube-system get pods --selector k8s-app=kube-dns"
            " --output jsonpath='{.items[*].spec.nodeName}'"
        )
        assert set(nodes.split()) == {"control"}, nodes
        worker.wait_until_succeeds(
            f"${lib.getExe pkgs.curl} --fail --silent --max-time 20 http://{address}:9153/metrics"
            " | grep -q coredns_build_info",
            timeout=SLOW,
        )
        print(control.succeed(KUBECTL + "get nodes,pods --all-namespaces --output wide"))

    with subtest("both nodes are ready"):
        ready()
        daemonsets = control.succeed(
            KUBECTL + "--namespace kube-system get daemonsets --output name"
        )
        assert daemonsets.split() == ["daemonset.apps/cilium"], daemonsets

    with subtest("the kubelet runs with the system's settings"):
        control.succeed("systemctl is-enabled kubelet.service")
        control.succeed(
            KUBECTL + "get --raw /api/v1/nodes/worker/proxy/configz"
            " | grep -q '\"protectKernelDefaults\":true'"
        )

    with subtest("what kubeadm wrote survives a reboot"):
        boot = "get node control --output jsonpath={.status.nodeInfo.bootID}"
        before = control.succeed(KUBECTL + boot)
        control.shutdown()
        control.start()
        control.wait_for_unit("multi-user.target", timeout=SLOW)
        # The API server answers with the node's old status until the kubelet
        # reports again.
        control.wait_until_succeeds(
            f"test $({KUBECTL}{boot}) != {before}", timeout=SLOW
        )
        ready()
  '';
}

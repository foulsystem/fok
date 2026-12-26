# Two nodes, booted from their disk images, form a cluster from Cluster API's
# own user data, with Cilium in place of kube-proxy, and without reaching a
# registry. The checkers then find on them what their lists say
# (docs/SECURITY.md#checks).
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

  # What the checkers call, and the released system need not have.
  tools = pkgs.buildEnv {
    name = "checker-tools";
    paths = [
      pkgs.bash
      pkgs.coreutils
      pkgs.findutils
      pkgs.gawk
      pkgs.gnugrep
      pkgs.gnused
      pkgs.jq
      pkgs.procps
      pkgs.util-linux
    ];
    pathsToLink = [ "/bin" ];
  };

  # kube-bench and its checks call `/bin/ps` and its like, which NixOS does
  # not have: the tools are its `/bin`, in a mount namespace of its own. Its
  # argument is the targets to check.
  kubeBench = pkgs.writeShellScript "kube-bench" ''
    exec ${tools}/bin/unshare --mount -- ${tools}/bin/sh -c '
      ${tools}/bin/mount --bind ${tools}/bin /bin &&
        exec ${pkgs.kube-bench}/bin/kube-bench run --benchmark cis-1.12 --json \
          --config-dir ${pkgs.kube-bench}/share/kube-bench/cfg --targets "$1"
    ' kube-bench "$1"
  '';

  # Prints Lynis's report file, which ends with the hardening index when the
  # run finished; what Lynis prints goes to the console.
  lynis = pkgs.writeShellScript "lynis" ''
    PATH=${tools}/bin:$PATH ${pkgs.lynis}/bin/lynis audit system --quick --no-colors \
      --report-file /tmp/lynis-report.dat --logfile /tmp/lynis.log >&2
    cat /tmp/lynis-report.dat
  '';

  # Q10, once and not merged: Ubuntu's CIS profile as OpenSCAP judges a node
  # in three states: as it is, with the file that says the system is Ubuntu,
  # and with a package database that says a kernel is installed as well. Prints
  # how many rules got each result, what OpenSCAP warns of, and the whole
  # report compressed, for it to be read out of the log.
  openscap = import ./openscap.nix { inherit pkgs; };
  lsbRelease = pkgs.writeText "lsb-release" ''
    DISTRIB_ID=Ubuntu
    DISTRIB_CODENAME=resolute
  '';
  dpkgStatus = pkgs.writeText "status" ''
    Package: linux-base
    Status: install ok installed
    Architecture: all
    Version: 4.15
  '';
  oscap = pkgs.writeShellScript "oscap" ''
    PATH=${tools}/bin:${pkgs.xz}/bin:$PATH
    cd /tmp
    if [ "$1" != unchanged ] && [ -z "$BOUND" ]; then
      BOUND=1 exec unshare --mount -- "$0" "$1"
    fi
    if [ "$1" != unchanged ]; then
      mount --bind ${lsbRelease} /etc/lsb-release
    fi
    if [ "$1" = ubuntu-kernel ]; then
      mkdir -p /var/lib/dpkg && touch /var/lib/dpkg/status
      mount --bind ${dpkgStatus} /var/lib/dpkg/status
    fi
    ${openscap.openscap}/bin/oscap xccdf eval \
      --profile xccdf_org.ssgproject.content_profile_cis_level2_server \
      --results-arf arf.xml ${openscap.content}/ssg-ubuntu2604-ds.xml > rules 2> warnings
    echo "Q10 $1: oscap exits $?"
    tr -d '\r' < rules | grep '^Result' | sort | uniq -c | sed "s/^/Q10 $1 rules: /"
    sort warnings | uniq -c | sort -rn | sed "s/^/Q10 $1 warning: /"
    if [ "$1" != unchanged ]; then
      # Twice, numbered: a log loses bytes now and then.
      xz -c arf.xml > arf.xml.xz
      sha256sum arf.xml.xz | sed "s/^/Q10 $1 sha256: /"
      for copy in 1 2; do
        base64 -w 120 arf.xml.xz | cat -n | sed "s/^/Q10 arf $1 $copy:/"
      done
    fi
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
      kubeBench
      lynis
      tools
      oscap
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

    def report(machine, name, command):
        """What a command prints on a node, as a file of the test's output."""
        path = machine.out_dir / name
        path.write_text(machine.succeed(command))
        return str(path)

    # A test stops at its first failing subtest, and one run must show what
    # every checker found: they all run, then they are all compared.
    with subtest("the checkers run"):
        # The sysctls are read once Cilium has set its own. `sysctl` fails on
        # the keys that cannot be read.
        sysctls = report(worker, "sysctls", "${tools}/bin/sysctl -a || true")
        kernel = str(worker.out_dir / "kernel-hardening-checker.json")
        with open(kernel, "w") as file:
            subprocess.run(
                ["${pkgs.kernel-hardening-checker}/bin/kernel-hardening-checker", "-m", "json", "-s", sysctls],
                stdout=file,
                check=True,
            )
        kube_bench = [
            report(control, "kube-bench-control.json", "${kubeBench} master,etcd,node"),
            report(worker, "kube-bench-worker.json", "${kubeBench} node"),
        ]
        lynis = report(worker, "lynis-report.dat", "${lynis}")

    with subtest("Q10: OpenSCAP with Ubuntu's CIS profile"):
        for system in ["unchanged", "ubuntu", "ubuntu-kernel"]:
            print(worker.succeed(f"${oscap} {system}", timeout=SLOW))

    with subtest("the checkers find what their lists say"):
        results = [
            subprocess.run(["${pkgs.nushell}/bin/nu", "${../scripts/checkers.nu}", *arguments]).returncode
            for arguments in [
                ["kernel", "${./checkers/kernel.toml}", kernel],
                ["kube-bench", "${./checkers/kube-bench.toml}", *kube_bench],
                ["lynis", "${./checkers/lynis.toml}", lynis],
            ]
        ]
        assert results == [0, 0, 0], results
  '';
}

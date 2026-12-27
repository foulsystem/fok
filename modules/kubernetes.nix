# containerd, the kubelet and kubeadm of one Kubernetes minor
# (docs/ARCHITECTURE.md#kubernetes). The cluster itself comes from Cluster API's
# user data, run by cloud-init.
{
  config,
  lib,
  pkgs,
  ...
}:

let
  inherit
    (import ../kubernetes {
      inherit lib pkgs;
      inherit (config.fok.kubernetes) minor;
    })
    release
    package
    images
    ;

  pause = lib.findFirst (
    image: lib.hasSuffix "/pause" image.name
  ) (throw "no pause image") release.images;

  # Read after the file kubeadm writes, and wins over it: only what the system
  # itself guarantees.
  kubeletConfig = pkgs.writeTextDir "10-fok.conf" (
    lib.generators.toJSON { } {
      apiVersion = "kubelet.config.k8s.io/v1beta1";
      kind = "KubeletConfiguration";
      cgroupDriver = "systemd";
      resolvConf = "/run/systemd/resolve/resolv.conf";
      protectKernelDefaults = true;
      seccompDefault = true;
      serializeImagePulls = false;
    }
  );
in
{
  options.fok.kubernetes.minor = lib.mkOption {
    type = lib.types.enum (
      map (lib.removeSuffix ".json") (
        lib.filter (lib.hasSuffix ".json") (lib.attrNames (builtins.readDir ../kubernetes))
      )
    );
    description = "Kubernetes minor of the node, one of the files in kubernetes/.";
  };

  config = {
    boot.kernelModules = [
      "br_netfilter"
      "overlay"
    ];

    boot.kernel.sysctl = {
      "net.bridge.bridge-nf-call-iptables" = 1;
      "net.ipv4.ip_forward" = 1;
      # The values protectKernelDefaults wants.
      "kernel.keys.root_maxbytes" = 25000000;
      "kernel.keys.root_maxkeys" = 1000000;
      "kernel.panic" = 10;
      "kernel.panic_on_oops" = 1;
      "vm.overcommit_memory" = 1;
      "vm.panic_on_oom" = 0;
    };

    # Where containers' programs and files are
    # (docs/HARDENING.md#executable-mounts).
    fileSystems =
      lib.mapAttrs
        (path: options: {
          device = path;
          fsType = "none";
          options = [ "bind" ] ++ options;
        })
        {
          "/var/lib/containerd" = [
            "nodev"
            "suid"
            "exec"
          ];
          "/var/lib/kubelet" = [
            "dev"
            "nosuid"
            "exec"
          ];
          "/opt/cni/bin" = [
            "nodev"
            "nosuid"
            "exec"
          ];
        };

    # etcd has its own volume (D37), and kubeadm refuses a directory that is not
    # empty: remove what mkfs.ext4 left there.
    systemd.tmpfiles.rules = [
      "d /var/lib/etcd 0700 root root"
      "r /var/lib/etcd/lost+found"
      # The mode kubeadm gives it, when it is not a mount already there
      # (cmd/kubeadm/app/phases/kubelet/config.go:214, v1.36.8).
      "d /var/lib/kubelet 0700 root root"
    ];

    # Cilium's host firewall is the node's (D29).
    networking.firewall.enable = false;

    virtualisation.containerd = {
      enable = true;
      settings.plugins."io.containerd.grpc.v1.cri" = {
        sandbox_image = "${pause.name}:${pause.tag}";
        # Where Cilium installs its plugin.
        cni.bin_dir = "/opt/cni/bin";
        containerd.runtimes.runc = {
          runtime_type = "io.containerd.runc.v2";
          options.SystemdCgroup = true;
        };
      };
    };
    # Loads the default profile of containers.
    systemd.services.containerd.path = [ pkgs.apparmor-parser ];

    # containerd keeps the images, so once per disk is enough.
    systemd.services.fok-images = {
      description = "Import the images of Kubernetes ${release.version}";
      wantedBy = [ "multi-user.target" ];
      requires = [ "containerd.service" ];
      after = [ "containerd.service" ];
      before = [
        "cloud-final.service"
        "kubelet.service"
      ];
      unitConfig.ConditionPathExists = "!/var/lib/containerd/fok-images";
      path = [ pkgs.containerd ];
      script = ''
        for image in ${toString images}; do
          ctr --namespace k8s.io images import "$image"
        done
        touch /var/lib/containerd/fok-images
      '';
      serviceConfig = {
        Type = "oneshot";
        RemainAfterExit = true;
      };
    };

    # kubeadm's own unit and drop-in (kubernetes/release,
    # cmd/krel/templates/latest). It restarts until kubeadm writes its
    # configuration.
    systemd.services.kubelet = {
      description = "Kubernetes node agent";
      wantedBy = [ "multi-user.target" ];
      wants = [ "network-online.target" ];
      after = [
        "containerd.service"
        "network-online.target"
        "time-sync.target"
      ];
      unitConfig.StartLimitIntervalSec = 0;
      path = [
        pkgs.e2fsprogs
        pkgs.ethtool
        pkgs.iproute2
        pkgs.iptables
        pkgs.kmod
        pkgs.util-linux
        pkgs.xfsprogs
      ];
      environment = {
        KUBELET_KUBECONFIG_ARGS = "--bootstrap-kubeconfig=/etc/kubernetes/bootstrap-kubelet.conf --kubeconfig=/etc/kubernetes/kubelet.conf";
        KUBELET_CONFIG_ARGS = "--config=/var/lib/kubelet/config.yaml --config-dir=${kubeletConfig}";
      };
      serviceConfig = {
        # Written by kubeadm.
        EnvironmentFile = "-/var/lib/kubelet/kubeadm-flags.env";
        ExecStart = "${package}/bin/kubelet $KUBELET_KUBECONFIG_ARGS $KUBELET_CONFIG_ARGS $KUBELET_KUBEADM_ARGS";
        Restart = "always";
        RestartSec = 10;
      };
    };

    environment.systemPackages = [
      package
      pkgs.cri-tools
    ];
    environment.etc."crictl.yaml".text = ''
      runtime-endpoint: unix:///run/containerd/containerd.sock
    '';

    # What the user data's commands call: kubeadm, and what it calls.
    services.cloud-init.extraPackages = [
      package
      pkgs.cri-tools
    ];
  };
}

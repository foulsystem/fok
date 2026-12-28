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
      # A pod cannot use up the node's process identifiers.
      podPidsLimit = 4096;
      # CIS Kubernetes 4.2.12, for TLS 1.2: Go fixes those of 1.3.
      tlsCipherSuites = [
        "TLS_ECDHE_ECDSA_WITH_AES_128_GCM_SHA256"
        "TLS_ECDHE_ECDSA_WITH_AES_256_GCM_SHA384"
        "TLS_ECDHE_ECDSA_WITH_CHACHA20_POLY1305"
        "TLS_ECDHE_RSA_WITH_AES_128_GCM_SHA256"
        "TLS_ECDHE_RSA_WITH_AES_256_GCM_SHA384"
        "TLS_ECDHE_RSA_WITH_CHACHA20_POLY1305"
      ];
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
      # containerd gives containers no AppArmor profile, and says nothing,
      # unless this file exists (pkg/apparmor/apparmor_linux.go:38, v2.4.1).
      "L+ /sbin/apparmor_parser - - - - ${pkgs.apparmor-parser}/bin/apparmor_parser"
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
    systemd.services.containerd = {
      # Loads the default profile of containers.
      path = [ pkgs.apparmor-parser ];
      serviceConfig.AppArmorProfile = "containerd";
    };

    # containerd's default profile includes this file only if it is in
    # /etc/apparmor.d, and `abstractions/base`, which needs it, is there
    # (contrib/apparmor/template.go:127-134, v2.4.1).
    security.apparmor.includes."tunables/global" = ''
      include "${pkgs.apparmor-profiles}/etc/apparmor.d/tunables/global"
    '';

    security.apparmor.policies = {
      # What containerd starts containers with, and the containers that ask for
      # no profile, privileged ones among them. It allows everything: under one
      # that does not, a container without new privileges could not change to
      # its own profile (Linux 7.3 security/apparmor/domain.c:1046-1052).
      runc.profile = ''
        abi <abi/5.0>,
        include <tunables/global>

        profile runc flags=(unconfined) {
          userns,
        }
      '';

      containerd = {
        profile = ''
          abi <abi/5.0>,
          include <tunables/global>

          profile containerd flags=(attach_disconnected,mediate_deleted) {
            include <abstractions/base>
            include <abstractions/golang>
            include <abstractions/nameservice>
            include <abstractions/ssl_certs>

            capability chown,
            capability dac_override,
            capability dac_read_search,
            capability fowner,
            capability fsetid,
            capability mknod,
            capability net_admin,
            capability setfcap,
            capability setgid,
            capability setuid,
            capability sys_admin,
            capability sys_ptrace,
            capability sys_resource,

            mount,
            umount,
            ptrace (read),
            signal (send) peer=cri-containerd.apparmor.d,
            signal (send) peer=runc,
            # A network plugin that takes too long.
            signal (send) set=(kill) peer=unconfined,
            unix,

            # A child of its own, to make the user namespace of a pod.
            userns,
            ptrace (trace) peer=containerd,
            @{PROC}/@{pid}/{gid_map,setgroups,uid_map} w,

            /nix/store/** mrix,
            ${pkgs.containerd}/bin/containerd-shim-runc-v2 px -> runc,
            ${pkgs.runc}/bin/runc px -> runc,
            ${pkgs.apparmor-parser}/bin/apparmor_parser cx -> parser,
            # Network plugins, installed by Cilium.
            /opt/cni/bin/* ux,

            # Directories, not files: it makes the missing ones a pod mounts from
            # the host (internal/cri/opts/spec_linux_opts.go:133-141, v2.4.1),
            # and lists the devices of a privileged one.
            / r,
            /**/ rw,

            /etc/cni/net.d/{,**} r,
            /etc/containerd/{,**} r,
            @{run}/containerd/{,**} rwlk,
            @{run}/netns/{,*} rw,
            @{run}/nri/nri.sock rw,
            @{run}/systemd/notify w,
            /tmp/cri-containerd.apparmor.d* rw,
            /tmp/ctd-volume*/{,**} r,
            /var/lib/cni/{,**} rwlk,
            /var/lib/containerd/{,**} rwlk,
            # The same two, as the kernel names them from another mount
            # namespace.
            /systemd/notify w,
            /lib/containerd/{,**} rwlk,
            /var/log/pods/{,**} rw,
            @{PROC}/{,**} r,
            @{sys}/{,**} r,
            @{sys}/fs/cgroup/{,**} rw,

            profile parser flags=(attach_disconnected) {
              include <abstractions/base>

              capability dac_override,
              capability mac_admin,

              /nix/store/** mr,
              /etc/apparmor/** r,
              /etc/apparmor.d/{,**} r,
              /tmp/cri-containerd.apparmor.d* r,
              @{PROC}/@{pid}/mounts r,
              @{PROC}/sys/kernel/osrelease r,
              @{sys}/kernel/security/apparmor/{,**} r,
              @{sys}/kernel/security/apparmor/.replace w,
            }
          }
        '';
      };

      kubelet = {
        profile = ''
          abi <abi/5.0>,
          include <tunables/global>

          profile kubelet flags=(attach_disconnected) {
            include <abstractions/fok-privileged>

            capability syslog,
          }
        '';
      };
    };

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

        # It talks to containerd through its socket, and writes one file.
        CapabilityBoundingSet = "";
        LockPersonality = true;
        MemoryDenyWriteExecute = true;
        NoNewPrivileges = true;
        PrivateDevices = true;
        PrivateNetwork = true;
        PrivateTmp = true;
        ProtectClock = true;
        ProtectControlGroups = true;
        ProtectHome = true;
        ProtectHostname = true;
        ProtectKernelLogs = true;
        ProtectKernelModules = true;
        ProtectKernelTunables = true;
        ProtectSystem = "strict";
        ReadWritePaths = [ "/var/lib/containerd" ];
        RestrictAddressFamilies = [ "AF_UNIX" ];
        RestrictNamespaces = true;
        RestrictRealtime = true;
        RestrictSUIDSGID = true;
        SystemCallArchitectures = "native";
        SystemCallFilter = [ "@system-service" ];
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
        # kubeadm writes it with mode 644 (cmd/kubeadm/app/phases/kubelet/config.go:218,
        # v1.36.8). It is not there before kubeadm runs.
        ExecStartPre = "-${pkgs.coreutils}/bin/chmod --silent 600 /var/lib/kubelet/config.yaml";
        ExecStart = "${package}/bin/kubelet $KUBELET_KUBECONFIG_ARGS $KUBELET_CONFIG_ARGS $KUBELET_KUBEADM_ARGS";
        AppArmorProfile = "kubelet";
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

# The sysctls of every node and its security modules, each with its source in
# docs/HARDENING.md#sysctls, and the mounts systemd makes. The kubelet's sysctls
# are in kubernetes.nix, the kernel's options and command line in kernel.nix.
{ config, pkgs, ... }:

let
  remount =
    options: path: "${pkgs.util-linux}/bin/mount --options remount,bind,noexec,${options} ${path}";
in
{
  boot.kernel.sysctl = {
    "kernel.unprivileged_bpf_disabled" = 1;
    "net.core.bpf_jit_harden" = 2;
    "kernel.kptr_restrict" = 2;
    "kernel.dmesg_restrict" = 1;
    "kernel.yama.ptrace_scope" = 2;
    "kernel.io_uring_disabled" = 1;
    "kernel.io_uring_group" = config.users.groups.io_uring.gid;
    "kernel.perf_event_paranoid" = 3;
    "kernel.sysrq" = 0;
    "kernel.warn_limit" = 100;
    "kernel.randomize_va_space" = 2;
    "vm.unprivileged_userfaultfd" = 0;
    "vm.mmap_min_addr" = 65536;
    "dev.tty.ldisc_autoload" = 0;
    "dev.tty.legacy_tiocsti" = 0;
    "fs.protected_fifos" = 2;
    "fs.protected_regular" = 2;
    "fs.protected_symlinks" = 1;
    "fs.protected_hardlinks" = 1;
    "fs.suid_dumpable" = 0;

    "net.ipv4.icmp_echo_ignore_broadcasts" = 1;
    "net.ipv4.icmp_ignore_bogus_error_responses" = 1;
    "net.ipv4.tcp_syncookies" = 1;
    # Every interface, `all` and `default` among them: one that exists before
    # systemd-sysctl runs keeps the kernel's value, whatever `default` says.
    "net.ipv4.conf.*.accept_redirects" = 0;
    "net.ipv4.conf.*.secure_redirects" = 0;
    "net.ipv4.conf.*.send_redirects" = 0;
    "net.ipv4.conf.*.accept_source_route" = 0;
    "net.ipv4.conf.*.log_martians" = 1;
    "net.ipv4.conf.*.route_localnet" = 0;

    # Loose on the uplinks. Cilium sets `all` to 0, and needs 0 on its own
    # interfaces: of the patterns that match an interface, systemd-sysctl
    # applies the last, and NixOS writes them in the order of their names.
    "net.ipv4.conf.*.rp_filter" = 2;
    "net.ipv4.conf.all.rp_filter" = 0;
    "net.ipv4.conf.cilium_*.rp_filter" = 0;
    "net.ipv4.conf.default.rp_filter" = 2;
    "net.ipv4.conf.lxc*.rp_filter" = 0;
  };

  # The group `kernel.io_uring_group` names (Q6). nixpkgs keeps the numbers
  # below 400 for fixed ones, and its own end at 327
  # (nixos/modules/misc/ids.nix).
  users.groups.io_uring.gid = 390;

  boot.specialFileSystems."/proc".options = [
    "hidepid=invisible"
    "gid=${toString config.users.groups.proc.gid}"
  ];
  users.groups.proc.gid = 391;

  # No program runs from the mounts systemd and the initrd make
  # (docs/HARDENING.md#executable-mounts). Not in `fileSystems`: every volume's
  # device is below /dev, which NixOS would have to mount before /, and systemd
  # applies no option to /etc once it is mounted.
  systemd.services.systemd-remount-fs.serviceConfig = {
    CapabilityBoundingSet = "CAP_SYS_ADMIN";
    ExecStartPost = [
      (remount "nosuid" "/dev")
      (remount "nodev,nosuid" "/dev/shm")
      (remount "nodev,nosuid" "/etc")
      (remount "nodev,nosuid" "/run")
    ];
  };
  boot.specialFileSystems."/run/keys".options = [ "noexec" ];
  # systemd's options (units/dev-hugepages.mount, v262.2), and noexec.
  systemd.units."dev-hugepages.mount" = {
    overrideStrategy = "asDropin";
    text = ''
      [Mount]
      Options=nosuid,nodev,noexec
    '';
  };
  # A tmpfs for each user who logs in.
  systemd.services."user-runtime-dir@" = {
    overrideStrategy = "asDropin";
    serviceConfig = {
      # It mounts the directory, and deletes files of the user when they log out.
      CapabilityBoundingSet = [
        "CAP_DAC_OVERRIDE"
        "CAP_SYS_ADMIN"
      ];
      ExecStartPost = remount "nodev,nosuid" "/run/user/%i";
    };
  };

  # Without a policy, IPE allows everything: the policy comes with M3 (D40).
  security.lsm = [ "ipe" ];
}

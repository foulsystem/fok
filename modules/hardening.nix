# The sysctls of every node and its security modules, each with its source in
# docs/HARDENING.md#sysctls. The kubelet's are in kubernetes.nix, the kernel's
# options and command line in kernel.nix.
{ config, ... }:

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

  # Without a policy, IPE allows everything: the policy comes with M3 (D40).
  security.lsm = [ "ipe" ];
}

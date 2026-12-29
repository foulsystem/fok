# CIS and STIG controls

One row for each control of the two references of
[SECURITY](SECURITY.md#cis-level-2) (D6): the 347 controls of CIS Ubuntu
Linux 26.04 LTS v1.0.0, which Level 2 Server holds all of, and the 103
rules of DISA's Anduril NixOS STIG, Version 1 Release 3. SECURITY says how
each area maps to NixOS; this document says where each control stands.

## Statuses

- `implemented`: the node does what the control asks. The row says where,
  and names the test that shows it.
- `adapted`: the node reaches the control's aim by another way than the
  control's. The row says which, and names the test that shows it.
- `waived`: the node does not do it. The row says why.
- `open`: none of the three yet: not decided, not built or not tested.
  M2 leaves no row `open` ([ROADMAP](ROADMAP.md#m2-hardening-and-its-checks)).

`nix flake check` fails (`scripts/controls.nu`, the check `controls`)
when:

- a control of either list has no row or more than one, or a row is of
  no control;
- a status is none of the four;
- an `implemented`, `adapted` or `waived` row says neither how nor why;
- an `implemented` or `adapted` row names no test, or a file that
  `tests/` does not hold.

Whether the test named is the right one is for the review of the change
to say. Every table of this document is a table of controls: the check
reads them all.

## Sources

- **CIS**: the identifiers are those of ComplianceAsCode's control file,
  `products/ubuntu2604/controls/cis_ubuntu2604.yml` of
  `ComplianceAsCode/content` at `d03edcc0`, which gives the title of each.
  The check downloads it by its hash (`tests/controls.nix`). The file
  belongs to a profile its authors title "DRAFT". The benchmark itself
  was not read: what a control asks beyond its title is read from
  ComplianceAsCode's rules.
- **STIG**: the identifiers are those of the groups of DISA's
  `U_Anduril_NixOS_STIG_V1R3_Manual-xccdf.xml`, dated 30 Sep 2026, which
  gives the title of each. DISA removes the archive of a release once the
  next is out, so `tests/controls/stig.toml` keeps the identifiers, with
  the archive's address and hash.
- **No title is copied here.** CIS publishes its benchmarks under
  CC BY-NC-SA 4.0 (`cisecurity.org/terms-and-conditions-table-of-contents`,
  read 2026-12-26), and this repository is under Apache 2.0. A row says
  what its control is about once it says how, or why not.

## CIS Ubuntu Linux 26.04 LTS

### Section 1

File systems and their mounts, packages, AppArmor, the boot loader, process
hardening, banners and GDM: 90 controls.

| Control | Status | How, or why not | Test |
|---|---|---|---|
| 1.1.1.1 | implemented | cramfs is not built, and modprobe refuses it | tests/kernel.nix |
| 1.1.1.2 | implemented | Linux 7.3 has no freevxfs, and modprobe refuses the name | tests/kernel.nix |
| 1.1.1.3 | implemented | hfs is not built, and modprobe refuses it | tests/kernel.nix |
| 1.1.1.4 | implemented | hfsplus is not built, and modprobe refuses it | tests/kernel.nix |
| 1.1.1.5 | implemented | jffs2 is not built, and modprobe refuses it | tests/kernel.nix |
| 1.1.1.6 | waived | containerd mounts every container with overlay |  |
| 1.1.1.7 | implemented | squashfs is not built, and modprobe refuses it | tests/kernel.nix |
| 1.1.1.8 | implemented | udf is not built, and modprobe refuses it | tests/kernel.nix |
| 1.1.1.9 | implemented | firewire-core is not built, and modprobe refuses it | tests/kernel.nix |
| 1.1.1.10 | implemented | usb-storage is not built, and modprobe refuses it | tests/kernel.nix |
| 1.1.1.11 | adapted | The kernel builds no filesystem but those a node uses, where the control has modprobe refuse each: the test holds their list, and one more fails it | tests/kernel.nix |
| 1.1.2.1.1 | implemented | `/tmp` is a tmpfs of its own | tests/disk-image.nix |
| 1.1.2.1.2 | implemented | `/tmp` is mounted `nodev` | tests/disk-image.nix |
| 1.1.2.1.3 | implemented | `/tmp` is mounted `nosuid` | tests/disk-image.nix |
| 1.1.2.1.4 | implemented | `/tmp` is mounted `noexec` | tests/disk-image.nix |
| 1.1.2.2.1 | implemented | `/dev/shm` is a tmpfs of its own | tests/disk-image.nix |
| 1.1.2.2.2 | implemented | `/dev/shm` is mounted `nodev` | tests/disk-image.nix |
| 1.1.2.2.3 | implemented | `/dev/shm` is mounted `nosuid` | tests/disk-image.nix |
| 1.1.2.2.4 | implemented | `/dev/shm` is mounted `noexec` | tests/disk-image.nix |
| 1.1.2.3.1 | implemented | `/home` is a partition of its own | tests/disk-image.nix |
| 1.1.2.3.2 | implemented | `/home` is mounted `nodev` | tests/disk-image.nix |
| 1.1.2.3.3 | implemented | `/home` is mounted `nosuid` | tests/disk-image.nix |
| 1.1.2.4.1 | implemented | `/var` is a partition of its own | tests/disk-image.nix |
| 1.1.2.4.2 | implemented | `/var` is mounted `nodev` | tests/disk-image.nix |
| 1.1.2.4.3 | implemented | `/var` is mounted `nosuid` | tests/disk-image.nix |
| 1.1.2.5.1 | implemented | `/var/tmp` is a partition of its own | tests/disk-image.nix |
| 1.1.2.5.2 | implemented | `/var/tmp` is mounted `nodev` | tests/disk-image.nix |
| 1.1.2.5.3 | implemented | `/var/tmp` is mounted `nosuid` | tests/disk-image.nix |
| 1.1.2.5.4 | implemented | `/var/tmp` is mounted `noexec` | tests/disk-image.nix |
| 1.1.2.6.1 | implemented | `/var/log` is a partition of its own | tests/disk-image.nix |
| 1.1.2.6.2 | implemented | `/var/log` is mounted `nodev` | tests/disk-image.nix |
| 1.1.2.6.3 | implemented | `/var/log` is mounted `nosuid` | tests/disk-image.nix |
| 1.1.2.6.4 | implemented | `/var/log` is mounted `noexec` | tests/disk-image.nix |
| 1.1.2.7.1 | implemented | `/var/log/audit` is a partition of its own | tests/disk-image.nix |
| 1.1.2.7.2 | implemented | `/var/log/audit` is mounted `nodev` | tests/disk-image.nix |
| 1.1.2.7.3 | implemented | `/var/log/audit` is mounted `nosuid` | tests/disk-image.nix |
| 1.1.2.7.4 | implemented | `/var/log/audit` is mounted `noexec` | tests/disk-image.nix |
| 1.2.1.1 | adapted | No apt and no repository: a node runs the image it booted, and has no package manager (D12) | tests/programs.nix |
| 1.2.1.2 | adapted | No apt and no repository: a node runs the image it booted, and has no package manager (D12) | tests/programs.nix |
| 1.2.1.3 | adapted | No apt and no repository: a node runs the image it booted, and has no package manager (D12) | tests/programs.nix |
| 1.2.1.4 | adapted | No apt and no repository: a node runs the image it booted, and has no package manager (D12) | tests/programs.nix |
| 1.2.1.5 | adapted | No apt and no repository: a node runs the image it booted, and has no package manager (D12) | tests/programs.nix |
| 1.2.1.6 | adapted | No apt and no repository: a node runs the image it booted, and has no package manager (D12) | tests/programs.nix |
| 1.2.1.7 | adapted | No apt and no repository: a node runs the image it booted, and has no package manager (D12) | tests/programs.nix |
| 1.2.1.8 | adapted | No apt and no repository: a node runs the image it booted, and has no package manager (D12) | tests/programs.nix |
| 1.2.1.9 | adapted | No apt and no repository: a node runs the image it booted, and has no package manager (D12) | tests/programs.nix |
| 1.2.1.10 | adapted | No apt and no repository: a node runs the image it booted, and has no package manager (D12) | tests/programs.nix |
| 1.2.1.11 | adapted | No apt and no repository: a node runs the image it booted, and has no package manager (D12) | tests/programs.nix |
| 1.2.1.12 | adapted | No apt and no repository: a node runs the image it booted, and has no package manager (D12) | tests/programs.nix |
| 1.2.1.13 | adapted | No apt and no repository: a node runs the image it booted, and has no package manager (D12) | tests/programs.nix |
| 1.2.1.14 | adapted | No apt and no repository: a node runs the image it booted, and has no package manager (D12) | tests/programs.nix |
| 1.2.1.15 | adapted | No apt and no repository: a node runs the image it booted, and has no package manager (D12) | tests/programs.nix |
| 1.2.2.1 | adapted | Updates come as a new image, whose machine replaces the node (D12). The NixOS release it is built from is still supported | tests/node.nix |
| 1.3.1.1 | adapted | The parser is in the system, which loads its profiles at boot. The tools that edit profiles are not: profiles change with a release | tests/node.nix |
| 1.3.1.2 | implemented | `apparmor` is in `lsm=`, and in the list the kernel reports | tests/kernel.nix |
| 1.3.1.3 | adapted | Every profile enforces but `runc`, which allows everything: containerd starts containers with it, and privileged ones stay under it | tests/cluster.nix |
| 1.3.1.4 | implemented | `kernel.apparmor_restrict_unprivileged_unconfined` is 1 | tests/cluster.nix |
| 1.4.1 | adapted | No boot loader, so no menu or editor to protect: the firmware starts the unified kernel image (D7) | tests/disk-image.nix, tests/programs.nix |
| 1.4.2 | adapted | No boot loader, so no configuration of one: the kernel's command line is inside the unified kernel image (D7) | tests/disk-image.nix, tests/programs.nix |
| 1.5.1 | implemented | `fs.protected_hardlinks` is 1 | tests/cluster.nix |
| 1.5.2 | implemented | `fs.protected_symlinks` is 1 | tests/cluster.nix |
| 1.5.3 | adapted | `kernel.yama.ptrace_scope` is 2, where ComplianceAsCode's rule sets 1: attaching to a process takes `CAP_SYS_PTRACE` | tests/cluster.nix |
| 1.5.4 | implemented | `fs.suid_dumpable` is 0 | tests/cluster.nix |
| 1.5.5 | implemented | `kernel.dmesg_restrict` is 1 | tests/cluster.nix |
| 1.5.6 | implemented | No prelink | tests/programs.nix |
| 1.5.7 | implemented | No apport | tests/programs.nix |
| 1.5.8 | adapted | `kernel.kptr_restrict` is 2, where ComplianceAsCode's rule sets 1: kernel addresses are hidden from root too | tests/cluster.nix |
| 1.5.9 | implemented | `kernel.randomize_va_space` is 2 | tests/cluster.nix |
| 1.5.10 | implemented | A hard limit of 0 for every login session | tests/node.nix |
| 1.5.11 | implemented | `ProcessSizeMax=0` | tests/node.nix |
| 1.5.12 | implemented | `Storage=none`: a crash is logged, and its memory is not kept | tests/node.nix |
| 1.6.1 | adapted | No message of the day, and no `pam_motd`: the warning is shown before the login | tests/node.nix |
| 1.6.2 | implemented | The warning, without the system's name or version | tests/node.nix |
| 1.6.3 | implemented | sshd shows `/etc/issue.net`: the warning, without the system's name or version | tests/node.nix |
| 1.6.4 | adapted | No message of the day, and no `pam_motd`: the warning is shown before the login | tests/node.nix |
| 1.6.5 | implemented | sshd shows `/etc/issue.net`: the warning, without the system's name or version | tests/node.nix |
| 1.6.6 | adapted | No message of the day, and no `pam_motd`: the warning is shown before the login | tests/node.nix |
| 1.6.7 | implemented | Read-only, and root's | tests/node.nix |
| 1.6.8 | implemented | Read-only, and root's | tests/node.nix |
| 1.6.9 | adapted | No message of the day, and no `pam_motd`: the warning is shown before the login | tests/node.nix |
| 1.6.10 | implemented | Read-only, and root's | tests/node.nix |
| 1.6.11 | adapted | No update notifier: it announces the updates of apt, which a node does not have | tests/programs.nix |
| 1.6.12 | adapted | No update notifier: it announces the updates of apt, which a node does not have | tests/programs.nix |
| 1.7.1 | adapted | No graphical login: neither GDM nor an X server is in the image | tests/programs.nix |
| 1.7.2 | adapted | No graphical login: neither GDM nor an X server is in the image | tests/programs.nix |
| 1.7.3 | adapted | No graphical login: neither GDM nor an X server is in the image | tests/programs.nix |
| 1.7.4 | adapted | No graphical login: neither GDM nor an X server is in the image | tests/programs.nix |
| 1.7.5 | adapted | No graphical login: neither GDM nor an X server is in the image | tests/programs.nix |
| 1.7.6 | implemented | Neither GDM, an X server nor Xwayland is in the image | tests/programs.nix |
| 1.7.7 | implemented | Neither GDM, an X server nor Xwayland is in the image | tests/programs.nix |

### Section 2

Services, clients, time synchronisation and job schedulers: 45 controls.

| Control | Status | How, or why not | Test |
|---|---|---|---|
| 2.1.1 | implemented | No automounter | tests/programs.nix |
| 2.1.2 | implemented | No Avahi | tests/programs.nix |
| 2.1.3 | implemented | No DHCP server | tests/programs.nix |
| 2.1.4 | implemented | No DNS server for others: systemd-resolved answers the node alone | tests/programs.nix |
| 2.1.5 | implemented | No dnsmasq | tests/programs.nix |
| 2.1.6 | implemented | No such server runs. Busybox, which cloud-init needs for its DHCP client, holds one that is on no PATH | tests/node.nix, tests/programs.nix |
| 2.1.7 | implemented | No LDAP server | tests/programs.nix |
| 2.1.8 | implemented | No mail access server | tests/programs.nix |
| 2.1.9 | implemented | No NFS server | tests/programs.nix |
| 2.1.10 | implemented | No NIS server | tests/programs.nix |
| 2.1.11 | implemented | No print server | tests/programs.nix |
| 2.1.12 | implemented | No rpcbind | tests/programs.nix |
| 2.1.13 | implemented | No rsync | tests/programs.nix |
| 2.1.14 | implemented | No Samba | tests/programs.nix |
| 2.1.15 | implemented | No SNMP server | tests/programs.nix |
| 2.1.16 | implemented | No such server runs. Busybox, which cloud-init needs for its DHCP client, holds one that is on no PATH | tests/node.nix, tests/programs.nix |
| 2.1.17 | implemented | No such server runs. Busybox, which cloud-init needs for its DHCP client, holds one that is on no PATH | tests/node.nix, tests/programs.nix |
| 2.1.18 | implemented | No web proxy | tests/programs.nix |
| 2.1.19 | implemented | No such server runs. Busybox, which cloud-init needs for its DHCP client, holds one that is on no PATH | tests/node.nix, tests/programs.nix |
| 2.1.20 | implemented | No xinetd | tests/programs.nix |
| 2.1.21 | implemented | No X server | tests/programs.nix |
| 2.1.22 | implemented | No such server runs. Busybox, which cloud-init needs for its DHCP client, holds one that is on no PATH | tests/node.nix, tests/programs.nix |
| 2.1.23 | adapted | Before it joins a cluster, a node listens for SSH and its DHCP lease only. The list for a node in a cluster comes with M4 | tests/node.nix |
| 2.2.1 | implemented | No NIS client | tests/programs.nix |
| 2.2.2 | implemented | No rsh client | tests/programs.nix |
| 2.2.3 | implemented | No talk client | tests/programs.nix |
| 2.2.4 | adapted | No such client in the image but one: busybox, which cloud-init needs for its DHCP client, holds one that is on no PATH | tests/programs.nix |
| 2.2.5 | implemented | No LDAP client | tests/programs.nix |
| 2.2.6 | adapted | No such client in the image but one: busybox, which cloud-init needs for its DHCP client, holds one that is on no PATH | tests/programs.nix |
| 2.3.1.1 | implemented | chrony alone | tests/node.nix |
| 2.3.2.1 | adapted | chrony, not systemd-timesyncd (D34) | tests/node.nix |
| 2.3.2.2 | adapted | chrony, not systemd-timesyncd (D34) | tests/node.nix |
| 2.3.3.1 | implemented | NixOS's pool of servers. Authenticated ones come with M4 (D34) | tests/node.nix |
| 2.3.3.2 | implemented | Its user is `chrony` | tests/node.nix |
| 2.3.3.3 | implemented | chrony alone | tests/node.nix |
| 2.4.1.1 | adapted | Neither cron nor at: systemd's timers are the only scheduler, and root alone adds one to the system | tests/programs.nix |
| 2.4.1.2 | adapted | Neither cron nor at: systemd's timers are the only scheduler, and root alone adds one to the system | tests/programs.nix |
| 2.4.1.3 | adapted | Neither cron nor at: systemd's timers are the only scheduler, and root alone adds one to the system | tests/programs.nix |
| 2.4.1.4 | adapted | Neither cron nor at: systemd's timers are the only scheduler, and root alone adds one to the system | tests/programs.nix |
| 2.4.1.5 | adapted | Neither cron nor at: systemd's timers are the only scheduler, and root alone adds one to the system | tests/programs.nix |
| 2.4.1.6 | adapted | Neither cron nor at: systemd's timers are the only scheduler, and root alone adds one to the system | tests/programs.nix |
| 2.4.1.7 | adapted | Neither cron nor at: systemd's timers are the only scheduler, and root alone adds one to the system | tests/programs.nix |
| 2.4.1.8 | adapted | Neither cron nor at: systemd's timers are the only scheduler, and root alone adds one to the system | tests/programs.nix |
| 2.4.1.9 | adapted | Neither cron nor at: systemd's timers are the only scheduler, and root alone adds one to the system | tests/programs.nix |
| 2.4.2.1 | adapted | Neither cron nor at: systemd's timers are the only scheduler, and root alone adds one to the system | tests/programs.nix |

### Section 3

Network devices, network kernel modules and network sysctls: 37 controls.

| Control | Status | How, or why not | Test |
|---|---|---|---|
| 3.1.1 | implemented | IPv6 is off: `ipv6.disable=1` on the kernel's command line (D15) | tests/kernel.nix |
| 3.1.2 | implemented | No wireless driver is built | tests/kernel.nix |
| 3.1.3 | implemented | No Bluetooth: the kernel builds no driver, and the system has no service | tests/kernel.nix |
| 3.2.1 | implemented | atm is not built, and modprobe refuses it | tests/kernel.nix |
| 3.2.2 | implemented | can is not built, and modprobe refuses it | tests/kernel.nix |
| 3.2.3 | implemented | Linux has no dccp since 6.16, and modprobe refuses the name | tests/kernel.nix |
| 3.2.4 | implemented | rds is not built, and modprobe refuses it | tests/kernel.nix |
| 3.2.5 | implemented | sctp is not built, and modprobe refuses it | tests/kernel.nix |
| 3.2.6 | implemented | tipc is not built, and modprobe refuses it | tests/kernel.nix |
| 3.2.7 | adapted | The kernel builds no socket family but those of the test's list, and one more fails it; modprobe refuses `qrtr`, which arm64's configuration cannot leave out | tests/kernel.nix |
| 3.3.1.1 | waived | Forwarding stays on: the node routes the traffic of its pods, and kubeadm refuses to start without it |  |
| 3.3.1.2 | waived | Forwarding stays on: the node routes the traffic of its pods, and kubeadm refuses to start without it |  |
| 3.3.1.3 | waived | Forwarding stays on: the node routes the traffic of its pods, and kubeadm refuses to start without it |  |
| 3.3.1.4 | implemented | `net.ipv4.conf.all.send_redirects` is 0, as on every interface | tests/cluster.nix |
| 3.3.1.5 | implemented | `net.ipv4.conf.default.send_redirects` is 0, as on every interface | tests/cluster.nix |
| 3.3.1.6 | implemented | `net.ipv4.icmp_ignore_bogus_error_responses` is 1 | tests/cluster.nix |
| 3.3.1.7 | implemented | `net.ipv4.icmp_echo_ignore_broadcasts` is 1 | tests/cluster.nix |
| 3.3.1.8 | implemented | `net.ipv4.conf.all.accept_redirects` is 0, as on every interface | tests/cluster.nix |
| 3.3.1.9 | implemented | `net.ipv4.conf.default.accept_redirects` is 0, as on every interface | tests/cluster.nix |
| 3.3.1.10 | implemented | `net.ipv4.conf.all.secure_redirects` is 0, as on every interface | tests/cluster.nix |
| 3.3.1.11 | implemented | `net.ipv4.conf.default.secure_redirects` is 0, as on every interface | tests/cluster.nix |
| 3.3.1.12 | waived | `net.ipv4.conf.all.rp_filter` is 0: Cilium sets it, and the kernel takes the higher of `all` and the interface's, so 1 would check the pods' interfaces too, where Cilium needs 0 |  |
| 3.3.1.13 | waived | `net.ipv4.conf.default.rp_filter` is 2, the loose mode, as on the uplinks: the strict one drops the replies of asymmetric routes, which several interfaces and NodePort make |  |
| 3.3.1.14 | implemented | `net.ipv4.conf.all.accept_source_route` is 0, as on every interface | tests/cluster.nix |
| 3.3.1.15 | implemented | `net.ipv4.conf.default.accept_source_route` is 0, as on every interface | tests/cluster.nix |
| 3.3.1.16 | implemented | `net.ipv4.conf.all.log_martians` is 1, as on every interface | tests/cluster.nix |
| 3.3.1.17 | implemented | `net.ipv4.conf.default.log_martians` is 1, as on every interface | tests/cluster.nix |
| 3.3.1.18 | implemented | `net.ipv4.tcp_syncookies` is 1 | tests/cluster.nix |
| 3.3.1.19 | implemented | 0 on every interface | tests/cluster.nix |
| 3.3.2.1 | adapted | IPv6 is off (D15): the kernel has no `net.ipv6` sysctl to set | tests/kernel.nix |
| 3.3.2.2 | adapted | IPv6 is off (D15): the kernel has no `net.ipv6` sysctl to set | tests/kernel.nix |
| 3.3.2.3 | adapted | IPv6 is off (D15): the kernel has no `net.ipv6` sysctl to set | tests/kernel.nix |
| 3.3.2.4 | adapted | IPv6 is off (D15): the kernel has no `net.ipv6` sysctl to set | tests/kernel.nix |
| 3.3.2.5 | adapted | IPv6 is off (D15): the kernel has no `net.ipv6` sysctl to set | tests/kernel.nix |
| 3.3.2.6 | adapted | IPv6 is off (D15): the kernel has no `net.ipv6` sysctl to set | tests/kernel.nix |
| 3.3.2.7 | adapted | IPv6 is off (D15): the kernel has no `net.ipv6` sysctl to set | tests/kernel.nix |
| 3.3.2.8 | adapted | IPv6 is off (D15): the kernel has no `net.ipv6` sysctl to set | tests/kernel.nix |

### Section 4

The host firewall: 5 controls.

| Control | Status | How, or why not | Test |
|---|---|---|---|
| 4.1.1 | waived | No firewall of the node's own: Cilium's host firewall, whose rules are the cluster's (D29, R20) | |
| 4.1.2 | waived | No firewall of the node's own: Cilium's host firewall, whose rules are the cluster's (D29, R20) | |
| 4.1.3 | waived | No firewall of the node's own: Cilium's host firewall, whose rules are the cluster's (D29, R20) | |
| 4.1.4 | waived | No firewall of the node's own: Cilium's host firewall, whose rules are the cluster's (D29, R20) | |
| 4.1.5 | waived | No firewall of the node's own: Cilium's host firewall, whose rules are the cluster's (D29, R20) | |

### Section 5

sshd, sudo, PAM and accounts: 74 controls.

| Control | Status | How, or why not | Test |
|---|---|---|---|
| 5.1.1 | adapted | Written by the build, owned by root, and read-only. Everyone can read it: it holds no secret | tests/node.nix |
| 5.1.2 | adapted | NixOS writes one file: there is no `sshd_config.d` | tests/node.nix |
| 5.1.3 | implemented | `sshd-keygen` creates them for root alone | tests/node.nix |
| 5.1.4 | implemented | `sshd-keygen` creates them, and root alone writes them | tests/node.nix |
| 5.1.5 | adapted | No list of users, whose names Cluster API chooses: only those it gives a key can log in, and never root | tests/node.nix |
| 5.1.6 | implemented | `Banner` | tests/node.nix |
| 5.1.7 | implemented | NixOS's list: ChaCha20, AES-GCM and AES-CTR | tests/node.nix |
| 5.1.8 | implemented | `ClientAliveInterval 300`, `ClientAliveCountMax 1` | tests/node.nix |
| 5.1.9 | implemented | `DisableForwarding yes` | tests/node.nix |
| 5.1.10 | implemented | OpenSSH's default, or built without it | tests/node.nix |
| 5.1.11 | implemented | OpenSSH's default | tests/node.nix |
| 5.1.12 | implemented | OpenSSH's default | tests/node.nix |
| 5.1.13 | implemented | NixOS's list has no SHA-1 | tests/node.nix |
| 5.1.14 | implemented | `mlkem768x25519-sha256` comes first | tests/node.nix |
| 5.1.15 | implemented | `LoginGraceTime 60` | tests/node.nix |
| 5.1.16 | implemented | `LogLevel VERBOSE` | tests/node.nix |
| 5.1.17 | implemented | HMAC with SHA-2 only | tests/node.nix |
| 5.1.18 | implemented | `MaxAuthTries 3` | tests/node.nix |
| 5.1.19 | implemented | `MaxSessions 10` | tests/node.nix |
| 5.1.20 | implemented | `MaxStartups 10:30:60` | tests/node.nix |
| 5.1.21 | implemented | OpenSSH's default | tests/node.nix |
| 5.1.22 | implemented | `PermitRootLogin no` | tests/node.nix |
| 5.1.23 | implemented | OpenSSH's default | tests/node.nix |
| 5.1.24 | implemented | `UsePAM yes` | tests/node.nix |
| 5.2.1 | implemented | `security.sudo` | tests/node.nix |
| 5.2.2 | implemented | `Defaults use_pty` | tests/node.nix |
| 5.2.3 | adapted | sudo logs to the journal, which is kept across reboots, not to a file of its own | tests/node.nix |
| 5.2.4 | waived | Users have no password to give (D28) | |
| 5.2.5 | implemented | No rule of ours has `!authenticate` | tests/node.nix |
| 5.2.6 | implemented | `timestamp_timeout=0`: sudo remembers no password | tests/node.nix |
| 5.2.7 | implemented | Stricter: `su` is not set-user-ID, so it works for root alone | tests/node.nix |
| 5.3.1.1 | implemented | Built with the system | tests/node.nix |
| 5.3.1.2 | implemented | linux-pam's own modules, built with the system | tests/node.nix |
| 5.3.1.3 | waived | No password logs in, and no user sets one | |
| 5.3.1.4 | waived | No password logs in, and no user sets one | |
| 5.3.2.1 | implemented | In every service that checks a password | tests/node.nix |
| 5.3.2.2 | implemented | In `login` and `sudo`. Not in `sshd`, which takes keys only: wrong passwords at the console must not lock a key out | tests/node.nix |
| 5.3.2.3 | waived | No password logs in, and no user sets one | |
| 5.3.2.4 | waived | No password logs in, and no user sets one | |
| 5.3.3.1.1 | implemented | `deny=3` | tests/node.nix |
| 5.3.3.1.2 | implemented | `unlock_time=900` | tests/node.nix |
| 5.3.3.1.3 | implemented | `even_deny_root`, `root_unlock_time=60` | tests/node.nix |
| 5.3.3.2.1 | waived | No password logs in, and no user sets one | |
| 5.3.3.2.2 | waived | No password logs in, and no user sets one | |
| 5.3.3.2.3 | waived | No password logs in, and no user sets one | |
| 5.3.3.2.4 | waived | No password logs in, and no user sets one | |
| 5.3.3.2.5 | waived | No password logs in, and no user sets one | |
| 5.3.3.2.6 | waived | No password logs in, and no user sets one | |
| 5.3.3.2.7 | waived | No password logs in, and no user sets one | |
| 5.3.3.2.8 | waived | No password logs in, and no user sets one | |
| 5.3.3.3.1 | waived | No password logs in, and no user sets one | |
| 5.3.3.3.2 | waived | No password logs in, and no user sets one | |
| 5.3.3.3.3 | waived | No password logs in, and no user sets one | |
| 5.3.3.4.1 | implemented | Removed from every service: NixOS sets it when a password changes | tests/node.nix |
| 5.3.3.4.2 | implemented | NixOS does not set it | tests/node.nix |
| 5.3.3.4.3 | implemented | yescrypt, from `login.defs` | tests/node.nix |
| 5.3.3.4.4 | waived | No module before `pam_unix` asks for the new password | |
| 5.4.1.1 | waived | `pam_unix` applies it to accounts with a locked password too: it would end up refusing their SSH keys | |
| 5.4.1.2 | waived | No password logs in, and no user sets one | |
| 5.4.1.3 | waived | Passwords do not expire (5.4.1.1) | |
| 5.4.1.4 | implemented | `ENCRYPT_METHOD YESCRYPT` | tests/node.nix |
| 5.4.1.5 | waived | Counted from a password's expiry, and none expires (5.4.1.1) | |
| 5.4.1.6 | waived | No password logs in, and no user sets one | |
| 5.4.2.1 | implemented | `userborn` writes the accounts of the build | tests/node.nix |
| 5.4.2.2 | implemented | `userborn` writes the accounts of the build | tests/node.nix |
| 5.4.2.3 | implemented | `userborn` writes the groups of the build | tests/node.nix |
| 5.4.2.4 | implemented | root's password is locked, and sshd refuses root | tests/node.nix |
| 5.4.2.5 | adapted | NixOS writes it: directories of the store and of root | tests/node.nix |
| 5.4.2.6 | implemented | `umask 027` | tests/node.nix |
| 5.4.2.7 | implemented | `nologin` | tests/node.nix |
| 5.4.2.8 | implemented | No account has a password | tests/node.nix |
| 5.4.3.1 | implemented | `/etc/shells` lists bash and sh only | tests/node.nix |
| 5.4.3.2 | implemented | `readonly TMOUT=900` in every interactive bash | tests/node.nix |
| 5.4.3.3 | implemented | `umask 027` | tests/node.nix |

### Section 6

journald, rsyslog, auditd and file integrity: 72 controls.

| Control | Status | How, or why not | Test |
|---|---|---|---|
| 6.1.1.1.1 | implemented | journald runs | tests/node.nix |
| 6.1.1.1.2 | implemented | Not in the system | tests/node.nix |
| 6.1.1.1.3 | waived | No rsyslog: journald keeps the logs, and the cluster's Vector DaemonSet ships them (R19) | |
| 6.1.1.1.4 | implemented | Files are 640, group `systemd-journal` | tests/node.nix |
| 6.1.1.1.5 | implemented | `SystemMaxUse=2G` | tests/node.nix |
| 6.1.1.1.6 | implemented | `Storage=persistent` | tests/node.nix |
| 6.1.1.1.7 | implemented | `Compress=true` | tests/node.nix |
| 6.1.2.1 | waived | No rsyslog: journald keeps the logs, and the cluster's Vector DaemonSet ships them (R19) | |
| 6.1.2.2 | waived | No rsyslog: journald keeps the logs, and the cluster's Vector DaemonSet ships them (R19) | |
| 6.1.2.3 | waived | No rsyslog: journald keeps the logs, and the cluster's Vector DaemonSet ships them (R19) | |
| 6.1.2.4 | waived | No rsyslog: journald keeps the logs, and the cluster's Vector DaemonSet ships them (R19) | |
| 6.1.2.5 | waived | No rsyslog: journald keeps the logs, and the cluster's Vector DaemonSet ships them (R19) | |
| 6.1.2.6 | implemented | Nothing listens for logs | tests/node.nix |
| 6.1.2.7 | waived | No logrotate: journald and auditd rotate their own files | |
| 6.1.3.1 | implemented | 640 at most, but for the records of logins: `btmp` is 660, `wtmp` and `lastlog` 664, group `utmp` | tests/node.nix |
| 6.2.1.1 | implemented | auditd runs, and writes the records the test looks for | tests/node.nix |
| 6.2.1.2 | implemented | auditd runs, and writes the records the test looks for | tests/node.nix |
| 6.2.1.3 | implemented | `audit=1` | tests/node.nix |
| 6.2.1.4 | implemented | `audit_backlog_limit=8192` | tests/node.nix |
| 6.2.2.1 | implemented | `max_log_file = 32` | tests/node.nix |
| 6.2.2.2 | waived | Keeping every log fills the disk: auditd rotates them (D16) | |
| 6.2.2.3 | waived | Halting makes a full audit log a way to stop nodes (D16) | |
| 6.2.2.4 | adapted | A warning in the journal at 25% left, then the oldest file goes at 10% (D16) | tests/node.nix |
| 6.2.3.1 | adapted | The whole of `/etc` is watched. Login sessions only: services and pods are not audited (R25) | tests/node.nix |
| 6.2.3.2 | implemented | Every command of a login session is recorded, this one included | tests/node.nix |
| 6.2.3.3 | adapted | sudo logs to the journal: the whole of `/var/log` is watched | tests/node.nix |
| 6.2.3.4 | adapted | Login sessions only: services and pods are not audited (R25) | tests/node.nix |
| 6.2.3.5 | adapted | Login sessions only: services and pods are not audited (R25) | tests/node.nix |
| 6.2.3.6 | adapted | The whole of `/etc` is watched. Login sessions only: services and pods are not audited (R25) | tests/node.nix |
| 6.2.3.7 | adapted | The whole of `/etc` is watched. Login sessions only: services and pods are not audited (R25) | tests/node.nix |
| 6.2.3.8 | adapted | The whole of `/etc` is watched. Login sessions only: services and pods are not audited (R25) | tests/node.nix |
| 6.2.3.9 | adapted | No NetworkManager: systemd-networkd's files are in `/etc`, which is watched whole | tests/node.nix |
| 6.2.3.10 | implemented | Every command of a login session is recorded, this one included | tests/node.nix |
| 6.2.3.11 | implemented | Rule `access`: a file opened or truncated, and refused | tests/node.nix |
| 6.2.3.12 | adapted | The whole of `/etc` is watched. Login sessions only: services and pods are not audited (R25) | tests/node.nix |
| 6.2.3.13 | adapted | The whole of `/etc` is watched. Login sessions only: services and pods are not audited (R25) | tests/node.nix |
| 6.2.3.14 | adapted | The whole of `/etc` is watched. Login sessions only: services and pods are not audited (R25) | tests/node.nix |
| 6.2.3.15 | adapted | The whole of `/etc` is watched. Login sessions only: services and pods are not audited (R25) | tests/node.nix |
| 6.2.3.16 | adapted | The whole of `/etc` is watched. Login sessions only: services and pods are not audited (R25) | tests/node.nix |
| 6.2.3.17 | adapted | The whole of `/etc` is watched. Login sessions only: services and pods are not audited (R25) | tests/node.nix |
| 6.2.3.18 | implemented | Rule `permissions` | tests/node.nix |
| 6.2.3.19 | implemented | Rule `permissions` | tests/node.nix |
| 6.2.3.20 | implemented | Rule `permissions` | tests/node.nix |
| 6.2.3.21 | implemented | Rule `mounts`, with the calls that replaced `mount` | tests/node.nix |
| 6.2.3.22 | adapted | Login sessions only: services and pods are not audited (R25) | tests/node.nix |
| 6.2.3.23 | adapted | Login sessions only: services and pods are not audited (R25) | tests/node.nix |
| 6.2.3.24 | implemented | Rule `delete` | tests/node.nix |
| 6.2.3.25 | implemented | Rule `delete` | tests/node.nix |
| 6.2.3.26 | adapted | The profiles are in the store, which is read-only. The whole of `/etc` is watched. Login sessions only: services and pods are not audited (R25) | tests/node.nix |
| 6.2.3.27 | implemented | Every command of a login session is recorded, this one included | tests/node.nix |
| 6.2.3.28 | implemented | Every command of a login session is recorded, this one included | tests/node.nix |
| 6.2.3.29 | implemented | Every command of a login session is recorded, this one included | tests/node.nix |
| 6.2.3.30 | implemented | Every command of a login session is recorded, this one included | tests/node.nix |
| 6.2.3.31 | implemented | Every command of a login session is recorded, this one included | tests/node.nix |
| 6.2.3.32 | implemented | Rule `modules` | tests/node.nix |
| 6.2.3.33 | implemented | Rule `modules` | tests/node.nix |
| 6.2.3.34 | implemented | `-c`, and the unit failed when a rule does not load | tests/node.nix |
| 6.2.3.35 | implemented | `-e 2` | tests/node.nix |
| 6.2.3.36 | implemented | The rules are a file of the store, loaded once and locked | tests/node.nix |
| 6.2.4.1 | implemented | 600 | tests/node.nix |
| 6.2.4.2 | implemented | root | tests/node.nix |
| 6.2.4.3 | implemented | root | tests/node.nix |
| 6.2.4.4 | implemented | 700 | tests/node.nix |
| 6.2.4.5 | adapted | 444 in the read-only store, where the control asks for 640: they hold no secret | tests/node.nix |
| 6.2.4.6 | implemented | root | tests/node.nix |
| 6.2.4.7 | implemented | root | tests/node.nix |
| 6.2.4.8 | implemented | 555, in the read-only store | tests/node.nix |
| 6.2.4.9 | implemented | root | tests/node.nix |
| 6.2.4.10 | implemented | root | tests/node.nix |
| 6.3.1 | adapted | No AIDE. The programs and the `/etc` of the image are in the store, where dm-verity checks every block read. Changes to `/etc` by a login session are audited | tests/disk-image.nix |
| 6.3.2 | adapted | No AIDE. The programs and the `/etc` of the image are in the store, where dm-verity checks every block read. Changes to `/etc` by a login session are audited | tests/disk-image.nix |
| 6.3.3 | adapted | The audit tools are in the store, where dm-verity checks every block read | tests/disk-image.nix |

### Section 7

Access to system files, users and groups: 24 controls.

| Control | Status | How, or why not | Test |
|---|---|---|---|
| 7.1.1 | implemented | Root's, and nobody else writes it | tests/node.nix |
| 7.1.2 | implemented | Root's, and nobody else writes it | tests/node.nix |
| 7.1.3 | implemented | Root's, and nobody else writes it | tests/node.nix |
| 7.1.4 | implemented | Root's, and nobody else writes it | tests/node.nix |
| 7.1.5 | implemented | Root's, and no other user reads it | tests/node.nix |
| 7.1.6 | implemented | Root's, and no other user reads it | tests/node.nix |
| 7.1.7 | implemented | No such file: groups have no password. One that appeared would be checked like `/etc/shadow` | tests/node.nix |
| 7.1.8 | implemented | No such file: groups have no password. One that appeared would be checked like `/etc/shadow` | tests/node.nix |
| 7.1.9 | implemented | Read-only, and root's | tests/node.nix |
| 7.1.10 | implemented | No such file: no old password is kept | tests/node.nix |
| 7.1.11 | implemented | No file that everyone can write, and no such directory without the sticky bit | tests/node.nix |
| 7.1.12 | implemented | None | tests/node.nix |
| 7.1.13 | implemented | Three programs: sudo, sudoedit and `unix_chkpwd`. The test fails on a fourth | tests/node.nix |
| 7.2.1 | implemented | Every account's is in `/etc/shadow` | tests/node.nix |
| 7.2.2 | implemented | Every account is locked | tests/node.nix |
| 7.2.3 | implemented | Every one does | tests/node.nix |
| 7.2.4 | implemented | No member | tests/node.nix |
| 7.2.5 | implemented | None | tests/node.nix |
| 7.2.6 | implemented | None | tests/node.nix |
| 7.2.7 | implemented | None | tests/node.nix |
| 7.2.8 | implemented | None | tests/node.nix |
| 7.2.9 | implemented | Mode 0750 or stricter, and its user's | tests/node.nix |
| 7.2.10 | implemented | Nobody else writes them, and there is no `.rhosts`, `.forward` or `.netrc` | tests/node.nix |
| 7.2.11 | implemented | Nobody else writes them | tests/node.nix |

## Anduril NixOS STIG

| Control | Status | How, or why not | Test |
|---|---|---|---|
| V-268078 | waived | No firewall of the node's own: Cilium's host firewall, whose rules are the cluster's (D29, R20) | |
| V-268079 | waived | Nodes have no temporary accounts, and are replaced with each release (D12) | |
| V-268080 | implemented | auditd runs, and writes the records the test looks for | tests/node.nix |
| V-268081 | adapted | Three failures in 15 minutes lock the account for 15 minutes, not until an administrator unlocks it | tests/node.nix |
| V-268082 | adapted | A warning of our own, not the DoW's text, at the console and over SSH | tests/node.nix |
| V-268083 | adapted | A banner of our own, not the text of the United States' Department of Defense | tests/node.nix |
| V-268084 | adapted | No graphical login: neither GDM nor an X server is in the image | tests/programs.nix |
| V-268085 | implemented | `maxlogins 10` | tests/node.nix |
| V-268086 | adapted | No graphical login: neither GDM nor an X server is in the image | tests/programs.nix |
| V-268087 | waived | No session to lock: an idle shell closes after 15 minutes (5.4.3.2) | |
| V-268088 | implemented | `LogLevel VERBOSE` | tests/node.nix |
| V-268089 | adapted | No FIPS mode: ChaCha20 and AES-GCM stay beside AES-CTR | tests/node.nix |
| V-268090 | implemented | auditd runs, and writes the records the test looks for | tests/node.nix |
| V-268091 | implemented | Every command of a login session is recorded, this one included | tests/node.nix |
| V-268092 | implemented | `audit=1` | tests/node.nix |
| V-268093 | implemented | `audit_backlog_limit=8192` | tests/node.nix |
| V-268094 | implemented | Rule `mounts`, with the calls that replaced `mount` | tests/node.nix |
| V-268095 | implemented | Rule `delete` | tests/node.nix |
| V-268096 | implemented | Rule `modules` | tests/node.nix |
| V-268097 | waived | Nodes have no cron | |
| V-268098 | implemented | Rule `access`: a file opened or truncated, and refused | tests/node.nix |
| V-268099 | implemented | Rule `permissions` | tests/node.nix |
| V-268100 | implemented | Rule `permissions` | tests/node.nix |
| V-268101 | implemented | `space_left_action = syslog` | tests/node.nix |
| V-268102 | adapted | The warning comes at 75%. At 90% the oldest file goes (D16) | tests/node.nix |
| V-268103 | implemented | `space_left = 25%` | tests/node.nix |
| V-268104 | implemented | `admin_space_left = 10%` | tests/node.nix |
| V-268105 | adapted | The oldest file goes: halting makes a full audit log a way to stop nodes (D16) | tests/node.nix |
| V-268106 | implemented | `disk_error_action = syslog` | tests/node.nix |
| V-268107 | waived | Shipping logs is the job of the cluster's Vector DaemonSet, not of the node (R19) | |
| V-268108 | waived | Shipping logs is the job of the cluster's Vector DaemonSet, not of the node (R19) | |
| V-268109 | waived | Shipping logs is the job of the cluster's Vector DaemonSet, not of the node (R19) | |
| V-268110 | implemented | auditd's default | tests/node.nix |
| V-268111 | implemented | root | tests/node.nix |
| V-268112 | implemented | root | tests/node.nix |
| V-268113 | implemented | 700 | tests/node.nix |
| V-268114 | implemented | 600 | tests/node.nix |
| V-268115 | implemented | root, group `systemd-journal` | tests/node.nix |
| V-268116 | implemented | root, group `systemd-journal` | tests/node.nix |
| V-268117 | implemented | 2755 | tests/node.nix |
| V-268118 | implemented | 640 | tests/node.nix |
| V-268119 | implemented | `--loginuid-immutable` | tests/node.nix |
| V-268120 | implemented | 444, in the read-only store | tests/node.nix |
| V-268121 | implemented | auditd's files and units are root's, and nobody else writes them | tests/node.nix |
| V-268122 | implemented | auditd's files and units are root's, and nobody else writes them | tests/node.nix |
| V-268123 | implemented | auditd's files and units are root's, and nobody else writes them | tests/node.nix |
| V-268124 | waived | No login with certificates before M8 (D28) | |
| V-268125 | waived | Users' private keys are not on nodes | |
| V-268126 | waived | No password logs in, and no user sets one | |
| V-268127 | waived | No password logs in, and no user sets one | |
| V-268128 | waived | No password logs in, and no user sets one | |
| V-268129 | waived | No password logs in, and no user sets one | |
| V-268130 | implemented | yescrypt, from `login.defs` | tests/node.nix |
| V-268131 | adapted | No such client in the image but one: busybox, which cloud-init needs for its DHCP client, holds one that is on no PATH | tests/programs.nix |
| V-268132 | waived | No password logs in, and no user sets one | |
| V-268133 | waived | `pam_unix` applies it to accounts with a locked password too: it would end up refusing their SSH keys | |
| V-268134 | waived | No password logs in, and no user sets one | |
| V-268135 | implemented | No two accounts share an identifier | tests/node.nix |
| V-268136 | waived | One factor, a key (D28) | |
| V-268137 | implemented | `PermitRootLogin no` | tests/node.nix |
| V-268138 | implemented | root's password is locked | tests/node.nix |
| V-268139 | waived | No USBGuard: the kernel has no driver for USB storage, and other USB devices are trusted like the machine they are plugged into | |
| V-268140 | implemented | No file that everyone can write, and no such directory without the sticky bit | tests/node.nix |
| V-268141 | implemented | TCP syncookies | tests/cluster.nix |
| V-268142 | implemented | Stricter: `ClientAliveInterval 300` | tests/node.nix |
| V-268143 | implemented | `ClientAliveCountMax 1` | tests/node.nix |
| V-268144 | waived | Bare metal disks are encrypted (`tests/disk-key.nix`), those of virtual machines are not: no TPM to hold a key (R17) | |
| V-268145 | waived | No password logs in, and no user sets one | |
| V-268146 | implemented | The kernel has no driver for it | tests/kernel.nix |
| V-268147 | implemented | The kernel has no driver for it | tests/kernel.nix |
| V-268148 | adapted | Every command of a login session is recorded, what sudo runs included. Services are not (R25) | tests/node.nix |
| V-268149 | waived | NixOS's pool of servers, none of them the USNO's. Authenticated ones come with M4 (D34) | |
| V-268150 | adapted | chrony, not systemd-timesyncd: it steps the clock when it starts, then corrects it all the time (D34) | tests/node.nix |
| V-268151 | adapted | chrony, not systemd-timesyncd (D34) | tests/node.nix |
| V-268152 | adapted | Nobody installs software: Nix is not in the image (D12) | tests/closure.nix |
| V-268153 | adapted | No AIDE. The programs and the `/etc` of the image are in the store, where dm-verity checks every block read. Changes to `/etc` by a login session are audited | tests/disk-image.nix |
| V-268154 | adapted | Nothing is installed: Nix is not in the image (D12). The kernel loads signed modules only (D17) | tests/closure.nix, tests/kernel.nix |
| V-268155 | implemented | `timestamp_timeout=0` | tests/node.nix |
| V-268156 | waived | Users have no password to give (D28) | |
| V-268157 | adapted | The same two algorithms, and their encrypt-then-MAC variants | tests/node.nix |
| V-268158 | waived | No firewall of the node's own (D29, R20). sshd limits the connections that have not logged in | |
| V-268159 | implemented | `services.openssh` | tests/node.nix |
| V-268160 | implemented | `kernel.kptr_restrict` is 2, stricter than the 1 it asks for | tests/cluster.nix |
| V-268161 | implemented | `kernel.randomize_va_space` is 2 | tests/cluster.nix |
| V-268163 | implemented | Rule `permissions` | tests/node.nix |
| V-268164 | implemented | Every command of a login session is recorded, this one included | tests/node.nix |
| V-268165 | implemented | Every command of a login session is recorded, this one included | tests/node.nix |
| V-268166 | adapted | Login sessions only: services and pods are not audited (R25) | tests/node.nix |
| V-268167 | adapted | The whole of `/etc` is watched. Login sessions only: services and pods are not audited (R25) | tests/node.nix |
| V-268168 | waived | FIPS mode is not a goal (D6) | |
| V-268169 | waived | No password logs in, and no user sets one | |
| V-268170 | waived | No password logs in, and no user sets one | |
| V-268171 | implemented | `pam_faildelay` in `login`, four seconds: PAM does not read `FAIL_DELAY` | tests/node.nix |
| V-268172 | implemented | NixOS's default: the consoles ask for a login | tests/node.nix |
| V-268173 | implemented | AppArmor is enabled, and sshd runs under its profile | tests/node.nix |
| V-268174 | waived | Counted from a password's expiry, and none expires (5.4.1.1) | |
| V-268175 | adapted | yescrypt, not SHA-512: no FIPS mode | tests/node.nix |
| V-268176 | implemented | `UsePAM yes` | tests/node.nix |
| V-268177 | waived | One factor, a key (D28) | |
| V-268178 | waived | Nothing caches credentials: no SSSD | |
| V-268179 | waived | No login with certificates before M8 (D28) | |
| V-268180 | implemented | The test fails once the NixOS release is no longer supported | tests/node.nix |
| V-268181 | implemented | `UMASK 077`, NixOS's default | tests/node.nix |

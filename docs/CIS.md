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
| 1.2.1.1 | open | | |
| 1.2.1.2 | open | | |
| 1.2.1.3 | open | | |
| 1.2.1.4 | open | | |
| 1.2.1.5 | open | | |
| 1.2.1.6 | open | | |
| 1.2.1.7 | open | | |
| 1.2.1.8 | open | | |
| 1.2.1.9 | open | | |
| 1.2.1.10 | open | | |
| 1.2.1.11 | open | | |
| 1.2.1.12 | open | | |
| 1.2.1.13 | open | | |
| 1.2.1.14 | open | | |
| 1.2.1.15 | open | | |
| 1.2.2.1 | open | | |
| 1.3.1.1 | adapted | The parser is in the system, which loads its profiles at boot. The tools that edit profiles are not: profiles change with a release | tests/node.nix |
| 1.3.1.2 | implemented | `apparmor` is in `lsm=`, and in the list the kernel reports | tests/kernel.nix |
| 1.3.1.3 | adapted | Every profile enforces but `runc`, which allows everything: containerd starts containers with it, and privileged ones stay under it | tests/cluster.nix |
| 1.3.1.4 | implemented | `kernel.apparmor_restrict_unprivileged_unconfined` is 1 | tests/cluster.nix |
| 1.4.1 | open | | |
| 1.4.2 | open | | |
| 1.5.1 | implemented | `fs.protected_hardlinks` is 1 | tests/cluster.nix |
| 1.5.2 | implemented | `fs.protected_symlinks` is 1 | tests/cluster.nix |
| 1.5.3 | adapted | `kernel.yama.ptrace_scope` is 2, where ComplianceAsCode's rule sets 1: attaching to a process takes `CAP_SYS_PTRACE` | tests/cluster.nix |
| 1.5.4 | implemented | `fs.suid_dumpable` is 0 | tests/cluster.nix |
| 1.5.5 | implemented | `kernel.dmesg_restrict` is 1 | tests/cluster.nix |
| 1.5.6 | open | | |
| 1.5.7 | open | | |
| 1.5.8 | adapted | `kernel.kptr_restrict` is 2, where ComplianceAsCode's rule sets 1: kernel addresses are hidden from root too | tests/cluster.nix |
| 1.5.9 | implemented | `kernel.randomize_va_space` is 2 | tests/cluster.nix |
| 1.5.10 | open | | |
| 1.5.11 | open | | |
| 1.5.12 | open | | |
| 1.6.1 | open | | |
| 1.6.2 | open | | |
| 1.6.3 | open | | |
| 1.6.4 | open | | |
| 1.6.5 | open | | |
| 1.6.6 | open | | |
| 1.6.7 | open | | |
| 1.6.8 | open | | |
| 1.6.9 | open | | |
| 1.6.10 | open | | |
| 1.6.11 | open | | |
| 1.6.12 | open | | |
| 1.7.1 | open | | |
| 1.7.2 | open | | |
| 1.7.3 | open | | |
| 1.7.4 | open | | |
| 1.7.5 | open | | |
| 1.7.6 | open | | |
| 1.7.7 | open | | |

### Section 2

Services, clients, time synchronisation and job schedulers: 45 controls.

| Control | Status | How, or why not | Test |
|---|---|---|---|
| 2.1.1 | open | | |
| 2.1.2 | open | | |
| 2.1.3 | open | | |
| 2.1.4 | open | | |
| 2.1.5 | open | | |
| 2.1.6 | open | | |
| 2.1.7 | open | | |
| 2.1.8 | open | | |
| 2.1.9 | open | | |
| 2.1.10 | open | | |
| 2.1.11 | open | | |
| 2.1.12 | open | | |
| 2.1.13 | open | | |
| 2.1.14 | open | | |
| 2.1.15 | open | | |
| 2.1.16 | open | | |
| 2.1.17 | open | | |
| 2.1.18 | open | | |
| 2.1.19 | open | | |
| 2.1.20 | open | | |
| 2.1.21 | open | | |
| 2.1.22 | open | | |
| 2.1.23 | open | | |
| 2.2.1 | open | | |
| 2.2.2 | open | | |
| 2.2.3 | open | | |
| 2.2.4 | open | | |
| 2.2.5 | open | | |
| 2.2.6 | open | | |
| 2.3.1.1 | open | | |
| 2.3.2.1 | open | | |
| 2.3.2.2 | open | | |
| 2.3.3.1 | open | | |
| 2.3.3.2 | open | | |
| 2.3.3.3 | open | | |
| 2.4.1.1 | open | | |
| 2.4.1.2 | open | | |
| 2.4.1.3 | open | | |
| 2.4.1.4 | open | | |
| 2.4.1.5 | open | | |
| 2.4.1.6 | open | | |
| 2.4.1.7 | open | | |
| 2.4.1.8 | open | | |
| 2.4.1.9 | open | | |
| 2.4.2.1 | open | | |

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
| 3.3.1.19 | open | | |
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
| 4.1.1 | open | | |
| 4.1.2 | open | | |
| 4.1.3 | open | | |
| 4.1.4 | open | | |
| 4.1.5 | open | | |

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
| 7.1.1 | open | | |
| 7.1.2 | open | | |
| 7.1.3 | open | | |
| 7.1.4 | open | | |
| 7.1.5 | open | | |
| 7.1.6 | open | | |
| 7.1.7 | open | | |
| 7.1.8 | open | | |
| 7.1.9 | open | | |
| 7.1.10 | open | | |
| 7.1.11 | open | | |
| 7.1.12 | open | | |
| 7.1.13 | open | | |
| 7.2.1 | open | | |
| 7.2.2 | open | | |
| 7.2.3 | open | | |
| 7.2.4 | open | | |
| 7.2.5 | open | | |
| 7.2.6 | open | | |
| 7.2.7 | open | | |
| 7.2.8 | open | | |
| 7.2.9 | open | | |
| 7.2.10 | open | | |
| 7.2.11 | open | | |

## Anduril NixOS STIG

| Control | Status | How, or why not | Test |
|---|---|---|---|
| V-268078 | open | | |
| V-268079 | waived | Nodes have no temporary accounts, and are replaced with each release (D12) | |
| V-268080 | implemented | auditd runs, and writes the records the test looks for | tests/node.nix |
| V-268081 | adapted | Three failures in 15 minutes lock the account for 15 minutes, not until an administrator unlocks it | tests/node.nix |
| V-268082 | open | | |
| V-268083 | adapted | A banner of our own, not the text of the United States' Department of Defense | tests/node.nix |
| V-268084 | open | | |
| V-268085 | implemented | `maxlogins 10` | tests/node.nix |
| V-268086 | open | | |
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
| V-268121 | open | | |
| V-268122 | open | | |
| V-268123 | open | | |
| V-268124 | waived | No login with certificates before M8 (D28) | |
| V-268125 | waived | Users' private keys are not on nodes | |
| V-268126 | waived | No password logs in, and no user sets one | |
| V-268127 | waived | No password logs in, and no user sets one | |
| V-268128 | waived | No password logs in, and no user sets one | |
| V-268129 | waived | No password logs in, and no user sets one | |
| V-268130 | implemented | yescrypt, from `login.defs` | tests/node.nix |
| V-268131 | open | | |
| V-268132 | waived | No password logs in, and no user sets one | |
| V-268133 | waived | `pam_unix` applies it to accounts with a locked password too: it would end up refusing their SSH keys | |
| V-268134 | waived | No password logs in, and no user sets one | |
| V-268135 | implemented | No two accounts share an identifier | tests/node.nix |
| V-268136 | waived | One factor, a key (D28) | |
| V-268137 | implemented | `PermitRootLogin no` | tests/node.nix |
| V-268138 | implemented | root's password is locked | tests/node.nix |
| V-268139 | open | | |
| V-268140 | open | | |
| V-268141 | open | | |
| V-268142 | implemented | Stricter: `ClientAliveInterval 300` | tests/node.nix |
| V-268143 | implemented | `ClientAliveCountMax 1` | tests/node.nix |
| V-268144 | open | | |
| V-268145 | waived | No password logs in, and no user sets one | |
| V-268146 | open | | |
| V-268147 | open | | |
| V-268148 | open | | |
| V-268149 | open | | |
| V-268150 | open | | |
| V-268151 | open | | |
| V-268152 | open | | |
| V-268153 | open | | |
| V-268154 | open | | |
| V-268155 | implemented | `timestamp_timeout=0` | tests/node.nix |
| V-268156 | waived | Users have no password to give (D28) | |
| V-268157 | adapted | The same two algorithms, and their encrypt-then-MAC variants | tests/node.nix |
| V-268158 | open | | |
| V-268159 | implemented | `services.openssh` | tests/node.nix |
| V-268160 | open | | |
| V-268161 | implemented | `kernel.randomize_va_space` is 2 | tests/cluster.nix |
| V-268163 | implemented | Rule `permissions` | tests/node.nix |
| V-268164 | implemented | Every command of a login session is recorded, this one included | tests/node.nix |
| V-268165 | implemented | Every command of a login session is recorded, this one included | tests/node.nix |
| V-268166 | adapted | Login sessions only: services and pods are not audited (R25) | tests/node.nix |
| V-268167 | adapted | The whole of `/etc` is watched. Login sessions only: services and pods are not audited (R25) | tests/node.nix |
| V-268168 | open | | |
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
| V-268180 | open | | |
| V-268181 | implemented | `UMASK 077`, NixOS's default | tests/node.nix |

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

- **CIS**: the identifiers and the titles are those of ComplianceAsCode's
  control file, `products/ubuntu2604/controls/cis_ubuntu2604.yml` of
  `ComplianceAsCode/content` at `d03edcc0`, under BSD-3-Clause. The check
  downloads it by its hash (`tests/controls.nix`). The file belongs to a
  profile its authors title "DRAFT". The benchmark itself was not read:
  what a control asks beyond its title is read from ComplianceAsCode's
  rules. The titles are CIS's, whose benchmarks are published under
  CC BY-NC-SA 4.0 (`cisecurity.org/terms-and-conditions-table-of-contents`,
  read 2026-12-26).
- **STIG**: the identifiers, those of the groups, and the titles are those
  of DISA's `U_Anduril_NixOS_STIG_V1R3_Manual-xccdf.xml`, dated 30 Sep
  2026. DISA removes the archive of a release once the next is out, so
  `tests/controls/stig.toml` keeps the identifiers, with the archive's
  address and hash.

## CIS Ubuntu Linux 26.04 LTS

### Section 1

File systems and their mounts, packages, AppArmor, the boot loader, process
hardening, banners and GDM: 90 controls.

| Control | Title | Status | How, or why not | Test |
|---|---|---|---|---|
| 1.1.1.1 | Ensure cramfs kernel module is not available (Automated) | open | | |
| 1.1.1.2 | Ensure freevxfs kernel module is not available (Automated) | open | | |
| 1.1.1.3 | Ensure hfs kernel module is not available (Automated) | open | | |
| 1.1.1.4 | Ensure hfsplus kernel module is not available (Automated) | open | | |
| 1.1.1.5 | Ensure jffs2 kernel module is not available (Automated) | open | | |
| 1.1.1.6 | Ensure overlay kernel module is not available (Automated) | open | | |
| 1.1.1.7 | Ensure squashfs kernel module is not available (Automated) | open | | |
| 1.1.1.8 | Ensure udf kernel module is not available (Automated) | open | | |
| 1.1.1.9 | Ensure firewire-core kernel module is not available (Automated) | open | | |
| 1.1.1.10 | Ensure usb-storage kernel module is not available (Automated) | open | | |
| 1.1.1.11 | Ensure unused filesystems kernel modules are not available (Manual) | open | | |
| 1.1.2.1.1 | Ensure /tmp is tmpfs or a separate partition (Automated) | open | | |
| 1.1.2.1.2 | Ensure nodev option set on /tmp partition (Automated) | open | | |
| 1.1.2.1.3 | Ensure nosuid option set on /tmp partition (Automated) | open | | |
| 1.1.2.1.4 | Ensure noexec option set on /tmp partition (Automated) | open | | |
| 1.1.2.2.1 | Ensure /dev/shm is tmpfs or a separate partition (Automated) | open | | |
| 1.1.2.2.2 | Ensure nodev option set on /dev/shm partition (Automated) | open | | |
| 1.1.2.2.3 | Ensure nosuid option set on /dev/shm partition (Automated) | open | | |
| 1.1.2.2.4 | Ensure noexec option set on /dev/shm partition (Automated) | open | | |
| 1.1.2.3.1 | Ensure separate partition exists for /home (Automated) | open | | |
| 1.1.2.3.2 | Ensure nodev option set on /home partition (Automated) | open | | |
| 1.1.2.3.3 | Ensure nosuid option set on /home partition (Automated) | open | | |
| 1.1.2.4.1 | Ensure separate partition exists for /var (Automated) | open | | |
| 1.1.2.4.2 | Ensure nodev option set on /var partition (Automated) | open | | |
| 1.1.2.4.3 | Ensure nosuid option set on /var partition (Automated) | open | | |
| 1.1.2.5.1 | Ensure separate partition exists for /var/tmp (Automated) | open | | |
| 1.1.2.5.2 | Ensure nodev option set on /var/tmp partition (Automated) | open | | |
| 1.1.2.5.3 | Ensure nosuid option set on /var/tmp partition (Automated) | open | | |
| 1.1.2.5.4 | Ensure noexec option set on /var/tmp partition (Automated) | open | | |
| 1.1.2.6.1 | Ensure separate partition exists for /var/log (Automated) | open | | |
| 1.1.2.6.2 | Ensure nodev option set on /var/log partition (Automated) | open | | |
| 1.1.2.6.3 | Ensure nosuid option set on /var/log partition (Automated) | open | | |
| 1.1.2.6.4 | Ensure noexec option set on /var/log partition (Automated) | open | | |
| 1.1.2.7.1 | Ensure separate partition exists for /var/log/audit (Automated) | open | | |
| 1.1.2.7.2 | Ensure nodev option set on /var/log/audit partition (Automated) | open | | |
| 1.1.2.7.3 | Ensure nosuid option set on /var/log/audit partition (Automated) | open | | |
| 1.1.2.7.4 | Ensure noexec option set on /var/log/audit partition (Automated) | open | | |
| 1.2.1.1 | Ensure source.list and .source files use the Signed-By option (Manual) | open | | |
| 1.2.1.2 | Ensure weak dependencies are configured (Automated) | open | | |
| 1.2.1.3 | Ensure access to gpg key files are configured (Automated) | open | | |
| 1.2.1.4 | Ensure access to /etc/apt/trusted.gpg.d directory is configured (Automated) | open | | |
| 1.2.1.5 | Ensure access to /etc/apt/auth.conf.d directory is configured (Automated) | open | | |
| 1.2.1.6 | Ensure access to files in /etc/apt/auth.conf.d is configured (Automated) | open | | |
| 1.2.1.7 | Ensure access to /usr/share/keyrings directory is configured (Automated) | open | | |
| 1.2.1.8 | Ensure access to /etc/apt/sources.list.d directory is configured (Automated) | open | | |
| 1.2.1.9 | Ensure access to files in /etc/apt/sources.list.d is configured (Automated) | open | | |
| 1.2.1.10 | Ensure repositories are configured to use HTTPS in /etc/apt/sources.list (Automated) | open | | |
| 1.2.1.11 | Ensure repositories are configured to use HTTPS in /etc/apt/sources.list.d (Automated) | open | | |
| 1.2.1.12 | Ensure AllowInsecureRepositories is configured (Automated) | open | | |
| 1.2.1.13 | Ensure AllowWeakRepositories is configured (Automated) | open | | |
| 1.2.1.14 | Ensure AllowDowngradeToInsecureRepositories is configured (Automated) | open | | |
| 1.2.1.15 | Ensure Acquire::Check-Date is configured (Automated) | open | | |
| 1.2.2.1 | Ensure updates, patches, and additional security software are installed (Manual) | open | | |
| 1.3.1.1 | Ensure apparmor packages are installed (Automated) | open | | |
| 1.3.1.2 | Ensure AppArmor is enabled (Automated) | open | | |
| 1.3.1.3 | Ensure all AppArmor Profiles are enforcing (Automated) | open | | |
| 1.3.1.4 | Ensure kernel.apparmor_restrict_unprivileged_unconfined is configured (Automated) | open | | |
| 1.4.1 | Ensure bootloader password is set (Automated) | open | | |
| 1.4.2 | Ensure access to bootloader config is configured (Automated) | open | | |
| 1.5.1 | Ensure fs.protected_hardlinks is configured (Automated) | open | | |
| 1.5.2 | Ensure fs.protected_symlinks is configured (Automated) | open | | |
| 1.5.3 | Ensure kernel.yama.ptrace_scope is configured (Automated) | open | | |
| 1.5.4 | Ensure fs.suid_dumpable is configured (Automated) | open | | |
| 1.5.5 | Ensure kernel.dmesg_restrict is configured (Automated) | open | | |
| 1.5.6 | Ensure prelink is not installed (Automated) | open | | |
| 1.5.7 | Ensure Automatic Error Reporting is configured (Automated) | open | | |
| 1.5.8 | Ensure kernel.kptr_restrict is configured (Automated) | open | | |
| 1.5.9 | Ensure kernel.randomize_va_space is configured (Automated) | open | | |
| 1.5.10 | Ensure core file size is configured (Automated) | open | | |
| 1.5.11 | Ensure systemd-coredump ProcessSizeMax is configured (Automated) | open | | |
| 1.5.12 | Ensure systemd-coredump Storage is configured (Automated) | open | | |
| 1.6.1 | Ensure /etc/motd is configured (Automated) | open | | |
| 1.6.2 | Ensure /etc/issue is configured (Automated) | open | | |
| 1.6.3 | Ensure /etc/issue.net is configured (Automated) | open | | |
| 1.6.4 | Ensure pam_motd is configured (Automated) | open | | |
| 1.6.5 | Ensure sshd warning Banner is configured (Automated) | open | | |
| 1.6.6 | Ensure access to /etc/motd is configured (Automated) | open | | |
| 1.6.7 | Ensure access to /etc/issue is configured (Automated) | open | | |
| 1.6.8 | Ensure access to /etc/issue.net is configured (Automated) | open | | |
| 1.6.9 | Ensure access to pam_motd file is configured (Automated) | open | | |
| 1.6.10 | Ensure access to sshd warning banner is configured (Automated) | open | | |
| 1.6.11 | Ensure update-notifier-motd.service is not in use (Automated) | open | | |
| 1.6.12 | Ensure update-notifier-motd.timer is not in use (Automated) | open | | |
| 1.7.1 | Ensure GDM login banner is configured (Automated) | open | | |
| 1.7.2 | Ensure GDM disable-user-list is configured (Automated) | open | | |
| 1.7.3 | Ensure GDM screen lock is configured (Automated) | open | | |
| 1.7.4 | Ensure GDM automount is configured (Automated) | open | | |
| 1.7.5 | Ensure GDM autorun-never is configured (Automated) | open | | |
| 1.7.6 | Ensure XDMCP is not enabled (Automated) | open | | |
| 1.7.7 | Ensure Xwayland is configured (Automated) | open | | |

### Section 2

Services, clients, time synchronisation and job schedulers: 45 controls.

| Control | Title | Status | How, or why not | Test |
|---|---|---|---|---|
| 2.1.1 | Ensure autofs services are not in use (Automated) | open | | |
| 2.1.2 | Ensure avahi daemon services are not in use (Automated) | open | | |
| 2.1.3 | Ensure dhcp server services are not in use (Automated) | open | | |
| 2.1.4 | Ensure dns server services are not in use (Automated) | open | | |
| 2.1.5 | Ensure dnsmasq services are not in use (Automated) | open | | |
| 2.1.6 | Ensure ftp server services are not in use (Automated) | open | | |
| 2.1.7 | Ensure ldap server services are not in use (Automated) | open | | |
| 2.1.8 | Ensure message access server services are not in use (Automated) | open | | |
| 2.1.9 | Ensure network file system services are not in use (Automated) | open | | |
| 2.1.10 | Ensure nis server services are not in use (Automated) | open | | |
| 2.1.11 | Ensure print server services are not in use (Automated) | open | | |
| 2.1.12 | Ensure rpcbind services are not in use (Automated) | open | | |
| 2.1.13 | Ensure rsync services are not in use (Automated) | open | | |
| 2.1.14 | Ensure samba file server services are not in use (Automated) | open | | |
| 2.1.15 | Ensure snmp services are not in use (Automated) | open | | |
| 2.1.16 | Ensure telnet server services are not in use (Automated) | open | | |
| 2.1.17 | Ensure tftp server services are not in use (Automated) | open | | |
| 2.1.18 | Ensure web proxy server services are not in use (Automated) | open | | |
| 2.1.19 | Ensure web server services are not in use (Automated) | open | | |
| 2.1.20 | Ensure xinetd services are not in use (Automated) | open | | |
| 2.1.21 | Ensure X window server services are not in use (Automated) | open | | |
| 2.1.22 | Ensure mail transfer agents are configured for local-only mode (Automated) | open | | |
| 2.1.23 | Ensure only approved services are listening on a network interface (Manual) | open | | |
| 2.2.1 | Ensure nis client is not installed (Automated) | open | | |
| 2.2.2 | Ensure rsh client is not installed (Automated) | open | | |
| 2.2.3 | Ensure talk client is not installed (Automated) | open | | |
| 2.2.4 | Ensure telnet client is not installed (Automated) | open | | |
| 2.2.5 | Ensure ldap client is not installed (Automated) | open | | |
| 2.2.6 | Ensure ftp client is not installed (Automated) | open | | |
| 2.3.1.1 | Ensure a single time synchronization daemon is in use (Automated) | open | | |
| 2.3.2.1 | Ensure systemd-timesyncd is configured with authorized timeserver (Automated) | open | | |
| 2.3.2.2 | Ensure systemd-timesyncd is enabled and running (Automated) | open | | |
| 2.3.3.1 | Ensure chrony is configured (Automated) | open | | |
| 2.3.3.2 | Ensure chrony is running as user _chrony (Automated) | open | | |
| 2.3.3.3 | Ensure chrony is enabled and running (Automated) | open | | |
| 2.4.1.1 | Ensure cron daemon is enabled and active (Automated) | open | | |
| 2.4.1.2 | Ensure access to /etc/crontab is configured (Automated) | open | | |
| 2.4.1.3 | Ensure access to /etc/cron.hourly is configured (Automated) | open | | |
| 2.4.1.4 | Ensure access to /etc/cron.daily is configured (Automated) | open | | |
| 2.4.1.5 | Ensure access to /etc/cron.weekly is configured (Automated) | open | | |
| 2.4.1.6 | Ensure access to /etc/cron.monthly is configured (Automated) | open | | |
| 2.4.1.7 | Ensure access to /etc/cron.yearly is configured (Automated) | open | | |
| 2.4.1.8 | Ensure access to /etc/cron.d is configured (Automated) | open | | |
| 2.4.1.9 | Ensure access to crontab is configured (Automated) | open | | |
| 2.4.2.1 | Ensure access to at is configured (Automated) | open | | |

### Section 3

Network devices, network kernel modules and network sysctls: 37 controls.

| Control | Title | Status | How, or why not | Test |
|---|---|---|---|---|
| 3.1.1 | Ensure IPv6 status is identified (Manual) | implemented | IPv6 is off: `ipv6.disable=1` on the kernel's command line (D15) | tests/kernel.nix |
| 3.1.2 | Ensure wireless interfaces are not available (Automated) | open | | |
| 3.1.3 | Ensure bluetooth services are not in use (Automated) | open | | |
| 3.2.1 | Ensure atm kernel module is not available (Automated) | open | | |
| 3.2.2 | Ensure can kernel module is not available (Automated) | open | | |
| 3.2.3 | Ensure dccp kernel module is not available (Automated) | open | | |
| 3.2.4 | Ensure rds kernel module is not available (Automated) | open | | |
| 3.2.5 | Ensure sctp kernel module is not available (Automated) | open | | |
| 3.2.6 | Ensure tipc kernel module is not available (Automated) | open | | |
| 3.2.7 | Ensure unneeded network protocols are not available (Manual) | open | | |
| 3.3.1.1 | Ensure net.ipv4.ip_forward is configured (Automated) | open | | |
| 3.3.1.2 | Ensure net.ipv4.conf.all.forwarding is configured (Automated) | open | | |
| 3.3.1.3 | Ensure net.ipv4.conf.default.forwarding is configured (Automated) | open | | |
| 3.3.1.4 | Ensure net.ipv4.conf.all.send_redirects is configured (Automated) | open | | |
| 3.3.1.5 | Ensure net.ipv4.conf.default.send_redirects is configured (Automated) | open | | |
| 3.3.1.6 | Ensure net.ipv4.icmp_ignore_bogus_error_responses is configured (Automated) | open | | |
| 3.3.1.7 | Ensure net.ipv4.icmp_echo_ignore_broadcasts is configured (Automated) | open | | |
| 3.3.1.8 | Ensure net.ipv4.conf.all.accept_redirects is configured (Automated) | open | | |
| 3.3.1.9 | Ensure net.ipv4.conf.default.accept_redirects is configured (Automated) | open | | |
| 3.3.1.10 | Ensure net.ipv4.conf.all.secure_redirects is configured (Automated) | open | | |
| 3.3.1.11 | Ensure net.ipv4.conf.default.secure_redirects is configured (Automated) | open | | |
| 3.3.1.12 | Ensure net.ipv4.conf.all.rp_filter is configured (Automated) | open | | |
| 3.3.1.13 | Ensure net.ipv4.conf.default.rp_filter is configured (Automated) | open | | |
| 3.3.1.14 | Ensure net.ipv4.conf.all.accept_source_route is configured (Automated) | open | | |
| 3.3.1.15 | Ensure net.ipv4.conf.default.accept_source_route is configured (Automated) | open | | |
| 3.3.1.16 | Ensure net.ipv4.conf.all.log_martians is configured (Automated) | open | | |
| 3.3.1.17 | Ensure net.ipv4.conf.default.log_martians is configured (Automated) | open | | |
| 3.3.1.18 | Ensure net.ipv4.tcp_syncookies is configured (Automated) | open | | |
| 3.3.1.19 | Ensure net.ipv4.conf.all.route_localnet is configured (Automated) | open | | |
| 3.3.2.1 | Ensure net.ipv6.conf.all.forwarding is configured (Automated) | adapted | IPv6 is off (D15): the kernel has no `net.ipv6` sysctl to set | tests/kernel.nix |
| 3.3.2.2 | Ensure net.ipv6.conf.default.forwarding is configured (Automated) | adapted | IPv6 is off (D15): the kernel has no `net.ipv6` sysctl to set | tests/kernel.nix |
| 3.3.2.3 | Ensure net.ipv6.conf.all.accept_redirects is configured (Automated) | adapted | IPv6 is off (D15): the kernel has no `net.ipv6` sysctl to set | tests/kernel.nix |
| 3.3.2.4 | Ensure net.ipv6.conf.default.accept_redirects is configured (Automated) | adapted | IPv6 is off (D15): the kernel has no `net.ipv6` sysctl to set | tests/kernel.nix |
| 3.3.2.5 | Ensure net.ipv6.conf.all.accept_source_route is configured (Automated) | adapted | IPv6 is off (D15): the kernel has no `net.ipv6` sysctl to set | tests/kernel.nix |
| 3.3.2.6 | Ensure net.ipv6.conf.default.accept_source_route is configured (Automated) | adapted | IPv6 is off (D15): the kernel has no `net.ipv6` sysctl to set | tests/kernel.nix |
| 3.3.2.7 | Ensure net.ipv6.conf.all.accept_ra is configured (Automated) | adapted | IPv6 is off (D15): the kernel has no `net.ipv6` sysctl to set | tests/kernel.nix |
| 3.3.2.8 | Ensure net.ipv6.conf.default.accept_ra is configured (Automated) | adapted | IPv6 is off (D15): the kernel has no `net.ipv6` sysctl to set | tests/kernel.nix |

### Section 4

The host firewall: 5 controls.

| Control | Title | Status | How, or why not | Test |
|---|---|---|---|---|
| 4.1.1 | Ensure ufw is installed (Automated) | open | | |
| 4.1.2 | Ensure ufw service is configured (Automated) | open | | |
| 4.1.3 | Ensure ufw incoming default is configured (Automated) | open | | |
| 4.1.4 | Ensure ufw outgoing default is configured (Automated) | open | | |
| 4.1.5 | Ensure ufw routed default is configured (Automated) | open | | |

### Section 5

sshd, sudo, PAM and accounts: 74 controls.

| Control | Title | Status | How, or why not | Test |
|---|---|---|---|---|
| 5.1.1 | Ensure access to /etc/ssh/sshd_config is configured (Automated) | open | | |
| 5.1.2 | Ensure access to /etc/ssh/sshd_config.d is configured (Automated) | open | | |
| 5.1.3 | Ensure access to SSH private host key files is configured (Automated) | open | | |
| 5.1.4 | Ensure access to SSH public host key files is configured (Automated) | open | | |
| 5.1.5 | Ensure sshd access is configured (Automated) | open | | |
| 5.1.6 | Ensure sshd Banner is configured (Automated) | open | | |
| 5.1.7 | Ensure sshd Ciphers are configured (Automated) | open | | |
| 5.1.8 | Ensure sshd ClientAliveInterval and ClientAliveCountMax are configured (Automated) | open | | |
| 5.1.9 | Ensure sshd DisableForwarding is enabled (Automated) | open | | |
| 5.1.10 | Ensure sshd GSSAPIAuthentication is disabled (Automated) | open | | |
| 5.1.11 | Ensure sshd HostbasedAuthentication is disabled (Automated) | open | | |
| 5.1.12 | Ensure sshd IgnoreRhosts is enabled (Automated) | open | | |
| 5.1.13 | Ensure sshd KexAlgorithms is configured (Automated) | open | | |
| 5.1.14 | Ensure sshd post-quantum key exchange algorithms are configured (Manual) | open | | |
| 5.1.15 | Ensure sshd LoginGraceTime is configured (Automated) | open | | |
| 5.1.16 | Ensure sshd LogLevel is configured (Automated) | open | | |
| 5.1.17 | Ensure sshd MACs are configured (Automated) | open | | |
| 5.1.18 | Ensure sshd MaxAuthTries is configured (Automated) | open | | |
| 5.1.19 | Ensure sshd MaxSessions is configured (Automated) | open | | |
| 5.1.20 | Ensure sshd MaxStartups is configured (Automated) | open | | |
| 5.1.21 | Ensure sshd PermitEmptyPasswords is disabled (Automated) | open | | |
| 5.1.22 | Ensure sshd PermitRootLogin is disabled (Automated) | open | | |
| 5.1.23 | Ensure sshd PermitUserEnvironment is disabled (Automated) | open | | |
| 5.1.24 | Ensure sshd UsePAM is enabled (Automated) | open | | |
| 5.2.1 | Ensure sudo is installed (Automated) | open | | |
| 5.2.2 | Ensure sudo commands use pty (Automated) | open | | |
| 5.2.3 | Ensure sudo log file exists (Automated) | open | | |
| 5.2.4 | Ensure users must provide password for escalation (Automated) | open | | |
| 5.2.5 | Ensure users must provide a password for privilege escalation (Automated) | open | | |
| 5.2.6 | Ensure sudo timestamp_timeout is configured (Automated) | open | | |
| 5.2.7 | Ensure access to the su command is restricted (Automated) | open | | |
| 5.3.1.1 | Ensure latest version of pam is installed (Automated) | open | | |
| 5.3.1.2 | Ensure latest version of libpam-modules is installed (Automated) | open | | |
| 5.3.1.3 | Ensure latest version of libpam-pwquality is installed (Automated) | open | | |
| 5.3.1.4 | Ensure latest version of cracklib-runtime is installed (Automated) | open | | |
| 5.3.2.1 | Ensure pam_unix module is enabled (Automated) | open | | |
| 5.3.2.2 | Ensure pam_faillock module is enabled (Automated) | open | | |
| 5.3.2.3 | Ensure pam_pwquality module is enabled (Automated) | open | | |
| 5.3.2.4 | Ensure pam_pwhistory module is enabled (Automated) | open | | |
| 5.3.3.1.1 | Ensure password failed attempts lockout is configured (Automated) | open | | |
| 5.3.3.1.2 | Ensure password unlock time is configured (Automated) | open | | |
| 5.3.3.1.3 | Ensure password failed attempts lockout includes root account (Automated) | open | | |
| 5.3.3.2.1 | Ensure password number of changed characters is configured (Automated) | open | | |
| 5.3.3.2.2 | Ensure password length is configured (Automated) | open | | |
| 5.3.3.2.3 | Ensure password complexity is configured (Manual) | open | | |
| 5.3.3.2.4 | Ensure password same consecutive characters is configured (Automated) | open | | |
| 5.3.3.2.5 | Ensure password maximum sequential characters is configured (Automated) | open | | |
| 5.3.3.2.6 | Ensure password dictionary check is enabled (Automated) | open | | |
| 5.3.3.2.7 | Ensure password quality checking is enforced (Automated) | open | | |
| 5.3.3.2.8 | Ensure password quality is enforced for the root user (Automated) | open | | |
| 5.3.3.3.1 | Ensure password history remember is configured (Automated) | open | | |
| 5.3.3.3.2 | Ensure password history is enforced for the root user (Automated) | open | | |
| 5.3.3.3.3 | Ensure pam_pwhistory includes use_authtok (Automated) | open | | |
| 5.3.3.4.1 | Ensure pam_unix does not include nullok (Automated) | open | | |
| 5.3.3.4.2 | Ensure pam_unix does not include remember (Automated) | open | | |
| 5.3.3.4.3 | Ensure pam_unix includes a strong password hashing algorithm (Automated) | open | | |
| 5.3.3.4.4 | Ensure pam_unix includes use_authtok (Automated) | open | | |
| 5.4.1.1 | Ensure password expiration is configured (Automated) | open | | |
| 5.4.1.2 | Ensure minimum password days is configured (Manual) | open | | |
| 5.4.1.3 | Ensure password expiration warning days is configured (Automated) | open | | |
| 5.4.1.4 | Ensure strong password hashing algorithm is configured (Automated) | open | | |
| 5.4.1.5 | Ensure inactive password lock is configured (Automated) | open | | |
| 5.4.1.6 | Ensure all users last password change date is in the past (Automated) | open | | |
| 5.4.2.1 | Ensure root is the only UID 0 account (Automated) | open | | |
| 5.4.2.2 | Ensure root is the only GID 0 account (Automated) | open | | |
| 5.4.2.3 | Ensure group root is the only GID 0 group (Automated) | open | | |
| 5.4.2.4 | Ensure root account access is controlled (Automated) | open | | |
| 5.4.2.5 | Ensure root path integrity (Automated) | open | | |
| 5.4.2.6 | Ensure root user umask is configured (Automated) | open | | |
| 5.4.2.7 | Ensure system accounts do not have a valid login shell (Automated) | open | | |
| 5.4.2.8 | Ensure accounts without a valid login shell are locked (Automated) | open | | |
| 5.4.3.1 | Ensure nologin is not listed in /etc/shells (Automated) | open | | |
| 5.4.3.2 | Ensure default user shell timeout is configured (Automated) | open | | |
| 5.4.3.3 | Ensure default user umask is configured (Automated) | open | | |

### Section 6

journald, rsyslog, auditd and file integrity: 72 controls.

| Control | Title | Status | How, or why not | Test |
|---|---|---|---|---|
| 6.1.1.1.1 | Ensure journald service is active (Automated) | open | | |
| 6.1.1.1.2 | Ensure systemd-journal-remote service is not in use (Automated) | open | | |
| 6.1.1.1.3 | Ensure journald is configured to send logs to rsyslog (Automated) | open | | |
| 6.1.1.1.4 | Ensure journald log file access is configured (Manual) | open | | |
| 6.1.1.1.5 | Ensure journald log file rotation is configured (Manual) | open | | |
| 6.1.1.1.6 | Ensure journald Storage is configured (Automated) | open | | |
| 6.1.1.1.7 | Ensure journald Compress is configured (Automated) | open | | |
| 6.1.2.1 | Ensure rsyslog is installed (Automated) | open | | |
| 6.1.2.2 | Ensure rsyslog service is enabled and active (Automated) | open | | |
| 6.1.2.3 | Ensure rsyslog log file creation mode is configured (Automated) | open | | |
| 6.1.2.4 | Ensure rsyslog logging is configured (Manual) | open | | |
| 6.1.2.5 | Ensure rsyslog is configured to send logs to a remote log host (Manual) | open | | |
| 6.1.2.6 | Ensure rsyslog is not configured to receive logs from a remote client (Automated) | open | | |
| 6.1.2.7 | Ensure logrotate is configured (Manual) | open | | |
| 6.1.3.1 | Ensure access to all logfiles has been configured (Automated) | open | | |
| 6.2.1.1 | Ensure auditd packages are installed (Automated) | open | | |
| 6.2.1.2 | Ensure auditd service is enabled and active (Automated) | open | | |
| 6.2.1.3 | Ensure auditing for processes that start prior to auditd is enabled (Automated) | open | | |
| 6.2.1.4 | Ensure audit_backlog_limit is configured (Automated) | open | | |
| 6.2.2.1 | Ensure audit log storage size is configured (Automated) | open | | |
| 6.2.2.2 | Ensure audit logs are not automatically deleted (Automated) | open | | |
| 6.2.2.3 | Ensure system is disabled when audit logs are full (Automated) | open | | |
| 6.2.2.4 | Ensure system warns when audit logs are low on space (Automated) | open | | |
| 6.2.3.1 | Ensure modification of the /etc/sudoers file is collected (Automated) | open | | |
| 6.2.3.2 | Ensure actions as another user are always logged (Automated) | open | | |
| 6.2.3.3 | Ensure events that modify the sudo log file are collected (Automated) | open | | |
| 6.2.3.4 | Ensure events that modify date and time information are collected (Automated) | open | | |
| 6.2.3.5 | Ensure events that modify sethostname and setdomainname are collected (Automated) | open | | |
| 6.2.3.6 | Ensure events that modify /etc/issue and /etc/issue.net are collected (Automated) | open | | |
| 6.2.3.7 | Ensure events that modify /etc/hosts and /etc/hostname are collected (Automated) | open | | |
| 6.2.3.8 | Ensure events that modify the system's network environment are collected (Automated) | open | | |
| 6.2.3.9 | Ensure events that modify /etc/NetworkManager directory are collected (Automated) | open | | |
| 6.2.3.10 | Ensure use of privileged commands are collected (Automated) | open | | |
| 6.2.3.11 | Ensure unsuccessful file access attempts are collected (Automated) | open | | |
| 6.2.3.12 | Ensure events that modify /etc/group information are collected (Automated) | open | | |
| 6.2.3.13 | Ensure events that modify /etc/passwd information are collected (Automated) | open | | |
| 6.2.3.14 | Ensure events that modify /etc/shadow and /etc/gshadow are collected (Automated) | open | | |
| 6.2.3.15 | Ensure events that modify /etc/security/opasswd are collected (Automated) | open | | |
| 6.2.3.16 | Ensure events that modify /etc/nsswitch.conf file are collected (Automated) | open | | |
| 6.2.3.17 | Ensure events that modify /etc/pam.conf and /etc/pam.d/ information are collected (Automated) | open | | |
| 6.2.3.18 | Ensure discretionary access control permission modification events chmod,fchmod,fchmodat,fchmodat2 are collected (Automated) | open | | |
| 6.2.3.19 | Ensure discretionary access control permission modification events chown,fchown,lchown,fchownat are collected (Automated) | open | | |
| 6.2.3.20 | Ensure discretionary access control permission modification events setxattr,lsetxattr,fsetxattr,removexattr,lremovexattr,fremovexattr collected (Automated) | open | | |
| 6.2.3.21 | Ensure successful file system mounts are collected (Automated) | open | | |
| 6.2.3.22 | Ensure session initiation information is collected (Automated) | open | | |
| 6.2.3.23 | Ensure login and logout events are collected (Automated) | open | | |
| 6.2.3.24 | Ensure unlink file deletion events by users are collected (Automated) | open | | |
| 6.2.3.25 | Ensure rename file deletion events by users are collected (Automated) | open | | |
| 6.2.3.26 | Ensure events that modify the system's Mandatory Access Controls are collected (Automated) | open | | |
| 6.2.3.27 | Ensure successful and unsuccessful attempts to use the chcon command are collected (Automated) | open | | |
| 6.2.3.28 | Ensure successful and unsuccessful attempts to use the setfacl command are collected (Automated) | open | | |
| 6.2.3.29 | Ensure successful and unsuccessful attempts to use the chacl command are collected (Automated) | open | | |
| 6.2.3.30 | Ensure successful and unsuccessful attempts to use the usermod command are collected (Automated) | open | | |
| 6.2.3.31 | Ensure kernel module loading unloading and modification is collected (Automated) | open | | |
| 6.2.3.32 | Ensure kernel "init_module" and "finit_module" loading unloading and modification is collected (Automated) | open | | |
| 6.2.3.33 | Ensure kernel "delete_module" loading unloading and modification is collected (Automated) | open | | |
| 6.2.3.34 | Ensure the audit configuration is loaded regardless of errors (Automated) | open | | |
| 6.2.3.35 | Ensure the audit configuration is immutable (Automated) | open | | |
| 6.2.3.36 | Ensure the running and on disk configuration is the same (Manual) | open | | |
| 6.2.4.1 | Ensure audit log files mode is configured (Automated) | open | | |
| 6.2.4.2 | Ensure audit log files owner is configured (Automated) | open | | |
| 6.2.4.3 | Ensure audit log files group owner is configured (Automated) | open | | |
| 6.2.4.4 | Ensure the audit log file directory mode is configured (Automated) | open | | |
| 6.2.4.5 | Ensure audit configuration files mode is configured (Automated) | open | | |
| 6.2.4.6 | Ensure audit configuration files owner is configured (Automated) | open | | |
| 6.2.4.7 | Ensure audit configuration files group owner is configured (Automated) | open | | |
| 6.2.4.8 | Ensure audit tools mode is configured (Automated) | open | | |
| 6.2.4.9 | Ensure audit tools owner is configured (Automated) | open | | |
| 6.2.4.10 | Ensure audit tools group owner is configured (Automated) | open | | |
| 6.3.1 | Ensure AIDE is installed (Automated) | open | | |
| 6.3.2 | Ensure filesystem integrity is regularly checked (Automated) | open | | |
| 6.3.3 | Ensure cryptographic mechanisms are used to protect the integrity of audit tools (Automated) | open | | |

### Section 7

Access to system files, users and groups: 24 controls.

| Control | Title | Status | How, or why not | Test |
|---|---|---|---|---|
| 7.1.1 | Ensure access to /etc/passwd is configured (Automated) | open | | |
| 7.1.2 | Ensure access to /etc/passwd- is configured (Automated) | open | | |
| 7.1.3 | Ensure access to /etc/group is configured (Automated) | open | | |
| 7.1.4 | Ensure access to /etc/group- is configured (Automated) | open | | |
| 7.1.5 | Ensure access to /etc/shadow is configured (Automated) | open | | |
| 7.1.6 | Ensure access to /etc/shadow- is configured (Automated) | open | | |
| 7.1.7 | Ensure access to /etc/gshadow is configured (Automated) | open | | |
| 7.1.8 | Ensure access to /etc/gshadow- is configured (Automated) | open | | |
| 7.1.9 | Ensure access to /etc/shells is configured (Automated) | open | | |
| 7.1.10 | Ensure access to /etc/security/opasswd is configured (Automated) | open | | |
| 7.1.11 | Ensure world writable files and directories are secured (Automated) | open | | |
| 7.1.12 | Ensure no files or directories without an owner and a group exist (Automated) | open | | |
| 7.1.13 | Ensure SUID and SGID files are reviewed (Manual) | open | | |
| 7.2.1 | Ensure accounts in /etc/passwd use shadowed passwords (Automated) | open | | |
| 7.2.2 | Ensure /etc/shadow password fields are not empty (Automated) | open | | |
| 7.2.3 | Ensure all groups in /etc/passwd exist in /etc/group (Automated) | open | | |
| 7.2.4 | Ensure shadow group is empty (Automated) | open | | |
| 7.2.5 | Ensure no duplicate UIDs exist (Automated) | open | | |
| 7.2.6 | Ensure no duplicate GIDs exist (Automated) | open | | |
| 7.2.7 | Ensure no duplicate user names exist (Automated) | open | | |
| 7.2.8 | Ensure no duplicate group names exist (Automated) | open | | |
| 7.2.9 | Ensure local interactive user home directories are configured (Automated) | open | | |
| 7.2.10 | Ensure local interactive user dot files access is configured (Automated) | open | | |
| 7.2.11 | Ensure local interactive user dot directories access is configured (Automated) | open | | |

## Anduril NixOS STIG

| Control | Title | Status | How, or why not | Test |
|---|---|---|---|---|
| V-268078 | NixOS must enable the built-in firewall. | open | | |
| V-268079 | NixOS emergency or temporary user accounts must be provisioned with an expiration time of 72 hours or less. | open | | |
| V-268080 | NixOS must enable the audit daemon. | open | | |
| V-268081 | NixOS must enforce the limit of three consecutive invalid logon attempts by a user during a 15-minute time period. | open | | |
| V-268082 | NixOS must be configured to display the Standard Mandatory DoW Notice and Consent Banner before granting local or remote access to the system via a command line user logon. | open | | |
| V-268083 | NixOS must be configured to display the Standard Mandatory DoW Notice and Consent Banner before granting local or remote access to the system via an SSH logon. | open | | |
| V-268084 | NixOS must be configured to display the Standard Mandatory DoW Notice and Consent Banner before granting local or remote access to the system via a graphical user logon. | open | | |
| V-268085 | NixOS must be configured to limit the number of concurrent sessions to 10 for all accounts and/or account types. | open | | |
| V-268086 | NixOS must initiate a session lock after a 10-minute period of inactivity for graphical user logon. | open | | |
| V-268087 | NixOS must provide the capability for users to directly initiate a session lock for all connection types. | open | | |
| V-268088 | NixOS must monitor remote access methods. | open | | |
| V-268089 | NixOS must implement DoW-approved encryption to protect the confidentiality of remote access sessions. | open | | |
| V-268090 | The NixOS audit package must be installed. | open | | |
| V-268091 | NixOS must generate audit records for all usage of privileged commands. | open | | |
| V-268092 | NixOS must enable auditing of processes that start prior to the audit daemon. | open | | |
| V-268093 | NixOS must allocate an audit_backlog_limit of sufficient size to capture processes that start prior to the audit daemon. | open | | |
| V-268094 | Successful/unsuccessful uses of the mount syscall in NixOS must generate an audit record. | open | | |
| V-268095 | Successful/unsuccessful uses of the rename, unlink, rmdir, renameat, and unlinkat system calls in NixOS must generate an audit record. | open | | |
| V-268096 | Successful/unsuccessful uses of the init_module, finit_module, and delete_module system calls in NixOS must generate an audit record. | open | | |
| V-268097 | NixOS must generate an audit record for successful/unsuccessful modifications to the cron configuration. | open | | |
| V-268098 | NixOS must generate an audit record for successful/unsuccessful uses of the truncate, ftruncate, creat, open, openat, and open_by_handle_at system calls. | open | | |
| V-268099 | Successful/unsuccessful uses of the chown, fchown, fchownat, and lchown system calls in NixOS must generate an audit record. | open | | |
| V-268100 | Successful/unsuccessful uses of the chmod, fchmod, and fchmodat system calls in NixOS must generate an audit record. | open | | |
| V-268101 | NixOS must notify the system administrator (SA) and information system security officer (ISSO) (at a minimum) when allocated audit record storage volume reaches 75 percent utilization. | open | | |
| V-268102 | NixOS must notify the system administrator (SA) and information system security officer (ISSO) (at a minimum) when allocated audit record storage volume reaches 90 percent utilization. | open | | |
| V-268103 | NixOS must take action when allocated audit record storage volume reaches 75 percent of the repository maximum audit record storage capacity. | open | | |
| V-268104 | NixOS must take action when allocated audit record storage volume reaches 90 percent of the repository maximum audit record storage capacity. | open | | |
| V-268105 | The NixOS audit system must take appropriate action when the audit storage volume is full. | open | | |
| V-268106 | The NixOS audit system must take appropriate action when an audit processing failure occurs. | open | | |
| V-268107 | NixOS must have the packages required for offloading audit logs installed and running. | open | | |
| V-268108 | The NixOS audit records must be off-loaded onto a different system or storage media from the system being audited. | open | | |
| V-268109 | NixOS must authenticate the remote logging server for off-loading audit logs. | open | | |
| V-268110 | NixOS audit daemon must generate logs that are group-owned by root. | open | | |
| V-268111 | NixOS audit directory and logs must be owned by root to prevent unauthorized read access. | open | | |
| V-268112 | NixOS audit directory and logs must be group-owned by root to prevent unauthorized read access. | open | | |
| V-268113 | NixOS audit log directory must have a mode of 0700 or less permissive. | open | | |
| V-268114 | NixOS audit logs must have a mode of 0600 or less permissive. | open | | |
| V-268115 | NixOS journald directory and logs must be owned by root to prevent unauthorized read access. | open | | |
| V-268116 | NixOS journald directory and logs must be group-owned by systemd-journald to prevent unauthorized read access. | open | | |
| V-268117 | NixOS systemd-journald directory must have a mode of 2755 or less permissive. | open | | |
| V-268118 | NixOS systemd-journald logs must have a mode of 0640 or less permissive. | open | | |
| V-268119 | NixOS audit system must protect logon UIDs from unauthorized change. | open | | |
| V-268120 | NixOS audit configuration files must have a mode of 444 or less permissive. | open | | |
| V-268121 | NixOS system configuration file directories must have a mode of "0755" or less permissive. | open | | |
| V-268122 | NixOS system configuration files and directories must be owned by root. | open | | |
| V-268123 | NixOS system configuration files and directories must be group-owned by root. | open | | |
| V-268124 | NixOS, for PKI-based authentication, must validate certificates by constructing a certification path (which includes status information) to an accepted trust anchor. | open | | |
| V-268125 | NixOS must enforce authorized access to the corresponding private key for PKI-based authentication. | open | | |
| V-268126 | NixOS must enforce password complexity by requiring that at least one uppercase character be used. | open | | |
| V-268127 | NixOS must enforce password complexity by requiring that at least one lowercase character be used. | open | | |
| V-268128 | NixOS must enforce password complexity by requiring that at least one numeric character be used. | open | | |
| V-268129 | NixOS must require the change of at least 50 percent of the total number of characters when passwords are changed. | open | | |
| V-268130 | NixOS must store only encrypted representations of passwords. | open | | |
| V-268131 | NixOS must not have the telnet package installed. | open | | |
| V-268132 | NixOS must enforce 24 hours/one day as the minimum password lifetime. | open | | |
| V-268133 | NixOS must enforce a 180-day maximum password lifetime restriction. | open | | |
| V-268134 | NixOS must enforce a minimum 15-character password length. | open | | |
| V-268135 | NixOS must uniquely identify and must authenticate organizational users (or processes acting on behalf of organizational users). | open | | |
| V-268136 | NixOS must use multifactor authentication for network access to privileged accounts. | open | | |
| V-268137 | NixOS must not allow direct login to the root account via SSH. | open | | |
| V-268138 | NixOS must not allow direct login to the root account. | open | | |
| V-268139 | NixOS must enable USBguard. | open | | |
| V-268140 | A sticky bit must be set on all NixOS public directories to prevent unauthorized and unintended information transferred via shared system resources. | open | | |
| V-268141 | NixOS must manage excess capacity, bandwidth, or other redundancy to limit the effects of information flooding types of denial-of-service (DoS) attacks. | open | | |
| V-268142 | NixOS must terminate all SSH connections after 10 minutes of becoming unresponsive. | open | | |
| V-268143 | NixOS must terminate all SSH connections after becoming unresponsive. | open | | |
| V-268144 | NixOS must protect the confidentiality and integrity of all information at rest. | open | | |
| V-268145 | NixOS must enforce password complexity by requiring that at least one special character be used. | open | | |
| V-268146 | NixOS must protect wireless access to and from the system using encryption. | open | | |
| V-268147 | NixOS must protect wireless access to the system using authentication of users and/or devices. | open | | |
| V-268148 | NixOS must prevent all software from executing at higher privilege levels than users executing the software. | open | | |
| V-268149 | NixOS must, for networked systems, compare internal information system clocks at least every 24 hours with a server which is synchronized to one of the redundant United States Naval Observatory (USNO) time servers, or a time server designated for the appropriate DoW network (NIPRNet/SIPRNet), and/or the Global Positioning System (GPS). | open | | |
| V-268150 | NixOS must synchronize internal information system clocks to the authoritative time source when the time difference is greater than one second. | open | | |
| V-268151 | NixOS must have time synchronization enabled. | open | | |
| V-268152 | NixOS must prohibit user installation of system software without explicit privileged status. | open | | |
| V-268153 | NixOS must notify designated personnel if baseline configurations are changed in an unauthorized manner. | open | | |
| V-268154 | NixOS must prevent the installation of patches, service packs, device drivers, or operating system components without verification they have been digitally signed using a certificate that is recognized and approved by the organization. | open | | |
| V-268155 | NixOS must require users to reauthenticate for privilege escalation. | open | | |
| V-268156 | NixOS must require users to reauthenticate when changing roles. | open | | |
| V-268157 | NixOS must implement cryptographic mechanisms to protect the integrity of nonlocal maintenance and diagnostic communications, when used for nonlocal maintenance sessions. | open | | |
| V-268158 | NixOS must protect against or limit the effects of denial-of-service (DoS) attacks by ensuring the operating system is implementing rate-limiting measures on impacted network interfaces. | open | | |
| V-268159 | NixOS must protect the confidentiality and integrity of transmitted information. | open | | |
| V-268160 | NixOS must implement nonexecutable data to protect its memory from unauthorized code execution. | open | | |
| V-268161 | NixOS must implement address space layout randomization to protect its memory from unauthorized code execution. | open | | |
| V-268163 | NixOS must generate audit records when successful/unsuccessful attempts to modify security objects occur. | open | | |
| V-268164 | NixOS must generate audit records when successful/unsuccessful attempts to delete privileges occur. | open | | |
| V-268165 | NixOS must generate audit records when successful/unsuccessful attempts to delete security objects occur. | open | | |
| V-268166 | NixOS must generate audit records when concurrent logons to the same account occur from different sources. | open | | |
| V-268167 | NixOS must generate audit records for all account creations, modifications, disabling, and termination events. | open | | |
| V-268168 | NixOS must implement NIST FIPS-validated cryptography for the following: to provision digital signatures, to generate cryptographic hashes, and to protect unclassified information requiring confidentiality and cryptographic protection in accordance with applicable federal laws, Executive Orders, directives, policies, regulations, and standards. | open | | |
| V-268169 | NixOS must prevent the use of dictionary words for passwords. | open | | |
| V-268170 | NixOS must enable the use of pwquality. | open | | |
| V-268171 | NixOS must enforce a delay of at least four seconds between logon prompts following a failed logon attempt. | open | | |
| V-268172 | NixOS must not allow an unattended or automatic logon to the system via the console. | open | | |
| V-268173 | NixOS must be configured to use AppArmor. | open | | |
| V-268174 | NixOS must disable account identifiers (individuals, groups, roles, and devices) after 35 days of inactivity. | open | | |
| V-268175 | NixOS must employ approved cryptographic hashing algorithms for all stored passwords. | open | | |
| V-268176 | NixOS must employ strong authenticators in the establishment of nonlocal maintenance and diagnostic sessions. | open | | |
| V-268177 | NixOS must implement multifactor authentication for remote access to privileged accounts in such a way that one of the factors is provided by a device separate from the system gaining access. | open | | |
| V-268178 | NixOS must prohibit the use of cached authenticators after one day. | open | | |
| V-268179 | For PKI-based authentication, NixOS must implement a local cache of revocation data to support path discovery and validation in case of the inability to access revocation information via the network. | open | | |
| V-268180 | NixOS must run a supported release of the operating system. | open | | |
| V-268181 | NixOS must define default permissions for all authenticated users in such a way that the user can only read and modify their own files. | open | | |

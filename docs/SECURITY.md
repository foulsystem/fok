# Security

## What is protected, and what is not

| Threat | Protection |
|---|---|
| A disk that leaves the machine (returned to the vendor, decommissioned) | LUKS2, key sealed in the machine's TPM (bare metal) |
| Anyone who boots the machine into another system (console, OVHcloud API, rescue mode, a Microsoft-signed system) | Secure Boot with our keys; the TPM releases the disk key only when PCR 7 shows our node certificate (D8) |
| A disk whose LUKS header is replaced by an attacker's, with the same identifiers, so that our signed initrd boots the attacker's root, which then asks the TPM for the real key | The key is also bound to PCR 15 being zero; the initrd measures every opened volume into PCR 15 and stops if it did not ([below](#disk-encryption)) |
| Our own installer booted on an installed machine | Signed with a different `db` key than nodes, so PCR 7 differs and the TPM refuses (D8; to verify, M3). It can still wipe the machine |
| A compromised container | AppArmor, seccomp by default, CIS Level 2 controls, kernel hardening ([HARDENING](HARDENING.md)), read-only `/nix/store`, signed modules only |
| Root on a running node loading code into the kernel | Module signature enforcement, lockdown `integrity` |
| Root on a running node, or anyone with the disk, changing the system's files | The store, and the base of `/etc` with D35, is a read-only image checked block by block against a hash in the signed unified kernel image (dm-verity, [below](#store-integrity)). Not covered: `/etc`'s upper layer, `/var` (R10) |
| Someone with root on a node erasing the logs of what they did | Logs shipped off the node by the cluster's Vector DaemonSet ([ARCHITECTURE](ARCHITECTURE.md#observability)), with the gaps of R19; audit rules locked (`-e 2`); sessions recorded by `pam_tty_audit` |
| Someone on the network between nodes reading or changing pod traffic | Cilium's WireGuard encryption between nodes ([ARCHITECTURE](ARCHITECTURE.md#network)) |
| A forged time server moving the clock (certificates, etcd leases, audit timestamps) | chrony with Network Time Security (NTS), which authenticates the servers ([ARCHITECTURE](ARCHITECTURE.md#time)) |
| A tampered package or source | In CI, Nix checks every source hash and every store path signature ([BUILD](BUILD.md#binary-caches-and-trust)); on nodes, dm-verity checks the store against the signed unified kernel image (D26) |
| Root on a node reading that node's disk key or bootstrap data | Not protected: root is trusted with the node's own secrets. The TPM refuses once the node runs (PCR 15), but root can read the key from the kernel (`dmsetup table --showkeys`) |
| An older release, signed with our node key, booted on purpose | Not protected by PCR 7: it boots and opens the disk. Rotating the `db` key, or adding old images to `dbx`, is the remedy (R4) |
| The window between install and the node's first boot | Not protected: the TPM slot is bound to no PCR for one reboot ([ARCHITECTURE](ARCHITECTURE.md#installation)) |
| A `db` private key stolen from CI | Not protected: it signs a system that boots and opens the disks signed for. Custody in D39, recovery in R23 |
| A vulnerable Microsoft-signed boot loader | Partly: it boots, but cannot open the disk (PCR 7). Microsoft's `dbx` updates do not reach machines under our `PK` until we ship them (R4, M8) |

Virtual machines on OVHcloud Public Cloud have no Secure Boot keys of
ours, no TPM and no disk encryption
([RESEARCH](RESEARCH.md#ovhcloud-public-cloud-machines)). They rely on
OpenStack's isolation. Their store is still checked by dm-verity, but
without Secure Boot the hash it is checked against can be changed by
anyone who can write the disk; it protects against changes at run time,
not offline. Whether OVHcloud's OpenStack offers Secure Boot or a virtual
TPM through image properties: to verify, M4 (risk R17).

## Secure Boot

The firmware starts a unified kernel image signed in CI, with no boot
loader (D7, [ARCHITECTURE](ARCHITECTURE.md#boot)).

| Key | Holds | Lives |
|---|---|---|
| `PK` | platform key, ours | offline |
| `KEK` | ours, plus Microsoft's | offline |
| `db` | our node key, our installer key, Microsoft's certificates | node and installer keys in a protected GitHub environment |

- Microsoft's certificates stay in `db`: option ROMs of network cards and
  storage controllers are signed by Microsoft, and removing them can leave
  a server without a working network card or console. The price: any
  Microsoft-signed boot loader also boots. It cannot open the disk (PCR 7
  records which certificate allowed the boot), but it can wipe it.
  Microsoft's 2011 certificates expired in 2026 and newer option ROMs are
  signed by its 2023 CAs. We prepare the `db` update ourselves, so we
  choose which ones; the ones OVHcloud's option ROMs need: to verify per
  server range, M0.
- **`dbx`**: with our own `PK`, the firmware vendor's and Microsoft's
  revocation updates no longer apply. We sign `dbx` updates with our
  `KEK`, and the installer applies them (M8, R4).
- Enrolled by the installer on the first install, while the firmware is
  in Setup Mode. Whoever boots the machine first in Setup Mode owns it:
  servers are installed by our provider as soon as they are delivered.
- Firmware setup is reachable from the OVHcloud console. Turning Secure
  Boot off there changes PCR 7: the disk stays closed.
- No boot loader, so no menu and no cmdline editor. The kernel, initrd
  and cmdline are inside the signed unified kernel image, and under
  Secure Boot systemd's stub ignores any cmdline a boot entry passes: it
  uses its own (systemd v262.2 `src/boot/stub.c:1156`). Root on a node
  can still change the firmware boot entries; they can only name signed
  programs, the same exposure as root replacing the file on the ESP.

## Disk encryption

Bare metal (D8, D9): LUKS2 over the RAID10, created by the installer
([ARCHITECTURE](ARCHITECTURE.md#installation)).

- **Key**: random, created by the installer, never written in clear. The
  only key slot is the TPM's: no recovery passphrase. A machine that
  cannot open its disk is reinstalled (D12).
- **Policy: PCR 7, and PCR 15 all zeros** (D8). Enrolled with
  `systemd-cryptenroll --tpm2-pcrs=7+15:sha256=<64 zeros>` (literal PCR
  values in nixpkgs' systemd 262.2: to verify, M3).
- **PCR 7**: the Secure Boot state and the certificates that allowed
  this boot. Firmware updates change PCR 0 and 2, and usually not PCR 7,
  so they do not lock the disk; an update that changes `db`, `dbx` or how
  the firmware measures does (to verify per OVHcloud range, M6). Not
  bound: PCR 4 (the unified kernel image) and PCR 11 (the
  image's sections, measured by systemd's stub). Binding them ties the
  disk to one release, and a new release changes them; not needed with
  one system per machine, since PCR 7 already names our key.
- **PCR 15, against the filesystem confusion attack**
  ([oddlama, January 2025](https://oddlama.org/blog/bypassing-disk-encryption-with-tpm2-unlock/)).
  The initrd and cmdline are readable on the ESP, so an attacker learns
  the volume's identifiers, replaces the LUKS header with one of their own
  (same UUID, a filesystem of the same label, a known passphrase), and
  our signed initrd asks for that passphrase and boots their root. With
  PCR 7 alone nothing changed, so their root asks the TPM for the real
  key and gets it; then they restore the header. The PCRs chosen do not
  matter, only checking the volume does. Our counter:
  - systemd measures the key of each volume it opens into PCR 15
    (`tpm2-measure-pcr=yes` in crypttab, through
    `boot.initrd.luks.devices.<name>.crypttabExtraOpts`; systemd 253 and
    later; to verify, M3). PCR 15 is zero only until the first volume
    opens, so an attacker's volume changes it before any of their code
    runs.
  - That measurement fails open: skipped when the boot does not look
    measured, errors ignored (systemd `src/cryptsetup/cryptsetup.c:1033-1039,1156`).
    So `systemd.tpm2_measured_os=1` on the cmdline, and an initrd unit of
    ours, ordered before `sysroot.mount`, halts the machine if PCR 15 is
    still zero (to verify, M3).
  - The expected value, zero, is the same on every machine: one image
    signed in CI works everywhere. `fixate-volume-key=` (systemd 260)
    would need each machine's key hash inside the signed initrd.
  - nixpkgs has no option for the PCR 15 check (`nixos/modules/system/boot/systemd/tpm2.nix:37`:
    "TODO: pcrextend, pcrfs, pcrmachine"): our module, proposed upstream.
- **Two `db` keys**: what separates the node from the installer in PCR 7.
  Reading edk2 (`DxeImageVerificationLib`): PCR 7 gets one authority event
  per `db` certificate that verified an image. The unified kernel image, signed
  with the node key, leaves the node certificate; the kernel inside, started by systemd's stub without the firmware's loader
  when there is no shim, adds none (systemd v262.2 `src/boot/linux.c:248`). So the two differ (to
  verify, M3). Option ROMs verified by
  Microsoft's certificate add their own events, which is why the TPM is
  enrolled on the machine itself.
- **The initrd has no shell**: `boot.initrd.systemd.emergencyAccess`
  stays `false` (nixpkgs default: root locked in the initrd), and
  `boot.panic_on_fail` on the cmdline turns any emergency target into a
  panic, which `panic=10` turns into a reboot (D36; to verify, M3).
- **Unsigned files the stub reads from the ESP**: systemd's stub appends
  `*.cred`, `*.raw` and `*.confext.raw` files from the image's
  `.extra.d` directory, and from `\loader\credentials\` and
  `\loader\extensions\`, to the initrd without a signature check,
  measured only into PCRs 12 and 13 (systemd v262.2
  `src/boot/stub.c:805-877`). Add-ons (`*.addon.efi`, extra cmdline) are
  loaded through the firmware, so they need a `db` signature
  (`stub.c:526-584`). We ship none;
  systemd accepts such credentials only when encrypted for the machine
  (to verify, M3); whether the NixOS initrd merges such system
  extensions: to verify, M3, and to refuse if it does.
- **Root on the node**: once the node runs, PCR 15 is no longer zero and
  the TPM refuses. The key is still in the kernel, readable by root.
  Accepted.
- **Decommissioning**: clear the TPM. The disk is then unreadable.
- Later, optional: Clevis with a Tang server
  (`nixos/modules/system/boot/clevis.nix`), so that a stolen machine
  cannot open its disk away from our network.

Virtual machines: unencrypted. OVHcloud Public Cloud offers no virtual
TPM, and their volumes never leave OVHcloud. CIS asks for no disk
encryption, so this is not a benchmark exception.

## Store integrity

D26. Each release's `/nix/store` is one read-only EROFS image, with a
dm-verity hash tree next to it. The root hash of that tree is on the
kernel cmdline in the signed unified kernel image (`usrhash=`), so
Secure Boot covers every file of the system, not only the kernel and
initrd:

```
 firmware -> unified kernel image (signed: kernel, initrd, cmdline with usrhash=)
   -> /nix/store (dm-verity, usrhash)
```

- **The route nixpkgs' `image.repart.verityStore` takes**
  (`nixos/modules/image/repart-verity-store.nix:85-120,147-177` on
  `nixos-26.11` `ff8c1669a`):
  partitions with `Verity = "data"`, `Verity = "hash"` and
  `Format = "erofs"`; `usrhash=` on the cmdline; systemd's veritysetup
  generator opens the image as `/dev/mapper/usr`, mounted on `/usr`, and
  `/usr/nix/store` is bind mounted on `/nix/store`. Tested by
  `nixos/tests/appliance-repart-image-verity-store.nix`.
- **Bare metal**: the image and its hash tree are two LVM volumes inside
  LUKS ([ARCHITECTURE](ARCHITECTURE.md#disk-layout)). systemd's generator
  takes their paths: `systemd.verity_usr_data=/dev/<vg>/store
  systemd.verity_usr_hash=/dev/<vg>/store-verity` (systemd v262.2
  `src/veritysetup/veritysetup-generator.c:186-221`); without them it
  looks for GPT partitions. On LVM inside LUKS: to verify, M3 (R21).
  Encryption alone does not detect a changed block (LUKS2 without
  dm-integrity is not authenticated); dm-verity does.
- **Not `nix-store-veritysetup`**: nixpkgs' other generator reads
  `storehash=` and finds the two halves only as GPT partitions whose
  UUIDs are the halves of the hash, so never LVM volumes, and passes no
  verity options (`nikstur/nix-store-veritysetup-generator` 1.1.0
  `rust/src/main.rs:33-41,123`).
- **The hash cannot be in the system it covers**: the system holds its
  own cmdline (`boot.json`, `kernelParams`), so `usrhash=` is added after
  the store image is built. nixpkgs' `repart-verity-store.nix` builds the
  unified kernel image at that point, and before building the disk image
  checks that the image's cmdline matches the store's hash, a check meant
  for images signed offline (`:200-209`). We sign that same file in CI
  (D7). This is why lanzaboote was dropped: it builds its stub's cmdline
  from the system's boot specification, which cannot hold the hash.
- **A changed block panics the machine** (D36):
  `systemd.verity_usr_options=panic-on-corruption`
  (`src/veritysetup/veritysetup.c:148-154`; to verify, M3). The panic's
  log survives in pstore, and the machine reboots into the same image: a
  corrupted disk panics again, and its node is replaced.
- **What it covers**: every program, library, module, unit file and
  container image shipped in the system, and the base of `/etc` with D35.
  Not covered: `/etc`'s upper layer (R10), and `/var`.
- **Installation**: the installer writes the two files from our object
  storage to the volumes and checks them with `veritysetup verify`
  against the hash in the unified kernel image it installs, before
  rebooting. No `nix` on the installer, no store path substituted: the
  signed unified kernel image is the only thing to trust ([Network boot integrity](#network-boot-integrity)).
- **Size**: the whole closure, container images of the version included,
  in one image. Measured on the first build.

## Network boot integrity

D11. The chain on bare metal:

```
 firmware PXE -> iPXE -> our installer (signed) -> store image
   (checked against the hash in the signed unified kernel image)
   -> reboot from disk: unified kernel image (signed)
   -> /nix/store (dm-verity)
```

1. **Firmware to iPXE**: under Secure Boot, the firmware runs only an iPXE
   signed by a `db` key or listed by hash in `db`. OVHcloud's network boot
   hands the server OVHcloud's iPXE; whether it is signed, and by whom, is
   to verify, M0 (R4). Options: our own iPXE build signed with our installer
   key, if OVHcloud lets us chain to it; or OVHcloud's iPXE's hash added to
   `db`.
2. **iPXE to installer**: one unified kernel image with the installer's
   whole root inside, signed with our installer key. The firmware's Secure
   Boot check covers it; no second check needed in iPXE.
3. **Installer to system**: the store image is downloaded and checked
   with `veritysetup verify` against `usrhash=` in the release's signed
   unified kernel image ([Store integrity](#store-integrity)). That file
   is fetched with the store image; its signature is checked by the firmware at the next boot,
   and by the installer before writing (`sbverify` against our node
   certificate), so a wrong release fails before the reboot.
4. **Bootstrap data**: HTTPS to our provider, its certificate pinned in
   the installer, and a one-time token in the server's iPXE script, valid
   for one install window. The address alone is not enough.
5. **OVHcloud API credentials** can reinstall or wipe any server, but not
   read a disk: the installer they boot cannot open it. They live only in
   our provider, scoped to the servers and calls it needs, rotated, their
   use logged.

The first install happens before our keys are enrolled: steps 1 and 2 are
then unchecked. Steps 3 and 4 still hold.

Virtual machines: the image comes from Glance, uploaded by our pipeline
after a signature check; no network boot.

## AppArmor

Enabled (D5), `security.apparmor.enable`. NixOS has no SELinux module, so
CIS's SELinux controls are replaced by its AppArmor ones, as in the CIS
Ubuntu benchmark.

- **Containers**: containerd's CRI plugin loads its default profile
  (`cri-containerd.apparmor.d`) by running `apparmor_parser`. nixpkgs'
  containerd module and package do not mention AppArmor: putting
  `apparmor_parser` on containerd's PATH is ours (that pods then run
  under the profile: to verify, M2).
- **Host services**: NixOS ships few profiles. Our own, for the services we
  run (sshd, cloud-init, containerd, kubelet), declared with
  `security.apparmor.policies`, in complain mode until the CI tests run
  clean, then enforce. `killUnconfinedConfinables` restarts processes
  started before their profile was loaded.
- CIS Level 2 asks that every loaded profile enforce. It does not ask that
  every process be confined; unconfined processes are reported in the
  test results, not hidden.

## Access

D28: SSH stays on, for debugging.

- Keys only, from Cluster API's `users` key in the bootstrap data,
  written by cloud-init. No root login, no passwords (root and the users
  have locked passwords). sshd settings in the CIS table
  ([below](#cis-level-2)).
- `sudo` without a password for the users Cluster API declares with a
  `sudo` line: cloud-init writes it to `/etc/sudoers.d`, which NixOS's
  sudoers does not include, so our module adds `@includedir
  /etc/sudoers.d` (`security.sudo.extraConfig`; to verify, M1). Every
  session audited (`pam_tty_audit`, auditd rules on `sudo` and on changes
  to users, [Audit](#audit)).
- A node someone logged into is a node to replace (D12): changes made by
  hand do not survive the next release, and the store cannot be changed
  ([Store integrity](#store-integrity)).
- Before production (M8): SSH certificates signed by our own
  certificate authority, valid for hours (`TrustedUserCAKeys`), so that
  no long-lived key sits in the bootstrap data; or sshd off, with the
  OVHcloud console and `kubectl debug node` as the break-glass path.

## Supply chain

Inputs, binary caches and CI rules: [BUILD](BUILD.md).

- **nixpkgs** pinned by commit in `flake.lock`; updated by automated pull
  requests, reviewed like code.
- **Sources** fixed by hash in their derivations. A source that changes
  upstream breaks the build rather than changing the system.
- **Kubernetes**: built from the tagged source (D3), not from release
  binaries. The bump job checks the tag's signature (proposed; that
  Kubernetes signs its tags: to verify, M5).
- **Container images built into the system** (control plane, Cilium):
  pinned by digest (`dockerTools.pullImage`). Their cosign signatures are
  checked in the bump job before the digest is written (identities to
  pin: to verify, M5).
- **Workload images**: checked on the node that runs them by
  Spéculaire's NRI plugin against the cluster's policy, once it is
  adopted (D32). Until then nothing on the node checks them.
- **Binaries from `cache.nixos.org`**: trusted as NixOS's build farm's
  output (D19, R8). A weekly job rebuilds a sample and compares.

## Vulnerability scanning

D22. Fixes land in nixpkgs, mostly as version bumps. NixOS's security
tracker (`tracker.security.nixos.org`) links advisories to nixpkgs
packages: a feed per package (`/feeds/package/<attribute>/`) and an
API (`/api/v1/issues`).

| What | How | Gate |
|---|---|---|
| Every package of the closure | `vulnix` (name and version against the National Vulnerability Database), with our whitelist of reviewed false positives | report; fail on a critical with a fix in nixpkgs |
| Advisories triaged by NixOS | the security tracker, queried every day for the packages of the closure | an advisory against a published release starts an out-of-band release |
| Bill of materials | CycloneDX from the closure (`sbomnix`, to verify, M5), with each package's `meta.sourceProvenance` (built from source or binary), published with the release | none, for consumers |
| Go binaries (kubelet, kubeadm, containerd, runc) | `govulncheck -mode=binary` | fail on a high or critical with a fix available |
| Kernel | the pinned version against the newest stable release of its series; the kernel's own CVE list (`git.kernel.org/pub/scm/linux/security/vulns.git`) | fail when the stable release is more than a week behind |
| Container images in the system (control plane, Cilium) | an image scanner (Trivy or Grype) | same as Go binaries |

Published releases are rescanned every day: a new advisory against an
unchanged release triggers an out-of-band release, within D38's targets
(a critical: release built in 24 hours, machines rolled in 72). No live
kernel patching: the fix is the roll.

## CIS Level 2

No CIS benchmark exists for NixOS (D6). Reference: **CIS Ubuntu Linux
26.04 LTS v1.0.0, Level 2 Server** (proposed; exact edition and control
numbers recorded when pinned), plus the **CIS Kubernetes benchmark**
through `kube-bench`. Ubuntu's is the closest: AppArmor, systemd, glibc.
Claim: "follows the CIS Level 2 controls", never "CIS
certified". Every control is either implemented in `modules/cis.nix` and
tested, adapted, or waived with a reason, one line per control in
`docs/CIS.md` (written in M2). The table below maps areas, not controls.

Second reference, for the controls CIS does not cover: the **DISA Anduril
NixOS STIG** (V1R3, 103 rules), the only published benchmark written for
NixOS (D6). Claim: "assessed against the Anduril NixOS STIG V1R3, with
documented deviations", never "STIG compliant": some of its rules
cannot hold on a node (FIPS mode, immutable users, USBGuard, AIDE, DoD
certificates).

How each area maps to NixOS:

| Area | Implementation | Note |
|---|---|---|
| Filesystem modules (cramfs, freevxfs, hfs, hfsplus, jffs2, udf, usb-storage) | Not built: `=n` in our kernel options ([HARDENING](HARDENING.md#kernel-options)) | Stronger than CIS's `install /bin/false`. The CIS checks look for modprobe lines: we also write them (`boot.extraModprobeConfig`), so that standard tools agree. Kept for storage drivers: xfs, nfs, iSCSI, rbd, nbd, dm-crypt |
| Network protocols (DCCP, SCTP, RDS, TIPC) | Not built, same as above | SCTP: unless a workload needs it |
| Other hardware and protocols (Thunderbolt, FireWire, Bluetooth, CAN, ATM, AX.25, NET/ROM, sound, `v4l2loopback`) | Not built, or blocked with `install /bin/false` | From our Fedora CoreOS node image |
| Legacy iptables tables (`ip_tables`, `iptable_*`, `ebtables`) | Blocked with `install /bin/false` | The `xt_*` matches and `nft_compat` stay: `iptables-nft` and Cilium use them through nftables (to verify, M1) |
| Separate partitions and their mount options | LVM volumes and tmpfs ([ARCHITECTURE](ARCHITECTURE.md#disk-layout)); `/dev/shm` remounted `noexec` | Stricter: `/`, `/run`, `/dev`, `/var` and `/home` are `noexec` too, with listed exceptions (D41, [HARDENING](HARDENING.md#executable-mounts)) |
| Package manager and its keys | Nodes and the installer have no Nix (D12, D26); the installer trusts only the hash in the release's signed unified kernel image | Adapted: the check is our build, not the node |
| File integrity (AIDE) | dm-verity on `/nix/store` and the base of `/etc` ([above](#store-integrity)): every read checked against a hash in the signed unified kernel image | Adapted: stronger than AIDE's periodic scan. `/etc`'s upper layer and `/var` not covered (R10) |
| Boot loader | No boot loader: the firmware starts the signed unified kernel image (D7) | Adapted: CIS asks for a GRUB password; there is no menu or editor to protect |
| Core dumps, ASLR, ptrace, other sysctls | `systemd.coredump` `Storage=none`, `boot.kernel.sysctl` ([HARDENING](HARDENING.md#sysctls)) | |
| `/proc` of other users | `hidepid=invisible` ([HARDENING](HARDENING.md#proc)) | Not in CIS; KSPP and STIG |
| Mandatory access control | AppArmor (above) | |
| Banners | `/etc/issue`, `/etc/issue.net`, `/etc/motd` | |
| Services | minimal profile: no X, no avahi, no cups, no cron | Timers are systemd's |
| Time | chrony with NTS, four authenticated servers ([ARCHITECTURE](ARCHITECTURE.md#time)) | CIS accepts chrony or timesyncd; NTS goes further: a forged server cannot move the clock |
| Firewall | No NixOS firewall; Cilium's host firewall, its policies set by the cluster (D29, [ARCHITECTURE](ARCHITECTURE.md#network)) | Adapted: CIS asks for a host firewall with default deny. Cilium's is the host firewall, but its rules and any default deny are outside this project (R20) |
| IP forwarding, redirects | Forwarding on; redirects and source routing off | Forwarding waived: Kubernetes routes pod traffic |
| Reverse path filtering | Loose (2) on uplinks, 0 on `all` and Cilium's interfaces ([HARDENING](HARDENING.md#reverse-path-filtering)) | Waived: Cilium sets `all` to 0, and strict filtering breaks asymmetric routes |
| IPv6 | `ipv6.disable=1` (D15) | |
| sshd | `services.openssh.settings`: no root login, no passwords, CIS ciphers, MACs and key exchanges, `MaxAuthTries 3`, `ClientAliveInterval` with `ClientAliveCountMax 1`, `LoginGraceTime 60`, `MaxStartups 10:30:60`, `MaxSessions 10`, `LogLevel VERBOSE`; no TCP, agent, socket or X11 forwarding; no GSSAPI, `PermitUserEnvironment no`, `UseDNS no` | `UsePAM` stays `yes`: with a locked password (`!`) and `UsePAM no`, sshd refuses key logins too (seen on our Fedora CoreOS image) |
| sudo | `security.sudo`: `use_pty`, a log file; rules from Cluster API's `users[].sudo` ([Access](#access)) | Passwordless: users have no password |
| PAM and passwords | `pam_faillock`; root locked (`hashedPassword = "!"`) | Password quality and history waived: no password logs in (SSH keys only). `pam_pwquality` is not in NixOS's PAM module, would need our own rules |
| Users and files | `/etc/passwd`, `/etc/shadow` and the like written by `userborn` (D35); permissions checked in tests | Users stay mutable for cloud-init ([ARCHITECTURE](ARCHITECTURE.md#systems)) |
| Shell timeout, umask | `readonly TMOUT=900` in `environment.extraInit`; umask `027` for login shells | |
| Logging | journald persistent, compressed, size limited ([ARCHITECTURE](ARCHITECTURE.md#observability)); shipped off the node by the cluster's Vector DaemonSet ([ARCHITECTURE](ARCHITECTURE.md#observability)) | Adapted: CIS's remote logging is met by the cluster, not by a node service (R19) |
| Audit | auditd, rules, rotation ([below](#audit)) | |
| Kernel module loading after boot | Signature enforcement (D17) | `kernel.modules_disabled` stays 0: Cilium and containerd load modules after boot ([HARDENING](HARDENING.md#sysctls)) |
| Container isolation | kubelet `seccompDefault: true`, AppArmor's container profile, `protectKernelDefaults: true` | CIS Kubernetes; seccomp is what keeps user namespaces from unprivileged pods |

### Audit

`security.auditd.enable` with its freeform `security.auditd.settings`
(`auditd.conf`), and `security.audit.rules`. Kernel: `audit=1
audit_backlog_limit=8192`. Rules locked with `-e 2`.

CIS asks for keeping every log, and for halting the machine when the audit
disk is full. Halting makes "fill the audit log" a way to stop nodes, and
keeping every log fills the disk (D16):

```
max_log_file = 32
num_logs = 8
max_log_file_action = rotate
space_left_action = syslog
admin_space_left_action = rotate
disk_full_action = rotate
disk_error_action = syslog
```

- Those two controls are waived, for node availability.
- Rules for privileged commands: one per setuid or setgid binary, which on
  NixOS are only the wrappers in `/run/wrappers/bin`
  (`security.wrappers`). The list is generated from the system's
  configuration at build time, so it is complete by construction.
- Rules naming paths (`/etc/passwd`, `/etc/sudoers`, ...) watch files of
  the `/etc` overlay (D35). That a watch fires on a file of the overlay,
  and on one that is a symlink into the store: to verify, M2.
- Shipping is not the OS's job: the cluster's Vector DaemonSet reads
  `/var/log/audit` ([ARCHITECTURE](ARCHITECTURE.md#observability)). The OS guarantees the files exist,
  rotate, and are readable by that agent.
- journald does not replace auditd: `systemd-journald-audit.socket` is
  masked, so that records are not stored twice.
- Processes with no login session, that is services and every pod, are
  not audited: `-a task,never -F auid=unset`, and netfilter
  configuration records from them are dropped (`-a always,exclude -F
  msgtype=NETFILTER_CFG -F auid=unset`; Cilium rewrites rules often).
  The syscall rules then cost nothing on the pods' path. What the rules
  record is what people do on the node; what pods do is the job of the
  cluster's runtime security tool. From our Fedora CoreOS node image;
  a deviation from CIS's "all privileged commands" for container
  processes, recorded in `docs/CIS.md`. It also blinds the file watches
  to changes made by services and pods (R25).
- `pam_tty_audit` for every user Cluster API creates: keystrokes of
  interactive sessions go to the audit log.

### Checks

- **NixOS virtual machine tests** (`checks`): one test boots a node
  system and asserts every implemented control (mount options, sysctls,
  modules, sshd configuration, auditd configuration, AppArmor status,
  file permissions). They run on every pull request.
- **Ubuntu's tooling reads Debian package databases and paths**: the CIS
  benchmark's automated checks, OpenSCAP and Ubuntu's `usg`. Whether to
  run one anyway and record which checks pass unchanged: Q10.
- **`kube-bench`** against a cluster built in CI, with the `cis-1.x`
  version matching our Kubernetes minor. Its node checks look for the
  kubelet configuration at kubeadm's paths, which we keep
  ([ARCHITECTURE](ARCHITECTURE.md#kubernetes)).
- **Lynis** (in nixpkgs) runs in the same test, as a second opinion that
  does not depend on Debian package databases. Its hardening index is
  recorded per release, and a drop fails the check. Its findings feed the
  table above; it is not a benchmark we claim.
- **`kernel-hardening-checker`**, with a waivers file:
  [HARDENING](HARDENING.md#checks).
- **STIG**: each rule of the Anduril NixOS STIG has a line in
  `docs/CIS.md`: implemented, adapted or waived. The community implementation
  (`nixos-stig-anduril`, no license) is a reference to read, not code to
  import.

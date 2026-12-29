# Security

## What is protected, and what is not

| Threat | Protection |
|---|---|
| A disk that leaves the machine (returned to the vendor, decommissioned) | LUKS2, key sealed in the machine's TPM (bare metal) |
| Anyone who boots the machine into another system (console, OVHcloud API, rescue mode, a Microsoft-signed system) | The TPM releases the disk key only when PCRs 4 and 9 show the programs, initrd and cmdline of this machine's first boot (D8). Secure Boot, where it is on, stops the other system from starting |
| The provider's network, API or iPXE serving another program to a machine without Secure Boot | An installed disk stays closed (PCR 4). An install is not protected (R27) |
| An iPXE script adding an initrd or a cmdline to our signed image | PCR 9, which the kernel extends with the initrd and cmdline it really gets ([below](#disk-encryption)) |
| A disk whose LUKS header is replaced by an attacker's, with the same identifiers, so that our signed initrd boots the attacker's root, which then asks the TPM for the real key | The key is also bound to PCR 15 being zero; the initrd measures every opened volume into PCR 15 and stops if it did not ([below](#disk-encryption)) |
| Our own installer booted on an installed machine | A different program, so PCR 4 differs and the TPM refuses; with Secure Boot, a different `db` key, so PCR 7 differs (D8, [below](#disk-encryption)). It can still wipe the machine |
| A compromised container | AppArmor, seccomp by default, CIS Level 2 controls, kernel hardening ([HARDENING](HARDENING.md)), read-only `/nix/store`, signed modules only |
| Root on a running node loading code into the kernel | Module signature enforcement, which loads only this system's modules (D17), and lockdown `integrity` |
| Root on a running node, or anyone with the disk, changing the system's files | The store, and the base of `/etc` with D35, is a read-only image checked block by block against a hash in the unified kernel image (dm-verity, [below](#store-integrity)). Root can replace that image on the ESP: Secure Boot then refuses to start it, and without Secure Boot the disk stays closed (PCR 4, bare metal). Not covered: `/etc`'s upper layer, `/var` (R10) |
| Someone with root on a node erasing the logs of what they did | Logs shipped off the node by the cluster's Vector DaemonSet ([ARCHITECTURE](ARCHITECTURE.md#observability)), with the gaps of R19; audit rules locked (`-e 2`); sessions recorded by `pam_tty_audit` |
| Someone on the network between nodes reading or changing pod traffic | Cilium's WireGuard encryption between nodes ([ARCHITECTURE](ARCHITECTURE.md#network)) |
| A forged time server moving the clock (certificates, etcd leases, audit timestamps) | chrony with Network Time Security (NTS), which authenticates the servers ([ARCHITECTURE](ARCHITECTURE.md#time)) |
| A tampered package or source | In CI, Nix checks every source hash and every store path signature ([BUILD](BUILD.md#binary-caches-and-trust)); on nodes, dm-verity checks the store against the signed unified kernel image (D26) |
| Root on a node reading that node's disk key or bootstrap data | Not protected: root is trusted with the node's own secrets. The TPM refuses once the node runs (PCR 15), but root reads the opened volume, and the key through kprobes or BPF reads of kernel memory, which lockdown `integrity` allows |
| An older release, signed with our node key, booted on purpose | PCR 9 differs, so the disk stays closed |
| The window between install and the node's first boot | Not protected: the TPM slot is bound to no PCR for one reboot ([ARCHITECTURE](ARCHITECTURE.md#installation)) |
| A node private key stolen from CI | Not protected: the installer and Secure Boot accept what it signs. Installed disks stay closed to it by PCR 4, not where Secure Boot is on: a program with our signature has the right PCR 7 and can extend PCR 9 with the expected values. Custody in D39, recovery in R23 |
| A vulnerable Microsoft-signed boot loader, where Secure Boot is on | Partly: it boots, but cannot open the disk (PCR 7). Microsoft's `dbx` updates do not reach machines under our `PK` until we ship them (R4, M8) |

Virtual machines on OVHcloud Public Cloud have no Secure Boot keys of
ours, no TPM and no disk encryption: dm-verity protects their store at
run time only (R17; Secure Boot or a virtual TPM through image
properties: to verify, M4).

## Secure Boot

Used only on machines whose firmware takes our keys (D7). OVHcloud neither
documents nor exposes it on dedicated servers
([RESEARCH](RESEARCH.md#ovhcloud-dedicated-servers); each range to verify,
M0), so nothing in the design depends on it. The rest of this section
applies where it is on. The firmware then starts only a unified kernel
image signed in CI, with no boot loader
([ARCHITECTURE](ARCHITECTURE.md#boot)).

| Key | Holds |
|---|---|
| `PK` | platform key, ours |
| `KEK` | ours, plus Microsoft's |
| `db` | our node key, our installer key, Microsoft's certificates |

Custody: D39, [BUILD](BUILD.md#signing).

- Microsoft's certificates stay in `db`: option ROMs of network cards and
  storage controllers are signed by Microsoft, and removing them can leave
  a server without a working network card or console. The price: any
  Microsoft-signed boot loader also boots. It cannot open the disk (PCR 7
  records which certificate allowed the boot), but it can wipe it.
  Microsoft's 2011 certificates expired in 2026 and newer option ROMs are
  signed by its 2023 CAs. We prepare the `db` update ourselves, so we
  choose which ones; the ones option ROMs need: to verify per server range
  with Secure Boot, M0.
- **`dbx`**: nothing on a node applies revocation updates. The installer
  does: Microsoft's as published (its `KEK` stays enrolled), others
  signed with our `KEK` (M8, R4).
- Enrolled by the installer on the first install, while the firmware is
  in Setup Mode. Whoever boots the machine first in Setup Mode owns it:
  servers are installed by our provider as soon as they are delivered.
- Firmware setup is reachable from the provider's console. Turning Secure
  Boot off there changes PCR 7: the disk stays closed.
- A provider's iPXE runs only if its hash is in `db`, and its scripts are
  not signed: they can still add an initrd to our image, hence PCR 9 in
  the disk policy.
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
- **Policy** (D8), sealed on the first boot from disk to the values of
  that boot, except PCR 15, a literal zero (`modules/metal.nix`; tested by
  `tests/disk-key.nix`):

  | Machine | PCRs | `systemd-cryptenroll --tpm2-pcrs=` |
  |---|---|---|
  | Without Secure Boot | 4, 9, 15 | `4:sha256+9:sha256+15:sha256=<64 zeros>` |
  | With Secure Boot and our keys | 7, 9, 15 | `7:sha256+9:sha256+15:sha256=<64 zeros>` |

  They tie the disk to one release, which costs nothing: a machine never
  gets another one (D12). Until the disk is sealed, cloud-init does not
  start: the node gets no secret and joins no cluster.
- **PCR 4**: every program the firmware starts, iPXE and our unified
  kernel image included (edk2 `ad79787a`
  `SecurityPkg/Library/DxeTpm2MeasureBootLib/DxeTpm2MeasureBootLib.c:474-478`;
  iPXE starts programs through the firmware's `LoadImage`, `8a310fe6`
  `src/interface/efi/efi_block.c:854`). Another system, the rescue mode or
  the installer gives another value. So does a new version of the
  provider's iPXE: installed disks then stay closed at the next boot, and
  the machines are reinstalled (R28). Whether it is stable on OVHcloud:
  to verify, M0. If it is not: a TPM key bound to no PCR, which protects
  only a disk that leaves its machine. The firmware also measures each
  start after one that failed (edk2 `8cb39627bf`
  `SecurityPkg/Tcg/Tcg2Dxe/Tcg2Dxe.c:2829-2851`): where it starts the disks
  itself, a lost first disk changes PCR 4 and the other one stays closed.
  Where iPXE always starts first, the firmware makes one start whatever the
  disks (`tests/metal.nix`).
- **PCR 9**: the whole initrd and the cmdline, measured by the kernel's
  EFI stub as it receives them (Linux 7.3.10
  `drivers/firmware/efi/libstub/efi-stub-helper.c:222-232,344-346,639-642`).
  Without it an iPXE script defeats the policy: iPXE offers an initrd
  loaded by its script to the program it starts
  (`src/interface/efi/efi_file.c:1175-1184`), systemd's stub adds it to
  ours, trusting that whoever registered it measured it (systemd v262.2
  `src/boot/stub.c:511-524`), and iPXE measures nothing. PCRs 4 and 7 do
  not change. The stub also adds a secret of its own to the initrd,
  derived from an EFI variable and a file on the ESP
  (`src/boot/boot-secret.c`), stable across boots and disks because every
  ESP holds the same file (`tests/disk-key.nix`).
- **PCR 7**, with Secure Boot: its state and the certificates that
  allowed this boot. System and option ROM firmware updates change PCRs 0
  to 3, and usually not PCR 7, so they do not lock the disk; an update
  that changes `db`, `dbx` or how the firmware measures does (to verify
  per provider, M6). PCR 4 is then left out, so that a new iPXE does not
  lock the disk.
- **PCR 15, against the filesystem confusion attack**
  ([oddlama, January 2025](https://oddlama.org/blog/bypassing-disk-encryption-with-tpm2-unlock/)).
  The initrd and cmdline are readable on the ESP, so an attacker learns
  the volume's identifiers, replaces the LUKS header with one of their own
  (same UUID, a filesystem of the same label, a known passphrase), and
  our signed initrd asks for that passphrase and boots their root. With
  PCR 7 alone nothing changed, so their root asks the TPM for the real
  key and gets it; then they restore the header. The PCRs chosen do not
  matter, only checking the volume does; a boot with their header leaves
  PCRs 4 and 9 as they were. Our counter, tested by `tests/disk-key.nix`:
  - The initrd asks for no passphrase (`headless` in crypttab): a disk the
    TPM does not open stops the boot.
  - systemd measures the key of each volume it opens into PCR 15
    (`tpm2-measure-pcr=yes` in crypttab, through
    `boot.initrd.luks.devices.<name>.crypttabExtraOpts`). PCR 15 is zero
    only until the first volume opens, so an attacker's volume changes it
    before any of their code runs. They can still boot one: whoever starts
    another system on the machine can seal a key of their own in its TPM.
    Their root then runs, and the TPM refuses it the key of our disk.
  - That measurement fails open: skipped when the boot does not look
    measured, errors ignored (systemd v262.2
    `src/cryptsetup/cryptsetup.c:1020-1026,1156`). So
    `systemd.tpm2_measured_os=1` on the cmdline, the socket that measures
    started before the disk is opened, and an initrd unit of ours,
    `fok-disk-measured`, that panics the machine before `sysroot.mount` if
    PCR 15 is still zero.
  - The expected value, zero, is the same on every machine: one image
    signed in CI works everywhere
    ([RESEARCH](RESEARCH.md#disk-encryption-attack)).
  - nixpkgs has no option for the PCR 15 check: our module, sent upstream
    (R16).
- **Two `db` keys**, with Secure Boot: what separates the node from the installer in PCR 7.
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
  panic, which `panic=10` turns into a reboot (D36; tested by
  `tests/disk-image.nix`). A disk the TPM does not open gets there at once,
  a store that never opens after 90 seconds, systemd's default timeout for
  a device.
- **Unsigned files the stub reads from the ESP**: systemd's stub appends
  `*.cred`, `*.raw` and `*.confext.raw` files from the image's
  `.extra.d` directory, and from `\loader\credentials\` and
  `\loader\extensions\`, to the initrd without a signature check,
  measured into PCRs 12 and 13 (systemd v262.2
  `src/boot/stub.c:805-877`), and into PCR 9 with the rest of the initrd,
  so adding one closes the disk. Add-ons (`*.addon.efi`, extra cmdline) are
  loaded through the firmware, so they need a `db` signature where Secure
  Boot is on (`stub.c:526-584`). We ship none. systemd takes such
  credentials only when encrypted, but by default, without Secure Boot, an
  empty key is enough (`src/shared/creds-util.c:391-413`):
  `systemd.credentials_boot_policy=strict` refuses those
  (`tests/disk-key.nix`). Nothing merges such extensions: the NixOS initrd
  has none of the units that do (`units/systemd-sysext-initrd.service`,
  `units/systemd-confext-initrd.service`).
- **Volumes on another disk**: LVM looks at the encrypted disk only
  (`global_filter`), so an attached disk with a volume group of the same
  name is ignored (`tests/disk-key.nix`).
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
kernel cmdline in the signed unified kernel image (`usrhash=`), so what
checks that image covers every file of the system, not only the kernel
and initrd: Secure Boot where it is on, else PCR 4 on bare metal, and
nothing in virtual machines (R17):

- **The route nixpkgs' `image.repart.verityStore` takes**
  (`nixos/modules/image/repart-verity-store.nix:85-120,147-177`):
  partitions with `Verity = "data"`, `Verity = "hash"` and
  `Format = "erofs"`; `usrhash=` on the cmdline; systemd's veritysetup
  generator opens the image as `/dev/mapper/usr`, mounted on `/usr`, and
  `/usr/nix/store` is bind mounted on `/nix/store`. Tested by
  `nixos/tests/appliance-repart-image-verity-store.nix`.
- **Bare metal**: the image and its hash tree are two LVM volumes inside
  LUKS ([ARCHITECTURE](ARCHITECTURE.md#disk-layout)). systemd's generator
  takes their paths: `systemd.verity_usr_data=/dev/fok/store
  systemd.verity_usr_hash=/dev/fok/store-verity` (systemd v262.2
  `src/veritysetup/veritysetup-generator.c:186-221`; tested by
  `tests/metal.nix`); without them it looks for GPT partitions.
  Encryption alone does not detect a changed block (LUKS2 without
  dm-integrity is not authenticated); dm-verity does.
- **A changed block panics the machine** (D36):
  `systemd.verity_usr_options=panic-on-corruption`
  (`src/veritysetup/veritysetup.c:154-155`; tested by
  `tests/disk-image.nix`). The panic's log survives in pstore, and the
  machine reboots into the same image: a corrupted disk panics again, and
  its node is replaced. Until then each panic adds records to the EFI
  variables, which only a boot that succeeds removes. On x86 the kernel
  refuses a record that would leave less than 5 KiB free (Linux 7.3.10
  `arch/x86/platform/efi/quirks.c:146`); on arm64 the firmware's limit is
  the only one (`include/linux/efi.h:727-732`).
- **A block the disk cannot read does not panic**: the program that reads it
  gets an I/O error. The kernel has a mode for it
  (`drivers/md/dm-verity-target.c:636`), and systemd v262.2 no option.
- **What it covers**: every program, library, module, unit file and
  container image shipped in the system, and the base of `/etc` with D35.
  Not covered: `/etc`'s upper layer (R10), and `/var`.
- **Size**: the whole closure, container images of the version included,
  in one image. Measured: [BUILD](BUILD.md#github-actions).

## Network boot integrity

D11. The chain on bare metal:

```
 firmware PXE -> iPXE -> our installer -> store image
   (checked against the hash in the signed unified kernel image)
   -> reboot: iPXE -> unified kernel image on the disk
   -> /nix/store (dm-verity)
```

1. **Firmware to iPXE**: without Secure Boot, nothing checks it: we trust
   the provider's network, or our own boot service
   ([ARCHITECTURE](ARCHITECTURE.md#network-boot)). With Secure Boot, the
   firmware runs only an iPXE signed by a `db` key or listed by hash in
   `db`: ours signed with our installer key, or the provider's by hash.
2. **iPXE to installer**: one unified kernel image with the installer's
   whole root inside, signed with our installer key. Only Secure Boot
   checks that signature; without it, whoever controls step 1 or the
   script controls the install (R27).
3. **Installer to system**: the store image is downloaded and checked
   with `veritysetup verify` against `usrhash=` in the release's signed
   unified kernel image ([Store integrity](#store-integrity)). That file
   is fetched with the store image; the installer checks its signature
   before writing (`sbverify` against our node certificate), so a wrong
   release fails before the reboot. Without Secure Boot, this is the only
   check of that signature.
4. **Bootstrap data**: HTTPS to our provider, its certificate pinned in
   the installer, and a one-time token in the server's iPXE script, valid
   for one install window. The address alone is not enough.
5. **OVHcloud API credentials** can reinstall or wipe any server, and set
   its iPXE script, but not read an installed disk: what they boot changes
   PCR 4 or 9. They live only in
   our provider, scoped to the servers and calls it needs, rotated, their
   use logged.

Steps 3 and 4 hold only if the installer that ran is ours. With Secure
Boot, the first install happens before our keys are enrolled: its steps 1
and 2 are unchecked too.

Virtual machines: the image comes from Glance, uploaded by our pipeline
after a signature check; no network boot.

## AppArmor

Enabled (D5), `security.apparmor.enable`. NixOS has no SELinux module, so
CIS's SELinux controls are replaced by its AppArmor ones, as in the CIS
Ubuntu benchmark.

- **Containers** run under containerd's default profile,
  `cri-containerd.apparmor.d`, unless they are privileged or ask for
  another. containerd gives them none, and says nothing, when
  `/sbin/apparmor_parser` does not exist
  (`pkg/apparmor/apparmor_linux.go:38`, v2.4.1): `modules/kubernetes.nix`
  puts it there. A pod of the cluster test reads its own profile.
- **Host services**: sshd and cloud-init (`modules/apparmor.nix`),
  containerd and the kubelet (`modules/kubernetes.nix`) each run under a
  profile of ours, which enforces. The unit names it
  (`AppArmorProfile=`), so a service whose profile is not loaded does not
  start.
- **`runc`**, the profile containerd starts containers with, allows
  everything. It exists for its name: from no profile at all, the kernel
  would stack a container's profile on `unconfined`
  (`modules/apparmor.nix`). Privileged containers, Cilium's agent among
  them, stay under it.

What the host profiles refuse:

| Profile | Refuses | Does not stop |
|---|---|---|
| `sshd` | Files, programs and capabilities other than those a login needs | A user's session, which is not confined |
| `containerd` | Running a program from outside the store, network plugins aside; writing files outside its own directories | Whoever controls containerd: it starts privileged containers |
| `kubelet`, `cloud-init` | Running a program from outside the store, cloud-init's own directories aside; loading kernel modules; changing AppArmor's policy | Reading and writing any other file: the kubelet mounts volumes anywhere, and cloud-init writes what the bootstrap data says. Asking systemd to start a service, which their profile does not follow |

The tests fail on any access a profile refuses, and on any loaded profile
that does not enforce, `runc` aside (`tests/apparmor.nix`). They print the
processes no profile confines, which CIS Level 2 does not forbid:
systemd and its daemons, D-Bus, nsncd, auditd, chrony, the consoles and
users' sessions.

## Access

D28: SSH stays on, for debugging.

- Keys only, from Cluster API's `users` key in the bootstrap data,
  written by cloud-init. No root login, no passwords (root and the users
  have locked passwords). sshd settings in the CIS table
  ([below](#cis-level-2)).
- `sudo` without a password for the users Cluster API declares with a
  `sudo` line: cloud-init writes it to `/etc/sudoers.d`, which NixOS's
  sudoers does not include, so our module adds `@includedir
  /etc/sudoers.d` (`security.sudo.extraConfig`, `tests/node.nix`). Every
  session audited ([Audit](#audit)).
- A node someone logged into is a node to replace (D12): changes made by
  hand do not survive the next release, and the store cannot be changed
  ([Store integrity](#store-integrity)).
- Before production (M8): SSH certificates signed by our own
  certificate authority, valid for hours (`TrustedUserCAKeys`), so that
  no long-lived key sits in the bootstrap data; or sshd off, with the
  OVHcloud console and `kubectl debug node` as the break-glass path.

## Supply chain

Inputs, binary caches and CI rules: [BUILD](BUILD.md).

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
26.04 LTS v1.0.0, Level 2 Server**, plus the **CIS Kubernetes benchmark**
through `kube-bench`. Ubuntu's is the closest: AppArmor, systemd, glibc.
Claim: "follows the CIS Level 2 controls", never "CIS
certified". Every control has one row in [CIS](CIS.md), which says
whether it is implemented, adapted, waived or still open
([statuses](CIS.md#statuses)). The table below maps areas, not controls.

Second reference, for the controls CIS does not cover: the **DISA Anduril
NixOS STIG** (V1R3, 103 rules), the only published benchmark written for
NixOS (D6). Claim: "assessed against the Anduril NixOS STIG V1R3, with
documented deviations", never "STIG compliant": some of its rules
cannot hold on a node (FIPS mode, immutable users, USBGuard, AIDE, DoD
certificates).

How each area maps to NixOS:

| Area | Implementation | Note |
|---|---|---|
| Filesystem modules (cramfs, freevxfs, hfs, hfsplus, jffs2, squashfs, udf, usb-storage) | Not built: `=n` in our kernel options ([HARDENING](HARDENING.md#kernel-options)), with every filesystem a node does not use; freevxfs is no longer in Linux 7.3 | Stronger than CIS's `install /bin/false`. The CIS checks look for modprobe lines: we also write them (`boot.extraModprobeConfig`), so that standard tools agree. Kept: overlay, which containerd mounts every container with, and for storage drivers xfs, nfs, iSCSI, rbd, nbd, dm-crypt |
| Network protocols (ATM, CAN, SCTP, RDS, TIPC) | Not built, same as above | DCCP left the kernel in 6.16. SCTP comes back as a module if a workload needs it |
| Other hardware and protocols (Thunderbolt, FireWire, Bluetooth, wireless, sound, X.25, Phonet, IEEE 802.15.4, NFC, LLC2, KCM, SMC, RxRPC, PPP, SLIP, L2TP, HSR, BATMAN, FCoE, `qrtr`) | Not built; `qrtr`, which is, blocked with `install /bin/false` | From our Fedora CoreOS node image, the socket families any process can make the kernel load, and networks no node is on. AX.25 and NET/ROM are no longer in Linux 7.3 |
| Legacy iptables tables (`ip_tables`, `iptable_*`, `ebtables`) | Not built (`NETFILTER_XTABLES_LEGACY=n`) | The `xt_*` matches and `nft_compat` stay: `iptables-nft` and Cilium use them through nftables |
| Separate partitions and their mount options | LVM volumes and tmpfs ([ARCHITECTURE](ARCHITECTURE.md#disk-layout)); `/dev/shm` remounted `noexec` | Stricter: `/`, `/run`, `/dev`, `/var` and `/home` are `noexec` too, with listed exceptions (D41, [HARDENING](HARDENING.md#executable-mounts)) |
| Package manager and its keys | Nodes and the installer have no Nix (D12, D26); the installer trusts only the hash in the release's signed unified kernel image | Adapted: the check is our build, not the node |
| File integrity (AIDE) | dm-verity on `/nix/store` and the base of `/etc` ([above](#store-integrity)): every read checked against a hash in the signed unified kernel image | Adapted: stronger than AIDE's periodic scan. `/etc`'s upper layer and `/var` not covered (R10) |
| Boot loader | No boot loader: the firmware or the provider's iPXE starts the unified kernel image (D7) | Adapted: CIS asks for a GRUB password; there is no menu or editor to protect |
| Core dumps, ASLR, ptrace, other sysctls | `systemd.coredump` `Storage=none` and `ProcessSizeMax=0`, a hard limit of 0 in login sessions, `boot.kernel.sysctl` ([HARDENING](HARDENING.md#sysctls)) | A crash is logged, and its memory is not kept |
| `/proc` of other users | `hidepid=invisible` ([HARDENING](HARDENING.md#proc)) | Not in CIS; KSPP and STIG |
| Mandatory access control | AppArmor (above) | |
| Banners | `/etc/issue` at the console, `/etc/issue.net` over SSH | No `/etc/motd`: the warning is shown before the login |
| Services | None of the servers and clients the controls name is in the image (the check `programs`, `tests/programs.nix`); systemd-resolved answers neither LLMNR nor multicast DNS | Timers are systemd's. Two exceptions, on no PATH: busybox, which holds small versions of telnet, ftp and others, and which nixpkgs' cloud-init needs for its DHCP client; and on bare metal the script `system-sendmail`, which `mdadm` names: it looks for a mail server and finds none |
| Time | chrony with NTS, four authenticated servers ([ARCHITECTURE](ARCHITECTURE.md#time)) | CIS accepts chrony or timesyncd; NTS goes further: a forged server cannot move the clock |
| Firewall | No NixOS firewall; Cilium's host firewall, its policies set by the cluster (D29, [ARCHITECTURE](ARCHITECTURE.md#network)) | Waived: CIS asks for a host firewall with default deny. Cilium's is the host firewall, but its rules and any default deny are outside this project (R20) |
| IP forwarding, redirects | Forwarding on; redirects and source routing off | Forwarding waived: Kubernetes routes pod traffic |
| Reverse path filtering | Loose (2) on uplinks, 0 on `all` and Cilium's interfaces ([HARDENING](HARDENING.md#reverse-path-filtering)) | Waived: Cilium sets `all` to 0, and strict filtering breaks asymmetric routes |
| IPv6 | `ipv6.disable=1` (D15) | |
| sshd | `services.openssh.settings` in `modules/cis.nix`: no root login, no passwords, CIS ciphers, MACs and key exchanges, `MaxAuthTries 3`, `ClientAliveInterval 300` with `ClientAliveCountMax 1`, `LoginGraceTime 60`, `MaxStartups 10:30:60`, `MaxSessions 10`, `LogLevel VERBOSE`; no TCP, agent, socket or X11 forwarding; no GSSAPI, `PermitUserEnvironment no`, `UseDNS no` | `UsePAM` stays `yes`: with a locked password (`!`) and `UsePAM no`, sshd refuses key logins too (seen on our Fedora CoreOS image) |
| sudo | `security.sudo`: `use_pty`, `timestamp_timeout=0`; rules from Cluster API's `users[].sudo` ([Access](#access)); `su` for root alone | Passwordless: users have no password. sudo logs to the journal, not to a file of its own |
| PAM and passwords | `pam_faillock` in `login` and `sudo`; ten sessions per user; root locked, NixOS's default without a password | Our own rules: NixOS's `logFailures` checks the count and never adds to it. Password quality, history and expiry waived: no password logs in, and `pam_unix` applies expiry to locked passwords too, which would refuse SSH keys |
| Users and files | `/etc/passwd`, `/etc/shadow` and the like written by `userborn` (D35); `sudo`, `sudoedit` and `unix_chkpwd` are the only set-user-ID programs; permissions checked in tests | Users stay mutable for cloud-init ([ARCHITECTURE](ARCHITECTURE.md#systems)) |
| Shell timeout, umask | `readonly TMOUT=900` in interactive bash; umask `027` in `environment.extraInit` | |
| Logging | journald persistent, compressed, size limited ([ARCHITECTURE](ARCHITECTURE.md#observability)); shipped off the node by the cluster's Vector DaemonSet ([ARCHITECTURE](ARCHITECTURE.md#observability)) | Adapted: CIS's remote logging is met by the cluster, not by a node service (R19) |
| Audit | auditd, rules, rotation ([below](#audit)) | |
| Kernel module loading after boot | Signature enforcement (D17) | `kernel.modules_disabled` stays 0: Cilium and containerd load modules after boot ([HARDENING](HARDENING.md#sysctls)) |
| Container isolation | kubelet `seccompDefault: true`, AppArmor's container profile, `protectKernelDefaults: true`, at most 4096 processes in a pod | CIS Kubernetes; seccomp is what keeps user namespaces from unprivileged pods |

### Audit

`modules/audit.nix`: auditd, its rules, and journald's settings; kernel
arguments in [HARDENING](HARDENING.md#command-line).

CIS asks for keeping every log, and for halting the machine when the audit
disk is full. Halting makes "fill the audit log" a way to stop nodes, and
keeping every log fills the disk. Those two controls are waived (D16):
auditd keeps eight files of 32 MiB and rotates them, also when the disk is
full.

- The rules record what people do on a node: every command of a login
  session, what it writes in `/etc` and `/var/log`, the files it was refused,
  and its changes to permissions, mounts, modules, the clock and the host
  name. `pam_tty_audit` adds what is typed at the console and over SSH.
- Every command is recorded, so no list of privileged programs has to be
  kept, and a setuid program added later is covered.
- `/etc` and `/var/log` are watched as directories. A watch on one file
  compares inode numbers (`kernel/audit_watch.c:128`), and the `/etc` overlay
  gives a file another one at its first write
  (`fs/overlayfs/inode.c:1285`). A directory rule looks at the parents of the
  name (`handle_path`, `kernel/auditsc.c:2089`), and holds when a file is
  replaced (`tests/node.nix`).
- Processes with no login session, that is services and every pod, are not
  audited: `-a task,never -F auid=unset`. The rules then cost nothing on the
  pods' path. What pods do is the job of the cluster's runtime security tool.
  From our Fedora CoreOS node image; a deviation from CIS, recorded in
  [CIS](CIS.md). It also hides what services and pods write in `/etc` (R25).
  The kernel writes `NETFILTER_CFG` and `BPF` records for them all the same,
  and Cilium causes many: two more rules drop those.
- The rules are locked (`-e 2`): root changes them only with a reboot. A rule
  that fails to load leaves the others in place, and its unit failed.
- Shipping is not the OS's job: the cluster's Vector DaemonSet reads
  `/var/log/audit` ([ARCHITECTURE](ARCHITECTURE.md#observability)). The OS
  guarantees the files exist, rotate, and are readable by that agent.
- journald does not replace auditd: `systemd-journald-audit.socket` is
  masked, so that records are not stored twice.

### Checks

- **NixOS virtual machine tests** (`checks`): one test boots a node
  system and asserts every implemented control (mount options, sysctls,
  modules, sshd configuration, auditd configuration, AppArmor status,
  file permissions). They run on every pull request.
- **Ubuntu's tooling reads Debian package databases and paths**: the CIS
  benchmark's automated checks, OpenSCAP and Ubuntu's `usg`. OpenSCAP with
  Ubuntu's CIS profile judges no rule applicable on a node, and is not one
  of our checks ([RESEARCH](RESEARCH.md#ubuntus-cis-checks-on-a-node),
  Q10).
- **`kube-bench`** on both nodes of the cluster test, with the benchmark
  `cis-1.12`: the newest its release has, whose map of Kubernetes
  versions stops at 1.34 (`aquasecurity/kube-bench` v0.16.0,
  `cfg/config.yaml:298-300`). The test names it, so that a new release
  changes the benchmark in a pull request and not unseen. It runs `node` on both nodes, `master` and `etcd` on the control plane;
  `controlplane` and `policies` judge what a cluster holds, not its nodes.
  Its node checks read the kubelet's configuration in kubeadm's file only,
  without the system's drop-in
  ([ARCHITECTURE](ARCHITECTURE.md#kubernetes)): the test puts there what
  the kubelet answers that it runs with (`/configz`). Until D31, 4.2.9
  passes on a certificate the kubelet signs itself. Its checks call `/bin/ps` and its like (`cmd/util.go:87`), which a node does not
  have: the test gives it a `/bin` of its own, in a mount namespace.
  `tests/checkers/kube-bench.toml` lists what fails, as
  [HARDENING](HARDENING.md#checks) does for the kernel, with one part
  more: `cluster`, the flags of the API server, the controller manager
  and the scheduler, which the cluster's kubeadm configuration sets, each
  with the setting that answers it.
- **Lynis** (in nixpkgs) runs on the worker of the same test, as a second
  opinion that does not depend on Debian package databases. Its hardening
  index is recorded in `tests/checkers/lynis.toml`, and a lower one fails
  the test, which prints what Lynis suggests. Its findings feed the table
  above; it is not a benchmark we claim.
- **`kernel-hardening-checker`**, with its list:
  [HARDENING](HARDENING.md#checks).
- None of the three is in the released system: the test adds them, and
  the tools they call, to the store of its nodes.
- **STIG**: each rule of the Anduril NixOS STIG has a row in
  [CIS](CIS.md#anduril-nixos-stig). The community implementation
  (`nixos-stig-anduril`, no license) is a reference to read, not code to
  import.

# Research

Findings behind the decisions, as of 2026-12-11 (chalkos and the boot
chain: 2026-12-12). "(to verify)" marks what
was not checked against source code or a running system; the milestone
that closes each is in [RISKS](RISKS.md#to-verify). Sections marked
"history" record a path not taken, kept for the reasons.

## Landscape

| | Hadron | Talos | Flatcar | Kairos on a distribution | chalkos | fok |
|---|---|---|---|---|---|---|
| Base | From scratch | From scratch | Gentoo-derived | Ubuntu, Rocky, AlmaLinux, openSUSE, ... | NixOS unstable | NixOS stable |
| Build | One Dockerfile, 4971 lines, 306 `FROM` stages | `siderolabs/pkgs` and `bldr` (to verify) | Portage SDK, `flatcar/scripts` | `apt` or `dnf`, then kairos-init | Nix flake and Go tools | one Nix flake |
| libc | musl | musl (to verify) | glibc | glibc | glibc | glibc |
| Init | systemd | `machined` | systemd | systemd | systemd | systemd |
| Shell and SSH | yes | no, API only | yes | yes | no, API only | yes |
| Kubernetes | k3s, k0s | Talos's own | kubeadm through Ignition | k3s, k0s | its own static pods | kubeadm through cloud-init |
| Mandatory access control | none | to verify | SELinux | SELinux on RHEL and SUSE only | IPE for modules only | AppArmor |
| Security fixes from | Kairos team | Sidero | Flatcar team | Distribution vendor | nixpkgs and one maintainer | nixpkgs and us |

- Not Hadron: its build method, and NVIDIA on musl only works by copying
  a glibc from Ubuntu next to the driver
  (`kairos-io/hadron` `examples/add-packages/Dockerfile.nvidia`, which
  also turns module signing off).
- Not Talos: we want something more standard (shell, SSH, systemd, glibc).
- Not Flatcar: changing it means forking its SDK.
- Not chalkos: no Cluster API, cloud-init, RAID, LVM, network boot or
  OpenStack, and one maintainer on a ten-week-old project. Some of its
  choices were taken ([below](#chalkos)).

## Base distribution

The design started on Gentoo with Kairos, was re-evaluated against the
distributions below on 2026-12-11, and moved to NixOS without Kairos
(D1, D2).

| | Gentoo | AlmaLinux 10 | Ubuntu 26.04 | Wolfi | Alpine | Guix | **NixOS** |
|---|---|---|---|---|---|---|---|
| Minimal system | best (USE flags) | medium | medium | no kernel | best | good | good (closure) |
| Official CIS benchmark | none: the vendor-neutral Linux benchmark is withdrawn | v1.0.0 | v1.0.0 | none | none | none | none |
| SELinux for containers | refpolicy, rarely used | `container-selinux`, tested in Kairos CI | AppArmor | libraries only | testing only | none | AppArmor |
| NVIDIA open modules signed | ours | yes, AlmaLinux's key | yes | paid repository | source only | Nonguix only | ours (D17) |
| Vulnerability scanners | syft only | Trivy, Grype | Trivy, Grype | Trivy, Grype | Trivy, Grype | none | `vulnix`; syft lists packages, Grype and Trivy do not match them |
| Kairos | needs our patches | supported | supported | unknown | OpenRC only | no | no |
| Cluster API bootstrap data | yip, needs a fix | yip, needs a fix | yip, needs a fix | | | no cloud-init service | real cloud-init |
| Encryption, PXE, RAID | Kairos plus our steps | Kairos plus our steps | Kairos plus our steps | | | no TPM unlock found | nixpkgs modules and disko |
| Build | compile everything | install binaries | install binaries | | | build from a small seed | Nix, binary cache |
| Support of a release | rolling | 10 years | 5 years | rolling | 2 years | rolling | about 7 months |

- **Gentoo**: dominated. Less reproducible than Nix, less compliant than
  AlmaLinux; amd64 has a `hardened/selinux/systemd` profile, arm64 only as
  "dev"; Kubernetes lagged upstream patch releases (1.37.0 against
  1.37.4); no Gentoo ecosystem in OSV, so no scanner matches its packages.
- **AlmaLinux 10 with Kairos**: the best fit for an officially claimable
  CIS Level 2 with SELinux. Rejected because CIS with SELinux is a means
  to "secure by default", not a requirement in itself, and NixOS needs
  much less of our own code for the operational requirements: bootstrap
  data, disks, installation.
- **Wolfi**: not a host OS. Its FAQ says it "does not currently build its
  own Linux kernel"; kernels, `tpm2-tools` and NVIDIA are in Chainguard's
  paid repository; packages leave without notice (Kubernetes 1.35 and 1.36
  were dropped).
- **Alpine**: musl, OpenRC; NVIDIA's userspace needs glibc.
- **Guix** (`codeberg.org/guix/guix` `e68ce1b`, GPLv3 or later):
  - free software only: `linux-libre`, no firmware, no NVIDIA. The fix is
    the third-party Nonguix channel, which the Guix project does not
    support.
  - no systemd: Shepherd. kubeadm starts the kubelet only through systemd
    or OpenRC (`kubernetes/kubernetes`
    `cmd/kubeadm/app/util/initsystem/initsystem_unix.go`). No TPM disk
    unlock found in `gnu/system` or `gnu/services`.
  - no kubelet, kubeadm or kubectl packages; cloud-init only as a Python
    library, no boot service.
  - better than Nix on build integrity (full-source bootstrap), which does
    not make up for the rest.
  - license: our Scheme code loading Guix modules would be one GPLv3 work
    when distributed. Not the blocker.

## NixOS

nixpkgs `23fe1d4c` (master, 2026-12-11), unless a line names
`nixos-26.11` (`4d32be5e`, 2026-12-08), the branch we pin. Line numbers
from master: to re-check on `nixos-26.11`, M1. What we use and where it
is:

| Need | nixpkgs | Note |
|---|---|---|
| Minimal, immutable node | `nixos/modules/profiles/minimal.nix`, `profiles/image-based-appliance.nix` (`nix.enable = false`, `system.switch.enable = false`) | |
| Read-only store | `boot.nixStoreMountOpts` (`nixos/modules/system/boot/stage-2.nix:63-70`) | Superseded by the dm-verity store image (D26, [below](#store-integrity-options)) |
| No Perl at boot | `nixos/modules/profiles/perlless.nix` (`nixos-26.11`): `system.etc.overlay.enable`, `services.userborn.enable`, `system.forbiddenDependenciesRegexes = [ "perl" ]` | D35. Tested by `nixosTests.activation-perlless` |
| `/etc` as an overlay | `system.etc.overlay` (`nixos/modules/system/etc/etc.nix:98-121`), `mutable` defaults to `true` (`:110-112`) | marked experimental (`:105`); used through the profile (D35, to verify, M1) |
| Users without Perl | `services.userborn` (`nixos/modules/services/system/userborn.nix:101,226`), mutable users kept | tested by `nixosTests.userborn-mutable-users` |
| Closure guard | `system.forbiddenDependenciesRegexes` (`nixos/modules/system/activation/top-level.nix:359-368`) | build fails if a forbidden store path is in the closure |
| Release in `/etc/os-release` | `system.image.id`, `system.image.version` (`nixos/modules/misc/version.nix`) → `IMAGE_ID`, `IMAGE_VERSION` | |
| cloud-init | `nixos/modules/services/system/cloud-init.nix`, upstream cloud-init with a `nixos` distribution class (`pkgs/by-name/cl/cloud-init/0001-add-nixos-support.patch`) | default modules include `write-files`, `users-groups`, `bootcmd`, `runcmd`, `disk_setup`, `mounts`; network rendered for systemd-networkd (`cloud-init.nix:122-123`) |
| Kubernetes | `pkgs/by-name/ku/kubernetes/package.nix` (1.37.3 on master, 1.37.2 on `nixos-26.11`), builds `cmd/kubeadm` | the NixOS Kubernetes module (`services.kubernetes`) has its own PKI and no kubeadm path: not used |
| containerd | `virtualisation.containerd` | |
| RAID, LUKS, TPM | `boot.swraid` (`nixos/modules/tasks/swraid.nix`), `nixos/modules/system/boot/luksroot.nix` (TPM token in the initrd, `:366`), `systemd-cryptenroll` | |
| Unlock without a TPM | `nixos/modules/system/boot/clevis.nix` (Tang) | later option |
| Disk images | `nixos/modules/image/repart.nix`, `boot.initrd.systemd.repart`; `split` writes partitions to their own files (`:174-194`), `seed` fixes partition identifiers (`repart-image.nix:176`) | virtual machines; the bare metal store image |
| Network boot | `nixos/modules/installer/netboot/` | the installer |
| Audit | `nixos/modules/security/auditd.nix`: freeform `security.auditd.settings`, plugins | |
| AppArmor | `nixos/modules/security/apparmor.nix`: `policies`, `killUnconfinedConfinables` | few profiles shipped; nothing in the containerd module or package |
| Kernel module signing | `pkgs/os-specific/linux/kernel/common-config.nix:847-861` (`MODULE_SIG`, empty `MODULE_SIG_KEY`), `common-flags.nix:28-33` (`kmodigest` signs each module with a deterministic certificate), `rebuild-image.nix` (`insert-sys-cert` embeds them) | not wired into NixOS options (R13) |
| Compiler hardening | `pkgs/build-support/bintools-wrapper/default.nix:47-60`: `bindnow`, `fortify3`, `stackclashprotection`, `stackprotector`, `relro`, `zerocallusedregs` | on by default |
| Hardening profile | `profiles/hardened.nix` is a removal notice since 26.05 | our own module instead |
| Minimal container images | `dockerTools.buildLayeredImage`, `nix2container` | for later |
| Advisories | NixOS security tracker (`NixOS/nix-security-tracker` `3147cec5`, `tracker.security.nixos.org`): advisories linked to nixpkgs packages, a feed per package, an API | D22 |
| Channel gate | `NixOS/infra` `c8df449`, `channels.nix:42-46`; nixpkgs `nixos/release-combined.nix:71-150` | the tests a channel waits for; ours are not among them (R24) |

- **Not a standard file layout**: no `/usr`, no package database. Tools
  that query rpm or dpkg, or edit `/etc` files in place, do not apply.
  `envfs` and `nix-ld` make foreign binaries run; they do not make other
  tools treat NixOS as a standard distribution.
- **kubeadm on NixOS**: kubeadm restarts the kubelet with `systemctl`;
  the kubelet unit is ours, following kubeadm's drop-in. A GitHub search
  for Cluster API and NixOS found one repository, with no stars (R9).
- **Support**: a stable release every six months (May, November), each
  supported about seven months (R5).
- Related tools, outside nixpkgs' modules: `disko` 1.13.0 and
  `nixos-anywhere` 1.14.0 (both packaged in nixpkgs). lanzaboote was
  used, then dropped ([below](#lanzaboote)).
- **Looked at, not used**:
  - `profiles/bashless.nix`: also turns off the firewall's scripts, sudo's
    wrappers and kexec; too much at once before M1. Revisit after D35
    works.
  - `nixos-init`, the Rust replacement of stage 2: needs the `/etc`
    overlay and userborn first. Revisit with D35.
  - `nixos/modules/virtualisation/openstack-config.nix`: uses
    `amazon-init`, not cloud-init; our OpenStack module is our own.
  - RFCs 0080 (nixos-init), 0085, 0089 (`meta.sourceProvenance`, used in
    the bill of materials), 0125, and the open cache key rotation
    proposal (RFC 0149, R8).

## Why not Kairos

History. Findings from `kairos-io/kairos` and `kairos-io/kairos-docs` `048d624`,
when the design was Gentoo with Kairos:

- **kairos-init needs a known distribution**: `/etc/os-release` `ID` or
  `ID_LIKE` among debian, redhat, arch, alpine, suse, hadron
  (`kairos-init/pkg/system/system.go`, `kairos-init/pkg/values/values.go`);
  its initramfs stages run only for matching `PRETTY_NAME`s
  (`kairos-init/pkg/stages/steps_init.go:44,58`); packages go through yip,
  which knows `apt-get`, `dnf`, `pacman`, `zypper`, `apk`
  (`mudler/yip` `pkg/plugins/packages.go:20-25`).
- **immucore is a dracut module**; NixOS builds its own initrd, with
  systemd, and has no dracut.
- **systemd-boot only in Trusted Boot**, which needs Secure Boot and a TPM
  and puts the whole OS in RAM: immucore reboots when Secure Boot is off
  (`immucore/pkg/state/steps_uki.go:173`) and stops when it cannot extend
  a PCR (`immucore/pkg/state/uki_fallback.go:144`). Everything else is
  GRUB (`kairos-init/pkg/bundled/bundled.go:880,907`).
- **Kubernetes providers**: k3s and k0s only, no kubeadm.
- **CIS**: Level 1 applied by kairos-init
  (`kairos-init/pkg/stages/steps_cis_hardening.go`), checked with
  `dev-sec/cis-dil-benchmark` against a benchmark CIS has withdrawn.
- **SELinux**: RHEL and SUSE families only; every boot starts permissive,
  then `setenforce 1` (`kairos-docs` `docs/security/selinux.md`).
- **Disk encryption**: kcrypt stores a passphrase in a TPM NV index
  (`sdk/kcrypt/tpm_passphrase.go`), and reuses one it finds there
  (`:95`).

On NixOS, each of these jobs has a module: the initrd and mounts
(systemd in the initrd), cloud configuration (cloud-init), the image
(`image.repart`), encryption (`systemd-cryptenroll`). Kairos would have to
be rewritten rather than reused.

## Cluster API bootstrap data

What the kubeadm bootstrap provider renders (`kubernetes-sigs/cluster-api`
`19bd74895`, `bootstrap/kubeadm/pkg/cloudinit/`):

- Header `## template: jinja`, then `#cloud-config` (`cloudinit.go:35`).
- `write_files` with kubeadm configuration and certificates, written to
  `/run/kubeadm/` and `/run/cluster-api/`; fields `encoding`, `owner`,
  `permissions`, `append`, `defer` (`files.go`).
- `runcmd`: pre-kubeadm commands, then `kubeadm init --config
  /run/kubeadm/kubeadm.yaml && echo success >
  /run/cluster-api/bootstrap-success.complete` (or `kubeadm join`), then
  post-kubeadm commands (`controlplane_init.go`, `cloudinit.go:31-34`).
- Optional: `bootcmd`, `ntp`, `users` (with `sudo`), `disk_setup`,
  `fs_setup`, `mounts`.
- The OpenStack provider's templates use jinja variables:
  `name: '{{ local_hostname }}'`, `provider-id:
  openstack:///'{{ instance_id }}'`
  (`kubernetes-sigs/cluster-api-provider-openstack`,
  `templates/cluster-template.yaml:24-25`).

Kairos runs this through yip (`mudler/yip` `e8a2711`), which would have
needed a fix: it ignores `append`, `defer`, `sudo`, `ntp`, `bootcmd` and
the disk keys; runs `runcmd` on every boot in the `boot` stage, not once
after the network (`pkg/schema/loader_cloudinit.go`); and renders no
jinja (`pkg/plugins/common.go:74`), so kubeadm would get the literal
`{{ local_hostname }}` as node name. The real cloud-init, which NixOS
packages, does all of this as designed (D4).

## lanzaboote

History: chosen for the boot chain until 2026-12-12, then dropped for a
unified kernel image built by nixpkgs (D7). Its stub's cmdline comes from
the system's boot specification, which cannot hold the hash of the store
image the system is part of; nixpkgs builds its unified kernel image after
the store image, with that hash. Its handling of generations is unused
with one system per machine (D12).

`nix-community/lanzaboote` `69c7f74` (2026-11-14), about 2000 stars,
maintained.

- systemd-boot, then lanzaboote's stub: a signed EFI file carrying the
  cmdline and the hashes of the kernel and initrd, which sit on the ESP
  next to it.
- `lzbt install` signs with `privateKeyFile` from `pkiBundle`
  (`nix/modules/lanzaboote.nix`); `installCommand` is exposed "to build
  images by adding the directory to install to and the path to the
  toplevel" (`:233-245`). `extraEfiSysMountPoints` installs to several
  ESPs.
- Automatic provisioning (`docs/explanation/automatic-provisioning.md`) is
  trust on first use: `autoGenerateKeys` runs `sbctl create-keys` on the
  machine; `autoEnrollKeys` places `PK.auth`, `KEK.auth`, `db.auth` on the
  ESP for systemd-boot to enroll on the next boot. Microsoft's keys are
  included by default; leaving them out needs `allowBrickingMyMachine`,
  because of option ROMs. Not used as is: the private key would live on
  each node ([ARCHITECTURE](ARCHITECTURE.md#boot)).
- Measured boot: `systemd-pcrlock` over PCRs 0 to 4 and 7, with at most
  4 generations on the ESP; PCRs 1 to 3 "might be flaky"
  (`docs/how-to-guides/enable-measured-boot.md`). `autoCryptenroll`
  re-enrolls a LUKS2 volume with `systemd-cryptenroll --wipe-slot=tpm2`.

## chalkos

`chalkos-dev/chalkos` `5d607e1b` and `chalkos-dev/chalkos-k8s` `2f45d8a`,
read 2026-12-12. An image-based NixOS for Kubernetes, managed through an
API, Apache-2.0.

- **Health**: first commit 2026-10-05; 3124 commits, 3056 by one person;
  v0.35.0, 30 releases in three weeks; 27 stars. About 46 commits a day
  at every hour of the night, which suggests heavy use of agents. Follows
  `nixos-unstable`.
- **Boot**: systemd-boot and a unified kernel image built by nixpkgs,
  whose cmdline gets `usrhash=` from the store image
  (`modules/node/base/module-policy.nix:73-107`). Images are signed after
  the build by its own tool. The store is nixpkgs' `verityStore`, EROFS
  with `-b 4096 -zzstd,level=9 -C65536` and 4 KiB verity blocks for 4Kn
  disks (`modules/node/base/disk.nix:138-179`). This is our D26, and
  our D7 without systemd-boot: we boot the image directly.
- **Updates**: two slots, A and B, with boot counting and rollback; the
  disk key sealed to PCR 7 only, whose limits it lists itself (an older
  signed image still unseals; `docs/how-it-works/node/security.md:413-425`).
- **Disk**: one disk, no RAID, no LVM (its installer deactivates LVM).
- **Kubernetes**: its own static pods for the control plane, no kubeadm,
  no Cluster API, no cloud-init; kubelet built from source per minor
  (`chalkos-k8s` `modules/k8s/releases.nix`). Flannel, or none.
- **Hardening**: stock nixpkgs kernel; IPE module policy; `noexec` on
  `/`, `/run`, `/dev`, `/dev/shm` with declared exceptions; a build
  check that every unit has a capability bounding set
  (`nix/checks/hardening.nix:374-414`). Few sysctls, no audit rules, no
  AppArmor, no CIS or STIG claim.
- **Tests**: boot tests in Go under QEMU with OVMF, Secure Boot and a
  software TPM (`pkg/lab`).
- **Taken**: the unified kernel image route (D7), the IPE module policy
  (D40), the `noexec` mounts (D41), the unit check (D42). As ideas and
  settings, not code: its project is too young to depend on.
- **Not taken**: A/B slots (we replace machines, D12), no shell (D28),
  PCR 7 only (we add PCR 15, D8), immutable `/etc` (cloud-init needs
  ours writable, D35), its own bootstrap (we use Cluster API).

## NVIDIA

For D18, which comes after the first releases. Findings in nixpkgs
(`pkgs/os-specific/linux/nvidia-x11/default.nix`):

- Data center branches `dc_580` (580.196.07, the default `dc`), `dc_590`,
  `dc_570`; production 620.85.02. Data center drivers are x86_64 only.
- `hardware.nvidia.open = true` for the open kernel modules;
  `hardware.nvidia.datacenter.enable` adds fabric manager.
- `hardware.nvidia-container-toolkit` generates CDI specifications for
  containerd.
- Licence: `unfreeRedistributable`, and nixpkgs requires accepting
  NVIDIA's licence explicitly (`acceptLicense`,
  `pkgs/os-specific/linux/nvidia-x11/generic.nix:119`). nixpkgs patches the
  binaries' library paths: read the licence before publishing images with
  the driver outside the company.
- Module signatures: the NVIDIA modules join the system's module tree, so
  their certificates are embedded like the others (to verify with
  `rebuildImage`, at NVIDIA time).
- In Kubernetes: NVIDIA's GPU Operator with `driver.enabled=false` and
  `toolkit.enabled=false`: its driver container compiles modules on the
  node, which signature enforcement forbids.
- A separate flavour, `nodeMetalNvidia-*`, so other nodes carry no GPU
  code.
- IOMMU strict mode with GPUs: to measure then.

## OVHcloud Public Cloud machines

Two machines checked, read only:

| | `57.128.61.157` (`capi-mgmt`) | `141.94.47.107` (`test`) |
|---|---|---|
| OS | Fedora CoreOS 44 | Ubuntu 26.04, kernel 7.0.0-28, systemd 259 |
| Flavor | `b3-16` | `b3-8` (2 vCPU, 8 GB), AMD EPYC Milan |
| Firmware | SeaBIOS, legacy BIOS | OVMF (EDK II), UEFI |
| Machine type | | i440FX (PCI `8086:1237`), not q35 |
| Secure Boot | impossible | firmware supports it, disabled, Setup Mode: no PK, KEK or db |
| TPM | none | none |
| Nova version (SMBIOS) | | `19.3.2`, Stein (2019) |

- UEFI is available by image property (`hw_firmware_type=uefi`).
- No virtual TPM: Nova added it in Victoria and managed Secure Boot in
  Wallaby (to verify), both after Stein.
- Secure Boot would be ours to enroll, but would protect little on
  virtual machines: on i440FX, OVMF has no System Management Mode, so root
  in the guest can rewrite the variable store and replace our keys.

## Installation options

For bare metal with RAID10 on every server (D9, D10):

| Option | Verdict |
|---|---|
| Write a whole disk image built offline (`systemd-repart`, as Tinkerbell's `image2disk` or Ironic do) | No: an image describes one disk's partitions. RAID10 spans every disk and must be created on the machine, so the installer partitions anyway |
| PXE installer: disko, then `nixos-install --system` of the release's store path | First choice, replaced by the next row: the installer needed Nix and our cache key, and the installed store, once on disk, was checked by nothing |
| **PXE installer: disko, then the release's store image written to a volume and checked with dm-verity** | **Chosen** (D26). disko declares the layout (`example/luks-on-mdadm.nix`, `example/boot-raid1.nix`); the image is a partition, not a disk, so it fits inside the RAID10 and LUKS; its hash is in the signed unified kernel image; nothing is built or substituted on the machine |
| `nixos-anywhere` over SSH from OVHcloud's rescue mode | Fallback, in part: its kexec into our installer from rescue mode, then our own steps |
| A/B partitions with `systemd-sysupdate` | No: machines are replaced, never updated (D12) |
| Run from RAM over PXE | No: the system is whatever the PXE server serves at the next reboot, which breaks Cluster API's rule that a Machine's version is fixed; and the root costs memory |
| `bootc install to-disk` (`bootc-dev/bootc` `7d7c285f`) | No: needs an OCI image of a bootc system |

Virtual machines have one disk and no RAID: a `systemd-repart` image in
Glance.

## Hardening sources

Where our kernel options, cmdline and sysctls come from (D24). None is
imported as code; values are copied with a comment naming the source.

| Source | What it is | Verdict |
|---|---|---|
| Kernel Self Protection Project (KSPP) recommended settings | The kernel community's list of options, cmdline and sysctls | Main reference. Deviations where it breaks a node: `ptrace_scope` 2 not 3, `proc_mem.force_override=ptrace`, `oops_limit` 100 not 1, user namespaces kept |
| `a13xp0p0v/kernel-hardening-checker` (in nixpkgs) | Checks a configuration, cmdline and sysctls against KSPP, CLIP OS, grsecurity and others | Our CI check, with a waivers file. Its exit code may not reflect failures (to verify, M2): read its JSON. It has no `rp_filter` checks |
| DISA Anduril NixOS STIG V1R3 (benchmark date 30 September 2026, 103 rules: 11 category I, 91 category II, 1 category III) | The only published benchmark written for NixOS | Second reference (D6). Cannot hold on a node: FIPS mode (V-268168, category I), immutable users (V-268138), USBGuard, AIDE, cron, journal upload, DoD certificates, counter-mode ciphers only |
| `nealfennimore/nixos-stig-anduril` `01b8a35` | Community NixOS modules for that STIG: 83 of 103 rules, no switch per rule, one author | Read, not imported: no license, follows nixos-unstable |
| `cynicsketch/nix-mineral` `337dbff` | Hardening module, alpha, GPL-3.0 | Values read, code not copied (GPL). Desktop threat model; breaks nodes: `ip_forward` 0, `rp_filter` 1, `noexec` bind mounts on the whole of `/var` (we keep the container paths executable, D41), `drop_gratuitous_arp`, `tcp_sack` 0, DNSSEC, `ptrace_scope` 3 forced |
| NixOS wiki, Hardening page (revision 35728) | The old `profiles/hardened.nix` as snippets | Its `bpf_jit_enable` off and `rp_filter` 1 break Cilium |
| nixpkgs `profiles/hardened.nix` | Removed in 26.05 (`rl-2605.section.md:214-219`), with `linux_hardened`; `security.unprivilegedUsernsClone` removed in 26.11 | Gone. Remaining options we use: `security.apparmor`, `security.auditd`. Not `security.protectKernelImage`: kexec is not built ([HARDENING](HARDENING.md#kernel-options)) |
| Cilium source (`pkg/datapath/linux/requirements.go`, `pkg/datapath/loader/base.go`, `pkg/datapath/linux/sysctl/cell.go`) | What Cilium needs and writes: JIT on, unprivileged BPF off, `rp_filter` 0 on `all` and its interfaces, re-applied every 10 minutes | Constraints we follow |
| kubelet `protectKernelDefaults` (`pkg/kubelet/cm/container_manager_linux.go:497-504`) | Six sysctls kubelet refuses to start without | Exact values |
| Our Fedora CoreOS node image (`spnngl/images`, `bootc/fedora-coreos`) | Production settings and the lessons behind them | Node settings ported ([ARCHITECTURE](ARCHITECTURE.md#kubernetes)); its failures listed as values not to use |
| [SFEIR Institute: kernel hardening for Kubernetes](https://institute.sfeir.com/en/kubernetes-training/hardening-kernel-security-kubernetes/) and [Kubernetes: Linux kernel security constraints](https://kubernetes.io/docs/concepts/security/linux-kernel-security-constraints/) | Articles | `ip_forward` 0 and `rp_filter` 1 in the article are wrong for nodes; Kubernetes recommends seccomp `RuntimeDefault` for every pod, which we set |
| `chalkos-dev/chalkos` `5d607e1b` | Image-based NixOS for Kubernetes ([above](#chalkos)) | Ideas taken: IPE module policy, `noexec` mounts, unit capability check (D40 to D42) |
| `CISOfy/lynis` 3.1.7 (in nixpkgs) | Host audit tool, no distribution package database needed | A check in our tests, not a benchmark ([SECURITY](SECURITY.md#checks)) |

## Disk encryption attack

[Bypassing disk encryption with TPM2 unlock](https://oddlama.org/blog/bypassing-disk-encryption-with-tpm2-unlock/)
(oddlama, 16 January 2025) applies to any system whose key is sealed to
PCRs and whose initrd falls back to a passphrase: replace the LUKS header
with one of known passphrase and the same identifiers, let the signed
initrd boot the attacker's root, which asks the TPM for the real key.
Our answer, PCR 15: [SECURITY](SECURITY.md#disk-encryption).

- systemd (versions from systemd's NEWS, to verify, M3):
  `tpm2-measure-pcr=` in crypttab since 253; `fixate-volume-key=` since
  260 (needs the key's hash in the signed initrd: one image per machine,
  so not for us); `tpm2-measure-bank=` deprecated in 262.
- `nixos-26.11` ships systemd 262.2
  (`pkgs/os-specific/linux/systemd/default.nix:217`) and has no option for
  PCR 15 (`nixos/modules/system/boot/systemd/tpm2.nix:37`); the crypttab option
  passes through `boot.initrd.luks.devices.<name>.crypttabExtraOpts`.
  A community module (`forge.lel.lol/patrick/nix-config`,
  `modules/ensure-pcr.nix`) checks a per-machine value instead.
- `systemd-pcrlock` and `systemd-pcrosseparator` were not chosen: the
  first limits the number of generations and is fragile on some firmware;
  the second measures a separator into PCRs 0 to 7, 9 and 12 to 14, which
  changes PCR 7's value.
- Predicting PCR 7 for the node from the installer (to seal at install
  time rather than on first boot) is possible by replaying the event log
  with the node certificate, but breaks on option ROMs, firmware updates
  and byte differences in the signature lists. Not done: first boot
  enrollment instead ([ARCHITECTURE](ARCHITECTURE.md#installation)).

## Deployment tools

| Tool | What it does | Verdict |
|---|---|---|
| `nix-community/colmena` | Builds systems and pushes them to machines over SSH, then switches | No (D25): needs Nix and `switch-to-configuration` on the node; we replace machines (D12) |
| `serokell/deploy-rs` | Same, with automatic rollback if the machine stops answering | No, same reason |
| NixOps | Same, plus cloud provisioning | No, same reason; Cluster API provisions |

Useful for developer machines and the build infrastructure, not for
nodes.

## Store integrity options

What checks the system's files after Secure Boot has checked the kernel
(D26). How the chosen one works: [SECURITY](SECURITY.md#store-integrity).

| Option | Verdict |
|---|---|
| `/nix/store` mounted read only (NixOS default) | Not enough: root remounts it, and an offline attacker with the disk changes it |
| AIDE, or IMA appraisal | No: AIDE scans periodically and is changed by whoever it watches; IMA needs a signature on every file and a policy, which NixOS does not provide |
| fs-verity per file | No: per file, and checked only if something asks |
| **dm-verity on an EROFS image of the store, opened by systemd's generator from `usrhash=`** | **Chosen.** Every block checked at read against a hash tree whose root is in the signed unified kernel image. nixpkgs' `image.repart.verityStore` takes this route (`nixos/modules/image/repart-verity-store.nix:85-120,147-177`), tested by `nixos/tests/appliance-repart-image-verity-store.nix`. systemd's generator takes device paths (`systemd.verity_usr_data=`, `systemd.verity_usr_hash=`) and options (`systemd.verity_usr_options=`) from the cmdline (systemd v262.2 `src/veritysetup/veritysetup-generator.c:186-221`), so LVM volumes work |
| dm-verity through `boot.initrd.nix-store-veritysetup` (`storehash=`) | No: its generator (`nikstur/nix-store-veritysetup-generator` 1.1.0) finds the data and hash only as GPT partitions whose UUIDs are the two halves of the hash (`rust/src/main.rs:33-41`), so never LVM volumes, and passes no verity options (`:123`) |
| A/B images with `systemd-sysupdate` (as ParticleOS does) | No, the A/B part only: machines are replaced (D12), one image per machine |

## Ephemeral root

`nix-community/impermanence` and its successor `nix-community/preservation`
(no activation script, works with the systemd initrd) make `/` a tmpfs or a
fresh volume on each boot and bind mount only declared state (`/var/lib/kubelet`,
`/var/lib/etcd`, `/etc/kubernetes`, ...). Everything else written at run time
disappears at reboot: an answer to the mutable `/etc` of risk R10.
Later, once the list of state kubeadm and cloud-init write is known from
the first clusters; `preservation` preferred, since `impermanence` relies
on NixOS's activation scripts.

## Name

- **fok**, foulsystem on Kubernetes (D23), since 2026-12-15, when the
  project moved to the `foulsystem` GitHub organisation.
- Checked 2026-12-15: no Linux distribution or Kubernetes project named
  fok on GitHub, no Docker Hub official image for `fok` or `foulsystem`.
  `fok.dev` and every `foulsystem` domain (`.com`, `.org`, `.dev`, `.io`)
  returned no name servers; `fok.io` is parked for sale, `fok.org` parked,
  `fok.com` registered.
- Meanings elsewhere: FOK is a trading term (fill or kill, an order type);
  in Dutch, "fok" is a foresail or breeding; in Afrikaans it is a swear
  word. Check trademarks before publishing.
- History: **Kerguelen**, the islands in the French Southern and
  Antarctic Lands, chosen when the design was based on Gentoo (gentoo
  penguins breed there) and kept after the move to NixOS. Checked
  2026-12-10: no software project of that name on GitHub;
  `kerguelen.io` and `kerguelen.dev` had no name servers.

## Sources

- `NixOS/nixpkgs` `23fe1d4c`, store integrity:
  `nixos/modules/image/repart-verity-store.nix`,
  `nixos/modules/system/boot/systemd/dm-verity.nix`,
  `nixos/modules/system/boot/nix-store-veritysetup.nix`,
  `nixos/tests/nix-store-veritysetup.nix`; time:
  `nixos/modules/services/networking/ntp/chrony.nix` (`enableNTS`).
- Decisions D27 to D34, from upstream documentation, not yet read in
  source (to verify, M4): Cilium's WireGuard transparent encryption and host
  firewall (`docs.cilium.io`, `security/network/encryption-wireguard`,
  `security/host-firewall`); chrony's `nts` and `ntsdumpdir` directives
  and the NTS servers of Cloudflare, Netnod and PTB; Vector's
  `journald` and `file` sources; the node exporter's `textfile` and
  `mdadm` collectors; `postfinance/kubelet-csr-approver`; containerd's
  registry host configuration (`docs/hosts.md`); Kubernetes'
  `serverTLSBootstrap` and `--kubelet-certificate-authority`.
- `spnngl/speculaire` v0.2.0: `README.md` (status 0.x),
  `docs/install.md` (node prerequisites, `configure`, unit or chart),
  `docs/operations.md` (`enforce`, `required_plugins`, break glass),
  `docs/security.md` (peer API, nodes authenticated by kubelet's client
  certificate), `docs/configuration.md` (`identity.certificate`,
  `identity.ca`).
- NixOS organisation, read 2026-12-11: `NixOS/nixpkgs` `nixos-26.11`
  `4d32be5e` (`nixos/modules/profiles/perlless.nix`, `bashless.nix`,
  `nixos/modules/system/etc/etc.nix`, `nixos/modules/misc/version.nix`,
  `nixos/modules/image/repart-verity-store.nix`,
  `nixos/modules/tasks/swraid.nix`, `nixos/release-combined.nix`);
  `NixOS/nix-security-tracker` `3147cec5`; `NixOS/infra` `c8df449`;
  `NixOS/release-wiki` `8dcfd46` (end of life one month after the next
  release); `NixOS/rfcs` `32c871c`; `NixOS/nix-installer-action`
  `525a109`; `nikstur/nix-store-veritysetup-generator` 1.1.0;
  `systemd/systemd` v262.2 `63511d72`
  (`src/veritysetup/veritysetup-generator.c`, `veritysetup.c`).
- `nix-community/lanzaboote`: `rust/tool/systemd/src/install.rs`
  (`assemble_kernel_cmdline`, the stub's cmdline from the boot
  specification).
- Read 2026-12-12: `NixOS/nixpkgs` `nixos-26.11` `ff8c1669a`
  (`nixos/modules/image/repart-verity-store.nix`,
  `nixos/modules/system/boot/uki.nix`); `systemd/systemd` v262.2
  (`src/boot/stub.c`, `src/boot/linux.c`, `src/sbsign/sbsign.c`);
  `chalkos-dev/chalkos` `5d607e1b` (`modules/node/base/disk.nix`,
  `module-policy.nix`, `appliance.nix`, `exec-paths.nix`,
  `nix/checks/hardening.nix`, `docs/how-it-works/node/security.md`,
  `storage.md`, `docs/get-started/decisions.md`);
  `chalkos-dev/chalkos-k8s` `2f45d8a` (`README.md`,
  `modules/k8s/releases.nix`, `containerd.nix`).
- `NixOS/nixpkgs` `23fe1d4c`: `nixos/modules/profiles/`,
  `nixos/modules/system/boot/` (`stage-2.nix`, `luksroot.nix`,
  `clevis.nix`, `uki.nix`), `nixos/modules/system/etc/etc.nix`,
  `nixos/modules/services/system/cloud-init.nix`,
  `nixos/modules/security/` (`auditd.nix`, `apparmor.nix`, `pam.nix`,
  `lock-kernel-modules.nix`), `nixos/modules/tasks/swraid.nix`,
  `nixos/modules/image/repart.nix`, `nixos/modules/installer/netboot/`,
  `nixos/modules/virtualisation/containerd.nix`,
  `pkgs/by-name/cl/cloud-init/`, `pkgs/by-name/ku/kubernetes/package.nix`,
  `pkgs/os-specific/linux/kernel/` (`common-config.nix`,
  `common-flags.nix`, `build.nix`, `rebuild-image.nix`),
  `pkgs/build-support/bintools-wrapper/default.nix`.
- `nix-community/lanzaboote` `69c7f74`: `nix/modules/lanzaboote.nix`,
  `docs/explanation/automatic-provisioning.md`,
  `docs/how-to-guides/enable-measured-boot.md`.
- `nix-community/disko` `e1bafa5`: `example/luks-on-mdadm.nix`,
  `example/boot-raid1.nix`, `lib/types/mdadm.nix`, `lib/types/luks.nix`,
  `lib/types/gpt.nix`.
- `systemd/systemd`: `src/cryptsetup/cryptsetup.c`; `tianocore/edk2`:
  `DxeImageVerificationLib`; lanzaboote `rust/uefi/stub/src/common.rs`,
  `rust/uefi/linux-bootloader/src/companions.rs`.
- `cilium/cilium`: `pkg/datapath/linux/requirements.go`,
  `pkg/datapath/loader/base.go`, `pkg/datapath/linux/sysctl/cell.go`,
  `install/kubernetes/cilium/values.yaml` (`sysctlfix`).
- KSPP recommended settings; `a13xp0p0v/kernel-hardening-checker`;
  DISA Anduril NixOS STIG V1R3; `nealfennimore/nixos-stig-anduril`
  `01b8a35`; `cynicsketch/nix-mineral` `337dbff`; NixOS wiki Hardening.
- `spnngl/images` `bootc/fedora-coreos`: our production node image.
- `codeberg.org/guix/guix` `e68ce1b`: `COPYING`, `gnu/packages/linux.scm`,
  `gnu/packages/containers.scm`.
- `kubernetes/kubernetes`:
  `cmd/kubeadm/app/util/initsystem/initsystem_unix.go`,
  `hack/lib/golang.sh`.
- `kubernetes-sigs/cluster-api` `19bd74895`:
  `bootstrap/kubeadm/pkg/cloudinit/`.
- `kubernetes-sigs/cluster-api-provider-openstack`:
  `templates/cluster-template.yaml`.
- `kairos-io/kairos`: `kairos-init/`, `immucore/`, `agent/`, `sdk/kcrypt/`;
  `kairos-io/kairos-docs` `048d624`: `docs/security/`,
  `docs/architecture/trustedboot.md`; `kairos-io/hadron`.
- `mudler/yip` `e8a2711`: `pkg/plugins/`, `pkg/schema/`.
- `bootc-dev/bootc` `7d7c285f`: `docs/src/bootc-installation.7.md`.
- Gentoo (`gentoo/gentoo` `cb90efab`, `profiles/profiles.desc`, binary
  package indexes), AlmaLinux, Ubuntu, Wolfi (`packages.wolfi.dev`),
  Alpine package indexes; `ossf/osv-schema` `ecosystems.json`;
  `ComplianceAsCode/content`.
- Live machines `57.128.61.157`, `141.94.47.107`: `/etc/os-release`, DMI,
  `lspci`, `/sys/firmware/efi/efivars`, `mokutil --sb-state`, `/dev/tpm*`,
  OpenStack metadata service.

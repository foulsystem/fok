# Research

Findings behind the decisions; reading dates are in [Sources](#sources).
"(to verify, Mn)" marks what
was not checked against source code or a running system; the milestone
that closes each is in [RISKS](RISKS.md#to-verify). Sections marked
"history" record a path not taken, kept for the reasons.

## Landscape

| | Hadron | Talos | Flatcar | Kairos on a distribution | chalkos | fok |
|---|---|---|---|---|---|---|
| Base | From scratch | From scratch | Gentoo-derived | Ubuntu, Rocky, AlmaLinux, openSUSE, ... | NixOS unstable | NixOS stable |
| Build | One Dockerfile, 4971 lines, 306 `FROM` stages | `siderolabs/toolchain` and `siderolabs/pkgs`, built with `bldr` from `Pkgfile`s | Portage SDK, `flatcar/scripts` | `apt` or `dnf`, then kairos-init | Nix flake and Go tools | one Nix flake |
| libc | musl | musl | glibc | glibc | glibc | glibc |
| Init | systemd | `machined` | systemd | systemd | systemd | systemd |
| Shell and SSH | yes | no, API only | yes | yes | no, API only | yes |
| Kubernetes | k3s, k0s | Talos's own | kubeadm through Ignition | k3s, k0s | its own static pods | kubeadm through cloud-init |
| Mandatory access control | none | SELinux, permissive unless `enforcing=1`; AppArmor built in, off by default | SELinux | SELinux on RHEL and SUSE only | IPE for modules only | AppArmor |
| Security fixes from | Kairos team | Sidero | Flatcar team | Distribution vendor | nixpkgs and one maintainer | nixpkgs and us |

- Not Hadron: its build method, and NVIDIA on musl only works by copying
  a glibc from Ubuntu next to the driver
  (`kairos-io/hadron` `examples/add-packages/Dockerfile.nvidia`, which
  also turns module signing off).
- Not Talos: we want something more standard (shell, SSH, systemd, glibc).
- Not Flatcar: changing it means forking its SDK.
- Not chalkos: no Cluster API, cloud-init, RAID, LVM, network boot or
  OpenStack, and one maintainer on a project started 2026-10-05. Some of
  its ideas are in our design ([below](#chalkos)).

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

nixpkgs `nixos-26.11` `a70507a5` (2026-12-23), the commit `flake.lock`
pinned when every line cited in these documents was last checked,
2026-12-25. What we use and where it is:

| Need | nixpkgs | Note |
|---|---|---|
| Minimal, immutable node | `nixos/modules/profiles/minimal.nix`, `profiles/image-based-appliance.nix` (`nix.enable = false`, `system.switch.enable = false`) | |
| No Perl at boot | `nixos/modules/profiles/perlless.nix`: `system.etc.overlay.enable`, `services.userborn.enable`, `system.forbiddenDependenciesRegexes = [ "perl" ]` | D35. Tested by `nixosTests.activation-perlless` |
| `/etc` as an overlay | `system.etc.overlay` (`nixos/modules/system/etc/etc.nix:98-121`), `mutable` defaults to `true` (`:110-112`) | marked experimental (`:105`); used through the profile (D35) |
| Users without Perl | `services.userborn` (`nixos/modules/services/system/userborn.nix:101,226`), mutable users kept | tested by `nixosTests.userborn-mutable-users` |
| Closure guard | `system.forbiddenDependenciesRegexes` (`nixos/modules/system/activation/top-level.nix:359-368`) | build fails if a forbidden store path is in the closure |
| Release in `/etc/os-release` | `system.image.id`, `system.image.version` (`nixos/modules/misc/version.nix`) → `IMAGE_ID`, `IMAGE_VERSION` | |
| cloud-init | `nixos/modules/services/system/cloud-init.nix`, upstream cloud-init with a `nixos` distribution class (`pkgs/by-name/cl/cloud-init/0001-add-nixos-support.patch`) | default modules include `write-files`, `users-groups`, `bootcmd`, `runcmd`, `disk_setup`, `mounts`; network rendered for systemd-networkd (`cloud-init.nix:122-123`) |
| Kubernetes | `pkgs/by-name/ku/kubernetes/package.nix` (1.37.2), builds `cmd/kubeadm` | the NixOS Kubernetes module (`services.kubernetes`) has its own PKI and no kubeadm path: not used |
| containerd | `virtualisation.containerd` | |
| RAID, LUKS, TPM | `boot.swraid` (`nixos/modules/tasks/swraid.nix`), `nixos/modules/system/boot/luksroot.nix` (TPM token in the initrd, `:366`), `systemd-cryptenroll` | |
| Unlock without a TPM | `nixos/modules/system/boot/clevis.nix` (Tang) | later option |
| Disk images | `nixos/modules/image/repart.nix`, `boot.initrd.systemd.repart`; `split` writes partitions to their own files (`:185-193`), `seed` fixes partition identifiers (`repart-image.nix:179-181`) | virtual machines; the bare metal store image |
| Network boot | `nixos/modules/installer/netboot/` | the installer |
| Audit | `nixos/modules/security/auditd.nix`: freeform `security.auditd.settings`, plugins | |
| AppArmor | `nixos/modules/security/apparmor.nix`: `policies`, `killUnconfinedConfinables` | few profiles shipped; nothing in the containerd module or package |
| Kernel module signing | `pkgs/os-specific/linux/kernel/common-config.nix:843-857` (`MODULE_SIG`, empty `MODULE_SIG_KEY`), `common-flags.nix:28-33` (`kmodigest` signs each module with a deterministic certificate), `rebuild-image.nix` (`insert-sys-cert` embeds them) | not wired into NixOS options (R13) |
| Compiler hardening | `pkgs/build-support/bintools-wrapper/default.nix:47-60`: `bindnow`, `fortify3`, `stackclashprotection`, `stackprotector`, `relro`, `zerocallusedregs` | on by default |
| Minimal container images | `dockerTools.buildLayeredImage`, `nix2container` | for later |
| Advisories | NixOS security tracker (`NixOS/nix-security-tracker` `3147cec5`, `tracker.security.nixos.org`): advisories linked to nixpkgs packages, a feed per package, an API | D22 |
| Channel gate | `NixOS/infra` `c8df449`, `channels.nix:42-46`; nixpkgs `nixos/release-combined.nix:71-203` | the tests a channel waits for; ours are not among them (R24) |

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
  `nixos-anywhere` 1.14.0 (both packaged in nixpkgs).
- **Looked at, not used**:
  - `profiles/bashless.nix`: also turns off the firewall's scripts, sudo's
    wrappers and kexec; too much at once before M1. Revisit after D35
    works.
  - `nixos-init`, the Rust replacement of stage 2: needs the `/etc`
    overlay and userborn first. Revisit with D35.
  - `nixos/modules/virtualisation/openstack-config.nix`: uses
    `amazon-init`, not cloud-init; our OpenStack module is our own.
  - RFC 0080 (nixos-init) and the open cache key rotation proposal
    (RFC 0149, R8). RFC 0089's `meta.sourceProvenance` is used in the
    bill of materials.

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
- **Boot**: GRUB (`kairos-init/pkg/bundled/bundled.go:880,907`), or
  Trusted Boot, which needs Secure Boot and a TPM and runs the whole OS
  from RAM (`immucore/pkg/state/steps_uki.go:173`).
- **Kubernetes providers**: k3s and k0s only, no kubeadm.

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

## chalkos

`chalkos-dev/chalkos` `5d607e1b` and `chalkos-dev/chalkos-k8s` `2f45d8a`,
read 2026-12-12. An image-based NixOS for Kubernetes, managed through an
API, Apache-2.0.

- **Health**: first commit 2026-10-05; 3124 commits, 3056 by one person;
  v0.35.0, 30 releases in three weeks; 27 stars. Follows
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
- **Ideas in our design**: the unified kernel image route (D7), the IPE
  module policy (D40, with our certificate in the kernel rather than in
  `db`), the `noexec` mounts (D41), the unit check (D42).
  Ideas and settings, not code: its project is too young to depend on.
- **Not taken**: A/B slots (we replace machines, D12), no shell (D28),
  PCR 7 only (we use PCRs 4, 9 and 15, D8), immutable `/etc` (cloud-init needs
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
  their certificates are embedded like the others (to verify, later, with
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
  Wallaby (to verify, M4), both after Stein.
- Secure Boot would be ours to enroll, but would protect little on
  virtual machines: on i440FX, OVMF has no System Management Mode, so root
  in the guest can rewrite the variable store and replace our keys.

## OVHcloud dedicated servers

From their documentation, `ovh/docs` `989d55b1b8` (2026-09-01),
`pages/bare_metal_cloud/dedicated_servers/`, and their API's schema
(`eu.api.ovh.com/v1/dedicated/server.json`), read 2026-12-25. No server
looked at yet (M0).

- **Secure Boot**: not mentioned in the English and French guides. The
  API's only BIOS setting is SGX
  (`/dedicated/server/{serviceName}/biosSettings/sgx`). Whether the
  firmware setup offers it from the console: to verify, M0.
- **TPM**: not mentioned for dedicated servers (to verify, M0).
- **Every boot goes through their network** (`boot-process/guide.en-gb.md`):
  PXE, their iPXE, then a script chosen by the boot mode. To boot the
  disk, iPXE applies a CPU microcode update, then runs `sanboot` on
  `efiBootloaderPath`, and falls back to rEFInd. They ask not to change
  the boot order nor use `efibootmgr`.
- **Custom script**: `bootScript` in `PUT /dedicated/server/{serviceName}`
  (`ipxe-scripts/guide.en-gb.md`); it skips the microcode update, which
  our initrd does anyway. `bootId` 1 goes back to the disk.
- **Link aggregation with private interfaces only**: their DHCP and boot
  service are out of reach, so one must run one's own
  (`pxe-with-full-private-dedicated/guide.en-gb.md`). In February 2026
  they were working on network boot over private networks.
- **iPXE and unified kernel images** (`ipxe/ipxe` `8a310fe6`): `sanboot`
  passes no cmdline to the program it starts
  (`src/interface/efi/efi_block.c:854-870`), so our built-in one is used.
  `chain` and `boot` always pass one, the file's name at least
  (`src/image/efi_image.c:160-170,390`), which systemd's stub takes in
  place of the built-in one without Secure Boot (v262.2
  `src/boot/stub.c:1155-1172`). Which iPXE OVHcloud runs: to verify, M0.

## Installation options

For bare metal with RAID10 on every server (D9, D10):

| Option | Verdict |
|---|---|
| Write a whole disk image built offline (`systemd-repart`, as Tinkerbell's `image2disk` or Ironic do) | No: an image describes one disk's partitions. RAID10 spans every disk and must be created on the machine, so the installer partitions anyway |
| PXE installer: disko, then `nixos-install --system` of the release's store path | First choice, replaced by the next row: the installer needed Nix and our cache key, and the installed store, once on disk, was checked by nothing |
| **PXE installer: disko, then the release's store image written to a volume and checked with dm-verity** | **Chosen** (D10, D26). disko declares the layout (`example/luks-on-mdadm.nix`, `example/boot-raid1.nix`); the image is a partition, not a disk, so it fits inside the RAID10 and LUKS; its hash is in the signed unified kernel image; nothing is built or substituted on the machine |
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
| Kernel Self Protection Project (KSPP) recommended settings | The kernel community's list of options, cmdline and sysctls | Main reference. Deviations where it breaks a node: `ptrace_scope` 2 not 3, `proc_mem.force_override=ptrace`, `warn_limit` 100 not 1, user namespaces kept |
| `a13xp0p0v/kernel-hardening-checker` (in nixpkgs) | Checks a configuration, cmdline and sysctls against KSPP, CLIP OS, grsecurity and others | Our CI check, with its list ([HARDENING](HARDENING.md#checks)). It has no `rp_filter` checks |
| DISA Anduril NixOS STIG V1R3 (benchmark date 30 September 2026, 103 rules: 11 category I, 91 category II, 1 category III) | The only published benchmark written for NixOS | Second reference (D6). Cannot hold on a node: FIPS mode (V-268168, category I), immutable users (V-268138), USBGuard, AIDE, cron, journal upload, DoD certificates, counter-mode ciphers only |
| `nealfennimore/nixos-stig-anduril` `01b8a35` | Community NixOS modules for that STIG: 83 of 103 rules, no switch per rule, one author | Read, not imported: no license, follows nixos-unstable |
| `cynicsketch/nix-mineral` `337dbff` | Hardening module, alpha, GPL-3.0 | Values read, code not copied (GPL). Desktop threat model; breaks nodes: `ip_forward` 0, `rp_filter` 1, `noexec` bind mounts on the whole of `/var` (we keep the container paths executable, D41), `drop_gratuitous_arp`, `tcp_sack` 0, DNSSEC, `ptrace_scope` 3 forced |
| NixOS wiki, Hardening page (revision 35728) | The old `profiles/hardened.nix` as snippets | Its `bpf_jit_enable` off and `rp_filter` 1 break Cilium |
| nixpkgs `profiles/hardened.nix` | Removed in 26.05 (`rl-2605.section.md:214-219`), with `linux_hardened`; `security.unprivilegedUsernsClone` removed in 26.11 | Gone. Remaining options we use: `security.apparmor`, `security.auditd`. Not `security.protectKernelImage`: kexec is not built ([HARDENING](HARDENING.md#kernel-options)) |
| Cilium source (`pkg/datapath/linux/requirements.go`, `pkg/datapath/loader/base.go`, `pkg/datapath/linux/sysctl/cell.go`) | What Cilium needs and writes: JIT on, unprivileged BPF off, `rp_filter` 0 on `all` and its interfaces, re-applied every 10 minutes | Constraints we follow |
| kubelet `protectKernelDefaults` (`pkg/kubelet/cm/container_manager_linux.go:497-504`) | Six sysctls kubelet refuses to start without | Exact values |
| Our Fedora CoreOS node image (`spnngl/images`, `bootc/fedora-coreos`) | Production settings and the lessons behind them | Node settings ported ([ARCHITECTURE](ARCHITECTURE.md#kubernetes)); its failures listed as values not to use |
| [SFEIR Institute: kernel hardening for Kubernetes](https://institute.sfeir.com/en/kubernetes-training/hardening-kernel-security-kubernetes/) and [Kubernetes: Linux kernel security constraints](https://kubernetes.io/docs/concepts/security/linux-kernel-security-constraints/) | Articles | `ip_forward` 0 and `rp_filter` 1 in the article are wrong for nodes; Kubernetes recommends seccomp `RuntimeDefault` for every pod, which we set |
| `CISOfy/lynis` 3.1.7 (in nixpkgs) | Host audit tool, no distribution package database needed | A check in our tests, not a benchmark ([SECURITY](SECURITY.md#checks)) |

## Cost of init_on_free

Measured 2026-12-25 with stress-ng 0.22.02 on our kernel of that day
(6.18.70), in a virtual machine with 4 processors on a GitHub amd64 runner
(AMD EPYC 9V74). Each load ran 10 seconds on each of four boots with
`init_on_free=1` and four with `init_on_free=0`, alternating. Medians, in
operations per second:

| Load | Off | On | Change |
|---|---|---|---|
| Memory bandwidth (`--stream 4`) | 1497 | 1501 | +0.2% |
| Heap grown and shrunk (`--brk 4`) | 112975 | 111469 | -1.3% |
| Process creation (`--fork 4`) | 6352 | 5954 | -6.3% |
| Local sockets (`--sock 2`) | 174 | 178 | +2.4% |

No change is larger than the spread between runs of the same load.
Process creation is the likeliest real cost: three of its four runs
without the option beat every run with it, and the fourth was the slowest
of all. Kept. Not measured: bare metal, network cards at full speed, and
the 7.3 series we build since 2026-12-26.

## Cost of bpf_jit_harden

Measured 2026-12-28 with netperf 20210121 and Cilium 1.20.6 on Linux
7.3.10, between pods of the two-node cluster test, on a GitHub amd64
runner (AMD EPYC 7763). Five rounds with `net.core.bpf_jit_harden=2` and
five with 0, mixed within one boot; Cilium's agents were restarted at each
change, since the kernel reads the value when a program is loaded. The
code is commit `61b66ef` of pull request 30, not merged. Medians:

| Load | 0 | 2 | Change |
|---|---|---|---|
| Time in Cilium's programs per request, same node | 5.0 µs | 6.1 µs | +21% |
| Time in Cilium's programs per request, two nodes, client's side | 10.2 µs | 11.7 µs | +15% |
| Requests per second, same node | 15817 | 15523 | -1.9% |
| Requests per second, two nodes | 1749 | 1737 | -0.7% |
| New connections per second, same node | 4628 | 4525 | -2.2% |
| New connections per second, two nodes | 698 | 727 | +4.3% |
| Throughput, same node, Mbit/s | 7717 | 7214 | -6.5% |
| Throughput, two nodes, Mbit/s | 292 | 295 | +1.1% |
| Size of the compiled programs | 321 kB | 660 kB | +105% |

The time in the programs, their size, and new connections on one node
change by more than the spread between rounds; the other lines do not.
With 2, the kernel hides the constants of each program, and turns Cilium's
direct tail calls into indirect ones (`kernel/bpf/fixups.c:2052`); the two
costs were not told apart.

The nodes' clock was set to `kvm-clock` for this. NixOS's tests boot with
`clocksource=acpi_pm`, whose reads leave the virtual machine: a first run
with it, on another processor, spent 2 to 9 times longer in the same
programs, and its differences were lost in the spread.

Kept at 2. Not measured: bare metal, and network cards at full speed,
where the programs take a larger share of the time than between these two
nodes.

## Ubuntu's CIS checks on a node

Q10, tried once on 2026-12-26: OpenSCAP 1.4.2 with ComplianceAsCode's
draft profile of CIS Ubuntu 26.04 v1.0.0 Level 2 Server
(`ComplianceAsCode/content` `d03edcc0`,
`products/ubuntu2604/profiles/cis_level2_server.profile`), on the worker of
the cluster test, on amd64, before any hardening of M2. The branch is not
merged (pull request 15). CIS-CAT and Ubuntu's `usg` were not tried.

The profile holds 546 rules for 347 controls. It ran three times, the
second and third with files added in a mount namespace of its own:

| The node | Pass | Fail | Error | Not applicable |
|---|---|---|---|---|
| Unchanged | 0 | 0 | 0 | 546 |
| `/etc/lsb-release` says Ubuntu 26.04 | 137 | 15 | 39 | 355 |
| and `/var/lib/dpkg/status` lists `linux-base` | 286 | 88 | 8 | 164 |

- **Unchanged, no rule applies.** The benchmark applies where
  `/etc/lsb-release` holds `DISTRIB_ID=Ubuntu` and
  `DISTRIB_CODENAME=resolute`
  (`shared/checks/oval/installed_OS_is_ubuntu.xml`,
  `installed_OS_is_ubuntu2604.xml`). NixOS writes its own name there
  (nixpkgs `nixos/modules/misc/version.nix:323-326`).
- **Told it is Ubuntu, a rule asks dpkg whether it applies.** 329 of the
  355 rules left out apply only where the package `linux-base` is
  installed, which is how the profile tells a machine from a container
  (`shared/applicability/system_with_kernel.yml`). OpenSCAP reads
  `/var/lib/dpkg/status`
  (`src/OVAL/probes/unix/linux/dpkginfo-helper.c:77-88`), which a node does
  not have: 35 of the 39 errors.
- **With that one package listed, 164 rules still do not apply**: they
  want another package in dpkg's database. 78 want the package of auditd,
  21 that of PAM, 12 that of `libpwquality`, 10 that of GDM, and 43
  another package, GRUB or a wireless interface.
- **Eight rules are scripts that do not start.** OpenSCAP executes them
  as they are (`src/SCE/sce_engine.c:582`); seven begin with
  `#!/bin/bash`, which a node does not have. The eighth begins with
  `#!/usr/bin/env bash`; why it fails was not sought.

What the 374 rules that gave a result read, in the third run:

| The rule's check | Rules | Pass | Fail |
|---|---|---|---|
| Asks dpkg whether a package is installed | 94 | 77 | 17 |
| Reads the owner and mode of files | 163 | 157 | 6 |
| Reads the content of files, the kernel modules' `modprobe.d` lines among them | 41 | 17 | 24 |
| Reads a sysctl and the files that set it | 35 | 4 | 31 |
| Reads the mounts and `/etc/fstab` | 26 | 19 | 7 |
| Other: accounts, `/etc/shadow`, systemd units, listening sockets, one script | 15 | 12 | 3 |

A result is not always the node's:

- The 94 answers of dpkg are those of a database with one entry. The 18
  rules on sshd pass whatever its configuration holds, because
  `openssh-server` is not in it
  (`shared/macros/10-oval.jinja:1054-1064`): control 5.1.18 passes on a
  node whose sshd sets no `MaxAuthTries`. 11 rules fail for wanting a
  package that it does not list.
- A rule on a file's mode passes when it finds no file with a wrong
  mode, and it leaves symbolic links out
  (`shared/templates/file_permissions/oval.template`): a file that is not
  there, or that is a symbolic link, passes.
- The 280 other results come from the node itself: 209 pass, 71 fail. A
  failure is not always a control unmet: the 15 rules on kernel modules
  want lines of `modprobe.d`, for cramfs, udf and usb-storage among
  others, which our kernel does not build
  ([HARDENING](HARDENING.md#kernel-options)). 31 of the failures are
  sysctls and 7 mount options, which M2 has not set yet.

By control, in the third run:

| What happened | Controls | Which |
|---|---|---|
| The profile has no rule: 14 manual, 1 met by construction, 2 not written | 17 | 1.1.1.7, 1.1.1.11, 1.2.1.1, 1.2.2.1, 2.1.23, 2.3.2.2, 2.3.3.3, 3.1.1, 3.2.7, 5.1.14, 6.1.1.1.4, 6.1.1.1.5, 6.1.2.4, 6.1.2.5, 6.1.2.7, 6.2.3.36, 7.1.13 |
| No rule applies: dpkg's database lacks the package | 106 | 1.3.1.3, 1.4.1, 1.4.2, 1.5.7, 1.5.10 to 1.5.12, 1.6.4, 1.6.9, 1.7.1 to 1.7.7, 2.3.2.1, 2.3.3.1, 2.3.3.2, 3.1.2, 4.1.2 to 4.1.5, 5.1.5, 5.2.2, 5.2.3, 5.2.6, 5.2.7, 5.3.1.2, 5.3.1.3, 5.3.2.1 to 5.3.2.4, 5.3.3.1.1 to 5.3.3.1.3, 5.3.3.2.1 to 5.3.3.2.8, 5.3.3.3.1 to 5.3.3.3.3, 5.3.3.4.1 to 5.3.3.4.4, 5.4.1.3, 5.4.1.4, 5.4.2.6, 6.2.1.2 to 6.2.1.4, 6.2.2.1 to 6.2.2.4, 6.2.3.1 to 6.2.3.35, 6.2.4.1 to 6.2.4.7, 6.3.2 |
| A script did not start | 6 | 1.2.1.12 to 1.2.1.15, 7.1.12, 7.2.11 |
| Ran and passed, from the node alone | 86 | 1.1.2.1.1 to 1.1.2.1.3, 1.1.2.2.1, 1.1.2.3.1 to 1.1.2.3.3, 1.1.2.4.1 to 1.1.2.4.3, 1.1.2.5.1 to 1.1.2.5.3, 1.1.2.6.1 to 1.1.2.6.3, 1.1.2.7.1 to 1.1.2.7.3, 1.2.1.3 to 1.2.1.11, 1.5.1, 1.5.2, 1.5.8, 1.6.1, 1.6.6 to 1.6.8, 1.6.10, 1.6.12, 2.1.22, 2.4.1.2 to 2.4.1.8, 3.3.1.15, 5.1.1 to 5.1.4, 5.2.4, 5.2.5, 5.4.1.1, 5.4.1.2, 5.4.1.5, 5.4.1.6, 5.4.2.1 to 5.4.2.4, 5.4.2.8, 5.4.3.1, 6.1.1.1.2, 6.1.2.6, 6.1.3.1, 6.2.4.8 to 6.2.4.10, 7.1.1 to 7.1.4, 7.1.7 to 7.1.10, 7.2.1 to 7.2.10 |
| Ran and failed, from the node alone | 71 | 1.1.1.1 to 1.1.1.6, 1.1.1.8 to 1.1.1.10, 1.1.2.1.4, 1.1.2.2.2 to 1.1.2.2.4, 1.1.2.5.4, 1.1.2.6.4, 1.1.2.7.4, 1.2.1.2, 1.3.1.2, 1.3.1.4, 1.5.3 to 1.5.5, 1.5.9, 1.6.2, 1.6.3, 1.6.5, 2.4.1.9, 2.4.2.1, 3.2.1 to 3.2.6, 3.3.1.1 to 3.3.1.14, 3.3.1.16 to 3.3.1.19, 3.3.2.1 to 3.3.2.8, 5.4.2.5, 5.4.2.7, 5.4.3.2, 5.4.3.3, 6.1.1.1.3, 6.1.1.1.6, 6.1.1.1.7, 6.1.2.3, 7.1.5, 7.1.6, 7.1.11 |
| Ran and passed, with an answer of dpkg in it | 49 | 1.5.6, 1.6.11, 2.1.1 to 2.1.21, 2.2.1 to 2.2.6, 3.1.3, 4.1.1, 5.1.6 to 5.1.13, 5.1.15 to 5.1.24 |
| Ran and failed, with an answer of dpkg in it | 12 | 1.3.1.1, 2.3.1.1, 2.4.1.1, 5.2.1, 5.3.1.1, 5.3.1.4, 6.1.1.1.1, 6.1.2.1, 6.1.2.2, 6.2.1.1, 6.3.1, 6.3.3 |

Built for the run: nixpkgs' `openscap` does not build at our revision
(its Python bindings), and leaves out the probes of partitions and of
systemd units for want of `blkid` and `dbus`; a first try without them
gave 19 rules "unknown". Each run took about 30 seconds on the node.

## Disk encryption attack

[Bypassing disk encryption with TPM2 unlock](https://oddlama.org/blog/bypassing-disk-encryption-with-tpm2-unlock/)
(oddlama, 16 January 2025) applies to any system whose key is sealed to
PCRs and whose initrd falls back to a passphrase: replace the LUKS header
with one of known passphrase and the same identifiers, let the signed
initrd boot the attacker's root, which asks the TPM for the real key.
Our answer, PCR 15: [SECURITY](SECURITY.md#disk-encryption).

- `fixate-volume-key=` (systemd 260) was not chosen: it needs the key's
  hash in the signed initrd, so one image per machine. A community module
  (`forge.lel.lol/patrick/nix-config`, `modules/ensure-pcr.nix`) checks a
  per-machine value instead.
- `systemd-pcrlock` and `systemd-pcrosseparator` were not chosen: the
  first is fragile on some firmware (PCRs 1 to 3 "might be flaky",
  lanzaboote `docs/how-to-guides/enable-measured-boot.md`);
  the second measures a separator into PCRs 0 to 7, 9 and 12 to 14, which
  changes PCR 7's value.
- PCRs 12 and 13 (systemd's stub: cmdline, credentials, extensions) were
  not chosen: PCR 9 covers the same, and an initrd added by iPXE besides.
- Predicting the PCRs of the node from the installer (to seal at install
  time rather than on first boot) is possible by replaying the event log,
  but breaks on option ROMs, firmware updates, another iPXE and byte
  differences in the signature lists. Not done: first boot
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
| **dm-verity on an EROFS image of the store** | **Chosen** (D26). Every block checked at read against a hash tree whose root is in the signed unified kernel image. Opened by systemd's generator from `usrhash=`, which takes device paths from the cmdline, so LVM volumes work |
| dm-verity through `boot.initrd.nix-store-veritysetup` (`storehash=`) | No: its generator (`nikstur/nix-store-veritysetup-generator` 1.1.0) finds the data and hash only as GPT partitions whose UUIDs are the two halves of the hash (`rust/src/main.rs:33-41`), so never LVM volumes, and passes no verity options (`:123`) |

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
  word. Trademarks not checked (to verify, M8).
- History: **Kerguelen**, islands where gentoo penguins breed, chosen
  when the design was based on Gentoo, used until 2026-12-15.

## Sources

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
- Read 2026-12-12: `NixOS/nixpkgs` `nixos-26.11` `ff8c1669a`
  (`nixos/modules/image/repart-verity-store.nix`,
  `nixos/modules/system/boot/uki.nix`); `systemd/systemd` v262.2
  (`src/boot/stub.c`, `src/boot/linux.c`, `src/sbsign/sbsign.c`);
  `chalkos-dev/chalkos` `5d607e1b` (`modules/node/base/disk.nix`,
  `module-policy.nix`, `appliance.nix`, `nix/checks/hardening.nix`,
  `docs/how-it-works/node/security.md`);
  `chalkos-dev/chalkos-k8s` `2f45d8a` (`README.md`,
  `modules/k8s/releases.nix`, `containerd.nix`).
- `NixOS/nixpkgs` `23fe1d4c` (master), checked again on 2026-12-25 on
  `nixos-26.11` `a70507a5`: `nixos/modules/profiles/`,
  `nixos/modules/system/boot/` (`luksroot.nix`, `clevis.nix`, `uki.nix`),
  `nixos/modules/system/etc/etc.nix`,
  `nixos/modules/services/system/cloud-init.nix`,
  `nixos/modules/security/` (`auditd.nix`, `apparmor.nix`),
  `nixos/modules/tasks/swraid.nix`,
  `nixos/modules/image/` (`repart.nix`, `repart-verity-store.nix`),
  `nixos/modules/system/boot/nix-store-veritysetup.nix`,
  `nixos/tests/nix-store-veritysetup.nix`,
  `nixos/modules/services/networking/ntp/chrony.nix` (`enableNTS`),
  `nixos/modules/installer/netboot/`,
  `nixos/modules/virtualisation/containerd.nix`,
  `pkgs/by-name/cl/cloud-init/`, `pkgs/by-name/ku/kubernetes/package.nix`,
  `pkgs/os-specific/linux/kernel/` (`common-config.nix`,
  `common-flags.nix`, `rebuild-image.nix`),
  `pkgs/build-support/bintools-wrapper/default.nix`.
- `nix-community/lanzaboote` `69c7f74`: `rust/tool/systemd/src/install.rs`
  (`assemble_kernel_cmdline`), `rust/uefi/stub/src/common.rs`,
  `rust/uefi/linux-bootloader/src/companions.rs`,
  `docs/how-to-guides/enable-measured-boot.md`.
- `nix-community/disko` `e1bafa5`: `example/luks-on-mdadm.nix`,
  `example/boot-raid1.nix`, `lib/types/mdadm.nix`, `lib/types/luks.nix`,
  `lib/types/gpt.nix`.
- `systemd/systemd`: `src/cryptsetup/cryptsetup.c`; `tianocore/edk2`:
  `DxeImageVerificationLib`.
- `cilium/cilium`: `pkg/datapath/linux/requirements.go`,
  `pkg/datapath/loader/base.go`, `pkg/datapath/linux/sysctl/cell.go`,
  `install/kubernetes/cilium/values.yaml` (`sysctlfix`).
- Read 2026-12-26: `ComplianceAsCode/content` `d03edcc0`
  (`products/ubuntu2604/controls/cis_ubuntu2604.yml`,
  `products/ubuntu2604/profiles/cis_level2_server.profile`,
  `shared/applicability/`, `shared/checks/oval/`,
  `shared/macros/10-oval.jinja`, `shared/templates/file_permissions/`, the
  `sce/` scripts of `linux_os/guide/`); `OpenSCAP/openscap` 1.4.2
  (`CMakeLists.txt`, `src/SCE/sce_engine.c`,
  `src/OVAL/probes/unix/linux/dpkginfo-helper.c`).
- KSPP recommended settings; `a13xp0p0v/kernel-hardening-checker`;
  DISA Anduril NixOS STIG V1R3; `nealfennimore/nixos-stig-anduril`
  `01b8a35`; `cynicsketch/nix-mineral` `337dbff`; NixOS wiki Hardening.
- `spnngl/images` `bootc/fedora-coreos`: our production node image.
- `codeberg.org/guix/guix` `e68ce1b`: `COPYING`, `gnu/packages/linux.scm`,
  `gnu/packages/containers.scm`.
- `kubernetes/kubernetes`:
  `cmd/kubeadm/app/util/initsystem/initsystem_unix.go`.
- `kubernetes-sigs/cluster-api` `19bd74895`:
  `bootstrap/kubeadm/pkg/cloudinit/`.
- `kubernetes-sigs/cluster-api-provider-openstack`:
  `templates/cluster-template.yaml`.
- `kairos-io/kairos`: `kairos-init/`, `immucore/`, `agent/`;
  `kairos-io/kairos-docs` `048d624`; `kairos-io/hadron`.
- `mudler/yip` `e8a2711`: `pkg/plugins/`, `pkg/schema/`.
- `bootc-dev/bootc` `7d7c285f`: `docs/src/bootc-installation.7.md`.
- Gentoo (`gentoo/gentoo` `cb90efab`, `profiles/profiles.desc`, binary
  package indexes), AlmaLinux, Ubuntu, Wolfi (`packages.wolfi.dev`),
  Alpine package indexes; `ossf/osv-schema` `ecosystems.json`.
- Read 2026-12-15: `siderolabs/talos` `8b0907bc` (`Dockerfile`,
  `pkg/machinery/kernel/kernel.go`, `internal/pkg/selinux/selinux.go`);
  `siderolabs/pkgs` `f62f40e7` (`Pkgfile`, `musl/`,
  `kernel/build/config-amd64`); `siderolabs/toolchain` `1de469ca`
  (`Pkgfile`, `toolchain-musl/`).
- Live machines `57.128.61.157`, `141.94.47.107`: `/etc/os-release`, DMI,
  `lspci`, `/sys/firmware/efi/efivars`, `mokutil --sb-state`, `/dev/tpm*`,
  OpenStack metadata service.

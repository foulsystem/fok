# Risks and open questions

## Risks

| # | Risk | Mitigation |
|---|---|---|
| R1 | Weekly release: 6 systems and a roll of every node each week, with one person on security triage (Q1) | Automated bumps and tests; out-of-band releases only for critical advisories (D38) |
| R2 | No official CIS benchmark for NixOS: the claim rests on our own mapping of Ubuntu's benchmark (D6), which an auditor may not accept | Mapping table kept in the repository, every waiver with its reason; the Anduril NixOS STIG, written for NixOS, assessed alongside; an auditor asked in M8 (Q2) |
| R3 | No SELinux (D5). AppArmor confines containers through containerd's default profile only; NixOS ships few host profiles, so we write and maintain them | Profiles in complain mode first, enforce once tests are clean (M2); unconfined processes reported |
| R4 | No Secure Boot is expected on OVHcloud dedicated servers: they neither document nor expose it ([RESEARCH](RESEARCH.md#ovhcloud-dedicated-servers)), and a TPM is not documented either. Without a TPM, the disk key has nowhere to live (Q14). Where a provider does have Secure Boot, our own `PK` stops Microsoft's `dbx` updates, and which Microsoft certificates (2011 CAs, expired in 2026; 2023 CAs) the option ROMs need is to verify | The design does not rely on Secure Boot (D7, D8, D11). TPM and firmware looked at in M0, in parallel with M1, before any other bare metal work. `db` rotation and `dbx` updates, signed with our `KEK` and applied by the installer, in M8 if a platform uses them |
| R5 | NixOS stable releases are supported about 7 months: each new release (May, November) must be adopted within a month, and option or package renames break our modules | Build against the next release's branch as soon as it is cut; the release notes' "backward incompatibilities" section read on each adoption |
| R6 | We build Kubernetes ourselves (D3), at versions nixpkgs does not carry: three minors, every patch release | Override of nixpkgs' package only (version and hash); the Cluster API end-to-end tests ([BUILD](BUILD.md#github-actions)) in CI |
| R7 | The installer, its TPM enrollment, the boot service (D44) and the Cluster API infrastructure provider for OVHcloud do not exist yet; the provider is written by a colleague, in another repository, and not started | Virtual machines first (M1 to M5); only the OVHcloud boot test (M0) runs in parallel. What the installer needs from the provider is written before M6 |
| R8 | Trust in `cache.nixos.org` (D19): a compromised NixOS build farm reaches our nodes; its signing key may be rotated (RFC 0149, open) | Weekly rebuild of a sample with `nix build --rebuild`; its public key written in one place in the flake; option to build everything ourselves stays open |
| R9 | No prior art found for Cluster API's kubeadm providers on NixOS: kubeadm's preflight checks, paths and PATH assumptions may fail in ways nobody has reported | Cluster API end-to-end tests in CI from the first cluster; fixes upstream to nixpkgs |
| R10 | Writable `/etc`: kubeadm and cloud-init write there, and so can anything running as root. The overlay of D35 is marked experimental in nixpkgs | With D35, the base `/etc` is an image in the verified store and every change sits in the overlay's upper layer, listed by a test; machine replacement (D12) caps the drift at one week. Without D35 (M1 test fails), NixOS's generated `/etc`, rewritten at every boot |
| R11 | Weekly bare metal roll: every bare metal node is reinstalled over PXE each week; with etcd on control plane nodes, every roll changes etcd membership | Measure reinstall time on the first servers (M6); roll in batches; etcd snapshots off the node and a tested restore (M8) |
| R12 | arm64 is developed on but not released: architecture-specific problems show up late | Confirm kernel, Cilium and AppArmor behaviour on amd64 before each release |
| R13 | Module signing with `kmodigest` and certificates embedded through `rebuildImage` is new in nixpkgs and not wired into NixOS's options; NVIDIA's out-of-tree modules join it later | Wire it in with the first kernel build, behind a test that an unsigned module is refused (M1); follow upstream changes |
| R14 | Closed 2026-12-12 with lanzaboote (D7); reopened if D7 is rejected | None |
| R15 | Hardening that breaks the node: a kernel update breaks Cilium's eBPF programs, or one of our sysctls or kernel options breaks Cilium, containerd or a workload (seen on our Fedora CoreOS image: lockdown `confidentiality`, `kptr_restrict`, `bpf_jit_harden`, user namespaces off, `modules_disabled`) | Every value with its source and the reason it is safe (D24); a cluster with Cilium booted in CI on every kernel or hardening change; values known to break listed in [HARDENING](HARDENING.md) with why they are not used |
| R16 | The PCR 15 protection against a replaced LUKS header depends on our own initrd unit, which nixpkgs does not provide, and on a systemd measurement that fails open | Boot test with a software TPM that replaces the LUKS header and expects a halt (M3); module proposed to nixpkgs |
| R17 | Virtual machines on OVHcloud Public Cloud have no Secure Boot of ours, no TPM and no disk encryption: dm-verity protects their store at run time only, and anyone who can write the volume can change both the store and its hash, and anyone who can edit the virtual machine's boot entries can change its cmdline | Their Nova reports Stein (2019), older than Nova's virtual TPM and Secure Boot support, so likely not available ([RESEARCH](RESEARCH.md#ovhcloud-public-cloud-machines)). Ask OVHcloud whether image properties (`os_secure_boot`, `hw_tpm_version`) are honoured anyway; until then, sensitive workloads on bare metal |
| R18 | Closed 2026-12-12 with lanzaboote (D7); reopened if D7 is rejected | None |
| R19 | Logs leave the node only through the cluster's Vector DaemonSet: what a node writes after Vector's last read is lost if the node dies or is deleted, and nothing ships before the cluster runs (the first boot, a node that never joins) | Journal persistent and Vector's position kept on the host, so restarts lose nothing; a panic's log kept by pstore (D36); machine deletion waits for the drain, and Vector is not drained; a node that never joins is debugged over SSH (D28) and replaced |
| R20 | No default deny on nodes from this project (D29): until Cilium's host firewall has policies, every listening port is reachable, and which ports are open depends on the cluster's configuration, not ours | Nodes listen on few ports, all authenticated (SSH keys, kubelet and API server certificates, etcd with client certificates); a test lists the ports a booted node listens on and fails on one not in its allowlist (M4) |
| R21 | The bare metal store image sits in LVM volumes inside LUKS. nixpkgs' `nix-store-veritysetup` cannot open it: it reads two GPT partition UUIDs from the halves of `storehash=` (`nix-store-veritysetup-generator` 1.1.0 `rust/src/main.rs:33-41`). systemd's generator takes any device (D26), on LVM inside LUKS untested | Boot test on the bare metal layout in a virtual machine (RAID, LUKS, LVM) in M3; if it fails, the store and its hash tree as two GPT partitions next to the RAID |
| R22 | Spéculaire's NRI plugin under `enforce` with `required_plugins`: a node whose agent is down starts no container, control plane included. Spéculaire is 0.x: a minor may rename a setting after two minors of warnings | `audit` first; its `/readyz` and `speculaire_nri_connected` in the node's health (D30); its break glass procedure (`docs/operations.md` of Spéculaire) |
| R23 | A `db` private key stolen from CI signs a system our installer accepts, and where Secure Boot is on boots any code and unseals every disk; a lost `PK` or `KEK` leaves no way to change `db` on installed machines (D39) | Keys usable only from the protected environment, on the default branch and tags; `PK` and `KEK` offline in two places; a hardware security module and a written key rotation procedure in M8 |
| R24 | NixOS's stable branch advances when its own tests pass, and those do not cover what we rely on: verity store, repart, TPM unlock, perlless, userborn, cloud-init (NixOS/infra `channels.nix:42-46`, nixpkgs `nixos/release-combined.nix:71-150`) | Those nixpkgs tests run in our CI on every `flake.lock` bump ([BUILD](BUILD.md#github-actions)) |
| R25 | The audit rule `-a task,never -F auid=unset` stops auditing whole tasks with no login session: services and every pod. Changes to `/etc/passwd` by cloud-init, or by a container that escaped, go unrecorded | Recorded as a CIS deviation; whether file watches can stay on for those tasks while syscall rules skip them: to verify, M2 |
| R26 | IPE (D40) is recent (Linux 6.12) and little used: a wrong policy refuses the modules a node needs, and the node boots without network or storage; root with `CAP_MAC_ADMIN` may switch it to permissive | The M3 boot test loads every module of a running cluster under the policy; D40 is dropped if it fails; the audit record of a policy change or a switch to permissive watched (D30) |
| R27 | Without Secure Boot, nothing checks iPXE or the installer (D11): whoever controls the provider's network, API or our boot service during an install controls the node from then on, bootstrap secrets included | Accepted: the provider is trusted with the hardware anyway. API credentials scoped and logged ([SECURITY](SECURITY.md#network-boot-integrity)); one-time token; once installed, the disk opens only to what first booted (D8) |
| R28 | The disk key is bound to the iPXE that ran (PCR 4). When the provider updates its iPXE, every installed machine that reboots afterwards stays closed and must be reinstalled; after a power loss, that can be a whole cluster, etcd included | Stability measured in M0, with a TPM key bound to no PCR as fallback (D8); our own iPXE on servers that use our boot service; etcd snapshots off the node (M8) |

## Open questions

| # | Question | Status |
|---|---|---|
| Q1 | Who owns security triage, and how long is a release supported (which also sets how many releases are kept for rollback)? | Triage: the project's owner, alone. Support window open, answered in M8; M5 uses a provisional retention |
| Q2 | Does an auditor accept "follows the CIS Ubuntu Level 2 controls" on NixOS? | Open, asked in M8 |
| Q3 | How does a degraded RAID10 surface, and is it a replacement trigger or a repair job? | Proposed: mdadm's `PROGRAM` hook and node exporter's `mdadm` collector, and a node condition that the `MachineHealthCheck` replaces on ([ARCHITECTURE](ARCHITECTURE.md#observability)) |
| Q4 | Firewall on nodes | Answered by D29 |
| Q5 | Sizes of the LVM volumes, per server range; ranges whose disks differ (NVMe with HDD) | Open for the sizes, before M6. No hardware RAID, software RAID only |
| Q6 | `io_uring` for everyone or for one group | Answered by D24 |
| Q7 | `bpf_jit_harden`: 2 (KSPP) or 0? 2 blinds Cilium's programs too; 1 protects nothing when only privileged code loads programs | Open: chosen in M2 after benchmarking Cilium with both; 2 until then |
| Q8 | Access to a node for debugging | Answered by D28 |
| Q9 | Spéculaire as a unit in the system or as its Helm chart? A unit starts before kubelet and the static control plane pods, is built from source and tested with the release, and fits `required_plugins`; its configuration and policy then come with the release or the bootstrap data. The chart changes them live, as our other agents (D30), but under `enforce` the control plane's static pods and Cilium must be tolerated while its pods are not yet running | Open (D32). Likely the unit; decided when Spéculaire is adopted |
| Q10 | Do any of Ubuntu's or CIS's automated checks (CIS-CAT, OpenSCAP, `usg`) run unchanged on NixOS? | Open, tried once in M2 |
| Q11 | Bare metal network: does each server use the vRack (private network), OVHcloud Link Aggregation (bonding), VLANs, jumbo frames, static addresses? Pod MTU follows from it and WireGuard's overhead | Answered 2026-12-25: all of them. Most servers have two Mellanox cards of two ports each, bonded; some keep a public interface ([ARCHITECTURE](ARCHITECTURE.md#network)) |
| Q12 | How is the installer versioned, and how is an old installer revoked (without Secure Boot, no longer served; with it, a `dbx` entry or a new installer `db` key)? | Open, answered in M8 |
| Q13 | Which provider comes second, to prove D43? | Open, after M7 |
| Q14 | What does a bare metal machine without a TPM do: refuse to install, install unencrypted, or use Clevis and Tang? | Open: decided if M0 finds one |

## To verify

Every statement marked "(to verify)" in the documents. Verifying one: cite
the source or the test, remove the mark, remove the row. "Closed by" is
the milestone whose done-when includes it ([ROADMAP](ROADMAP.md)).

| Statement | Marked in | Closed by |
|---|---|---|
| OVHcloud's network boot: `efiBootloaderPath` set to the removable path starts our unified kernel image with its own cmdline; which iPXE it runs | [ARCHITECTURE](ARCHITECTURE.md#boot), [RESEARCH](RESEARCH.md#ovhcloud-dedicated-servers) | M0 |
| A TPM 2.0 on OVHcloud dedicated servers; Secure Boot in their firmware setup | [ARCHITECTURE](ARCHITECTURE.md#goal-and-constraints), [SECURITY](SECURITY.md#secure-boot), [RESEARCH](RESEARCH.md#ovhcloud-dedicated-servers) | M0 |
| PCR 4 unchanged between boots on OVHcloud (R28) | [SECURITY](SECURITY.md#disk-encryption) | M0 |
| PCR 9 unchanged between boots with the stub's boot secret, and from every disk's ESP | [SECURITY](SECURITY.md#disk-encryption) | M3 |
| The installer's cmdline passed whole by the iPXE script | [ARCHITECTURE](ARCHITECTURE.md#installation) | M6 |
| The tool that enrolls prepared `.auth` files in Setup Mode, under OVMF | [ARCHITECTURE](ARCHITECTURE.md#installation) | M3 |
| PCR 7 unchanged across firmware updates, per provider with Secure Boot | [SECURITY](SECURITY.md#disk-encryption) | M6 |
| Our installer by kexec from rescue mode under Secure Boot | [ARCHITECTURE](ARCHITECTURE.md#installation) | M6 |
| The Nova releases that added virtual TPM and Secure Boot (Victoria, Wallaby); OVHcloud honouring `os_secure_boot` and `hw_tpm_version` | [RESEARCH](RESEARCH.md#ovhcloud-public-cloud-machines), [SECURITY](SECURITY.md#what-is-protected-and-what-is-not) | M4 |
| Which Microsoft certificates option ROMs need, per provider with Secure Boot (2011 and 2023 CAs) | [SECURITY](SECURITY.md#secure-boot) | M0 |
| `systemd-cryptenroll` with a literal PCR 15 value; `tpm2-measure-pcr=` in crypttab; credentials accepted only when encrypted for the machine, in nixpkgs' systemd 262.2 | [SECURITY](SECURITY.md#disk-encryption) | M3 |
| PCR 4 tells the node from the installer; with Secure Boot, PCR 7 tells the node key from the installer key (edk2's code says yes) | [SECURITY](SECURITY.md#disk-encryption) | M3 |
| The initrd halting when PCR 15 is still zero | [SECURITY](SECURITY.md#disk-encryption) | M3 |
| Whether the NixOS initrd merges system extensions systemd's stub picks up from the ESP | [SECURITY](SECURITY.md#disk-encryption) | M3 |
| Per-machine random seed on the ESP | [ARCHITECTURE](ARCHITECTURE.md#boot) | M3 |
| `panic=10` with `boot.panic_on_fail` reboots a machine whose initrd fails | [SECURITY](SECURITY.md#disk-encryption) | M3 |
| pstore keeping a panic's log in EFI variables, under OVMF and on OVHcloud firmware | [HARDENING](HARDENING.md#kernel-options) | M3 (OVMF), M6 |
| RAID, LUKS and LVM assembled in the initrd by systemd (`boot.swraid`, `boot.initrd.luks`, `boot.initrd.services.lvm.enable`) | [ARCHITECTURE](ARCHITECTURE.md#disk-layout) | M3 |
| systemd's veritysetup generator opening LVM volumes inside LUKS from `systemd.verity_usr_data=` and `systemd.verity_usr_hash=`, and the store bind mounted from `/usr/nix/store` (R21) | [SECURITY](SECURITY.md#store-integrity) | M3 |
| `panic-on-corruption` passed through `systemd.verity_usr_options=` | [SECURITY](SECURITY.md#store-integrity) | M3 |
| An EROFS store image identical across two builds | [BUILD](BUILD.md#signing) | M3 |
| `systemd-repart` in the initrd ordered before the mounts it creates partitions for | [ARCHITECTURE](ARCHITECTURE.md#disk-layout) | M1 |
| The `perlless` profile with a writable `/etc` overlay and `userborn` on a node: cloud-init adds users, kubeadm writes `/etc/kubernetes` (D35) | [ARCHITECTURE](ARCHITECTURE.md#systems) | M1 |
| nixpkgs citations in RESEARCH re-checked against `nixos-26.11` (they were read on master, `23fe1d4c`) | [RESEARCH](RESEARCH.md#nixos) | M1 |
| The PATH kubeadm needs | [ARCHITECTURE](ARCHITECTURE.md#kubernetes) | M1 |
| containerd's CNI directory set to `/opt/cni/bin` | [ARCHITECTURE](ARCHITECTURE.md#kubernetes) | M1 |
| cloud-init `runcmd` scripts run under D41's `noexec` `/var` | [HARDENING](HARDENING.md#executable-mounts) | M2 |
| NixOS's sudo reading `/etc/sudoers.d` once our module includes it, where cloud-init writes Cluster API's `sudo` lines | [SECURITY](SECURITY.md#access) | M1 |
| Cilium with `lockdown=integrity`, with no IPv6 stack, on the `nft` backend, with the legacy `x_tables` tables blocked and `xt_*` and `nft_compat` allowed | [HARDENING](HARDENING.md#kernel-options), [SECURITY](SECURITY.md#cis-level-2) | M1 |
| The `rp_filter` values after Cilium and systemd have run; the Cilium commit that sets them | [HARDENING](HARDENING.md#reverse-path-filtering) | M1 |
| `hash_pointers=` on 6.18; `debugfs=off` with Cilium and our tools | [HARDENING](HARDENING.md#command-line) | M1 |
| `rebuildImage` and `kmodigest` wired into the system: an unsigned module refused (R13) | [BUILD](BUILD.md#kernel) | M1 |
| `/dev/kvm` on GitHub's arm64 runners | [BUILD](BUILD.md#github-actions) | M1 |
| `/proc` with `hidepid=invisible` under systemd and cgroups version 2 | [HARDENING](HARDENING.md#proc) | M2 |
| `fs.protected_regular=2` with kubelet volume directories | [HARDENING](HARDENING.md#sysctls) | M2 |
| The `io_uring` group from a pod with `hostUsers: false` | [HARDENING](HARDENING.md#sysctls) | M2 |
| IPE next to AppArmor in `lsm=`; its policy accepted from our certificate embedded in the kernel; switching it to permissive under `lockdown=integrity`; modules loaded as files (`finit_module` with in-kernel decompression of nixpkgs' compressed modules), since one passed through `init_module` has no file and the policy refuses it | [HARDENING](HARDENING.md#module-loading-policy) | M2 (`lsm=`), M3 |
| `kernel-hardening-checker`'s exit code | [HARDENING](HARDENING.md#checks) | M2 |
| containerd loading its default AppArmor profile once `apparmor_parser` is on its PATH | [SECURITY](SECURITY.md#apparmor) | M2 |
| An audit watch on a file of the `/etc` overlay; watches kept for tasks with no login session (R25) | [SECURITY](SECURITY.md#audit) | M2 |
| Memory bandwidth cost of `init_on_free=1` | [HARDENING](HARDENING.md#command-line) | M1 |
| Cilium's WireGuard strict mode and node encryption; its host firewall with WireGuard and the kube-proxy replacement | [ARCHITECTURE](ARCHITECTURE.md#network) | M4 |
| OVHcloud's time servers offer no NTS; chrony reaching NTS servers from OVHcloud (TCP 4460), and starting with a wrong hardware clock | [ARCHITECTURE](ARCHITECTURE.md#time) | M4 |
| Vector's and the node exporter's pods reading the journal, the audit log and `/proc` under AppArmor and `hidepid`; the clusters running the node exporter | [ARCHITECTURE](ARCHITECTURE.md#observability) | M4 |
| The upstream documentation behind D27 to D34 (Cilium, chrony, Vector, node exporter, kubelet-csr-approver, containerd `hosts.md`, `serverTLSBootstrap`), read in source | [RESEARCH](RESEARCH.md#sources) | M4 |
| Patch version downgrade with kubeadm | [ARCHITECTURE](ARCHITECTURE.md#rollback) | M5 |
| Kubernetes tag signatures; the cosign identities of `registry.k8s.io` and Cilium images | [SECURITY](SECURITY.md#supply-chain) | M5 |
| `sbomnix` on our closures | [SECURITY](SECURITY.md#vulnerability-scanning) | M5 |
| IOMMU strict mode on 25 Gb/s network cards | [HARDENING](HARDENING.md#command-line) | M6 |
| No trademark on "fok" in the markets we publish in | [RESEARCH](RESEARCH.md#name) | M8 |
| `rebuildImage` with NVIDIA's modules | [RESEARCH](RESEARCH.md#nvidia) | Later (NVIDIA flavour) |

# Risks and open questions

Decision numbers (D1, D2, ...) refer to [DECISIONS.md](DECISIONS.md).

## Risks

| # | Risk | Mitigation |
|---|---|---|
| R1 | Weekly release: 6 systems and a roll of every node each week | Automated bumps and tests; out-of-band releases only for critical advisories; owner of security triage still to name (Q1) |
| R2 | No official CIS benchmark for NixOS: the claim rests on our own mapping of Ubuntu's benchmark (D6), which an auditor may not accept | Mapping table kept in the repository, every waiver with its reason; the Anduril NixOS STIG, written for NixOS, assessed alongside; ask an auditor early (Q2) |
| R3 | No SELinux (D5). AppArmor confines containers through containerd's default profile only; NixOS ships few host profiles, so we write and maintain them | Profiles in complain mode first, enforce once tests are clean; unconfined processes reported |
| R4 | Secure Boot on OVHcloud servers is untested: enrolling our keys from the installer in Setup Mode, booting OVHcloud's iPXE under our keys, firmware that rejects custom keys. An older release signed with our node key still opens the disk | Test on one server of each range we use, before any other bare metal work. Fallbacks: our own iPXE, or OVHcloud's iPXE hash in `db`. `db` key rotation and `dbx` entries documented before the first production install |
| R5 | NixOS stable releases are supported about 7 months: each new release (May, November) must be adopted within a month, and option or package renames break our modules | Build against the next release's branch as soon as it is cut; the release notes' "backward incompatibilities" section read on each adoption |
| R6 | We build Kubernetes ourselves (D3), at versions nixpkgs does not carry: three minors, every patch release | Override of nixpkgs' package only (version and hash); the kubeadm conformance tests of Cluster API in CI |
| R7 | The installer, its TPM enrollment and our Cluster API infrastructure provider for OVHcloud do not exist yet | Virtual machines first; bare metal in parallel |
| R8 | Trust in `cache.nixos.org` (D19): a compromised NixOS build farm reaches our nodes | Weekly rebuild of a sample with `nix build --rebuild`; option to build everything ourselves stays open |
| R9 | No prior art found for Cluster API's kubeadm providers on NixOS: kubeadm's preflight checks, paths and PATH assumptions may fail in ways nobody has reported | Cluster API tests in CI from the first cluster; fixes upstream to nixpkgs |
| R10 | Mutable `/etc` (system.etc.overlay is experimental): kubeadm and cloud-init write there, and so can anything running as root | Machine replacement (D12) caps the drift at one week; revisit the read-only overlay when it leaves experimental status |
| R11 | Weekly bare metal roll: every bare metal node is reinstalled over PXE each week; with etcd on control plane nodes, every roll changes etcd membership | Measure reinstall time on the first servers; roll in batches; workers can skip a week when only the control plane changed, and the other way round |
| R12 | arm64 is developed on but not released: architecture-specific problems show up late | Confirm kernel, Cilium and AppArmor behaviour on amd64 before each release |
| R13 | Module signing with `kmodigest` and certificates embedded through `rebuildImage` is new in nixpkgs and not wired into NixOS's options; NVIDIA's out-of-tree modules join it later | Wire it in with the first kernel build, behind a test that an unsigned module is refused; follow upstream changes |
| R14 | lanzaboote is outside nixpkgs, and running `lzbt` in CI rather than on the machine is not its documented use | Pinned in `flake.lock`; a boot test under Secure Boot with a software TPM on every pull request; contribute the CI signing mode upstream |
| R15 | Hardening that breaks the node: a kernel update breaks Cilium's eBPF programs, or one of our sysctls or kernel options breaks Cilium, containerd or a workload (seen on our Fedora CoreOS image: lockdown `confidentiality`, `kptr_restrict`, `bpf_jit_harden`, user namespaces off, `modules_disabled`) | Every value with its source and the reason it is safe (D24); a cluster with Cilium booted in CI on every kernel or hardening change; values known to break listed in SECURITY with why they are not used |
| R16 | The PCR 15 protection against a replaced LUKS header depends on our own initrd unit, which nixpkgs does not provide, and on a systemd measurement that fails open | Boot test that replaces the LUKS header and expects a halt; module proposed to nixpkgs |
| R17 | Virtual machines on OVHcloud Public Cloud have no Secure Boot of ours, no TPM and no disk encryption: dm-verity protects their store at run time only, and anyone who can write the volume can change both the store and its hash | Their Nova reports Stein (2019), older than Nova's virtual TPM and Secure Boot support, so likely not available ([RESEARCH](RESEARCH.md#ovhcloud-public-cloud-machines)). Ask OVHcloud whether image properties (`os_secure_boot`, `hw_tpm_version`) are honoured anyway; until then, sensitive workloads on bare metal |
| R18 | `storehash=` must reach lanzaboote's stub, but the system cannot hold its own store's hash: we run `lzbt` on an edited copy of the boot specification, which lanzaboote does not offer | Boot test under Secure Boot that changes one byte of the store image and expects a read error; an option proposed upstream to lanzaboote |
| R19 | Logs leave the node only through the cluster's Vector DaemonSet: what a node writes after Vector's last read is lost if the node dies or is deleted, and nothing ships before the cluster runs (the first boot, a node that never joins) | Journal persistent and Vector's position kept on the host, so restarts lose nothing; machine deletion waits for the drain, and Vector is not drained; a node that never joins is debugged over SSH (D28) and replaced |
| R20 | No default deny on nodes (D29): until Cilium's host firewall has policies, every listening port is reachable, and which ports are open depends on the cluster's configuration, not ours | Nodes listen on few ports, all authenticated (SSH keys, kubelet and API server certificates, etcd with client certificates); a test lists the ports a booted node listens on and fails on a new one |
| R21 | The bare metal store image sits in LVM volumes inside LUKS, but nixpkgs' `nix-store-veritysetup` generator is tested only with GPT partitions it finds by label (`nixos/tests/nix-store-veritysetup.nix`) | Boot test on the bare metal layout in a virtual machine (RAID, LUKS, LVM) in M3; if the generator cannot use volumes, our own `veritysetup` unit in the initrd, or the two as GPT partitions next to the RAID, proposed upstream |
| R22 | Spéculaire's NRI plugin under `enforce` with `required_plugins`: a node whose agent is down starts no container, control plane included. Spéculaire is 0.x: a minor may rename a setting after two minors of warnings | `audit` first; its `/readyz` and `speculaire_nri_connected` in the node's health (D30); its break glass procedure (`docs/operations.md` of Spéculaire): remove it from `required_plugins` and restart containerd |

## Open questions

| # | Question | Status |
|---|---|---|
| Q1 | Who owns security triage, and how long is a release supported (which also sets how many releases are kept for rollback)? | Open: decided once the project proves itself |
| Q2 | Does an auditor accept "follows the CIS Ubuntu Level 2 controls" on NixOS? Do any of Ubuntu's or CIS's automated checks run unchanged on NixOS? | Open |
| Q3 | How does a degraded RAID10 surface, and is it a replacement trigger or a repair job? | Proposed: node exporter's `mdadm` collector for alerts, and a node condition that the `MachineHealthCheck` replaces on ([ARCHITECTURE](ARCHITECTURE.md#observability)) |
| Q4 | Firewall on nodes: NixOS firewall with explicit ports, or a waiver and Cilium's host firewall? | Decided 2026-12-11: Cilium's host firewall, policies outside this project, no default deny (D29) |
| Q5 | Sizes of the LVM volumes, per server range | Open |
| Q6 | `io_uring`: off for everyone (`kernel.io_uring_disabled=2`), or allowed for one group that chosen pods join (1)? Some workloads (PostgreSQL's `io_method=io_uring`) use it | Decided 2026-12-11: allowed for one group (`io_uring_disabled=1`, [HARDENING](HARDENING.md#sysctls)) |
| Q7 | `bpf_jit_harden`: 2 (KSPP) or 0? 2 blinds Cilium's programs too; 1 protects nothing when only privileged code loads programs | Open. Decided 2026-12-11: the value is chosen after benchmarking Cilium with both (ROADMAP M2) |
| Q8 | Access to a node for debugging: SSH with keys from Cluster API (today), SSH certificates with a short lifetime, or no sshd and a break-glass path (console, a debug pod)? | Decided 2026-12-11: SSH with keys for now; revisit before production ([SECURITY](SECURITY.md#access)) |
| Q9 | Spéculaire as a unit in the system or as its Helm chart? A unit starts before kubelet and the static control plane pods, is built from source and tested with the release (D10), and fits `required_plugins`; its configuration and policy then come with the release or the bootstrap data. The chart changes them live, as our other agents (D30), but under `enforce` the control plane's static pods and Cilium must be tolerated while its pods are not yet running | Open (D32). Likely the unit (2026-12-11); decided when Spéculaire is adopted |

## To verify

Statements marked "(to verify)" across the documents, grouped:

- OVHcloud: the API calls that set a server's custom iPXE script and point
  it back at its disks; whether OVHcloud's iPXE is signed, and by whom;
  enrolling custom Secure Boot keys from the OS in Setup Mode; the Nova
  releases that added virtual TPM and Secure Boot (Victoria, Wallaby),
  against OVHcloud's Stein.
- Boot: `lzbt install` run in CI outside a machine; the tool that
  enrolls our keys from prepared authenticated variables; PCR 7 across
  firmware updates; systemd versions of the crypttab options and of
  encrypted-only credentials; whether PCR 7 tells
  the node key from the installer key (edk2's code says yes);
  our installer by kexec from rescue mode under Secure Boot;
  `systemd-cryptenroll` with a literal
  PCR 15 value; the initrd halting when PCR 15 is still zero; whether the
  NixOS initrd merges system extensions lanzaboote's stub picks up from
  the ESP.
- Disks: `systemd-repart` in the initrd ordered before the mounts it
  creates partitions for.
- Store integrity: the generator opening LVM volumes (R21); `lzbt` with
  `storehash=` added to a copy of the boot
  specification; `restart-on-corruption` through the veritysetup
  generator; an EROFS image identical across two builds; its size with
  container images inside.
- Network: Cilium's WireGuard strict mode, and its host firewall with
  WireGuard and the kube-proxy replacement; chrony reaching NTS servers from OVHcloud (TCP 4460), and
  starting with a wrong hardware clock.
- Kubernetes: the PATH kubeadm needs; containerd's CNI directory set to
  `/opt/cni/bin`; patch version downgrade with kubeadm; Cilium with
  `lockdown=integrity`, with no IPv6 stack, on the `nft` backend only,
  and the `rp_filter` values after Cilium and systemd.
- Hardening: `/proc` with `hidepid=invisible` under systemd and cgroups
  version 2; `fs.protected_regular=2` with kubelet volumes; IOMMU strict
  mode on 25 Gb/s network cards; the `io_uring` group from a pod with
  `hostUsers: false`.
- Kernel: `hash_pointers=` on 6.18; `debugfs=off` with Cilium and our
  tools; `kernel-hardening-checker`'s exit code; the Cilium commit that
  sets `rp_filter`; `rebuildImage` with NVIDIA's modules; `/dev/kvm` on GitHub's
  arm64 runners.
- Observability: Vector's and the node exporter's pods reading the
  journal, the audit log and `/proc` under AppArmor and `hidepid`; the
  clusters running the node exporter.
- AppArmor: containerd loading its default profile once
  `apparmor_parser` is on its PATH.
- Supply chain: Kubernetes tag signatures; the cosign identities of
  `registry.k8s.io` and Cilium images; `sbomnix` on our closures.
- CIS: an audit watch on a symlinked file in `/etc`.

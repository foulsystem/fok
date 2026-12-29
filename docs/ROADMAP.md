# Roadmap

Milestones in order, except M0, which runs alongside M1. Each one ends
with something booted and tested. Its done-when is the checklist: every
item is a check run in CI, a test run by hand with its result recorded, or an answer recorded in a document, and a
risk listed there has its mitigation tested. Every milestone also closes
the rows of [RISKS](RISKS.md#to-verify) marked with it: each verified
(mark removed, source cited) or moved to a later milestone with its
reason. A milestone that builds a proposed decision gets it decided first
([DECISIONS](DECISIONS.md)).

Virtual machines come before bare metal (R7): they need no installer, no
TPM and no provider of our own.

## M0: boot and TPM on OVHcloud servers

Alongside M1, because the disk key depends on it (R4, R28). On one server
of each range we use, Scale first, over SSH and the OVHcloud API, with a
stock NixOS unified kernel image.

Done when, for each range:

- the server boots our custom iPXE script, and the API points it back at
  its disks, where the unified kernel image boots from the removable path
  with its own cmdline;
- it is recorded whether the server has a TPM 2.0, and whether its
  firmware setup offers Secure Boot with our own keys;
- PCRs 4 and 9 are read on five boots from disk, one of them after a
  power cycle and one at least a week later, with the version of
  OVHcloud's iPXE each time;
- D8 is confirmed for the range, or falls back to a TPM key bound to no
  PCR, and R4 and R28 say so.

## M1: a node system in a virtual machine

The flake: nixpkgs and disko pinned; `modules/node.nix` with
the `perlless` profile (D35); `modules/kubernetes.nix` for Kubernetes
1.36, the newest minor a stable Cilium is tested with
([ARCHITECTURE](ARCHITECTURE.md#weekly-release)); our kernel with its options ([HARDENING](HARDENING.md#kernel-options))
and module signatures (D17).

Done when, in a NixOS test in `checks`, in CI on amd64:

- the real output of Cluster API's kubeadm bootstrap provider, fed through
  a NoCloud seed, runs `kubeadm init` on one node and `kubeadm join` on a
  second, with no `--ignore-preflight-errors`; Cilium replaces kube-proxy;
  images imported from the system, no network to registries (R9);
- Cilium runs with `lockdown=integrity`, no IPv6 stack, the `nft`
  backend and no legacy `x_tables` tables (R15);
- an unsigned module is refused (R13);
- the build fails when `perl`, `nix` or `gcc` is added to the closure,
  and the node boots with the `/etc` overlay and `userborn`; or D35 is
  dropped with its reason;
- the nixpkgs tests of R24 pass on the pinned nixpkgs;
- closure size, build time, kernel build time and the memory bandwidth
  cost of `init_on_free=1` are recorded.

## M2: hardening and its checks

`modules/cis.nix`, the sysctls, cmdline, `/proc`, AppArmor, module
loading policy, mount options and service sandboxing of
[HARDENING](HARDENING.md) and [SECURITY](SECURITY.md#cis-level-2).

Done when:

- [CIS](CIS.md) has no row `open`: every control of CIS Ubuntu 26.04
  v1.0.0 Level 2 Server and every rule of the STIG V1R3 is implemented
  with a test, adapted with a test, or waived with its reason;
- `kernel-hardening-checker` and `kube-bench` leave no entry `open` in
  their lists ([HARDENING](HARDENING.md#checks),
  [SECURITY](SECURITY.md#checks)): each failure is fixed, or waived with
  its reason, and Lynis's index is recorded;
- host AppArmor profiles enforce, and containers run under containerd's
  profile (R3);
- Q7 is decided from a Cilium benchmark with `bpf_jit_harden` 0 and 2,
  and HARDENING holds the value;
- Q10 is answered from one run of the CIS automated checks;
- the two-node cluster of M1, booted from its disk images since NixOS's
  tests replace the mounts of other machines, runs with the `noexec`
  mounts and their listed exceptions, and a program written to
  `/var/tmp`, `/` or `/run` does not run (D41);
- `nix flake check` fails on a service that keeps every capability
  without a listed reason (D42).

## M3: store integrity and the disk key, in a virtual machine

M1 already builds the store image, its hash tree and the unified kernel
image with `usrhash=`, unsigned, and boots them on the virtual machine
layout (`tests/disk-image.nix`). M3 adds: that image signed with
`systemd-sbsign` by the publishing job's code with test keys (D26, D7);
the bare metal layout (RAID, LUKS, LVM) built by disko in a virtual
machine.

Done when, in boot tests under OVMF with a software TPM, without Secure
Boot (M6):

- the node boots on the virtual machine layout and on the bare metal
  layout (R21);
- a virtual machine boots from its own root with a second disk attached
  whose partition carries the same label, and panics if that disk is a
  copy of its own (R29);
- one changed byte in the store image panics the machine, and the panic's
  log is in the next boot's journal (D36);
- the firmware boots the image from the removable path with no boot
  entry; `/sys/kernel/security/lockdown` reads `integrity`;
- the disk opens on every reboot of the node, from either disk's ESP, and
  stays closed (D8) under the installer, another release, a changed
  unified kernel image, a cmdline from a boot entry, and an initrd or a
  cmdline added by an iPXE script. One test covers both cmdlines: iPXE and
  a boot entry pass it in the same field, `LoadOptions` (iPXE `8a310fe6`
  `src/image/efi_image.c:390`, edk2 `8cb39627bf`
  `MdeModulePkg/Library/UefiBootManagerLib/BmBoot.c:2146-2147`);
- a replaced LUKS header stops the boot, and a system started from another
  volume does not get the key of ours (R16);
- the store image is identical across two builds on different runners.

## M4: OpenStack

The disk image in Glance, the Cluster API OpenStack provider, the kubeadm
providers with our templates, on OVHcloud Public Cloud; Vector and the
node exporter as DaemonSets. Time (D34): NTS, our servers, and the wait
for the clock before kubeadm and the kubelet. The node settings of
[ARCHITECTURE](ARCHITECTURE.md#kubernetes).

Done when a cluster of three control plane and three worker nodes:

- is created, then upgraded to the next patch release by replacement,
  and passes the Cluster API end-to-end tests
  ([BUILD](BUILD.md#github-actions));
- shows WireGuard with every peer in `cilium encrypt status`, and NTS
  on every source in `chronyc -N authdata` (D27, D34);
- has every kubelet serving certificate approved, and `kubectl logs`
  works with `--kubelet-certificate-authority` set (D31);
- ships a node's journal and audit log to the log store, its boot
  included (R19), and the node's status metrics (D30);
- passes the listening ports test against its allowlist (R20).

Also: R17 updated with OVHcloud's answer, or the date it was asked.

## M5: releases

The weekly release (D13): Kubernetes bumps, `system.image.version`,
builds of every system, signing in the protected environment, store
images and manifests published, software bill of materials,
vulnerability scan (D22).

Done when:

- two weekly releases are published by the pipeline alone, and a cluster
  rolls from one to the other and back (D12);
- an out-of-band release is cut and rolled within the targets of D38;
- a seeded vulnerability fails the scan;
- an arm64 failure does not block the release;
- a consumer verifies a Glance image and a manifest with cosign;
- releases past a provisional retention (Q1) are deleted, unless a machine template
  references them.

## M6: bare metal, one server

The PXE installer: disko with RAID10 and LUKS, TPM enrollment (D8),
Secure Boot keys where the firmware takes them, the store image written
and checked (D9, D10, D11). The networks of Q11. The boot service for
servers with private interfaces only (D44).

Done when, on one OVHcloud server of each range we use, installed by
hand through the API:

- the node boots and opens its disk, after a reboot too, and the disk
  stays closed in rescue mode;
- it installs over a public interface, and over bonded private interfaces
  with a VLAN and jumbo frames, through our boot service;
- a replaced LUKS header stops the boot, and a system started from another
  volume does not get the key of ours (R16);
- a reinstall over an installed server works, and its time is recorded
  (R11);
- a panic's log survives the reboot (D36).

Secure Boot is built only if M0 finds a server whose firmware takes our
keys: until then no machine would use it (R4). Done when, first in a
virtual machine under OVMF, then on that server: keys enroll from prepared
`.auth` files in Setup Mode, an unsigned or changed image does not boot, a
passed cmdline has no effect, and the disk opens under the node key and
stays closed under the installer key and with an initrd added by iPXE.

## M7: bare metal with Cluster API

The Cluster API infrastructure provider for OVHcloud dedicated servers,
in Go, in its own repository: ordering, iPXE script, one-time token,
bootstrap data over HTTPS, machine networks, and the boot service (D44).

Done when:

- the M4 cluster checks pass on bare metal, the weekly roll and the
  rollback included;
- a degraded RAID10, failed on purpose, raises its node condition and
  the machine is replaced (Q3).

## M8: production readiness

Done when:

- SSH certificates or sshd off (D28);
- node key rotation and installer revocation are written and tested once
  in a virtual machine, with `db` and `dbx` updates if a platform uses
  Secure Boot (R4, Q12);
- signing keys in a hardware security module, or the reason not to, and
  the key loss procedure written (D39, R23);
- etcd snapshots leave the node, and a restore is tested (R11);
- Q1 (support window) and Q2 (auditor) are answered.

## Later

- Spéculaire, once it is ready (D32, Q9): its containerd settings, then
  a cluster in `audit`, then `enforce` behind a boot test where the
  agent is stopped (R22).
- An ephemeral root with `preservation`
  ([RESEARCH](RESEARCH.md#ephemeral-root)).
- Remote attestation: the node proves its PCRs to our provider before it
  receives bootstrap data.
- A second provider, bare metal or virtual, tested (D43, Q13).
- Clevis and Tang for machines without a TPM (Q14).
- arm64 releases (R12); the NVIDIA flavour (D18).

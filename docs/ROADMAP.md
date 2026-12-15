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

## M0: Secure Boot on OVHcloud servers

Alongside M1, because a failure here changes the boot design (R4). On one
server of each range we use, by hand through the OVHcloud API, with a
stock NixOS unified kernel image signed with test keys.

Done when:

- the server boots our custom iPXE script, and the API points it back at
  its disks;
- test keys enroll from Setup Mode, and the signed image boots under
  them, initrd included, from the removable path and from a boot entry;
  OVHcloud's iPXE or our own boots under them;
- R4 is updated with what each range accepts, and the fallback chosen if
  one refuses.

## M1: a node system in a virtual machine

The flake: nixpkgs and disko pinned; `modules/node.nix` with
the `perlless` profile (D35); `modules/kubernetes.nix` for one Kubernetes
minor; our kernel with its options ([HARDENING](HARDENING.md#kernel-options))
and module signatures (D17).

Done when, in a NixOS test in `checks`, in CI on amd64:

- the real output of Cluster API's kubeadm bootstrap provider, fed through
  a NoCloud seed, runs `kubeadm init` on one node and `kubeadm join` on a
  second, with no `--ignore-preflight-errors`; Cilium replaces kube-proxy;
  images imported from the system, no network to registries (R9);
- Cilium runs with `lockdown=integrity`, no IPv6 stack, the `nft`
  backend and the legacy `x_tables` tables blocked (R15);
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

- `docs/CIS.md` lists every control of CIS Ubuntu 26.04 v1.0.0 Level 2
  Server and every rule of the STIG V1R3 (103), each implemented with a
  test, adapted with a test, or waived with its reason;
- the node test runs `kernel-hardening-checker` with its waivers file,
  Lynis with its index recorded, and `kube-bench`, all passing;
- host AppArmor profiles enforce, and containers run under containerd's
  profile (R3);
- Q7 is decided from a Cilium benchmark with `bpf_jit_harden` 0 and 2,
  and HARDENING holds the value;
- Q10 is answered from one run of the CIS automated checks;
- the two-node cluster of M1 runs with the `noexec` mounts and their
  listed exceptions, and a program written to `/var/tmp`, `/` or `/run`
  does not run (D41);
- `nix flake check` fails on a service that keeps every capability
  without a listed reason (D42).

## M3: store integrity and Secure Boot, in a virtual machine

The store image and its hash tree (`image.repart`), the unified kernel
image with `usrhash=` built by nixpkgs and signed with `systemd-sbsign`
by the publishing job's code with test keys (D26, D7); the bare metal layout
(RAID, LUKS, LVM) built by disko in a virtual machine.

Done when, in boot tests under OVMF with Secure Boot and a software TPM:

- the node boots on the virtual machine layout and on the bare metal
  layout (R21);
- one changed byte in the store image panics the machine, and the panic's
  log is in the next boot's journal (D36);
- IPE, its policy signed inside the unified kernel image, refuses a module
  copied from outside the store image and allows every module the M1
  cluster's nodes load (D40, R26);
- an unsigned or changed unified kernel image does not boot, nor does a
  cmdline passed by a firmware boot entry take effect;
- the firmware boots the image from the removable path with no boot
  entry, and from the entry the installer writes;
  `/sys/kernel/security/lockdown` reads `integrity`;
- the disk opens under the node key, stays closed under the installer key
  (D8), and a replaced LUKS header halts the boot (R16);
- keys enroll from prepared `.auth` files in Setup Mode;
- the store image is identical across two builds on different runners.

## M4: OpenStack

The disk image in Glance, the Cluster API OpenStack provider, the kubeadm
providers with our templates, on OVHcloud Public Cloud; Vector and the
node exporter as DaemonSets.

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

The weekly release (D13): bumps, builds of every system, signing in the
protected environment, store images and manifests published, software
bill of materials, vulnerability scan (D22).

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

The PXE installer: disko with RAID10 and LUKS, TPM enrollment with PCR
7 and 15, Secure Boot keys enrolled in Setup Mode, the store image
written and checked (D9, D10, D11). The network of Q11.

Done when, on one OVHcloud server of each range we use, installed by
hand through the API:

- the node boots under our keys and opens its disk;
- a replaced LUKS header halts the boot (R16);
- a reinstall over an installed server works, and its time is recorded
  (R11);
- a panic's log survives the reboot (D36).

## M7: bare metal with Cluster API

Our Cluster API infrastructure provider for OVHcloud dedicated servers:
ordering, iPXE script, one-time token, bootstrap data over HTTPS.

Done when:

- the M4 cluster checks pass on bare metal, the weekly roll and the
  rollback included;
- a degraded RAID10, failed on purpose, raises its node condition and
  the machine is replaced (Q3).

## M8: production readiness

Done when:

- SSH certificates or sshd off (D28);
- `db` key rotation, `dbx` updates and installer revocation are written
  and tested once in a virtual machine (R4, Q12);
- signing keys in a hardware security module, or the reason not to, and
  the key loss procedure written (D39, R23);
- etcd snapshots leave the node, and a restore is tested (R11);
- Q1 (triage owner, support window) and Q2 (auditor) are answered.

## Later

- Spéculaire, once it is ready (D32, Q9): its containerd settings, then
  a cluster in `audit`, then `enforce` behind a boot test where the
  agent is stopped (R22).
- An ephemeral root with `preservation`
  ([RESEARCH](RESEARCH.md#ephemeral-root)).
- Remote attestation: the node proves its PCRs to our provider before it
  receives bootstrap data.
- Clevis and Tang for machines without a TPM.
- arm64 releases (R12); the NVIDIA flavour (D18).

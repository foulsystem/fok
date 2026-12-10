# Roadmap

Milestones in order. Each ends with something booted and tested, and
closes the risks (R) and checks listed with it. Virtual machines come
first (R7): they need no installer, no TPM and no provider of our own.
Decision numbers (D1, D2, ...) refer to [DECISIONS.md](DECISIONS.md),
risks and questions (R, Q) to [RISKS.md](RISKS.md).

## M1: a node system in a virtual machine

- The flake: nixpkgs, disko and lanzaboote pinned, `modules/node.nix`,
  `modules/kubernetes.nix` for one Kubernetes minor, our kernel with its
  options ([HARDENING](HARDENING.md#kernel-options)).
- A NixOS test in `checks` that boots the node and runs `kubeadm init`
  with Cilium, images imported at build time, no network.
- Done when: the test passes in CI on amd64; the kubeadm PATH, CNI
  directory and preflight problems are fixed or reported upstream (R9);
  Cilium runs with `lockdown=integrity`, no IPv6 and the `nft` backend
  (R15).

## M2: hardening and its checks

- `modules/cis.nix`, the sysctls, cmdline, `/proc` and AppArmor of
  [HARDENING](HARDENING.md) and [SECURITY](SECURITY.md#cis-level-2).
- In the same test: `kernel-hardening-checker` with its waivers file,
  Lynis with its index recorded, `kube-bench`, and an assertion per
  control.
- Done when: every row of the CIS table is implemented, adapted or waived
  with a test; the STIG lines are filled; Cilium benchmarked with
  `bpf_jit_harden` 0 and 2 (Q7).

## M3: store integrity and Secure Boot, in a virtual machine

- The store image and its hash tree (`image.repart`), `storehash=` in the
  stub signed by `lzbt` in CI with test keys (D26, D7).
- A boot test under OVMF with Secure Boot and a software TPM.
- Done when: the node boots, on the virtual machine layout and on the
  bare metal layout (RAID, LUKS, LVM) in a virtual machine (R21); one
  changed byte in the store image gives a read error (R18); an unsigned stub does not boot; the image is
  identical across two builds.

## M4: OpenStack

- The disk image in Glance, the Cluster API OpenStack provider, the
  kubeadm providers with our templates, on OVHcloud Public Cloud.
- Cilium with WireGuard and its host firewall (D27, D29), chrony with NTS
  reaching its servers, kubelet serving certificates approved (D31).
- Vector and the node exporter as DaemonSets; the node's status metrics
  (D30).
- Done when: a cluster of three control plane and three worker nodes is
  created, upgraded to the next patch release by replacement, and passes
  Cluster API's conformance tests; OVHcloud answers on Secure Boot and a
  virtual TPM for its instances (R17); a node's journal and audit log
  reach the log store, its boot included (R19); the test of listening
  ports passes (R20).

## M5: releases

- The weekly release (D13): bumps, builds of every system, signing in the
  protected environment, store images and manifests published, software
  bill of materials, vulnerability scan (D22).
- Done when: two weekly releases are published by the pipeline alone, and
  a cluster rolls from one to the other.

## M6: bare metal, one server

- The PXE installer: disko with RAID10 and LUKS, TPM enrollment with PCR
  7 and 15, Secure Boot keys enrolled in Setup Mode, the store image
  written and checked (D9, D10, D11).
- On one OVHcloud server of each range we use, installed by hand through
  the API.
- Done when: Secure Boot keys enroll and OVHcloud's iPXE boots under them
  (R4); the disk opens only under our node key; a replaced LUKS header
  halts the boot (R16); a reinstall over an installed server works; the
  reinstall time is measured (R11).

## M7: bare metal with Cluster API

- Our Cluster API infrastructure provider for OVHcloud dedicated servers:
  ordering, iPXE script, one-time token, bootstrap data over HTTPS.
- Done when: the M4 cluster test passes on bare metal, the weekly roll
  included; a degraded RAID10, failed on purpose, raises its node
  condition and the machine is replaced (Q3).

## Later

- SSH certificates, or sshd off (D28, Q8).
- etcd backups: snapshots off the node, and a tested restore. The weekly
  roll changes every etcd member, so a lost quorum means rebuilding the
  control plane from a snapshot.
- Spéculaire, once it is ready (D32, Q9): its containerd settings, then
  a cluster in `audit`, then `enforce` behind a boot test where the
  agent is stopped (R22).
- An ephemeral root with `preservation` (R10,
  [RESEARCH](RESEARCH.md#ephemeral-root)).
- Remote attestation: the node proves its PCRs to our provider before it
  receives bootstrap data.
- arm64 releases (R12); NVIDIA's modules signed (R13).
- An auditor's view of the CIS claim (Q2).

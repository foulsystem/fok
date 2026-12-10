# Kerguelen

A minimal Linux distribution for Kubernetes nodes only, hardened by default
to the controls of CIS Level 2, built with NixOS.

Status: design. Nothing is built yet.

- NixOS provides the packages and the system: nixpkgs pinned in a flake,
  every node a store path whose hash names exactly what was tested. Nodes
  and the installer have no Nix, and nodes are never changed in place.
- Kubernetes comes from Cluster API with the kubeadm providers, bootstrapped
  by the real cloud-init. Cilium is the network plugin.
- Bare metal: PXE install onto RAID10, LUKS2 sealed in the TPM, Secure Boot
  with our own keys. Virtual machines: a disk image on OpenStack. On both,
  the system is a read-only image checked block by block (dm-verity).
- Every fix is a new release, and Cluster API replaces the machines.

The name: the Kerguelen Islands, kept from the project's first design.

## Documentation

| File | Content |
|---|---|
| [docs/DECISIONS.md](docs/DECISIONS.md) | Every decision, one line each, with its reason |
| [docs/ARCHITECTURE.md](docs/ARCHITECTURE.md) | Systems, boot, disk, installation, Kubernetes, network, observability, lifecycle |
| [docs/BUILD.md](docs/BUILD.md) | Flake, kernel, binary caches, signing, scripts, CI |
| [docs/SECURITY.md](docs/SECURITY.md) | Threats, Secure Boot, encryption, store integrity, network boot, AppArmor, access, supply chain, vulnerabilities, CIS, STIG |
| [docs/HARDENING.md](docs/HARDENING.md) | Kernel options, command line, sysctls, `/proc` |
| [docs/ROADMAP.md](docs/ROADMAP.md) | Milestones, and what each must verify |
| [docs/RISKS.md](docs/RISKS.md) | Risks, open questions, and the list of statements to verify |
| [docs/RESEARCH.md](docs/RESEARCH.md) | Findings behind the decisions, rejected options, and sources |

Conventions in these documents: "(to verify)" marks a statement not yet
checked against source code or a running system, collected in
[RISKS](docs/RISKS.md#to-verify). "(proposed)" marks a decision not yet
accepted; "accepted" or "Decided" with a date marks one the project's
owner took. D, R and Q numbers are decisions, risks and open questions.
Research date of the findings: 2026-12-11.

## Glossary

| Term | Meaning |
|---|---|
| Closure | A store path and every store path it depends on |
| Toplevel | The store path of a whole NixOS system: kernel, initrd, `/etc`, units |
| Store image | The release's `/nix/store` as one read-only EROFS file system image |
| EROFS | Enhanced Read-Only File System, a compressed read-only Linux file system |
| dm-verity | The kernel's block device checker: every block read is checked against a hash tree |
| ESP | EFI System Partition, the FAT partition the firmware boots from |
| Stub | lanzaboote's signed EFI program that checks and starts the kernel and initrd |
| PCR | Platform Configuration Register of the TPM, a hash of what was measured during boot |
| TPM | Trusted Platform Module, the chip that holds the disk key under a PCR policy |
| `db`, `dbx`, `KEK`, `PK` | Secure Boot's allowed keys, forbidden hashes, key exchange keys, platform key |
| KSPP | Kernel Self Protection Project, the kernel's hardening recommendations |
| CNI, CRI | Container Network Interface, Container Runtime Interface |
| NRI | Node Resource Interface, containerd's plugin interface, called on each container creation |
| NTS | Network Time Security, authenticated time from time servers |
| IOMMU, DMA | The unit that limits which memory a device can reach by direct memory access |
| OVMF | The UEFI firmware for virtual machines, used for Secure Boot tests |

## License

Apache License 2.0, see [LICENSE](LICENSE).

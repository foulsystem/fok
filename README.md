# fok

foulsystem on Kubernetes: a minimal Linux distribution for Kubernetes nodes only, hardened by default
to the controls of CIS Level 2, built with NixOS.

Status: the first three milestones, M1 to M3, are done; nothing to install yet ([ROADMAP](docs/ROADMAP.md)).

- NixOS provides the packages and the system: nixpkgs pinned in a flake,
  every node a store path whose hash names exactly what was tested. Nodes
  and the installer have no Nix, and nodes are never changed in place.
- Kubernetes comes from Cluster API with the kubeadm providers, bootstrapped
  by the real cloud-init. Cilium is the network plugin.
- Any provider whose machines boot by UEFI; OVHcloud first. Bare metal:
  PXE install onto RAID10, LUKS2 sealed in the TPM, Secure Boot with our
  own keys where the firmware takes them. Virtual machines: a disk image
  on OpenStack. On both, the system is a read-only image checked block by
  block (dm-verity).
- Every fix is a new release, and Cluster API replaces the machines,
  every week. Data on a node lives as long as its machine.

## Documentation

| File | Read it when |
|---|---|
| [docs/DECISIONS.md](docs/DECISIONS.md) | You need what was decided, why, and whether it is decided or proposed |
| [docs/ARCHITECTURE.md](docs/ARCHITECTURE.md) | You work on systems, boot, disks, installation, bootstrap data, Kubernetes, network, time, observability or lifecycle |
| [docs/BUILD.md](docs/BUILD.md) | You work on the flake, the kernel build, caches, signing, scripts or CI |
| [docs/SECURITY.md](docs/SECURITY.md) | You work on threats, Secure Boot, encryption, store integrity, network boot, AppArmor, access, supply chain, vulnerabilities, CIS or STIG |
| [docs/CIS.md](docs/CIS.md) | You need where one CIS control or STIG rule stands: implemented, adapted, waived or open |
| [docs/HARDENING.md](docs/HARDENING.md) | You change a kernel option, cmdline argument, sysctl, `/proc` setting, module loading policy, mount option or service sandbox |
| [docs/ROADMAP.md](docs/ROADMAP.md) | You plan work, or need the milestone that checks a statement |
| [docs/RISKS.md](docs/RISKS.md) | You need risks, open questions, or the statements still to verify |
| [docs/RESEARCH.md](docs/RESEARCH.md) | You need the findings behind a decision, rejected options, or sources |

D, R, Q and M numbers are decisions, risks, open questions and milestones.

## Glossary

| Term | Meaning |
|---|---|
| Release | One week's set of systems, one per Kubernetes minor and platform, with their store images and signed boot files |
| Flavour | One system of a release: bare metal or OpenStack, for one Kubernetes minor |
| Closure | A store path and every store path it depends on |
| Toplevel | The store path of a whole NixOS system: kernel, initrd, `/etc`, units |
| Store image | The release's `/nix/store` as one read-only EROFS file system image |
| EROFS | Enhanced Read-Only File System, a compressed read-only Linux file system |
| dm-verity | The kernel's block device checker: every block read is checked against a hash tree |
| ESP | EFI System Partition, the FAT partition the firmware boots from |
| Unified kernel image | One signed EFI file holding systemd's stub, the kernel, the initrd and the cmdline |
| IPE | Integrity Policy Enforcement, a kernel security module that allows actions by where a file comes from |
| PCR | Platform Configuration Register of the TPM, a hash of what was measured during boot |
| TPM | Trusted Platform Module, the chip that holds the disk key under a PCR policy |
| `db`, `dbx`, `KEK`, `PK` | Secure Boot's allowed keys, forbidden hashes, key exchange keys, platform key |
| Setup Mode | Firmware state with no platform key, in which anyone can enroll keys |
| NoCloud | cloud-init's datasource that reads its data from local files |
| CAPO | Cluster API Provider OpenStack |
| MachineHealthCheck | Cluster API object that replaces machines whose node fails given conditions |
| Spéculaire | Our image mirror and image signature checker, an NRI plugin (`spnngl/speculaire`) |
| KSPP | Kernel Self Protection Project, the kernel's hardening recommendations |
| CNI, CRI | Container Network Interface, Container Runtime Interface |
| NRI | Node Resource Interface, containerd's plugin interface, called on each container creation |
| NTS | Network Time Security, authenticated time from time servers |
| IOMMU, DMA | The unit that limits which memory a device can reach by direct memory access |
| OVMF | The UEFI firmware for virtual machines, used for Secure Boot tests |

## License

Apache License 2.0, see [LICENSE](LICENSE).

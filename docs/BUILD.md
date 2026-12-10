# Build

Decision numbers (D1, D2, ...) refer to [DECISIONS.md](DECISIONS.md),
risks (R1, R2, ...) to [RISKS.md](RISKS.md).

## Flake

Everything is built from one flake in this repository
([ARCHITECTURE](ARCHITECTURE.md#systems)).

- **Inputs**, pinned by commit and hash in `flake.lock`: nixpkgs on the
  stable branch `nixos-26.11`, disko, lanzaboote. Nothing else unless
  needed.
- **Our derivations**: the kernel with our options, the Kubernetes
  versions, the kubelet unit and other modules, the installer, the CIS
  checks.
- **Sources**: every source is a fixed-output derivation with its hash in
  the repository; Nix refuses a source whose hash differs. Builds run in
  Nix's sandbox, with no network.
- **Hardening**: nixpkgs builds with `bindnow format fortify fortify3
  libcxxhardeningfast pic relro stackclashprotection stackprotector
  strictflexarrays1 strictoverflow zerocallusedregs` by default
  (`pkgs/build-support/bintools-wrapper/default.nix:47-60`). nixpkgs'
  `profiles/hardened.nix` was removed in 26.05; our hardening is our own
  module ([SECURITY](SECURITY.md)).
- A developer builds exactly what CI builds: `nix build
  .#nodeMetal-1_37`, `nix flake check` for the tests.

## Kernel

nixpkgs' longterm kernel package, `linuxPackages_6_18`, with our options
on top through `structuredExtraConfig` (D17). No configuration file of our
own to rebase: nixpkgs maintains the base configuration and follows the
stable releases, which reach us with the weekly `flake.lock` update.

- **Our options**: the Kernel Self Protection Project's recommendations
  where nixpkgs differs, Cilium's eBPF requirements (BTF included), and
  removal of what a node never needs, each with its source (D24). The
  list, and the check that runs on it in CI:
  [HARDENING](HARDENING.md#kernel-options).
- **Module signatures without a key**: nixpkgs replaces the kernel's
  module signing step with `kmodigest`
  (`pkgs/os-specific/linux/kernel/common-flags.nix:28-33`), which makes a
  deterministic certificate per module, for in-tree and external modules
  alike. `linuxPackages.rebuildImage { modulesTree = ...; }`
  (`pkgs/os-specific/linux/kernel/rebuild-image.nix`) embeds the
  certificates of a module tree into the kernel image with
  `scripts/insert-sys-cert`, in space reserved for 12000 certificates
  (`common-config.nix:860-861`). With the system's module tree and
  `module.sig_enforce=1`, the kernel loads only the modules of this exact
  system, and there is no private key anywhere. This mechanism is new and
  not wired into NixOS's options: we wire it (to verify, risk R13).
- **Lockdown** `integrity` (`SECURITY_LOCKDOWN_LSM` is on in nixpkgs,
  `lockdown=integrity` on our cmdline): no `/dev/mem`, no unsigned kexec,
  no unsigned module. Cilium needs it not to be `confidentiality`
  ([HARDENING](HARDENING.md#command-line)); boot test. Lockdown is an
  early security module, active whatever the `lsm=` list: the test reads
  `/sys/kernel/security/lockdown`.
- **Kernel updates and Cilium**: a new kernel has broken Cilium's eBPF
  programs before (seen on our Fedora CoreOS image). The weekly update
  boots a cluster with Cilium in CI before release (risk R15).
- **Series**: longterm 6.18 today; the next longterm series once nixpkgs
  packages it and our options build. A series change is a reviewed pull
  request.

## Binary caches and trust

- **`cache.nixos.org`** (proposed, D19): nixpkgs packages we do not change
  are substituted from NixOS's cache, signed by NixOS's build farm
  (Hydra). Building the whole closure ourselves costs hours every week.
  Check: every week CI rebuilds a sample of substituted paths with `nix
  build --rebuild` and reports differences (risk R8).
- **Our cache** (proposed, D20): OVHcloud Object Storage through its S3
  interface (`nix copy --to 's3://<bucket>?endpoint=<ovh endpoint>'`),
  public read. It holds our derivations and the closures of every
  published release, for CI and developers. Store paths are signed with
  our Nix key (`nix store sign`) by the publishing job only.
- Neither nodes nor the installer use Nix. They receive each release as
  files next to the cache in the same object storage: the store image,
  its hash tree, the signed ESP content and the Glance image; the hash
  in the signed stub is what they trust (D26,
  [SECURITY](SECURITY.md#store-integrity)).

## Signing

| What | Key | Where it signs |
|---|---|---|
| Store paths in our cache | our Nix signing key | publishing job |
| Node ESP content: systemd-boot and lanzaboote's stub, whose cmdline holds the store image's `storehash=` | our node `db` key | publishing job, `lzbt install` on the release's system after its store image is built ([ARCHITECTURE](ARCHITECTURE.md#boot)) |
| Installer unified kernel image, our iPXE build | our installer `db` key | publishing job, `sbsign` on the file Nix built |
| Glance images, release manifests | cosign, keyless, GitHub's identity | publishing job |

- Keys live in a protected GitHub environment, used only from the default
  branch and release tags. Our Secure Boot platform key (`PK`) and key
  exchange key (`KEK`) stay offline: they are needed only to enroll or
  change a `db` key. The authenticated variables the installer enrolls
  are prepared offline once, not per release.
- Two `db` keys, so the installer and the node leave different
  certificates in PCR 7, and the installer cannot open a node's disk (D8,
  [SECURITY](SECURITY.md#disk-encryption)).
- Signing changes the bytes of the EFI files but not what they run: the
  kernel and initrd are Nix build outputs, and the stub records their
  hashes. The signed files are published next to the release's store
  image.
- Every release publishes a manifest: the store paths of each system, the
  store images and their root hashes, the signed EFI files and their
  digests, the software bill of materials.
- **Reproducibility check**: the store image is built twice on different
  runners and must be identical, byte for byte (EROFS built by
  `systemd-repart` with fixed timestamps and `Minimize`; to verify).

## NVIDIA (later)

Decided to come after the first releases (D18). Findings in nixpkgs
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
  `rebuildImage`).
- In Kubernetes: NVIDIA's GPU Operator with `driver.enabled=false` and
  `toolkit.enabled=false`: its driver container compiles modules on the
  node, which signature enforcement forbids.
- A separate flavour, `nodeMetalNvidia-*`, so other nodes carry no GPU
  code.

## Two architectures

amd64 on `ubuntu-24.04`, arm64 on `ubuntu-24.04-arm`, GitHub's hosted
runners, free for public repositories. Not QEMU emulation.

- **amd64** is released: built, tested and published by CI (D14).
- **arm64** is for development: built and published by CI the same way,
  but an arm64 failure never blocks a release. On an arm64 Mac, a Linux
  builder (nix-darwin's `linux-builder`, or a Linux virtual machine) builds
  `aarch64-linux`, and the tests boot in QEMU with `-accel hvf`.
- What is tested on the Mac is not what ships: anything
  architecture-specific (kernel options, Cilium eBPF, AppArmor) must be
  confirmed on amd64 (risk R12).

## Scripts

Every script is Nushell (D33): CI jobs, the installer's steps, checks.
Inside the flake they run with nixpkgs' `nushell`, so CI and nodes use
the version of the release: 0.116.1 in `nixos-26.11`. `nu-lint` (1.9.2)
comes from nixpkgs too, in the development shell and in
`nix flake check`.

- One file per tool, entry point `def main`, subcommands
  `def "main <name>"`; commands in kebab-case, variables in snake_case.
- Typed parameters and input and output signatures; at most two
  positional parameters, flags for the rest; every exported command
  documented.
- Structured data and built-in commands rather than parsing the text of
  external tools; an external tool's JSON output where it has one.
- Parse check and `nu-lint` clean before a commit, both in CI.
  `nu --ide-check` exits 0 even when a file does not parse, so the
  check goes through a wrapper that fails on its diagnostics.
- `nu-lint` reads only the user's configuration file, so ours,
  `nu-lint.toml` at the root, is passed with `--config`. It exits 1 on
  errors only; CI fails on warnings as well.
- Tests are commands marked `@test` (`std/testing`) using `std/assert`,
  run by `nix flake check`. Nushell ships no test runner.
- The wrapper and the test runner are `scripts/check.nu`, a copy of the
  `nu-coding` skill's script (`spnngl/agent-skills`,
  `skills/nushell/nu-coding`), with the commit it was copied from in its
  header. A copy, so that CI depends on no other repository; updated by
  hand when the skill's script changes.

## GitHub Actions

Public repositories, our CI only (D21).

- Pull requests, including from forks, build and test but never sign or
  publish; forks get no secrets anyway. No `pull_request_target` job checks
  out pull request code.
- Signing and publishing only from the default branch and release tags, in
  the protected environment that holds the keys.
- Third-party actions pinned by commit, not by tag.
- NixOS tests need KVM; GitHub's hosted Linux runners provide `/dev/kvm`
  (to verify on the arm64 runners).
- Runner limits: 4 processors, 16 GB of memory, about 14 GB of free disk,
  6 hours per job, 10 GB of cache per repository. Our binary cache is the
  cache between runs, not the GitHub cache. The kernel is the longest
  build; measure it first.
- Renovate opens the weekly pull requests: `flake.lock` (its `nix`
  manager), Kubernetes patch versions, pinned actions.

# Build

## Flake

Everything is built from one flake in this repository
([ARCHITECTURE](ARCHITECTURE.md#systems)).

- **Inputs**, pinned by commit and hash in `flake.lock`: nixpkgs on the
  stable branch `nixos-26.11`, disko. A new input needs a
  decision.
- **Our derivations**: the kernel with our options, the Kubernetes
  versions, the kubelet unit and other modules, the installer, the CIS
  checks.
- **Sources**: every source is a fixed-output derivation with its hash in
  the repository; Nix refuses a source whose hash differs. Builds run in
  Nix's sandbox, with no network.
- **Compiler hardening**: nixpkgs' defaults
  ([RESEARCH](RESEARCH.md#nixos)). System hardening is our own module
  ([HARDENING](HARDENING.md)).
- A developer builds exactly what CI builds: `nix flake check` for the
  tests, and `nix build .#nodeMetal-1_37` once that output exists (M6).

## Kernel

nixpkgs' longterm kernel package, `linuxPackages_7_3`, with our options
on top through `structuredExtraConfig` (D17). No configuration file of our
own to rebase: nixpkgs maintains the base configuration and follows the
stable releases, which reach us with the weekly `flake.lock` update.

- **Our options**: the Kernel Self Protection Project's recommendations
  where nixpkgs differs, Cilium's eBPF requirements (BTF included), and
  removal of what a node never needs, each with its source (D24). The
  list, and the check that runs on it in CI from M2:
  [HARDENING](HARDENING.md#kernel-options).
- **Module signatures without a key**: nixpkgs replaces the kernel's
  module signing step with `kmodigest`
  (`pkgs/os-specific/linux/kernel/common-flags.nix:28-33`), which makes a
  deterministic certificate per module, for in-tree and external modules
  alike. `linuxPackages.rebuildImage { modulesTree = ...; }`
  (`pkgs/os-specific/linux/kernel/rebuild-image.nix`) embeds the
  certificates of a module tree into the kernel image with
  `scripts/insert-sys-cert`, in space reserved for 10758 certificates
  (`pkgs/os-specific/linux/kernel/common-config.nix:856-857`). With the system's module tree and
  `module.sig_enforce=1`, the kernel loads only the modules of this exact
  system, and no private key signs them. This mechanism is new and
  not wired into NixOS's options: `modules/kernel.nix` does it, and
  `tests/kernel.nix` checks that a module from outside the system is
  refused, signed or not (risk R13).
- **Kernel updates and Cilium**: a new kernel has broken Cilium's eBPF
  programs before (seen on our Fedora CoreOS image). The weekly update
  boots a cluster with Cilium in CI before release (risk R15).
- **Series**: longterm 7.3 today, until October 2028 by kernel.org's
  releases page (read 2026-12-26); nixpkgs' own flag still says
  `"lts": false` (`pkgs/os-specific/linux/kernel/kernels-org.json`). The
  next longterm series once nixpkgs packages it and our options build. A
  series change is a reviewed pull request: an option of ours that the new
  series dropped fails the build, and the cluster test boots Cilium on it.

## Binary caches and trust

- **`cache.nixos.org`** (D19): nixpkgs packages we do not change are
  substituted from NixOS's cache, signed by NixOS's build farm (Hydra).
  Building the whole closure ourselves costs hours every week. Check:
  every week CI rebuilds a sample of substituted paths with `nix build
  --rebuild` and reports differences (risk R8).
- **Our cache** (D20): OVHcloud Object Storage through its S3
  interface (`nix copy --to 's3://<bucket>?endpoint=<ovh endpoint>'`),
  public read. It holds our derivations and the closures of every
  published release, for CI and developers. Store paths are signed with
  our Nix key (`nix store sign`) by the publishing job only.
- **Sources with each release**: the sources of every package of a
  published closure are copied to our cache too, so the source of the GPL
  software we ship stays available after upstream moves (proposed).
- Neither nodes nor the installer use Nix. They receive each release as
  files next to the cache in the same object storage: the store image,
  its hash tree, the signed ESP content and the Glance image; the hash
  in the signed unified kernel image is what they trust (D26,
  [SECURITY](SECURITY.md#store-integrity)).

## Signing

| What | Key | Where it signs |
|---|---|---|
| Store paths in our cache | our Nix signing key | publishing job |
| Node unified kernel image, whose cmdline holds the store image's `usrhash=` | our node `db` key | publishing job, `systemd-sbsign` on the files Nix built ([ARCHITECTURE](ARCHITECTURE.md#boot)) |
| Installer unified kernel image, our iPXE build | our installer `db` key, checked only by Secure Boot | publishing job, `systemd-sbsign` on the file Nix built |
| Glance images, release manifests | cosign, keyless, GitHub's identity | publishing job |

- Keys live in a protected GitHub environment, used only from the default
  branch and release tags (D39; theft and loss: R23). Our Secure Boot
  platform key (`PK`) and key
  exchange key (`KEK`) stay offline: they are needed only to enroll or
  change a `db` key. The authenticated variables the installer enrolls
  are prepared offline once, not per release.
- Two `db` keys, so that where Secure Boot is on, the installer and the
  node leave different certificates in PCR 7, and the installer cannot
  open a node's disk (D8, [SECURITY](SECURITY.md#disk-encryption)). The
  names stay where it is off: the installer checks the node image against
  the node certificate everywhere.
- Signing adds signatures and no code: the kernel, initrd and cmdline
  are Nix build outputs. The signed files are published next to the
  release's store image.
- `scripts/sign.nu` signs one file, or the unified kernel image inside a
  disk image, outside of Nix: a key read by a build would end up in the
  store. `tests/signed-image.nix` runs it with a key made for the test, and
  the test `disk-image` boots the result.
- Every release publishes a manifest: the store paths of each system, the
  store images and their root hashes, the signed EFI files and their
  digests, the software bill of materials. The manifest's cosign
  signature names the workflow and commit that built it (proposed).
- **Reproducibility check**: every week, `reproducible.yml` builds the
  unsigned disk image (`nix build .#image`), store and unified kernel image
  included, on two amd64 runners, and fails unless both are identical, byte
  for byte. The runners share nothing but what `cache.nixos.org` signed, so
  each compiles the kernel. `scripts/reproducible.nu` compares every path
  they built, and shows with `diffoscope` where a difference comes from. In
  the first run, on 2026-12-28, none of 152 paths differed. What the cache
  signed is not rebuilt: that is the weekly sample of
  [D19](#binary-caches-and-trust).

## Two architectures

amd64 on `ubuntu-26.04`, arm64 on `ubuntu-26.04-arm`, GitHub's hosted
runners, free for public repositories. Not QEMU emulation.

- **amd64** is released: built, tested and published by CI (D14).
- **arm64** is for development: CI builds the system and the kernel and
  publishes neither, and an arm64 failure never blocks a release. CI runs no arm64 virtual
  machine ([GitHub Actions](#github-actions)). On an arm64 Mac, a Linux
  builder (nix-darwin's `linux-builder`, or a Linux virtual machine) builds
  `aarch64-linux`, and the tests boot in QEMU with `-accel hvf`.
- What is tested on the Mac is not what ships: anything
  architecture-specific (kernel options, Cilium eBPF, AppArmor) must be
  confirmed on amd64 (risk R12).

## Nix code

Every `.nix` file passes four tools (D47) in the flake's check `nix`
(`tests/nix.nix`). They come from nixpkgs, like every tool of the flake.

- `nixfmt`: the format of nixpkgs, without `--strict`.
- `statix`: antipatterns, read from the syntax alone. `statix.toml` turns
  `repeated_keys` off, with the reason. It has no way to skip one line.
- `deadnix`: unused bindings, arguments and pattern names. A line that
  keeps one on purpose follows `# deadnix: skip` and the reason.
- `nixf-diagnose`, the analyzer of `nixd`: undefined variables, duplicated
  attributes, useless `rec` and `with`. Its four diagnostics of unused
  definitions are off, so that `deadnix` reports each once.

Before a commit, and in CI:

```
nix fmt
nix build -L .#checks.<system>.nix
```

`nix fmt` formats every `.nix` file. The check runs the four tools, each
even when another failed, and names those that did. The development shell
holds them: `statix fix` and `deadnix --edit` apply what they can. There
is no git hook.

## Scripts

Every script is Nushell (D33): CI jobs, the installer's steps, checks.
Inside the flake they run with nixpkgs' `nushell`, so CI and nodes use
the version of the release (`flake.lock`). `nu-lint` comes from nixpkgs
too, in the development shell and in `nix flake check`.

- One file per tool, entry point `def main`, subcommands
  `def "main <name>"`; commands in kebab-case, variables in snake_case.
- Typed parameters and input and output signatures; at most two
  positional parameters, flags for the rest; every exported command
  documented.
- Structured data and built-in commands rather than parsing the text of
  external tools; an external tool's JSON output where it has one.
- Before a commit, and in CI, every changed script passes:

  ```
  nu scripts/check.nu parse <file>
  nu-lint --config nu-lint.toml <file>
  nu scripts/check.nu test tests/*.nu
  ```

  `nu --ide-check` exits 0 even when a file does not parse, hence the
  wrapper, which fails on its diagnostics. `nu-lint` reads only the
  user's configuration file, hence `--config`; it exits 1 on errors only,
  and CI fails on warnings as well.
- Tests are commands marked `@test` (`std/testing`) using `std/assert`,
  run by `nix flake check`. Nushell ships no test runner.
- The wrapper and the test runner are `scripts/check.nu`, a copy of the
  `nu-coding` skill's script (`spnngl/agent-skills`,
  `skills/nushell/nu-coding`), with the commit it was copied from in its
  header. A copy, so that CI depends on no other repository; updated by
  hand when the skill's script changes.

## GitHub Actions

Public repositories, our CI only (D21).

- Pull requests, including from forks, build and test only; forks get no
  secrets anyway. Jobs that check out pull request code run on
  `pull_request`, never `pull_request_target`.
- `ci.yml` runs the flake's checks in four steps: `fast` (Nix code, scripts,
  the list of controls, and the list of jobs), one `build` job per slow
  package, one `test` job per test, and `required`, the one status that
  says all of them passed.
  `scripts/ci.nu` makes the list from the flake: a new check gets a `test`
  job of its own without a change to the workflow.
- Tests boot virtual machines, not containers (D45).
- `main` changes only through a pull request, merged by rebase once four
  checks pass: `required`, the commit check, the secret scan and the
  dependency review. The arm64 builds are part of `required`: they block a
  merge, never a release (D14). A change to the kernel makes `required`
  wait for its build. The rules are in `foulsystem/meta`, `rulesets.tf`.
- Workflow linting, commit and branch names, secret scanning, dependency
  review and the checks of `renovate.json5` and `security-insights.yml`
  are `foulsystem/.github`'s shared workflows, called at `@main` so that a
  change there reaches every repository. `scorecard.yml` is a copy of
  `foulsystem/meta`'s: the Scorecard API refuses a shared workflow.
- A failure nobody is watching opens an issue: `alert.yml`, a shared
  workflow too, follows the scheduled runs and the runs of `ci` on `main`,
  and closes the issue when the next one passes.
- Third-party actions pinned by commit, not by tag. Nix is installed by
  `NixOS/nix-installer-action`, whose `enable-kvm` input opens `/dev/kvm`
  to the build sandbox.
- NixOS tests need KVM. GitHub's hosted amd64 runners provide `/dev/kvm`;
  the arm64 ones do not (`kvm: HYP mode not available`, 2026-12-25), so
  the arm64 jobs build the system and the kernel and boot nothing.
- Each `flake.lock` update also runs the nixpkgs tests of the pieces we
  depend on, which NixOS's channel does not wait for (R24).
- Runner limits: 4 processors, 16 GB of memory, about 14 GB of free disk,
  6 hours per job, 10 GB of cache per repository. The kernel is the longest
  build.
- Measured on amd64, 2026-12-25: the node system's closure is 2.6 GiB,
  Kubernetes and its images included. The kernel builds in 1 hour. Every
  check takes 1 h 30 to 1 h 50 min from nothing, and
  18 minutes when the kernel is cached and the node system changed.
- Between runs, GitHub's cache keeps two things, under a key that hashes
  the derivations they come from:
  - what is slow to build or comes from a registry, one entry per `build`
    job: the kernel, and Kubernetes with its images (each about 500 MB
    compressed on arm64). Saved as soon as it is built, so an entry is
    complete or absent. The `test` jobs read it as a Nix binary cache.
  - that a test passed: an empty entry per `test` job, which skips the test
    until something it is built from changes.

  GitHub drops the entries unused for longest over the limit. Pull requests
  read the entries of `main` and cannot write them, so `main` builds again
  what a pull request built. The entries are not signed: the publishing job
  never restores them.
- Renovate (`renovate.json5`, on the organization's preset) opens pull
  requests for `flake.lock`, weekly, and for pinned actions. The
  `flake.lock` one merges itself once the required checks pass, and so do
  action updates short of a major version (D46). disko stays at the tag
  written in `flake.nix`. From M5, Kubernetes patch versions too:
  their hashes in `kubernetes/` need a script.

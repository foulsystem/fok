# Working on fok

fok, foulsystem on Kubernetes, is a minimal NixOS-based Linux distribution for Kubernetes
nodes. Its first three milestones, M1 to M3, are done; the rest is design.
[README](README.md) says which document to read for which task.

## Documents

- [docs/DECISIONS.md](docs/DECISIONS.md) is the source of truth: one line
  per decision with its reason, and its status in the Status column, the
  only place a decision's status is written. A detail that belongs to no
  decision yet is marked "(proposed)" where it is described. A change of
  design changes its line there first, then every document that cites its
  number or describes the old design.
- A statement not checked against source code or a running system gets
  "(to verify, Mn)", naming the milestone of
  [ROADMAP](docs/ROADMAP.md) that checks it, and a line in the table of
  [RISKS](docs/RISKS.md#to-verify).
- Check facts in source code: clone the project and cite its file and line
  or its commit. Memory and summaries are leads, not sources.
- Each fact lives in one document; the others link to it.
- Plain words, no em dashes, no emojis.

A document change is done when every D, R, Q and M number it cites exists,
every link and anchor resolves, every "to verify" it adds has a RISKS
row whose "Marked in" links its section, and every mark it removes has
its row removed.

## Nix code

Every `.nix` file passes the flake's check `nix` (D47). Before a commit,
run the two commands of [BUILD](docs/BUILD.md#nix-code).

## Scripts

Every script is Nushell (D33). Before writing or reviewing a `.nu` file,
read the `nu-coding` skill (`spnngl/agent-skills`,
`skills/nushell/nu-coding`) and the rules in
[BUILD](docs/BUILD.md#scripts). Check with the commands listed there, through
the flake's Nushell and `nu-lint.toml`, not the ones on your PATH.

## Commits

- Conventional Commits subject: `docs: ...`, `feat(installer): ...`.
- Branches are named `type/description`: `fix/etcd-volume`. CI checks both.
- Sign off every commit: `git commit -s`. Never `-S`.
- `plan/` holds local working notes and is ignored by git.

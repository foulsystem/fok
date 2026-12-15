# Working on fok

fok, foulsystem on Kubernetes, is a minimal NixOS-based Linux distribution for Kubernetes
nodes. The project is in design: the repository holds documents only.
[README](README.md) says which document to read for which task.

## Documents

- [docs/DECISIONS.md](docs/DECISIONS.md) is the source of truth: one line
  per decision with its reason, and its status in the Status column, the
  only place a decision's status is written. A detail that belongs to no
  decision yet is marked "(proposed)" where it is described. A change of
  design changes its line there first, then the documents it links to.
- A statement not checked against source code or a running system gets
  "(to verify, Mn)", naming the milestone of
  [ROADMAP](docs/ROADMAP.md) that checks it, and a line in the table of
  [RISKS](docs/RISKS.md#to-verify).
- Check facts in source code: clone the project and cite its file and line
  or its commit. Memory and summaries are leads, not sources.
- Each fact lives in one document; the others link to it.
- Plain words, no em dashes, no emojis.

A document change is done when every D, R, Q and M number it cites exists,
every link and anchor resolves, and every "to verify" it adds is in the
RISKS table.

## Scripts

Every script is Nushell (D33). Before writing or reviewing a `.nu` file,
read the `nu-coding` skill (`spnngl/agent-skills`,
`skills/nushell/nu-coding`) and the rules in
[BUILD](docs/BUILD.md#scripts). Check with the commands listed there: the
project pins its own Nushell, its `nu-lint` configuration and its copy of
`check.nu`.

## Commits

- Conventional Commits subject: `docs: ...`, `feat(installer): ...`.
- Sign off every commit: `git commit -s`. Never `-S`.
- `plan/` holds local working notes and is ignored by git.

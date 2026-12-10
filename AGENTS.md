# Working on Kerguelen

Kerguelen is a minimal NixOS-based Linux distribution for Kubernetes
nodes. The project is in design: the repository holds documents only.
[README](README.md) lists them and their conventions.

## Documents

- [docs/DECISIONS.md](docs/DECISIONS.md) is the source of truth: one line
  per decision with its reason. A change of design changes its line there
  first, then the documents it links to.
- Mark a statement not checked against source code or a running system
  "(to verify)", and add it to the list in
  [RISKS](docs/RISKS.md#to-verify). Mark a decision the project's owner
  has not taken "(proposed)".
- Check facts in source code, not in memory or summaries: clone the
  project and cite its file and line or its commit.
- Plain words, no em dashes, no emojis.

## Scripts

Every script is Nushell (D33), with the rules in
[BUILD](docs/BUILD.md#scripts). Follow the `nu-coding` skill
(`spnngl/agent-skills`, `skills/nushell/nu-coding`): read its `SKILL.md`
before writing or reviewing a `.nu` file. Check with the commands in
BUILD rather than the skill's: the project pins its own Nushell, its
`nu-lint` configuration and its copy of `check.nu`.

## Commits

- Conventional Commits subject: `docs: ...`, `feat(installer): ...`.
- Sign off every commit: `git commit -s`. Never `-S`.
- `plan/` is local working notes, ignored by git. Do not commit it.

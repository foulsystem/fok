# Every Nushell script parses, passes nu-lint without an error or a warning,
# and passes its tests (docs/BUILD.md#scripts).
{
  lib,
  runCommand,
  nushell,
  nu-lint,
}:

runCommand "scripts"
  {
    src = lib.fileset.toSource {
      root = ../.;
      fileset = lib.fileset.unions [
        ../nu-lint.toml
        (lib.fileset.fileFilter (file: file.hasExt "nu") ../.)
      ];
    };
    nativeBuildInputs = [
      nushell
      nu-lint
    ];
  }
  ''
    export HOME=$TMPDIR
    cd $src
    nu scripts/check.nu parse

    # nu-lint exits 1 on errors only, and CI fails on warnings too.
    nu-lint --config nu-lint.toml --format compact . > $TMPDIR/lint
    if grep ': warning(' $TMPDIR/lint; then
      exit 1
    fi

    nu scripts/check.nu test tests/*.nu
    touch $out
  ''

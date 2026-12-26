# Every Nix file is formatted, and passes the linters and the analyzer
# (docs/BUILD.md#nix-code).
{
  lib,
  runCommand,
  deadnix,
  nixf-diagnose,
  nixfmt,
  statix,
}:

runCommand "nix"
  {
    src = lib.fileset.toSource {
      root = ../.;
      fileset = lib.fileset.unions [
        ../statix.toml
        (lib.fileset.fileFilter (file: file.hasExt "nix") ../.)
      ];
    };
    nativeBuildInputs = [
      deadnix
      nixf-diagnose
      nixfmt
      statix
    ];
  }
  ''
    cd $src
    files=$(find . -name '*.nix')

    # Each tool runs even when another failed: one run shows every finding.
    failed=
    nixfmt --check $files || failed="$failed nixfmt"
    statix check || failed="$failed statix"
    deadnix --fail || failed="$failed deadnix"
    # deadnix reports the unused definitions.
    nixf-diagnose \
      --ignore sema-unused-def-let \
      --ignore sema-unused-def-lambda-noarg-formal \
      --ignore sema-unused-def-lambda-witharg-arg \
      --ignore sema-unused-def-lambda-witharg-formal \
      $files || failed="$failed nixf-diagnose"

    if [ -n "$failed" ]; then
      echo "failed:$failed"
      exit 1
    fi
    touch $out
  ''

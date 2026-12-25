# Every Nix file is formatted with nixfmt.
{
  lib,
  runCommand,
  nixfmt,
}:

runCommand "format"
  {
    src = lib.fileset.toSource {
      root = ../.;
      fileset = lib.fileset.fileFilter (file: file.hasExt "nix") ../.;
    };
    nativeBuildInputs = [ nixfmt ];
  }
  ''
    find $src -name '*.nix' -exec nixfmt --check {} +
    touch $out
  ''

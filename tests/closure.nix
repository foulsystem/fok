# The node system builds, and stops building once it contains an interpreter,
# a compiler or a package manager it must not have.
{ pkgs }:

let
  inherit (pkgs) lib;

  toplevel =
    extra:
    (pkgs.nixos {
      imports = [ ../modules/node.nix ];
      fileSystems."/" = {
        device = "/dev/disk/by-label/root";
        fsType = "ext4";
      };
      environment.systemPackages = extra;
    }).config.system.build.toplevel;

  refuses =
    package:
    pkgs.testers.testBuildFailure' {
      drv = toplevel [ package ];
      expectedBuilderLogEntries = [ "contains the following disallowed paths" ];
    };
in
{
  closure = toplevel [ ];
}
// lib.mapAttrs' (name: package: lib.nameValuePair "closure-refuses-${name}" (refuses package)) {
  inherit (pkgs) gcc nix perl;
}

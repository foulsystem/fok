# The node system builds, and stops building once it contains an interpreter,
# a compiler or a package manager it must not have.
{ pkgs }:

let
  inherit (pkgs) lib;

  minor = "1.36";

  node =
    extra:
    (pkgs.nixos {
      imports = [
        ../modules/node.nix
        ../modules/kubernetes.nix
        ../modules/disk-image.nix
      ];
      fok.kubernetes = { inherit minor; };
      environment.systemPackages = extra;
    }).config;

  refuses =
    package:
    pkgs.testers.testBuildFailure' {
      drv = (node [ package ]).system.build.toplevel;
      expectedBuilderLogEntries = [ "contains the following disallowed paths" ];
    };

  # Refers to every output of the packages: a missing one means building the
  # package again.
  keep =
    name: packages:
    pkgs.writeText name (
      lib.concatMapStrings (output: "${output}\n") (
        lib.concatMap (package: map (output: package.${output}) package.outputs) packages
      )
    );

  kubernetes = import ../kubernetes { inherit lib pkgs minor; };
in
{
  closure = (node [ ]).system.build.toplevel;

  # What takes long to build, or comes from a registry: CI keeps it between
  # runs (docs/BUILD.md#github-actions).
  kernel-outputs = keep "kernel-outputs" [ (node [ ]).boot.kernelPackages.kernel ];
  kubernetes-outputs = keep "kubernetes-outputs" ([ kubernetes.package ] ++ kubernetes.images);
}
// lib.mapAttrs' (name: package: lib.nameValuePair "closure-refuses-${name}" (refuses package)) {
  inherit (pkgs) gcc nix perl;
}

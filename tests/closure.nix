# The node system builds, and stops building once it contains an interpreter,
# a compiler or a package manager it must not have.
{ pkgs }:

let
  inherit (pkgs) lib;

  node =
    extra:
    (pkgs.nixos {
      imports = [
        ../modules/node.nix
        ../modules/kubernetes.nix
        ../modules/disk-image.nix
      ];
      fok.kubernetes.minor = "1.36";
      environment.systemPackages = extra;
    }).config;

  refuses =
    package:
    pkgs.testers.testBuildFailure' {
      drv = (node [ package ]).system.build.toplevel;
      expectedBuilderLogEntries = [ "contains the following disallowed paths" ];
    };

  inherit ((node [ ]).boot.kernelPackages) kernel;
in
{
  closure = (node [ ]).system.build.toplevel;

  # Refers to every output of the kernel, so that CI keeps them all between
  # runs (scripts/ci.nu): a missing one means building the kernel again.
  kernel-outputs = pkgs.writeText "kernel-outputs" (
    lib.concatMapStrings (output: "${kernel.${output}}\n") kernel.outputs
  );
}
// lib.mapAttrs' (name: package: lib.nameValuePair "closure-refuses-${name}" (refuses package)) {
  inherit (pkgs) gcc nix perl;
}

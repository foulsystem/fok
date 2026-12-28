# The node system builds, stops building once it contains an interpreter, a
# compiler or a package manager it must not have, its services name their
# capabilities, and its kernel fails no other check than the listed ones.
{ pkgs }:

let
  inherit (pkgs) lib;

  minor = "1.36";

  system =
    extra:
    pkgs.nixos {
      imports = [
        ../modules/node.nix
        ../modules/kubernetes.nix
        ../modules/disk-image.nix
      ];
      fok.kubernetes = { inherit minor; };
      environment.systemPackages = extra;
    };
  node = extra: (system extra).config;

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

  programs = import ./programs.nix {
    inherit pkgs;
    system = (node [ ]).system.build.toplevel;
  };

  service-capabilities = import ./services.nix {
    inherit pkgs;
    system = system [ ];
  };

  # The kernel's configuration and the system's command line, as
  # kernel-hardening-checker judges them (docs/HARDENING.md#checks). The
  # sysctls are those of a running node: tests/cluster.nix.
  kernel-hardening =
    let
      config = node [ ];
      inherit (config.boot.kernelPackages) kernel;
    in
    pkgs.runCommand "kernel-hardening"
      {
        nativeBuildInputs = [
          pkgs.kernel-hardening-checker
          pkgs.nushell
        ];
        commandLine = toString config.boot.kernelParams;
        passAsFile = [ "commandLine" ];
      }
      ''
        kernel-hardening-checker -m json -l $commandLinePath \
          -c ${kernel.dev}/lib/modules/${kernel.modDirVersion}/build/.config > report.json
        nu ${../scripts/checkers.nu} kernel ${./checkers/kernel.toml} report.json
        touch $out
      '';
}
// lib.mapAttrs' (name: package: lib.nameValuePair "closure-refuses-${name}" (refuses package)) {
  inherit (pkgs) gcc nix perl;
}

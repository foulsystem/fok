# The system of each platform builds, stops building once it contains an
# interpreter, a compiler or a package manager it must not have, its services name
# their capabilities, and its kernel fails no other check than the listed ones.
{ disko, pkgs }:

let
  inherit (pkgs) lib;

  minor = "1.36";

  system = arguments: import ../system.nix ({ inherit pkgs minor; } // arguments);
  virtual = system { };
  metal = system {
    platform.imports = [
      disko.nixosModules.disko
      ../modules/metal.nix
    ];
  };

  refuses =
    package:
    pkgs.testers.testBuildFailure' {
      drv = (system { extraPackages = [ package ]; }).config.system.build.toplevel;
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

  # `inInitrd` names services of ours the platform has in its initrd, and
  # `exceptions` its packages that hold a program no node should have.
  checks =
    {
      system,
      inInitrd,
      exceptions ? { },
    }:
    let
      inherit (system) config;
      inherit (config.boot.kernelPackages) kernel;
    in
    {
      programs = import ./programs.nix {
        inherit pkgs;
        system = config.system.build.toplevel;
        exceptions = {
          busybox = "cloud-init's DHCP client is one of its programs, and nixpkgs names the whole package";
        }
        // exceptions;
      };

      service-capabilities = import ./services.nix { inherit pkgs system inInitrd; };

      # The kernel's configuration and the system's command line, as
      # kernel-hardening-checker judges them (docs/HARDENING.md#checks). The
      # sysctls are those of a running node: tests/cluster.nix.
      kernel-hardening =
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
    };
in
{
  closure = virtual.config.system.build.toplevel;
  closure-metal = metal.config.system.build.toplevel;

  # What takes long to build, or comes from a registry: CI keeps it between
  # runs (docs/BUILD.md#github-actions).
  kernel-outputs = keep "kernel-outputs" [ virtual.config.boot.kernelPackages.kernel ];
  kubernetes-outputs = keep "kubernetes-outputs" ([ kubernetes.package ] ++ kubernetes.images);
}
// checks {
  system = virtual;
  inInitrd = [ "fok-one-boot-disk" ];
}
// lib.mapAttrs' (name: lib.nameValuePair "closure-metal-${name}") (checks {
  system = metal;
  inInitrd = [ "fok-disk-measured" ];
  exceptions.system-sendmail = "mdadm names this script, which looks for a sendmail and finds none";
})
// lib.mapAttrs' (name: package: lib.nameValuePair "closure-refuses-${name}" (refuses package)) {
  inherit (pkgs) gcc nix perl;
}

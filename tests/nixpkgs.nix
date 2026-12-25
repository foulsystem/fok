# nixpkgs' own tests of the pieces we rely on, which NixOS's stable channel
# does not wait for (docs/RISKS.md, R24). They run on every flake.lock update.
{ pkgs }:

let
  inherit (pkgs) lib;

  names = [
    "activation-etc-overlay-mutable"
    "activation-perlless"
    "appliance-repart-image-verity-store"
    "cloud-init"
    "cloud-init-hostname"
    "kernel-module-verification"
    "nix-store-veritysetup"
    "systemd-initrd-luks-tpm2"
    "systemd-repart"
    "userborn-mutable-etc"
    "userborn-mutable-users"
  ];

  # Failing on arm64 in every build of NixOS's own CI since 2026-11-29. Here,
  # under emulation, the UEFI firmware (OVMFFull) crashes before the boot
  # loader: "Synchronous Exception". Released systems are amd64 (D14). Remove an
  # entry once its latest build passes:
  # https://hydra.nixos.org/job/nixos/release-26.11/nixos.tests.<test>.aarch64-linux/all
  brokenOnArm64 = [
    "nixpkgs-systemd-initrd-luks-tpm2"
    "nixpkgs-systemd-repart-factory-reset"
  ];

  # An entry of nixosTests is one test, or a set of them (systemd-repart).
  flatten =
    name: value:
    if lib.isDerivation value then
      { ${name} = value; }
    else
      lib.concatMapAttrs (child: flatten "${name}-${child}") (
        lib.filterAttrs (_: v: lib.isAttrs v) value
      );
in
removeAttrs (lib.concatMapAttrs (name: flatten "nixpkgs-${name}") (
  lib.getAttrs names pkgs.nixosTests
)) (lib.optionals pkgs.stdenv.hostPlatform.isAarch64 brokenOnArm64)

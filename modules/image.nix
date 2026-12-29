# What the disks of every platform hold: the store under dm-verity, opened by
# the unified kernel image that names its hash (docs/ARCHITECTURE.md#boot).
{
  config,
  lib,
  modulesPath,
  pkgs,
  ...
}:

let
  inherit (import ./volumes.nix { inherit lib; }) mountOptions;
in
{
  imports = [ "${modulesPath}/image/repart.nix" ];

  image.repart = {
    enable = true;
    name = "fok";
    # Ours, so that partition identifiers are not those of every NixOS image.
    seed = "5f0c1a52-6a0b-4c3e-9d55-0f6f1f1b7a11";

    verityStore = {
      enable = true;
      # Firmware boots it from any disk, without a boot entry.
      ukiPath = "/EFI/BOOT/BOOT${lib.toUpper pkgs.stdenv.hostPlatform.efiArch}.EFI";
    };

    # The store image is mounted at /usr, read only.
    partitions.${config.image.repart.verityStore.partitionIds.store}.contents."/bin".source =
      pkgs.linkFarm "usr-bin"
        {
          env = config.environment.usrbinenv;
        };
  };
  system.activationScripts.usrbinenv = lib.mkForce "";

  boot.kernelParams = [
    # A corrupted store is not something to run on (D36).
    "systemd.verity_usr_options=panic-on-corruption"
    # systemd takes settings and secrets from files next to the image: not from
    # one encrypted with an empty key, which anyone can write.
    "systemd.credentials_boot_policy=strict"
    # What a cloud, or a server's BMC, shows of a machine that does not boot.
    "console=tty0"
    "console=${if pkgs.stdenv.hostPlatform.isAarch64 then "ttyAMA0" else "ttyS0"},115200"
  ];

  fileSystems."/tmp" = {
    device = "tmpfs";
    fsType = "tmpfs";
    options = mountOptions ++ [ "mode=1777" ];
  };
}

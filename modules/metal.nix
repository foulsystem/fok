# The disks of a bare metal server: the same files for the firmware on each, and
# the rest in one RAID10, encrypted, that holds every volume
# (docs/ARCHITECTURE.md#disk-layout). Needs disko's module.
{
  config,
  lib,
  pkgs,
  ...
}:

let
  inherit (config.image.repart.verityStore) partitionIds;
  inherit (import ./volumes.nix { inherit lib; }) mountOptions name volumes;
in
{
  imports = [ ./image.nix ];

  # The store and its hash tree, each in a file the installer writes to a volume.
  image.repart = {
    split = true;
    partitions = {
      ${partitionIds.store}.repartConfig.SplitName = "store";
      ${partitionIds.store-verity}.repartConfig.SplitName = "store-verity";
    };
  };
  boot.kernelParams = [
    "systemd.verity_usr_data=/dev/fok/store"
    "systemd.verity_usr_hash=/dev/fok/store-verity"
  ];

  # The installer adds the `device` of each disk: only its script reads them.
  disko.devices = {
    disk =
      lib.genAttrs
        [
          "first"
          "second"
        ]
        (_: {
          type = "disk";
          content = {
            type = "gpt";
            partitions = {
              esp = {
                type = "EF00";
                size = "1G";
                content = {
                  type = "filesystem";
                  format = "vfat";
                };
              };
              raid = {
                size = "100%";
                content = {
                  type = "mdraid";
                  name = "fok";
                };
              };
            };
          };
        });

    mdadm.fok = {
      type = "mdadm";
      level = 10;
      content = {
        type = "luks";
        name = "fok-crypt";
        # The installer's random key, whose slot it wipes once the TPM has one.
        passwordFile = "/run/fok-disk-key";
        # It is no password: nothing to slow down.
        extraFormatArgs = [ "--pbkdf=pbkdf2" ];
        settings.crypttabExtraOpts = [ "tpm2-device=auto" ];
        content = {
          type = "lvm_pv";
          vg = "fok";
        };
      };
    };

    lvm_vg.fok = {
      type = "lvm_vg";
      lvs = {
        store.size = "8G";
        store-verity.size = "256M";
      }
      // lib.listToAttrs (
        map (
          {
            path,
            size,
            grows ? false,
          }:
          lib.nameValuePair (name path) {
            size = if grows then "100%FREE" else "${toString size}G";
            content = {
              type = "filesystem";
              format = "ext4";
              mountpoint = path;
              inherit mountOptions;
            };
          }
        ) volumes
      );
    };
  };

  # It wants the EFI system partition mounted, and no node mounts one of its
  # disks'. systemd's stub refreshes the seed there itself, before the kernel.
  systemd.services.systemd-boot-random-seed.enable = false;

  # With one disk left in the array, systemd takes it for the root's and looks
  # for more partitions to mount there, outside of LUKS.
  systemd.generators.systemd-gpt-auto-generator = "/dev/null";

  # Every event of the array, a lost disk first, goes to the journal (D30).
  boot.swraid.mdadmConf = ''
    PROGRAM ${pkgs.writeShellScript "log-raid-event" ''
      exec ${lib.getExe' pkgs.util-linux "logger"} --tag mdadm --priority daemon.warning -- "$*"
    ''}
  '';

  # The installer writes the seed on the encrypted disk.
  services.cloud-init.settings.datasource_list = [ "NoCloud" ];
}

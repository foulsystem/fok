# The disk image of virtual machines: an ESP with the unified kernel image, the
# store under dm-verity, and a root that grows on first boot, when the other
# partitions are created (docs/ARCHITECTURE.md#disk-layout).
{
  config,
  lib,
  modulesPath,
  ...
}:

let
  inherit (config.image.repart.verityStore) partitionIds;
  inherit (import ./volumes.nix { inherit lib; }) mountOptions name volumes;

  label = path: "fok-${name path}";
  device = path: "/dev/disk/fok/${label path}";

  # An attached volume can carry our labels, and would win over by-partlabel
  # links. systemd marks the disk whose ESP the firmware booted, then the disk
  # that holds the root (R29).
  bootDiskLinks = ''
    SUBSYSTEM=="block", ENV{DEVTYPE}=="partition", ENV{ID_PART_GPT_AUTO_ROOT_DISK}=="1", ENV{ID_PART_ENTRY_NAME}=="fok-*", SYMLINK+="disk/fok/$env{ID_PART_ENTRY_NAME}"
  '';
in
{
  imports = [
    ./image.nix
    "${modulesPath}/profiles/qemu-guest.nix"
  ];

  image.repart.partitions = {
    ${partitionIds.esp}.repartConfig = {
      Type = "esp";
      Format = "vfat";
      SizeMinBytes = "256M";
    };
    "30-root".repartConfig = {
      Type = "root";
      Label = label "/";
      Format = "ext4";
      SizeMinBytes = "256M";
    };
  };

  # Not NoCloud: any attached volume labelled cidata would supply the data.
  services.cloud-init.settings.datasource_list = [
    "ConfigDrive"
    "OpenStack"
  ];

  boot.initrd.systemd.repart.enable = true;
  # The n-th definition of a type is the n-th partition of that type: the root
  # is the image's, and the others are created on first boot, in this order.
  systemd.repart.partitions = lib.listToAttrs (
    lib.imap0 (
      index:
      {
        path,
        size,
        grows ? false,
      }:
      lib.nameValuePair "${toString (10 + index)}-${name path}" (
        {
          SizeMinBytes = "${toString size}G";
        }
        // lib.optionalAttrs (!grows) { SizeMaxBytes = "${toString size}G"; }
        // (
          if path == "/" then
            { Type = "root"; }
          else
            {
              Type = "linux-generic";
              Label = label path;
              Format = "ext4";
            }
        )
      )
    ) volumes
  );

  boot.initrd.services.udev.rules = ''
    ${bootDiskLinks}
    SUBSYSTEM=="block", ENV{DEVTYPE}=="disk", ENV{ID_PART_GPT_AUTO_ROOT_DISK}=="1", SYMLINK+="disk/fok-boot/%k"
  '';
  services.udev.extraRules = bootDiskLinks;

  # A copy of our disk has the ESP's identifier too, and nothing tells the two
  # apart: the node does not boot (R29). After the mounts, since a disk has its
  # link before anything on it is mounted. The kernel's log survives the panic.
  boot.initrd.systemd.services.fok-one-boot-disk = {
    description = "Refuse a second disk that looks like the boot disk";
    after = [
      "initrd-fs.target"
      "initrd-root-fs.target"
    ];
    before = [
      "initrd.target"
      "shutdown.target"
    ];
    conflicts = [ "shutdown.target" ];
    requiredBy = [ "initrd.target" ];
    unitConfig.DefaultDependencies = false;
    serviceConfig = {
      Type = "oneshot";
      RemainAfterExit = true;
      StandardError = "kmsg";
      CapabilityBoundingSet = "";
    };
    script = ''
      /bin/udevadm settle
      disks=(/dev/disk/fok-boot/*)
      if [ "''${#disks[@]}" -ne 1 ]; then
        echo "<3>More than one disk looks like the boot disk: ''${disks[*]##*/}" >&2
        exit 1
      fi
    '';
  };

  fileSystems = lib.mkMerge [
    { "/".autoResize = true; }
    (lib.listToAttrs (
      map (
        { path, ... }:
        lib.nameValuePair path {
          device = device path;
          fsType = "ext4";
          options = mountOptions;
        }
      ) volumes
    ))
  ];
}

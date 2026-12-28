# The disk image of virtual machines: an ESP with the unified kernel image, the
# store under dm-verity, and a root that grows on first boot, when the other
# partitions are created (docs/ARCHITECTURE.md#disk-layout).
{
  config,
  lib,
  modulesPath,
  pkgs,
  ...
}:

let
  inherit (config.image.repart.verityStore) partitionIds;

  # Created on first boot, in this order. Sizes are provisional (Q5).
  created = [
    {
      path = "/var";
      size.SizeMinBytes = "8G";
    }
    (fixed "/var/lib/etcd" "8G")
    (fixed "/var/tmp" "2G")
    (fixed "/var/log" "4G")
    (fixed "/var/log/audit" "1G")
    (fixed "/home" "1G")
  ];

  fixed = path: size: {
    inherit path;
    size = {
      SizeMinBytes = size;
      SizeMaxBytes = size;
    };
  };

  label = path: "fok-" + (if path == "/" then "root" else name path);
  device = path: "/dev/disk/fok/${label path}";
  name = path: lib.replaceStrings [ "/" ] [ "-" ] (lib.removePrefix "/" path);

  # An attached volume can carry our labels, and would win over by-partlabel
  # links. systemd marks the disk whose ESP the firmware booted, then the disk
  # that holds the root (R29).
  bootDiskLinks = ''
    SUBSYSTEM=="block", ENV{DEVTYPE}=="partition", ENV{ID_PART_GPT_AUTO_ROOT_DISK}=="1", ENV{ID_PART_ENTRY_NAME}=="fok-*", SYMLINK+="disk/fok/$env{ID_PART_ENTRY_NAME}"
  '';

  # The directories that run programs are bind mounts of their own
  # (docs/HARDENING.md#executable-mounts).
  options = [
    "nodev"
    "nosuid"
    "noexec"
  ];
in
{
  imports = [
    "${modulesPath}/image/repart.nix"
    "${modulesPath}/profiles/qemu-guest.nix"
  ];

  image.repart = {
    enable = true;
    name = "fok";
    # Ours, so that partition identifiers are not those of every NixOS image.
    seed = "5f0c1a52-6a0b-4c3e-9d55-0f6f1f1b7a11";

    verityStore = {
      enable = true;
      # Firmware boots it from any disk, without a boot entry.
      ukiPath = "/EFI/BOOT/BOOT${lib.toUpper config.nixpkgs.hostPlatform.efiArch}.EFI";
    };

    partitions = {
      ${partitionIds.esp}.repartConfig = {
        Type = "esp";
        Format = "vfat";
        SizeMinBytes = "256M";
      };
      # The store partition is mounted at /usr, read only.
      ${partitionIds.store}.contents."/bin".source = pkgs.linkFarm "usr-bin" {
        env = config.environment.usrbinenv;
      };
      "30-root".repartConfig = {
        Type = "root";
        Label = label "/";
        Format = "ext4";
        SizeMinBytes = "256M";
      };
    };
  };
  system.activationScripts.usrbinenv = lib.mkForce "";

  boot.kernelParams = [
    # A corrupted store is not something to run on (D36).
    "systemd.verity_usr_options=panic-on-corruption"
    # What a cloud shows of a machine that does not boot.
    "console=tty0"
    "console=${if pkgs.stdenv.hostPlatform.isAarch64 then "ttyAMA0" else "ttyS0"},115200"
  ];

  # Not NoCloud: any attached volume labelled cidata would supply the data.
  services.cloud-init.settings.datasource_list = [
    "ConfigDrive"
    "OpenStack"
  ];

  boot.initrd.systemd.repart.enable = true;
  # The n-th definition of a type is the n-th partition of that type: the root
  # is the image's, and the others keep their order.
  systemd.repart.partitions = {
    "10-root" = {
      Type = "root";
      SizeMinBytes = "4G";
      SizeMaxBytes = "4G";
    };
  }
  // lib.listToAttrs (
    lib.imap0 (
      index:
      { path, size }:
      lib.nameValuePair "${toString (20 + index)}-${name path}" (
        size
        // {
          Type = "linux-generic";
          Label = label path;
          Format = "ext4";
        }
      )
    ) created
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

  fileSystems = {
    "/" = {
      device = device "/";
      fsType = "ext4";
      autoResize = true;
      inherit options;
    };
    "/tmp" = {
      device = "tmpfs";
      fsType = "tmpfs";
      options = options ++ [ "mode=1777" ];
    };
  }
  // lib.listToAttrs (
    map (
      { path, ... }:
      lib.nameValuePair path {
        device = device path;
        fsType = "ext4";
        inherit options;
      }
    ) created
  );
}

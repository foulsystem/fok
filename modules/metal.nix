# The disks of a bare metal server: the same files for the firmware on each, and
# the rest in one RAID10, encrypted, that holds every volume
# (docs/ARCHITECTURE.md#disk-layout). Needs disko's module.
{
  config,
  lib,
  pkgs,
  utils,
  ...
}:

let
  inherit (config.image.repart.verityStore) partitionIds;
  inherit (import ./volumes.nix { inherit lib; }) mountOptions name volumes;

  encrypted = "fok-crypt";
  opened = "systemd-cryptsetup@${utils.escapeSystemdPath encrypted}.service";

  # An attached disk can hold a group of volumes with the name of ours: only the
  # encrypted one counts.
  lvmFilter = ''
    devices/global_filter = [ "a|^/dev/mapper/${encrypted}$|", "r|.*|" ]
  '';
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
    # Without it, systemd does not measure the key of the disk it opens.
    "systemd.tpm2_measured_os=1"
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
        name = encrypted;
        # The installer's random key, whose slot it wipes once the TPM has one.
        passwordFile = "/run/fok-disk-key";
        # It is no password: nothing to slow down.
        extraFormatArgs = [ "--pbkdf=pbkdf2" ];
        settings.crypttabExtraOpts = [
          "tpm2-device=auto"
          "tpm2-measure-pcr=yes"
          # The TPM opens the disk, or nothing does: a passphrase would open one
          # an attacker made.
          "headless"
        ];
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

  environment.etc."lvm/lvm.conf".text = lvmFilter;
  boot.initrd.systemd.contents."/etc/lvm/lvm.conf".text = lvmFilter;

  # systemd measures through this socket, and goes on when it is not there yet.
  boot.initrd.systemd.sockets.systemd-pcrextend = {
    wantedBy = [ opened ];
    before = [ opened ];
  };

  # PCR 15 is zero until the key of the disk is measured, and the TPM gives the
  # key only then: a system that runs with a zero there could ask for it (R16).
  boot.initrd.systemd.services.fok-disk-measured = {
    description = "Refuse a disk whose key was not measured";
    requires = [ opened ];
    after = [ opened ];
    before = [
      "shutdown.target"
      "sysroot.mount"
    ];
    conflicts = [ "shutdown.target" ];
    requiredBy = [ "sysroot.mount" ];
    unitConfig.DefaultDependencies = false;
    serviceConfig = {
      Type = "oneshot";
      RemainAfterExit = true;
      StandardError = "kmsg";
      CapabilityBoundingSet = "";
    };
    script = ''
      if ! read -r value < /sys/class/tpm/tpm0/pcr-sha256/15 || [[ ! $value =~ [^0] ]]; then
        echo "<3>The key of the disk was not measured into PCR 15" >&2
        exit 1
      fi
    '';
  };

  # The installer's key slot opens for any system. The first boot replaces it
  # with one for the programs, initrd and command line that booted, as long as no
  # disk was opened (D8). Cut short, it runs again: the old slot goes last.
  systemd.services.fok-seal-disk-key = {
    description = "Bind the key of the disk to this system";
    wantedBy = [ "multi-user.target" ];
    # A node whose disk any system opens gets no secret, and joins no cluster.
    before = [ "cloud-init-local.service" ];
    requiredBy = [ "cloud-init-local.service" ];
    unitConfig.ConditionPathExists = "!/var/lib/fok/disk-key-sealed";
    script = ''
      ${lib.getExe' config.systemd.package "systemd-cryptenroll"} \
        --unlock-tpm2-device=auto --wipe-slot=tpm2 --tpm2-device=auto \
        --tpm2-pcrs=4:sha256+9:sha256+15:sha256=${lib.strings.replicate 64 "0"} \
        ${config.boot.initrd.luks.devices.${encrypted}.device}
      touch /var/lib/fok/disk-key-sealed
    '';
    serviceConfig = {
      Type = "oneshot";
      RemainAfterExit = true;
      StateDirectory = "fok";

      # It owns the disk and the TPM's device.
      CapabilityBoundingSet = "";
      LockPersonality = true;
      MemoryDenyWriteExecute = true;
      NoNewPrivileges = true;
      PrivateNetwork = true;
      PrivateTmp = true;
      ProtectControlGroups = true;
      ProtectHome = true;
      ProtectHostname = true;
      ProtectKernelLogs = true;
      ProtectKernelModules = true;
      ProtectKernelTunables = true;
      ProtectSystem = "full";
      RestrictAddressFamilies = [
        # The kernel's ciphers, for the key slots.
        "AF_ALG"
        "AF_UNIX"
      ];
      RestrictNamespaces = true;
      RestrictRealtime = true;
      RestrictSUIDSGID = true;
      SystemCallArchitectures = "native";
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

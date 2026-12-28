# The signed disk image boots by itself: its store is under dm-verity, and the
# first boot grows the root and creates the other partitions before mounting
# them. No program runs from what it can write to, but for the listed exceptions
# (D41).
{ hostPkgs, lib, ... }:

let
  fromImage = import ./from-image.nix;
  signed =
    node:
    hostPkgs.callPackage ./signed-image.nix {
      inherit (node.system.build) image;
      inherit (node.image) filePath;
      inherit (node.image.repart.verityStore) ukiPath;
    };
in
{
  name = "disk-image";

  nodes.machine = {
    imports = [
      fromImage.module
      ../modules/node.nix
    ];
    # Without a seed, it waits minutes for a metadata service.
    services.cloud-init.enable = lib.mkForce false;
  };

  testScript =
    { nodes, ... }:
    ''
      import subprocess

      ${fromImage.createDiskFrom (signed nodes.machine) "machine" nodes.machine}
      ${fromImage.mounts}

      CLOUD_INIT = ["/var/lib/cloud/instances", "/var/tmp/cloud-init"]
      CREATED = ["/var", "/var/lib/etcd", "/var/tmp", "/var/log", "/var/log/audit", "/home"]

      def check():
          machine.wait_for_unit("multi-user.target")
          verity = machine.succeed("dmsetup info --target verity usr")
          assert "ACTIVE" in verity, verity
          machine.succeed("findmnt --noheadings --output SOURCE /nix/store | grep -q /dev/mapper/usr")
          machine.succeed("/usr/bin/env true")
          for path in ["/"] + CREATED:
              name = "fok-" + (path.strip("/").replace("/", "-") or "root")
              source, options = machine.succeed(
                  f"findmnt --noheadings --output SOURCE,OPTIONS {path}"
              ).split()
              label = machine.succeed(f"lsblk --noheadings --nodeps --output PARTLABEL {source}").strip()
              assert label == name, f"{path} is on {source}, labelled {label}"
              assert {"nodev", "nosuid", "noexec"} <= set(options.split(",")), f"{path}: {options}"
          for path in ["/tmp", "/dev/shm"]:
              fstype, options = machine.succeed(
                  f"findmnt --noheadings --output FSTYPE,OPTIONS {path}"
              ).split()
              assert fstype == "tmpfs", f"{path} is {fstype}"
              assert {"nodev", "nosuid", "noexec"} <= set(options.split(",")), f"{path}: {options}"
          # What a user's login mounts.
          machine.succeed("systemctl start user-runtime-dir@0.service")
          machine.succeed("mountpoint /run/user/0")
          check_mounts(machine, {"/run/wrappers", *CLOUD_INIT})
          failed = machine.succeed("systemctl --failed --no-legend --plain").strip()
          assert failed == "", failed
          return machine.succeed("lsblk --noheadings --list --output PARTLABEL,PARTUUID,SIZE /dev/vda")

      with subtest("the first boot creates and mounts the partitions"):
          before = check()
          print(before)
          size = int(machine.succeed("df --output=size --block-size=1M / | tail -n1"))
          assert size > 3500, f"the root did not grow: {size} MiB"
          for path in CREATED:
              machine.succeed(f"touch {path}/kept")

      with subtest("the firmware found the image by its path, without a boot entry"):
          machine.succeed("grep -qF '[integrity]' /sys/kernel/security/lockdown")
          entries = "/sys/firmware/efi/efivars/Boot[0-9A-F][0-9A-F][0-9A-F][0-9A-F]-*"
          machine.succeed(f"ls {entries}")
          # Names are UTF-16 there.
          machine.fail(f"cat {entries} | tr -d '\\0' | grep -aiF .efi")

      with subtest("a program runs from the exceptions only"):
          check_programs(
              machine,
              runs=CLOUD_INIT,
              refused=["/root", "/etc", "/run", "/run/user/0", "/dev", "/dev/shm", "/tmp"] + CREATED,
          )

          # Only root writes where programs run.
          for path in CLOUD_INIT:
              mode = machine.succeed(f"stat --format '%U %a' {path}").strip()
              assert mode == "root 755", (path, mode)

      with subtest("a reboot changes nothing"):
          machine.shutdown()
          machine.start()
          assert check() == before
          for path in CREATED:
              machine.succeed(f"test -e {path}/kept")
    '';
}

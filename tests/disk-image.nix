# The disk image boots by itself: its store is under dm-verity, and the first
# boot grows the root and creates the other partitions before mounting them.
{ lib, ... }:

let
  fromImage = import ./from-image.nix;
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

      ${fromImage.createDisk "machine" nodes.machine}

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
              assert {"nodev", "nosuid"} <= set(options.split(",")), f"{path}: {options}"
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

      with subtest("a reboot changes nothing"):
          machine.shutdown()
          machine.start()
          assert check() == before
          for path in CREATED:
              machine.succeed(f"test -e {path}/kept")
    '';
}

# The disk image boots by itself: its store is under dm-verity, and the first
# boot grows the root and creates the other partitions before mounting them.
{ lib, ... }:

{
  name = "disk-image";

  nodes.machine = {
    imports = [
      ../modules/node.nix
      ../modules/disk-image.nix
    ];
    # Without a seed, it waits minutes for a metadata service.
    services.cloud-init.enable = lib.mkForce false;

    # Boot from the image alone, through the firmware.
    virtualisation = {
      directBoot.enable = false;
      fileSystems = lib.mkVMOverride { };
      mountHostNixStore = false;
      useEFIBoot = true;
    };
  };

  testScript =
    { nodes, ... }:
    ''
      import os
      import subprocess
      import tempfile

      disk = tempfile.NamedTemporaryFile()
      subprocess.run(
          [
              "${nodes.machine.virtualisation.qemu.package}/bin/qemu-img", "create",
              "-f", "qcow2", "-F", "raw",
              "-b", "${nodes.machine.system.build.image}/${nodes.machine.image.filePath}",
              disk.name, "40G",
          ],
          check=True,
      )
      os.environ["NIX_DISK_IMAGE"] = disk.name

      CREATED = ["/var", "/var/lib/etcd", "/var/tmp", "/var/log", "/var/log/audit", "/home"]

      def check():
          machine.wait_for_unit("multi-user.target")
          verity = machine.succeed("dmsetup info --target verity usr")
          assert "ACTIVE" in verity, verity
          machine.succeed("findmnt --noheadings --output SOURCE /nix/store | grep -q /dev/mapper/usr")
          machine.succeed("/usr/bin/env true")
          for path in ["/"] + CREATED:
              name = path.strip("/").replace("/", "-") or "root"
              source = machine.succeed(f"findmnt --noheadings --output SOURCE {path}").strip()
              label = machine.succeed(f"lsblk --noheadings --nodeps --output PARTLABEL {source}").strip()
              assert label == name, f"{path} is on {source}, labelled {label}"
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

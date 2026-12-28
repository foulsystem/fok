# A node mounts the partitions of the disk it booted from, whatever an attached
# disk carries (R29).
{ lib, ... }:

let
  fromImage = import ./from-image.nix;
in
{
  name = "attached-disk";

  nodes.machine = {
    imports = [
      fromImage.module
      ../modules/node.nix
    ];
    # Without a seed, it waits minutes for a metadata service.
    services.cloud-init.enable = lib.mkForce false;
    # Larger than the node's own, whose partition table is copied to it.
    virtualisation.emptyDiskImages = [ (33 * 1024) ];
  };

  testScript =
    { nodes, ... }:
    ''
      import subprocess

      ${fromImage.createDisk "machine" nodes.machine}

      PATHS = ["/", "/var", "/var/lib/etcd", "/var/tmp", "/var/log", "/var/log/audit", "/home"]

      def check():
          machine.wait_for_unit("multi-user.target")
          sources = {
              path: machine.succeed(f"findmnt --noheadings --output SOURCE {path}").strip()
              for path in PATHS
          }
          assert all(source.startswith("/dev/vda") for source in sources.values()), sources

      def check_boots():
          """Several, since the disks are found in any order."""
          for _ in range(4):
              machine.shutdown()
              machine.start()
              check()

      with subtest("no other disk"):
          check()

      with subtest("a disk with the label of the root"):
          machine.succeed("echo 'name=fok-root' | sfdisk --label gpt /dev/vdb && udevadm settle")
          machine.succeed("mkfs.ext4 -q /dev/vdb1")
          check_boots()

      with subtest("a disk with the labels and identifiers of every partition we mount"):
          machine.succeed(
              "sfdisk --dump /dev/vda | grep --invert-match '^/dev/.*name=\"[^f]' | sfdisk --wipe always /dev/vdb"
              " && udevadm settle"
          )
          copies = machine.succeed(
              "lsblk --noheadings --list --output PATH,PARTLABEL /dev/vdb | grep fok- | cut -d ' ' -f 1"
          ).split()
          assert len(copies) == len(PATHS), copies
          for copy in copies:
              machine.succeed(f"mkfs.ext4 -q -F {copy}")
          check_boots()
    '';
}

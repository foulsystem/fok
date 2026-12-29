# A bare metal node boots from its own disks: the verified store opens from LVM,
# inside LUKS, inside the RAID (R21), the TPM opens the disks, and one of them is
# enough.
{
  disko,
  lib,
  pkgs,
  ...
}:

let
  fromImage = import ./from-image.nix;
  fromInstaller = import ./from-installer.nix { inherit disko lib pkgs; };
in
{
  name = "metal";

  nodes = { inherit (fromInstaller) installer node; };

  testScript =
    { nodes, ... }:
    let
      inherit (import ../modules/volumes.nix { inherit lib; }) name volumes;
      paths = lib.listToAttrs (map ({ path, ... }: lib.nameValuePair path (name path)) volumes);
    in
    ''
      ${fromInstaller.install nodes}
      ${fromImage.mounts}

      VOLUMES = json.loads('${builtins.toJSON paths}')

      switch(installer, node)

      def check():
          node.wait_for_unit("multi-user.target")
          verity = node.succeed("dmsetup info --target verity usr")
          assert "ACTIVE" in verity, verity
          node.succeed("findmnt --noheadings --output SOURCE /nix/store | grep -q /dev/mapper/usr")
          below = node.succeed("lsblk --inverse --list --noheadings --output NAME,TYPE /dev/mapper/usr")
          for kind in ["lvm", "crypt", "raid10"]:
              assert kind in below, below
          for path, volume in VOLUMES.items():
              source, options = node.succeed(
                  f"findmnt --noheadings --output SOURCE,OPTIONS {path}"
              ).split()
              node.succeed(f"test $(realpath {source}) = $(realpath /dev/fok/{volume})")
              assert {"nodev", "nosuid", "noexec"} <= set(options.split(",")), f"{path}: {options}"
          check_mounts(
              node, {"/run/wrappers", "/var/lib/cloud/instances", "/var/tmp/cloud-init"}
          )
          failed = node.succeed("systemctl --failed --no-legend --plain").strip()
          assert failed == "", failed
          check_sealed()
          print(node.succeed("cat /proc/mdstat; lsblk"))

      def seeds():
          """Hashes of the random seeds on the disks' EFI system partitions."""
          hashes = node.succeed(
              "mkdir -p /run/esp; for disk in vda vdb; do"
              " mount -o ro /dev/''${disk}1 /run/esp;"
              " sha256sum /run/esp/loader/random-seed || true;"
              " umount /run/esp; done"
          )
          return set(hashes.splitlines())

      with subtest("the node boots from the disks of the installer"):
          check()
          first_seeds = seeds()
          assert first_seeds, "the stub wrote no seed"
          for path in VOLUMES:
              node.succeed(f"touch {path}/kept")

      with subtest("a reboot changes nothing"):
          node.shutdown()
          node.start()
          check()
          for path in VOLUMES:
              node.succeed(f"test -e {path}/kept")
          assert first_seeds.isdisjoint(seeds()), "a seed was not replaced"

      with subtest("the node boots without its first disk, and logs it"):
          node.shutdown()
          # An empty one takes its place.
          (node.state_dir / "empty0.qcow2").unlink()
          node.start()
          check()
          for path in VOLUMES:
              node.succeed(f"test -e {path}/kept")
          node.wait_until_succeeds(
              "journalctl --boot --identifier=mdadm | grep DegradedArray", timeout=60
          )
    '';
}

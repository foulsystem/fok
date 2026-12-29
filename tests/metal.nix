# A bare metal node boots from its own disks: the verified store opens from LVM,
# inside LUKS, inside the RAID (R21), the TPM opens the disks, and one of them is
# enough. A test machine stands in for the installer (M6).
{ disko, lib, ... }:

let
  fromImage = import ./from-image.nix;

  # Both machines are the same server, one after the other.
  server.virtualisation = {
    diskImage = null;
    emptyDiskImages = [
      (32 * 1024)
      (32 * 1024)
    ];
    tpm.enable = true;
  };
in
{
  name = "metal";

  nodes.installer = {
    imports = [ server ];
    boot.swraid = {
      enable = true;
      mdadmConf = "PROGRAM /run/current-system/sw/bin/true";
    };
  };

  nodes.node = {
    imports = [
      disko.nixosModules.disko
      server
      ../modules/metal.nix
      ../modules/node.nix
    ];
    disko.devices.disk = {
      first.device = "/dev/vda";
      second.device = "/dev/vdb";
    };
    virtualisation = {
      directBoot.enable = false;
      # The node's own, not the test framework's.
      fileSystems = lib.mkVMOverride { };
      useDefaultFilesystems = false;
      mountHostNixStore = false;
      useEFIBoot = true;
    };
    # Without a seed, it waits minutes for a metadata service.
    services.cloud-init.enable = lib.mkForce false;
    # systemd's default, which the test framework raises to 300.
    boot.initrd.systemd.settings.Manager.DefaultDeviceTimeoutSec = lib.mkForce 90;
  };

  testScript =
    { nodes, ... }:
    let
      inherit (nodes.node) image system;
      inherit (import ../modules/volumes.nix { inherit lib; }) name volumes;
      store = "${system.build.intermediateImage}/${image.baseName}";
      paths = lib.listToAttrs (map ({ path, ... }: lib.nameValuePair path (name path)) volumes);
    in
    ''
      import json

      ${fromImage.mounts}

      VOLUMES = json.loads('${builtins.toJSON paths}')

      with subtest("install"):
          installer.wait_for_unit("multi-user.target")
          installer.succeed("head -c 32 /dev/urandom | base64 --wrap=0 > /run/fok-disk-key")
          installer.succeed("${system.build.formatScript} >&2")
          for disk in ["vda", "vdb"]:
              installer.succeed(
                  f"mkdir -p /mnt && mount /dev/{disk}1 /mnt",
                  "install -D ${system.build.uki}/${system.boot.loader.ukiFile} /mnt${image.repart.verityStore.ukiPath}",
                  "umount /mnt",
              )
          for volume in ["store", "store-verity"]:
              installer.succeed(f"dd if=${store}.{volume}.raw of=/dev/fok/{volume} bs=4M conv=fsync")
          installer.succeed(
              "systemd-cryptenroll --unlock-key-file=/run/fok-disk-key --tpm2-device=auto"
              " --tpm2-pcrs= --wipe-slot=password /dev/md/fok >&2"
          )
          installer.shutdown()

      # The same server: its disks, and its TPM.
      node.state_dir = installer.state_dir
      (node.state_dir / "${nodes.installer.system.name}-swtpm").rename(
          node.state_dir / "${system.name}-swtpm"
      )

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

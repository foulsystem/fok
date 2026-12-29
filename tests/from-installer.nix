# Installs a bare metal node on the disks of a test machine, which stands in for
# the installer (M6), then boots the node on the same server. As on OVHcloud,
# the firmware starts iPXE, which starts the node from its disks: iPXE is here on
# a disk of its own, which a test can write again between two boots.
{
  disko,
  lib,
  pkgs,
}:

let
  # Holds iPXE, its script, and what else a test puts there.
  medium = "ipxe.img";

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
  installer = {
    imports = [ server ];
    boot.swraid = {
      enable = true;
      mdadmConf = "PROGRAM /run/current-system/sw/bin/true";
    };
  };

  node = {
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
      qemu.options = [
        "-drive file=${medium},format=raw,if=none,id=ipxe"
        "-device virtio-blk-pci,drive=ipxe,bootindex=0"
      ];
    };
    # Without a seed, it waits minutes for a metadata service.
    services.cloud-init.enable = lib.mkForce false;
    # systemd's default, which the test framework raises to 300.
    boot.initrd.systemd.settings.Manager.DefaultDeviceTimeoutSec = lib.mkForce 90;
  };

  # Python statements that install the node, and functions on the two machines.
  install =
    nodes:
    let
      inherit (nodes.node) image system;
      store = "${system.build.intermediateImage}/${image.baseName}";
    in
    ''
      import json
      import subprocess

      # Named after the system, which the node has no name for.
      TPM = {
          "installer": "${nodes.installer.system.name}-swtpm",
          "node": "${system.name}-swtpm",
      }

      def switch(old, new):
          """Stops a machine and starts the other: the same disks, the same TPM."""
          old.shutdown()
          (old.state_dir / TPM[old.name]).rename(new.state_dir / TPM[new.name])
          new.start()

      node.state_dir = installer.state_dir

      # Only our disks hold the second file: it tells them from iPXE's.
      FROM_DISK = r"sanboot --drive 0 --filename ${
        lib.replaceStrings [ "/" ] [ "\\" ] image.repart.verityStore.ukiPath
      } --extra \loader\boot-secret-mixin"

      def write_medium(script, files={}):
          """Writes the disk the firmware starts iPXE from."""
          path = node.state_dir / "${medium}"
          path.unlink(missing_ok=True)
          (node.state_dir / "autoexec.ipxe").write_text(f"#!ipxe\n{script}\n")

          def mtools(tool, *arguments):
              subprocess.run([f"${pkgs.mtools}/bin/{tool}", "-i", str(path), *arguments], check=True)

          # 512 MiB, in sectors.
          mtools("mformat", "-C", "-F", "-T", str(1024 * 1024), "::")
          mtools("mmd", "::/EFI", "::/EFI/BOOT")
          contents = {
              "/EFI/BOOT/BOOT${lib.toUpper pkgs.stdenv.hostPlatform.efiArch}.EFI": "${pkgs.ipxe}/ipxe.efi",
              "/autoexec.ipxe": str(node.state_dir / "autoexec.ipxe"),
              **files,
          }
          for target, source in contents.items():
              mtools("mcopy", source, f"::{target}")

      write_medium(FROM_DISK)

      with subtest("install"):
          installer.wait_for_unit("multi-user.target")
          installer.succeed("head -c 32 /dev/urandom | base64 --wrap=0 > /run/fok-disk-key")
          installer.succeed("${system.build.formatScript} >&2")
          # What the stub makes its secret from: PCR 9 is the same from each disk.
          installer.succeed("head -c 32 /dev/urandom > /run/boot-secret-mixin")
          for disk in ["vda", "vdb"]:
              installer.succeed(
                  f"mkdir -p /mnt && mount /dev/{disk}1 /mnt",
                  "install -D ${system.build.uki}/${system.boot.loader.ukiFile} /mnt${image.repart.verityStore.ukiPath}",
                  "install -D /run/boot-secret-mixin /mnt/loader/boot-secret-mixin",
                  "umount /mnt",
              )
          for volume in ["store", "store-verity"]:
              installer.succeed(f"dd if=${store}.{volume}.raw of=/dev/fok/{volume} bs=4M conv=fsync")
          installer.succeed(
              "systemd-cryptenroll --unlock-key-file=/run/fok-disk-key --tpm2-device=auto"
              " --tpm2-pcrs= --wipe-slot=password /dev/md/fok >&2"
          )

      def check_sealed():
          """The disk has one key, for this system, before any disk is open."""
          node.succeed("test -e /var/lib/fok/disk-key-sealed")
          header = json.loads(node.succeed("cryptsetup luksDump --dump-json-metadata /dev/md/fok"))
          tokens = list(header["tokens"].values())
          assert len(header["keyslots"]) == len(tokens) == 1, header
          assert tokens[0]["tpm2-pcrs"] == [4, 9, 15], tokens
          print(node.succeed("grep . /sys/class/tpm/tpm0/pcr-sha256/{4,9,15}"))
    '';
}

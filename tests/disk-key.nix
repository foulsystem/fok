# The TPM gives the key of the disk to the node that first booted, and to no
# other system (D8).
{
  disko,
  lib,
  pkgs,
  ...
}:

let
  fromInstaller = import ./from-installer.nix { inherit disko lib pkgs; };
in
{
  name = "disk-key";

  nodes = {
    installer = {
      imports = [ fromInstaller.installer ];
      environment.systemPackages = [
        pkgs.cryptsetup
        pkgs.e2fsprogs
      ];
      # An attached volume.
      virtualisation.emptyDiskImages = [ 1024 ];
    };
    node = {
      imports = [ fromInstaller.node ];
      virtualisation.emptyDiskImages = [ 1024 ];
    };
  };

  testScript =
    { nodes, ... }:
    let
      inherit (nodes.node) boot image system;
      node = "${system.build.uki}/${system.boot.loader.ukiFile}";
      commandLine = "init=${system.build.toplevel}/init ${toString boot.kernelParams}";

      # The node's image with a longer command line.
      variant =
        name: more:
        pkgs.runCommand "${name}.efi" { } ''
          ${pkgs.buildPackages.systemdUkify}/lib/systemd/ukify build \
            --config=${boot.uki.configFile} --cmdline="${commandLine} ${more}" --output=$out
        '';

      moreInitrd = pkgs.runCommand "more-initrd" { nativeBuildInputs = [ pkgs.cpio ]; } ''
        echo added > added
        echo added | cpio --create --format=newc > $out
      '';
    in
    ''
      from datetime import timedelta

      ${fromInstaller.install nodes}

      # What systemd says when the TPM does not give the key: at boot, and to a
      # command.
      CLOSED = "falling back to traditional unlocking"
      REFUSED = "TPM policy does not match current system state"

      def check_opens():
          node.wait_for_unit("multi-user.target")
          check_sealed()

      def check_refused(reason):
          """The node panics for that reason: the virtual machine stops where a
          real one reboots."""
          node.wait_for_shutdown(timeout=timedelta(minutes=5))
          log = node.get_console_log()
          assert reason in log and "Kernel panic" in log, f"not in the log: {reason}"

      with subtest("a node does not run from a disk whose key was not measured"):
          # Before the first boot, the disk opens for any system.
          write_medium(
              r"sanboot --drive 0 --filename \other.efi",
              {"/other.efi": "${variant "unmeasured" "systemd.tpm2_measured_os=0"}"},
          )
          switch(installer, node)
          check_refused("The key of the disk was not measured into PCR 15")

      with subtest("the first boot binds the key to the node"):
          write_medium(FROM_DISK)
          node.start()
          check_opens()

      with subtest("the disk opens after a reboot, and its key stays out of reach"):
          node.shutdown()
          node.start()
          check_opens()
          # What an attacker's root would try once it runs in place of ours.
          output = node.fail(
              "/run/current-system/systemd/bin/systemd-cryptsetup attach again /dev/md/fok -"
              " tpm2-device=auto,headless 2>&1"
          )
          assert REFUSED in output, output

      with subtest("a credential encrypted with an empty key is refused"):
          output = node.fail(
              "echo secret | systemd-creds encrypt --with-key=null --name=added - -"
              " | systemd-creds decrypt --name=added - - 2>&1"
          )
          assert "systemd.credentials_boot_policy=strict refuses it" in output, output

      with subtest("the disk opens from the other disk's files"):
          node.succeed("mkdir -p /run/esp && mount /dev/vda1 /run/esp")
          node.succeed("rm /run/esp${image.repart.verityStore.ukiPath} && umount /run/esp")
          node.shutdown()
          node.start()
          check_opens()

      with subtest("another image does not open the disk"):
          node.shutdown()
          write_medium(
              r"sanboot --drive 0 --filename \other.efi",
              {"/other.efi": "${variant "other" "fok.release=other"}"},
          )
          node.start()
          check_refused(CLOSED)

      # iPXE gives the program it starts the name of the file, then the words
      # that follow, as a command line. The first word of ours is the name here.
      NAME, _, REST = "${commandLine}".partition(" ")
      FETCH = f"imgfetch --name {NAME} file:/fok.efi"

      with subtest("a command line from an iPXE script does not open the disk"):
          write_medium(
              f"{FETCH}\nboot {NAME} {REST} systemd.log_level=info",
              {"/fok.efi": "${node}"},
          )
          node.start()
          check_refused(CLOSED)

      with subtest("an initrd from an iPXE script does not open the disk"):
          write_medium(
              f"{FETCH}\nimgfetch file:/more\nboot {NAME} {REST}",
              {"/fok.efi": "${node}", "/more": "${moreInitrd}"},
          )
          node.start()
          check_refused(CLOSED)

      with subtest("a file added next to the image does not open the disk"):
          write_medium(FROM_DISK)
          node.start()
          check_opens()
          credential = "/run/esp/loader/credentials/added.cred"
          node.succeed("mkdir -p /run/esp && mount /dev/vdb1 /run/esp")
          node.succeed(f"mkdir -p $(dirname {credential}) && echo added > {credential}")
          node.succeed("umount /run/esp")
          node.shutdown()
          node.start()
          check_refused(CLOSED)

      with subtest("the installer does not open the disk"):
          switch(node, installer)
          installer.wait_for_unit("multi-user.target")
          installer.wait_until_succeeds("test -e /dev/md/fok", timeout=60)
          output = installer.fail(
              "/run/current-system/systemd/bin/systemd-cryptsetup attach fok-crypt /dev/md/fok -"
              " tpm2-device=auto,headless 2>&1"
          )
          assert REFUSED in output, output
          installer.succeed("mkdir -p /mnt && mount /dev/vdb1 /mnt")
          installer.succeed("rm -r /mnt/loader/credentials && umount /mnt")

      with subtest("nobody can give the passphrase of a disk made by someone else"):
          installer.succeed(
              "cryptsetup luksHeaderBackup /dev/md/fok --header-backup-file /tmp/shared/header",
              "echo known | cryptsetup luksFormat --batch-mode --pbkdf=pbkdf2"
              " --uuid=$(cryptsetup luksUUID /dev/md/fok) /dev/md/fok -",
          )
          switch(installer, node)
          check_refused("Password querying disabled via 'headless' option")

      with subtest("the node ignores the volumes of an attached disk"):
          switch(node, installer)
          installer.wait_for_unit("multi-user.target")
          installer.wait_until_succeeds("test -e /dev/md/fok", timeout=60)
          installer.succeed(
              "cryptsetup luksHeaderRestore --batch-mode /dev/md/fok"
              " --header-backup-file /tmp/shared/header",
              "vgcreate fok /dev/vdc && lvcreate --yes --name root --size 512M fok",
              "mkfs.ext4 -q /dev/fok/root",
          )
          switch(installer, node)
          check_opens()
          groups = node.succeed("vgs --noheadings --options pv_name").split()
          assert groups == ["/dev/mapper/fok-crypt"], groups
    '';
}

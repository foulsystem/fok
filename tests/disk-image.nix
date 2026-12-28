# The signed disk image boots by itself: its store is under dm-verity, and the
# first boot grows the root and creates the other partitions before mounting
# them. No program runs from what it can write to, but for the listed exceptions
# (D41). A corrupted store panics it, and the panic's log survives (D36).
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
    # systemd's default, which the test framework raises to 300: how long an
    # initrd waits for a store that does not open.
    boot.initrd.systemd.settings.Manager.DefaultDeviceTimeoutSec = lib.mkForce 90;
  };

  testScript =
    { nodes, ... }:
    let
      inherit (nodes.machine.virtualisation.qemu) package;
    in
    ''
      import json
      import subprocess
      from datetime import timedelta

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

      with subtest("a corrupted store panics, and so does an initrd that fails"):
          with open("${nodes.machine.system.build.image}/repart-output.json") as report:
              offsets = {partition["label"]: partition["offset"] for partition in json.load(report)}
          disk = str(machine.state_dir / "disk.qcow2")

          def snapshot(action):
              subprocess.run(["${package}/bin/qemu-img", "snapshot", action, "good", disk], check=True)

          def panics(label):
              """The machine reboots when the first byte of a partition is not
              the image's; the test's virtual machine then stops."""
              write = f"write -P 0xff {offsets[label]} 1"
              subprocess.run(["${package}/bin/qemu-io", "-c", write, disk], check=True)
              machine.start()
              machine.wait_for_shutdown(timeout=timedelta(minutes=5))
              snapshot("-a")

          machine.shutdown()
          snapshot("-c")
          # The kernel finds the store's first block changed.
          panics("store")
          # The hash tree has lost its signature: the store is never opened.
          panics("store-verity")

      with subtest("the logs of both panics are in the journal"):
          machine.start()
          check()
          logs = machine.succeed(
              "journalctl --boot --all --output=cat --output-fields=FILE SYSLOG_IDENTIFIER=systemd-pstore"
          )
          for reason in ["dm-verity device corrupted", "sysrq triggered crash"]:
              assert f"Kernel panic - not syncing: {reason}" in logs, (reason, logs)
    '';
}

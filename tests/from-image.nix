# Boots a test node from its own disk image, through the firmware, as a virtual
# machine of a cloud does.
rec {
  module =
    { lib, ... }:
    {
      imports = [ ../modules/disk-image.nix ];
      virtualisation = {
        diskImage = "./disk.qcow2";
        directBoot.enable = false;
        # The image's own, not the test framework's.
        fileSystems = lib.mkVMOverride { };
        mountHostNixStore = false;
        useEFIBoot = true;
      };
    };

  # Python functions on where programs run from
  # (docs/HARDENING.md#executable-mounts).
  mounts = ''
    def check_mounts(machine, expected, containers=()):
        """The writable mounts programs run from are the expected ones, those
        below them, and those of containers."""
        mounts = [
            line.split()
            for line in machine.succeed(
                "findmnt --kernel --list --noheadings --output TARGET,FSTYPE,OPTIONS"
            ).splitlines()
        ]
        elsewhere = tuple(f"{path}/" for path in [*expected, *containers])
        found = {
            target
            for target, fstype, options in mounts
            # Neither holds a file.
            if fstype not in ["autofs", "nsfs"]
            and not {"ro", "noexec"} & set(options.split(","))
            and not target.startswith(elsewhere)
        }
        assert found == expected, (found ^ expected, mounts)

    def check_programs(machine, runs, refused):
        """A program copied to each directory runs, or is refused."""
        for path in [*runs, *refused]:
            # coreutils is one program that acts by its file's name.
            program = f"{path}/true"
            status, output = machine.execute(
                f"cp /run/current-system/sw/bin/true {program} || exit 1;"
                f" {program} 2>&1; status=$?; rm {program}; exit $status"
            )
            assert status == (0 if path in runs else 126), (path, status, output)
  '';

  # Python statement that creates the disk of a node, before its first start,
  # of the smallest size supported (docs/ARCHITECTURE.md#disk-layout).
  createDisk = name: node: createDiskFrom node.system.build.image name node;

  # The same, from another build of that node's image.
  createDiskFrom =
    image: name: node:
    ''subprocess.run(["${node.virtualisation.qemu.package}/bin/qemu-img", "create", "-f", "qcow2", "-F", "raw", "-b", "${image}/${node.image.filePath}", str(${name}.state_dir / "disk.qcow2"), "32G"], check=True)'';
}

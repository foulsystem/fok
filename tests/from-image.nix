# Boots a test node from its own disk image, through the firmware, as a virtual
# machine of a cloud does.
{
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

  # Python statement that creates the disk of a node, before its first start.
  createDisk =
    name: node:
    ''subprocess.run(["${node.virtualisation.qemu.package}/bin/qemu-img", "create", "-f", "qcow2", "-F", "raw", "-b", "${node.system.build.image}/${node.image.filePath}", str(${name}.state_dir / "disk.qcow2"), "40G"], check=True)'';
}

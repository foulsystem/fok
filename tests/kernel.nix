# The node boots our kernel, which loads the modules of its own system and no
# other (D17).
{ lib, ... }:

let
  stray =
    {
      stdenv,
      writeText,
      kernel,
      kernelModuleMakeFlags,
      signed,
    }:
    stdenv.mkDerivation {
      pname = "stray-module";
      inherit (kernel) version;

      dontUnpack = true;
      preBuild = ''
        cp ${writeText "stray.c" ''
          #include <linux/module.h>
          static int __init stray_init(void) { return 0; }
          static void __exit stray_exit(void) { }
          module_init(stray_init);
          module_exit(stray_exit);
          MODULE_DESCRIPTION("module outside of the system");
          MODULE_LICENSE("GPL");
        ''} stray.c
        echo 'obj-m = stray.o' > Kbuild
      '';

      nativeBuildInputs = kernel.moduleBuildDependencies;
      makeFlags = [
        "-C"
        "${kernel.dev}/lib/modules/${kernel.modDirVersion}/build"
        "M=$(PWD)"
        "INSTALL_MOD_PATH=${placeholder "out"}"
      ]
      ++ kernelModuleMakeFlags
      # Replaces nixpkgs' signing command.
      ++ lib.optional (!signed) "cmd_sign=:";
      installTargets = [ "modules_install" ];

      strictDeps = true;
      __structuredAttrs = true;
    };
in
{
  name = "kernel";

  nodes.machine =
    { config, ... }:
    {
      imports = [ ../modules/node.nix ];
      # Without a seed, it waits minutes for a metadata service.
      services.cloud-init.enable = lib.mkForce false;

      environment.etc =
        lib.mapAttrs'
          (
            name: signed:
            lib.nameValuePair "stray/${name}" {
              source = config.boot.kernelPackages.callPackage stray { inherit signed; };
            }
          )
          {
            signed = true;
            unsigned = false;
          };
    };

  testScript = ''
    import re

    FILESYSTEMS = {
        "9p", "autofs", "bpf", "ceph", "cgroup", "cgroup2", "configfs", "devpts", "devtmpfs",
        "efivarfs", "erofs", "ext2", "ext3", "ext4", "fuse", "fuseblk", "fusectl", "hugetlbfs",
        "iso9660", "mqueue", "nfs", "nfs4", "overlay", "pipefs", "proc", "pstore", "ramfs",
        "rpc_pipefs", "securityfs", "sockfs", "sysfs", "tmpfs", "tracefs", "vfat", "virtiofs", "xfs",
    }
    # By their numbers in `include/linux/socket.h`.
    FAMILIES = {15: "key", 17: "packet", 24: "pppox", 28: "mpls", 38: "alg", 40: "vsock", 42: "qipcrtr"}

    machine.wait_for_unit("multi-user.target")

    with subtest("the kernel is locked down, without IPv6 or debugfs"):
        machine.succeed("grep -qF '[integrity]' /sys/kernel/security/lockdown")
        machine.succeed("grep -qx Y /sys/module/module/parameters/sig_enforce")
        machine.fail("test -e /proc/sys/net/ipv6")
        machine.fail("grep -q debugfs /proc/mounts")
        failed = machine.succeed("systemctl --failed --no-legend --plain").strip()
        assert failed == "", failed

    with subtest("the security modules are those of `lsm=`, in its order"):
        # The kernel adds lockdown, capabilities and IMA by itself.
        lsm = machine.succeed("cat /sys/kernel/security/lsm")
        assert lsm == "lockdown,capability,ipe,landlock,yama,apparmor,bpf,ima", lsm

    with subtest("a module of the system loads"):
        machine.succeed("modprobe wireguard")

    def refuses(name, reason):
        module = machine.succeed(f"find -L /etc/stray/{name} -name stray.ko -o -name stray.ko.xz").strip()
        assert module != "", name
        machine.fail(f"insmod {module}")
        machine.succeed(f"dmesg | grep -F 'Loading of {reason} is rejected'")

    with subtest("a module of another system is refused, signed or not"):
        refuses("signed", "module with unavailable key")
        refuses("unsigned", "unsigned module")

    with subtest("legacy iptables tables do not exist"):
        machine.fail("modprobe ip_tables")

    with subtest("the modules CIS names are not built, and modprobe refuses them"):
        for name in [
            "atm", "can", "cramfs", "dccp", "firewire-core", "freevxfs", "hfs", "hfsplus",
            "jffs2", "rds", "sctp", "squashfs", "tipc", "udf", "usb-storage",
        ]:
            machine.fail(f"modinfo {name}")
            machine.succeed(f"grep -Fx 'install {name} /bin/false' /etc/modprobe.d/nixos.conf")
            machine.succeed(f"grep -Fx 'blacklist {name}' /etc/modprobe.d/nixos.conf")
        machine.fail("modinfo cfg80211")
        machine.fail("modinfo bluetooth")
        machine.fail("systemctl cat bluetooth.service")

    with subtest("qrtr is built, and modprobe refuses it"):
        machine.succeed("modinfo qrtr")
        machine.fail("modprobe qrtr")
        machine.fail("grep -qw qrtr /proc/modules")

    with subtest("no filesystem and no socket family but the kept ones"):
        # What the kernel loads when a process mounts a filesystem or opens a
        # socket: the aliases `fs-<name>` and `net-pf-<family>` of its modules.
        modules = "/run/booted-system/kernel-modules/lib/modules/*"
        aliases = re.findall(
            r"(?:^alias |\.alias=)(\S+)",
            machine.succeed(f"cat {modules}/modules.alias; tr '\\0' '\\n' < {modules}/modules.builtin.modinfo"),
            re.MULTILINE,
        )
        registered = {line.split()[-1] for line in machine.succeed("cat /proc/filesystems").splitlines()}
        filesystems = registered | {alias[3:] for alias in aliases if alias.startswith("fs-")}
        families = {int(alias[7:]) for alias in aliases if re.fullmatch(r"net-pf-\d+", alias)}
        # Built on amd64 for RAS_CEC, but `debugfs=off` keeps the kernel from
        # registering it: nothing can mount it.
        assert "debugfs" not in registered
        filesystems.discard("debugfs")
        assert filesystems == FILESYSTEMS, sorted(filesystems ^ FILESYSTEMS)
        assert families == set(FAMILIES), sorted(families ^ set(FAMILIES))
  '';
}

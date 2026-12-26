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
  '';
}

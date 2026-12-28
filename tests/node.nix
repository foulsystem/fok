# cloud-init's changes to users and /etc work on the perlless system and
# survive a reboot (D35).
{ pkgs, ... }:

let
  inherit (import "${pkgs.path}/nixos/tests/ssh-keys.nix" pkgs)
    snakeOilPrivateKey
    snakeOilPublicKey
    ;

  userData = pkgs.writeText "user-data" ''
    #cloud-config
    users:
      - name: operator
        shell: /run/current-system/sw/bin/bash
        sudo: ALL=(ALL) NOPASSWD:ALL
        ssh_authorized_keys:
          - ${snakeOilPublicKey}
    write_files:
      - path: /etc/kubernetes/seed
        permissions: "0600"
        content: from cloud-init
    runcmd:
      - echo ran >> /var/lib/runcmd
      - cat /proc/self/attr/current > /var/lib/runcmd-profile
  '';

  metaData = pkgs.writeText "meta-data" ''
    instance-id: test-1
    local-hostname: seeded
  '';

  seed = pkgs.runCommand "seed.iso" { nativeBuildInputs = [ pkgs.cdrkit ]; } ''
    cp ${userData} user-data
    cp ${metaData} meta-data
    genisoimage -volid cidata -joliet -rock -o $out user-data meta-data
  '';
in
{
  name = "node";

  nodes.machine = {
    imports = [ ../modules/node.nix ];
    virtualisation.qemu.options = [ "-cdrom ${seed}" ];
  };

  testScript = ''
    import re

    ${import ./apparmor.nix}

    def check():
        machine.wait_for_unit("multi-user.target")
        machine.wait_for_unit("cloud-final.service")
        machine.succeed("findmnt --kernel --type overlay /etc")
        machine.succeed("grep -qx 'from cloud-init' /etc/kubernetes/seed")
        machine.succeed("stat --format %a /etc/kubernetes/seed | grep -qx 600")
        machine.succeed("hostname | grep -qx seeded")
        machine.wait_for_open_port(22)
        machine.succeed("install -m 600 ${snakeOilPrivateKey} /root/key")
        ssh = (
            "ssh -i /root/key -o StrictHostKeyChecking=no -o UserKnownHostsFile=/dev/null"
            " operator@localhost "
        )
        machine.succeed(ssh + "sudo -n id -u | grep -qx 0")
        # `/proc` shows a user its own processes only.
        users = machine.succeed(ssh + "ps -e -o user= | sort -u")
        assert users.split() == ["operator"], users
        # Once per instance, not once per boot.
        machine.succeed("grep -c ran /var/lib/runcmd | grep -qx 1")
        served = machine.succeed("ssh-keyscan -t ed25519 localhost | cut -d ' ' -f 2,3")
        assert served.strip(), "no host key"
        # A type only cloud-init makes: the host keys are sshd-keygen's alone.
        machine.fail("test -e /etc/ssh/ssh_host_ecdsa_key")
        failed = machine.succeed("systemctl --failed --no-legend --plain").strip()
        assert failed == "", failed
        machine.succeed("grep -qxF 'cloud-init (enforce)' /var/lib/runcmd-profile")
        check_apparmor(machine, ["sshd"])
        return served

    with subtest("first boot"):
        host_key = check()
        uid = machine.succeed("id -u operator")

    with subtest("after a reboot"):
        machine.shutdown()
        machine.start()
        assert check() == host_key, "the SSH host key changed"
        assert machine.succeed("id -u operator") == uid
  '';
}

# Temporary: does ssh reading the driver's console lose the driver's replies?
{ pkgs, stdin }:
{
  name = "hang";
  nodes.machine = {
    imports = [ ../modules/node.nix ];
    users.users.root.hashedPasswordFile = null;
    users.users.operator = {
      isNormalUser = true;
      openssh.authorizedKeys.keys = [
        (import "${pkgs.path}/nixos/tests/ssh-keys.nix" pkgs).snakeOilPublicKey
      ];
    };
  };
  testScript = ''
    import signal
    import time


    def hung(*_):
        raise Exception("no reply after 60 seconds")


    signal.signal(signal.SIGALRM, hung)
    machine.wait_for_unit("multi-user.target")
    machine.wait_for_open_port(22)
    machine.succeed("install -m 600 ${(import "${pkgs.path}/nixos/tests/ssh-keys.nix" pkgs).snakeOilPrivateKey} /root/key")
    ssh = (
        "ssh -i /root/key -o StrictHostKeyChecking=no -o UserKnownHostsFile=/dev/null"
        " operator@localhost umask ${stdin}"
    )
    end = time.monotonic() + 25 * 60
    count = 0
    while time.monotonic() < end:
        signal.alarm(60)
        machine.succeed(ssh)
        signal.alarm(0)
        count += 1
    print(f"HANG-TEST: {count} commands, every reply received")
  '';
}

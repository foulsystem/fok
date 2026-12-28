# What every node has, whatever its platform and Kubernetes minor
# (docs/ARCHITECTURE.md#systems).
{ lib, modulesPath, ... }:

{
  imports = [
    ./apparmor.nix
    ./audit.nix
    ./cis.nix
    ./hardening.nix
    ./kernel.nix
    "${modulesPath}/profiles/minimal.nix"
    "${modulesPath}/profiles/perlless.nix"
  ];

  system.stateVersion = "26.11";
  system.image.id = "fok";

  # A node is replaced, never rebuilt.
  nix.enable = false;
  system.switch.enable = false;

  # Replaces the perlless profile's "perl", which also matches AppArmor's
  # text file abstractions-perl. The compiler's runtime libraries (gcc-*-lib,
  # gcc-*-libgcc) stay allowed.
  system.forbiddenDependenciesRegexes = lib.mkForce [
    "-perl[0-9.]*-"
    "-nix-[0-9]"
    "-gcc-[0-9.]*$"
    "-gcc-wrapper-"
  ];

  # cloud-init adds users and writes under /etc on first boot (D35).
  system.etc.overlay.mutable = true;
  users.mutableUsers = true;

  # cloud-init names the machine, from its metadata.
  networking.hostName = "";

  networking.useNetworkd = true;
  # Cilium's, which networkd would remove when it restarts.
  systemd.network.config.networkConfig = {
    ManageForeignNextHops = false;
    ManageForeignRoutes = false;
    ManageForeignRoutingPolicyRules = false;
  };
  services.resolved = {
    enable = true;
    # It would answer on every interface.
    settings.Resolve = {
      LLMNR = false;
      MulticastDNS = false;
    };
  };
  services.chrony.enable = true;

  services.openssh = {
    enable = true;
    settings = {
      KbdInteractiveAuthentication = false;
      PasswordAuthentication = false;
      PermitRootLogin = "no";
    };
  };

  services.cloud-init = {
    enable = true;
    network.enable = true;
    # The host keys are sshd-keygen's, which starts beside cloud-init: those
    # cloud-init would delete are the ones sshd serves, and those it would
    # make fail sshd-keygen, which finds a file it was about to write.
    settings = {
      ssh_deletekeys = false;
      ssh_genkeytypes = [ ];
    };
  };

  # cloud-init runs the user data's commands from a file below the first, and
  # its own temporary programs, udhcpc's script among them, from the second
  # (docs/HARDENING.md#executable-mounts).
  fileSystems =
    lib.genAttrs
      [
        "/var/lib/cloud/instances"
        "/var/tmp/cloud-init"
      ]
      (path: {
        device = path;
        fsType = "none";
        options = [
          "bind"
          "nodev"
          "nosuid"
          "exec"
        ];
      });

  # cloud-init writes the rules of the users it adds there.
  security.sudo.extraConfig = "@includedir /etc/sudoers.d";
}

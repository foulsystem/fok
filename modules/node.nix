# What every node has, whatever its platform and Kubernetes minor
# (docs/ARCHITECTURE.md#systems).
{ lib, modulesPath, ... }:

{
  imports = [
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
  services.resolved.enable = true;
  services.chrony.enable = true;

  services.openssh = {
    enable = true;
    settings = {
      KbdInteractiveAuthentication = false;
      PasswordAuthentication = false;
      PermitRootLogin = "no";
    };
  };

  security.audit.backlogLimit = 8192;
  security.auditd.enable = true;
  security.apparmor.enable = true;

  services.cloud-init = {
    enable = true;
    network.enable = true;
    # No image holds host keys: those it would delete are the ones sshd has
    # just made and serves.
    settings.ssh_deletekeys = false;
  };

  # cloud-init writes the rules of the users it adds there.
  security.sudo.extraConfig = "@includedir /etc/sudoers.d";
}

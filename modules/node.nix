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

  networking.useNetworkd = true;
  services.resolved.enable = true;
  services.chrony.enable = true;

  services.openssh = {
    enable = true;
    settings = {
      PasswordAuthentication = false;
      KbdInteractiveAuthentication = false;
    };
  };

  security.auditd.enable = true;
  security.apparmor.enable = true;

  services.cloud-init = {
    enable = true;
    network.enable = true;
  };

  # cloud-init writes the rules of the users it adds there.
  security.sudo.extraConfig = "@includedir /etc/sudoers.d";
}

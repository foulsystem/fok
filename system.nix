# The system of a node, a virtual machine unless `platform` says otherwise: what
# CI checks, and what a release ships.
{
  pkgs,
  minor ? "1.36",
  platform ? ./modules/disk-image.nix,
  extraPackages ? [ ],
}:

pkgs.nixos {
  imports = [
    ./modules/node.nix
    ./modules/kubernetes.nix
    platform
  ];
  fok.kubernetes = { inherit minor; };
  environment.systemPackages = extraPackages;
}

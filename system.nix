# The system of a virtual machine node: what CI checks, and what a release
# ships.
{
  pkgs,
  minor ? "1.36",
  extraPackages ? [ ],
}:

pkgs.nixos {
  imports = [
    ./modules/node.nix
    ./modules/kubernetes.nix
    ./modules/disk-image.nix
  ];
  fok.kubernetes = { inherit minor; };
  environment.systemPackages = extraPackages;
}

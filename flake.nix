{
  description = "foulsystem on Kubernetes: a minimal NixOS-based distribution for Kubernetes nodes";

  inputs = {
    nixpkgs.url = "github:NixOS/nixpkgs/nixos-26.11";
    disko = {
      url = "github:nix-community/disko/v1.13.0";
      inputs.nixpkgs.follows = "nixpkgs";
    };
  };

  outputs =
    { disko, nixpkgs, ... }:
    let
      inherit (nixpkgs) lib;
      forAllSystems =
        f: lib.genAttrs [ "x86_64-linux" "aarch64-linux" ] (system: f nixpkgs.legacyPackages.${system});
    in
    {
      checks = forAllSystems (
        pkgs:
        import ./tests/nixpkgs.nix { inherit pkgs; }
        // import ./tests/closure.nix { inherit disko pkgs; }
        // {
          bootstrap-data = pkgs.callPackage ./tests/bootstrap-data { };
          attached-disk = pkgs.testers.runNixOSTest ./tests/attached-disk.nix;
          cluster = pkgs.testers.runNixOSTest ./tests/cluster.nix;
          controls = pkgs.callPackage ./tests/controls.nix { };
          disk-image = pkgs.testers.runNixOSTest ./tests/disk-image.nix;
          disk-key = pkgs.testers.runNixOSTest {
            imports = [ ./tests/disk-key.nix ];
            _module.args = { inherit disko; };
          };
          kernel = pkgs.testers.runNixOSTest ./tests/kernel.nix;
          metal = pkgs.testers.runNixOSTest {
            imports = [ ./tests/metal.nix ];
            _module.args = { inherit disko; };
          };
          nix = pkgs.callPackage ./tests/nix.nix { };
          node = pkgs.testers.runNixOSTest ./tests/node.nix;
          scripts = pkgs.callPackage ./tests/scripts.nix { };
        }
      );

      packages = forAllSystems (pkgs: {
        # The disk image of a virtual machine node, unsigned.
        inherit ((import ./system.nix { inherit pkgs; }).config.system.build) image;
      });

      devShells = forAllSystems (pkgs: {
        default = pkgs.mkShellNoCC {
          packages = [
            pkgs.deadnix
            pkgs.nixf-diagnose
            pkgs.nixfmt
            pkgs.nu-lint
            pkgs.nushell
            pkgs.statix
          ];
        };
      });

      # `nix fmt` formats every Nix file of the tree.
      formatter = forAllSystems (pkgs: pkgs.nixfmt-tree);
    };
}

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
    { nixpkgs, ... }:
    let
      inherit (nixpkgs) lib;
      forAllSystems =
        f: lib.genAttrs [ "x86_64-linux" "aarch64-linux" ] (system: f nixpkgs.legacyPackages.${system});
    in
    {
      checks = forAllSystems (
        pkgs:
        import ./tests/nixpkgs.nix { inherit pkgs; }
        // import ./tests/closure.nix { inherit pkgs; }
        // {
          bootstrap-data = pkgs.callPackage ./tests/bootstrap-data { };
          cluster = pkgs.testers.runNixOSTest ./tests/cluster.nix;
          controls = pkgs.callPackage ./tests/controls.nix { };
          disk-image = pkgs.testers.runNixOSTest ./tests/disk-image.nix;
          kernel = pkgs.testers.runNixOSTest ./tests/kernel.nix;
          nix = pkgs.callPackage ./tests/nix.nix { };
          node = pkgs.testers.runNixOSTest ./tests/node.nix;
          hang-console = pkgs.testers.runNixOSTest (
            import ./tests/hang.nix {
              inherit pkgs;
              stdin = "";
            }
          );
          hang-null = pkgs.testers.runNixOSTest (
            import ./tests/hang.nix {
              inherit pkgs;
              stdin = "</dev/null";
            }
          );
          scripts = pkgs.callPackage ./tests/scripts.nix { };
        }
      );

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

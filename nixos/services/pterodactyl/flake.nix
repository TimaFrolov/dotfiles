{
  inputs = {
    nixpkgs.url = "github:nixos/nixpkgs?ref=nixos-unstable";
    systems.url = "github:nix-systems/default-linux";
    flake-parts = {
      url = "github:hercules-ci/flake-parts";
      inputs.nixpkgs-lib.follows = "nixpkgs";
    };

    pterodactyl-wings = {
      url = "github:pterodactyl/wings?ref=v1.13.5";
      inputs.nixpkgs.follows = "nixpkgs";
      inputs.flake-parts.follows = "flake-parts";
    };
    pterodactyl-panel = {
      url = "github:pterodactyl/panel?ref=v1.15.2";
      inputs.nixpkgs.follows = "nixpkgs";
      inputs.systems.follows = "systems";
      inputs.flake-parts.follows = "flake-parts";
    };
  };

  outputs =
    inputs@{
      self,
      systems,
      flake-parts,
      pterodactyl-wings,
      pterodactyl-panel,
      ...
    }:
    flake-parts.lib.mkFlake { inherit inputs; } {
      systems = import systems;
      perSystem =
        { self', pkgs, ... }:
        {
          packages = {
            wings = pkgs.buildGo126Module {
              pname = "pterodactyl-wings";
              version = "1.13.5";
              src = pterodactyl-wings;
              vendorHash = "sha256-98hvLcpcsZqC0DQ8JQ+xQ/OmvQ2fvO7neSBf3NHLlZw=";

              meta.mainProgram = "wings";
            };
            panel-assets = pkgs.callPackage ./panel-assets.nix {
              src = pterodactyl-panel;
              version = "1.15.2";
            };
            panel-unwrapped = pkgs.callPackage ./panel-unwrapped.nix {
              inherit (self'.packages) panel-assets;
              inherit (self'.packages.panel-assets) version;
              php = pkgs.php83.withExtensions (e: e.enabled);
              src = pterodactyl-panel;
            };
            panel = pkgs.callPackage ./panel.nix {
              inherit (self'.packages) panel-unwrapped;
            };
          };

          formatter = pkgs.nixfmt-tree;
        };

      flake = {
        nixosModules.panel = import ./modules/panel.nix self;

        nixosModules.wings = import ./modules/wings.nix self;
      };
    };
}

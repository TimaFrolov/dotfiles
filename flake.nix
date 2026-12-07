{
  nixConfig = {
    extra-experimental-features = [ "pipe-operators" ];
    extra-substituters = [
      "https://cache.nixos-cuda.org"
      "http://desktop.timafrolov.me:5000"
    ];
    extra-trusted-public-keys = [
      "cache.nixos-cuda.org:74DUi4Ye579gUqzH4ziL9IyiJBlDpMRn9MBN8oNan9M="
      "desktop.timafrolov.me:9PDPi2IcJs15pae+EfPsZsLqz0kitJNhO4UOp861p7g="
    ];
  };

  inputs = {
    # Base
    nixpkgs.url = "github:nixos/nixpkgs?ref=nixos-unstable";
    systems.url = "github:nix-systems/default-linux";
    flake-parts = {
      url = "github:hercules-ci/flake-parts";
      inputs.nixpkgs-lib.follows = "nixpkgs";
    };

    # nixpkgs patches
    nixpkgs-patcher.url = "github:gepbird/nixpkgs-patcher";
    nixpkgs-patch-jvb-fix = {
      url = "https://github.com/NixOS/nixpkgs/pull/589904.diff";
      flake = false;
    };
    nixpkgs-patch-discord-updater = {
      url = "https://github.com/NixOS/nixpkgs/pull/596428.diff";
      flake = false;
    };

    # Home manager, development inputs, GUI packages
    home-manager = {
      url = "github:nix-community/home-manager";
      inputs.nixpkgs.follows = "nixpkgs";
    };
    nixvim = {
      url = "github:nix-community/nixvim";
      inputs.nixpkgs.follows = "nixpkgs";
      inputs.systems.follows = "systems";
      inputs.flake-parts.follows = "flake-parts";
    };
    catppuccin = {
      url = "github:catppuccin/nix";
      inputs.nixpkgs.follows = "nixpkgs";
    };
    jail-nix.url = "sourcehut:~timafrolov/jail.nix";
    ## Custom locale
    en_RU = {
      url = "github:timafrolov/en_ru";
      inputs.nixpkgs.follows = "nixpkgs";
      inputs.home-manager.follows = "home-manager";
    };

    # Secret management
    agenix = {
      url = "github:ryantm/agenix";
      inputs.nixpkgs.follows = "nixpkgs";
    };
    self.submodules = true;
    secrets = {
      url = ./secrets;
      flake = false;
    };
  };

  outputs =
    inputs@{
      self,
      nixpkgs,
      nixpkgs-patcher,
      systems,
      flake-parts,
      home-manager,
      en_RU,
      jail-nix,
      nixvim,
      agenix,
      ...
    }:
    let
      inherit (nixpkgs) lib;
      mylib = import ./nixos/lib inputs;
      nixpkgs-patched = system: nixpkgs-patcher.lib.patchNixpkgs { inherit inputs system; };
      nixpkgs-modules = [
        {
          nixpkgs.overlays = [
            agenix.overlays.default
            (final: prev: {
              nv-sources = import ./_sources/generated.nix {
                inherit (final)
                  fetchgit
                  fetchurl
                  fetchFromGitHub
                  dockerTools
                  ;
              };
            })
          ];
        }
        ./nixos/package/options.nix
      ];
      home-modules = { username }: [
        ((import ./nixos/home.nix) { inherit username; })
        en_RU.homeModules.default
        nixvim.homeModules.default
        ({ pkgs, ... }: {
          programs.nixvim.nixpkgs.source = nixpkgs-patched pkgs.stdenv.hostPlatform.system;
        })
      ];
      common-modules =
        { users }:
        nixpkgs-modules
        ++ [
          home-manager.nixosModules.home-manager
          {
            home-manager.useGlobalPkgs = true;
            home-manager.useUserPackages = true;
            home-manager.extraSpecialArgs = { inherit mylib inputs; };
            home-manager.users = lib.genAttrs users (username: {
              imports = home-modules { inherit username; };
            });
          }
          en_RU.nixosModules.default
          (
            { config, ... }:
            let
              cudaFilter = lib.const (
                if (config.hardware.nvidia.enabled) then
                  lib.id
                else
                  lib.filter (s: isNull (builtins.match ".*cuda.*" s))
              );
            in
            {
              nix.settings = lib.mapAttrs cudaFilter {
                inherit ((import "${self}/flake.nix").nixConfig) extra-substituters extra-trusted-public-keys;

              };
            }
          )
        ];
      nixosSystem =
        attrs:
        nixpkgs-patcher.lib.nixosSystem (
          {
            specialArgs = { inherit inputs; };
            nixpkgsPatcher.inputs = inputs;
          }
          // attrs
        );
    in
    flake-parts.lib.mkFlake { inherit inputs; } {
      systems = import systems;
      flake = {
        nixosConfigurations = {
          "yoga" = nixosSystem {
            modules = [
              ./nixos/config/lenovo-yoga/configuration.nix
            ]
            ++ common-modules {
              users = [
                "tima"
                "fima"
              ];
            };
          };

          "desktop" = nixosSystem {
            modules = [ ./nixos/config/desktop/configuration.nix ] ++ common-modules { users = [ "tima" ]; };
          };

          "NB-9472" = nixosSystem {
            modules = [ ./nixos/config/kvadra/configuration.nix ] ++ common-modules { users = [ "tima" ]; };
          };

          "orangepi" = nixosSystem {
            modules = [ ./nixos/config/orangepi/configuration.nix ] ++ common-modules { users = [ "tima" ]; };
          };
        };

        homeConfigurations = {
          tima =
            let
              system = "x86_64-linux";
            in
            home-manager.lib.homeManagerConfiguration {
              pkgs = import (nixpkgs-patched system) { inherit system; };
              extraSpecialArgs = {
                inherit mylib inputs;
                osConfig = { };
              };
              modules = nixpkgs-modules ++ home-modules { username = "tima"; };
            };
        };

      };
      perSystem = { self', pkgs, ... }: {
        formatter = pkgs.nixfmt-tree;

        checks = {
          nixf-diagnose =
            pkgs.runCommand "nixf-diagnose-check" { nativeBuildInputs = [ pkgs.nixf-diagnose ]; }
              ''
                set -euo pipefail
                find "${./.}" -path "${./.}/_sources" -prune -or -name '*.nix' -exec nixf-diagnose {} +
                touch "$out"
              '';
          nixfmt = pkgs.runCommand "nixfmt-check" { nativeBuildInputs = [ self'.formatter ]; } ''
            set -euo pipefail
            cp -r "${./.}" work
            chmod -R u+w work
            rm -rf work/_sources
            treefmt --ci --tree-root "$PWD/work"
            touch "$out"
          '';
        }
        // lib.mapAttrs' (
          name: home: lib.nameValuePair "home-${name}" home.activationPackage
        ) self.homeConfigurations;
      };
    };
}

{ nixpkgs, jail-nix, ... }:
let
  inherit (nixpkgs) lib;
in
lib.fix (mylib: {
  importDir =
    dir:
    lib.mapAttrs' (
      filename: type:
      assert type == "regular";
      lib.nameValuePair (lib.removeSuffix ".nix" filename) (import "${dir}/${filename}")
    ) (builtins.readDir dir);

  call = f: args: f (builtins.intersectAttrs (builtins.functionArgs f) args);

  jail = import ./jail { inherit mylib jail-nix; };
})

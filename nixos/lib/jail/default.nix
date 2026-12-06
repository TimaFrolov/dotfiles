{ mylib, jail-nix }:
pkgs:
let
  inherit (pkgs) lib;
  wrappers =
    mylib.importDir ./wrappers |> builtins.mapAttrs (_: f: mylib.call f { inherit pkgs lib mylib; });
  helpers = import "${jail-nix}/lib/helpers.nix" pkgs;
  jail = jail-nix.lib.extend {
    inherit pkgs;
    basePermissions =
      combinators: with combinators; [
        base
        (ro-bind "${pkgs.coreutils}/bin/env" "/usr/bin/env")
        (add-path "/usr/bin")
        (try-fwd-env "TMUX")
        (try-fwd-env "COLORTERM")
        (try-fwd-env "LOCALE_ARCHIVE")
        (readonly (noescape ''"$LOCALE_ARCHIVE"''))
        bind-nix-store-runtime-closure
        fake-passwd
      ];
    additionalCombinators =
      builtinCombinators:
      lib.fix (
        combinators:
        builtinCombinators
        // (
          mylib.importDir ./combinators
          |> builtins.mapAttrs (
            _: f:
            mylib.call f {
              inherit
                combinators
                builtinCombinators
                helpers
                wrappers
                pkgs
                lib
                ;
            }
          )
        )
      );
  };
in
jail
// {
  __functor =
    self: name: exe: permissions:
    let
      inner = jail "${name}-inner" exe permissions;
      wrappers = inner.state.wrappers or [ ];
    in
    lib.pipe inner wrappers
    // lib.filterAttrs (
      n: v:
      builtins.elem n [
        "man"
        "version"
      ]
    ) exe
    // lib.optionalAttrs (exe ? override) {
      override = fn: self name (exe.override fn) permissions;
    };
}

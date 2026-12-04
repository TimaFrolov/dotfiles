{
  pkgs,
  ...
}:
{
  environment.systemPackages = with pkgs; [ wshowkeys ];
  nixpkgs.overlays = [
    (final: prev: {
      wshowkeys = prev.wshowkeys.overrideAttrs (old: {
        inherit (final.nv-sources.wshowkeys) src;
      });
    })
  ];
  security.wrappers.wshowkeys = {
    owner = "root";
    group = "wheel";
    permissions = "u+rs,g+x";
    source = "${pkgs.wshowkeys}/bin/wshowkeys";
  };
}

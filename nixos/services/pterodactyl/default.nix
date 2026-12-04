{
  inputs,
  config,
  pkgs,
  lib,
  ...
}:
{
  imports = [
    ./modules/panel.nix
    ./modules/wings.nix
  ];

  age.secrets.pterodactyl.file = "${inputs.secrets}/pterodactyl.env.age";

  services.pterodactyl = {
    wings = {
      enable = true;
      package = pkgs.callPackage ./packages/wings.nix {
        version = lib.removePrefix "v" pkgs.nv-sources.pterodactyl-wings.version;
        inherit (pkgs.nv-sources.pterodactyl-wings) src;
      };
    };
    panel = {
      enable = true;
      package = pkgs.callPackage ./packages/panel.nix {
        version = lib.removePrefix "v" pkgs.nv-sources.pterodactyl-panel.version;
        inherit (pkgs.nv-sources.pterodactyl-panel) src;
      };
      hostname = "mc.timafrolov.me";
      nginx.enable = true;
      mysql.enable = true;
      environmentFile = config.age.secrets.pterodactyl.path;
    };
  };

  networking.firewall.allowedTCPPorts = [ 9080 ];
}

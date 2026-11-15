{
  inputs,
  config,
  ...
}:
{
  imports = [
    inputs.pterodactyl.nixosModules.panel
    inputs.pterodactyl.nixosModules.wings
  ];

  age.secrets.pterodactyl.file = "${inputs.secrets}/pterodactyl.env.age";

  services.pterodactyl = {
    wings.enable = true;
    panel = {
      enable = true;
      hostname = "mc.timafrolov.me";
      nginx.enable = true;
      mysql.enable = true;
      environmentFile = config.age.secrets.pterodactyl.path;
    };
  };

  networking.firewall.allowedTCPPorts = [ 9080 ];
}

self:
{
  config,
  lib,
  pkgs,
  ...
}:
let
  cfg = config.services.pterodactyl.wings;
in
{
  options.services.pterodactyl.wings = {
    enable = lib.mkEnableOption "Pterodactyl Wings daemon";

    package = lib.mkOption {
      type = lib.types.package;
      default = self.packages.${pkgs.stdenv.hostPlatform.system}.wings;
      description = "The Wings daemon package to use.";
    };

    configFile = lib.mkOption {
      type = lib.types.path;
      default = "/etc/pterodactyl/config.yml";
      description = "Path to the Wings `config.yml`.";
    };

    environmentFile = lib.mkOption {
      type = lib.types.nullOr lib.types.path;
      default = null;
      description = "Environment file passed to the Wings service (systemd `EnvironmentFile=`).";
    };

    extraArgs = lib.mkOption {
      type = lib.types.listOf lib.types.str;
      default = [ ];
      description = "Extra arguments passed to the Wings binary.";
    };
  };

  config = lib.mkIf cfg.enable {
    virtualisation.docker.enable = true;

    systemd.tmpfiles.settings."10-pterodactyl-wings" = {
      "/etc/pterodactyl".d = {
        mode = "0700";
      };
      "/var/lib/pterodactyl".d = {
        mode = "0700";
      };
    };

    systemd.services.wings = {
      after = [ "docker.service" ];
      requires = [ "docker.service" ];
      partOf = [ "docker.service" ];
      wantedBy = [ "multi-user.target" ];
      serviceConfig = {
        WorkingDirectory = "/etc/pterodactyl";
        PIDFile = "/var/run/wings/daemon.pid";
        ExecStart = lib.concatStringsSep " " (
          [
            (lib.getExe cfg.package)
            "--config ${cfg.configFile}"
          ]
          ++ cfg.extraArgs
        );
        Restart = "on-failure";
        RestartSec = 5;
        EnvironmentFile = lib.mkIf (cfg.environmentFile != null) cfg.environmentFile;
      };
      unitConfig = {
        StartLimitIntervalSec = 180;
        StartLimitBurst = 30;
      };
      restartTriggers = [
        cfg.package
        cfg.configFile
      ];
    };
  };
}

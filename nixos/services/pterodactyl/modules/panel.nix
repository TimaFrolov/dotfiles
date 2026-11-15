self:
{
  config,
  lib,
  pkgs,
  ...
}:
let
  cfg = config.services.pterodactyl.panel;

  user = cfg.user;
  group = cfg.group;

  pkg = cfg.package;
  php = pkg.php;
  artisan = "${pkg}/artisan";

  # Laravel's `migrate` loads `database/schema/*.sql` by shelling out to the
  # `mysql` CLI, so a client must be on the services' PATH.
  mysqlClient =
    if cfg.mysql.enable then config.services.mysql.package.client else pkgs.mariadb.client;
  path = [ mysqlClient ];

  artisanScript =
    name: args: pkgs.writeShellScript "pterodactyl-${name}" "exec ${php}/bin/php ${artisan} ${args} ";

  # Non-secret panel configuration exported to every panel service. Secrets
  # (e.g. APP_KEY) belong in `environmentFile`, which systemd applies after
  # `Environment` and therefore takes precedence.
  environment = {
    APP_ENV = "production";
    APP_DEBUG = "false";
    APP_URL = "https://${cfg.hostname}";
    APP_TIMEZONE = "UTC";
    APP_LOCALE = "en";
    APP_ENVIRONMENT_ONLY = "true";
    REDIS_HOST = "127.0.0.1";
    REDIS_PORT = toString cfg.redisPort;
    CACHE_DRIVER = "redis";
    QUEUE_CONNECTION = "redis";
    SESSION_DRIVER = "redis";
  }
  // lib.optionalAttrs cfg.mysql.enable {
    DB_CONNECTION = "mysql";
    DB_DATABASE = cfg.mysql.database;
    DB_USERNAME = cfg.user;
    DB_SOCKET = "/run/mysqld/mysqld.sock";
  }
  // cfg.environment;
in
{
  options.services.pterodactyl.panel = {
    enable = lib.mkEnableOption "Pterodactyl Panel (game server management panel)";

    user = lib.mkOption {
      type = lib.types.str;
      default = "pterodactyl";
      description = "User account under which the panel runs.";
    };

    group = lib.mkOption {
      type = lib.types.str;
      default = cfg.user;
      description = "Group under which the panel runs.";
    };

    dataDir = lib.mkOption {
      type = lib.types.path;
      default = "/var/www/pterodactyl";
      description = ''
        Directory holding the panel's writable state (storage, caches, logs).
        Symlinked into the store package at `storage` and `bootstrap/cache`.
      '';
    };

    package = lib.mkOption {
      type = lib.types.package;
      default = self.packages.${pkgs.stdenv.hostPlatform.system}.panel;
      defaultText = lib.literalExpression "The `panel` package of the pterodactyl flake";
      apply = p: p.override { dataDir = cfg.dataDir; };
      description = "The Pterodactyl Panel package to use.";
    };

    nginx.enable = lib.mkOption {
      type = lib.types.bool;
      default = true;
      description = ''
        Whether to configure nginx to serve the panel over php-fpm. If disabled,
        use `"${config.services.pterodactyl.panel.package}/public"` as the document
        root of your own webserver.
      '';
    };

    hostname = lib.mkOption {
      type = lib.types.str;
      default = "localhost";
      description = "Hostname at which the panel is served.";
    };

    environmentFile = lib.mkOption {
      type = lib.types.nullOr lib.types.path;
      default = null;
      description = ''
        File (in systemd `EnvironmentFile=` format) with additional environment
        variables such as `APP_KEY`. Passed to every panel service and to the
        php-fpm pool.
      '';
    };

    environment = lib.mkOption {
      type = lib.types.attrsOf lib.types.str;
      default = { };
      description = ''
        Extra environment variables exported to every panel service, merged over
        the defaults derived from the module configuration. Values must be
        strings. Do not put secrets here; use `environmentFile` instead.
      '';
    };

    poolConfig = lib.mkOption {
      type = lib.types.attrsOf (
        lib.types.oneOf [
          lib.types.str
          lib.types.int
          lib.types.bool
        ]
      );
      default = { };
      description = "Extra PHP-FPM pool directives (see `php-fpm.conf` docs).";
    };

    redisPort = lib.mkOption {
      type = lib.types.int;
      default = 6379;
      description = "Port for the dedicated Redis server.";
    };

    mysql = {
      enable = lib.mkOption {
        type = lib.types.bool;
        default = true;
        description = "Whether to enable MariaDB/MySQL for the panel.";
      };

      database = lib.mkOption {
        type = lib.types.str;
        default = "panel";
        description = "Database name the panel uses (`DB_DATABASE`).";
      };
    };

    migrations.enable = lib.mkOption {
      type = lib.types.bool;
      default = true;
      description = ''
        Whether the setup service runs `php artisan migrate --seed --force` on every
        start. See the official docs; it is recommended to run migrations manually.
      '';
    };

    queue.sleep = lib.mkOption {
      type = lib.types.int;
      default = 3;
      description = "Seconds the queue worker sleeps between jobs.";
    };

    queue.tries = lib.mkOption {
      type = lib.types.int;
      default = 3;
      description = "Attempts per job before marking it as failed.";
    };

    schedule.enable = lib.mkOption {
      type = lib.types.bool;
      default = true;
      description = "Whether to run `artisan schedule:run` every minute (required by the panel).";
    };
  };

  config = lib.mkIf cfg.enable {
    users.users.${user} = {
      description = "Pterodactyl Panel service user";
      inherit group;
      isSystemUser = true;
      home = cfg.dataDir;
    };
    users.groups.${group} = { };

    systemd.tmpfiles.settings."10-pterodactyl" =
      lib.genAttrs
        [
          cfg.dataDir
          "${cfg.dataDir}/storage"
          "${cfg.dataDir}/storage/app"
          "${cfg.dataDir}/storage/framework"
          "${cfg.dataDir}/storage/framework/sessions"
          "${cfg.dataDir}/storage/framework/views"
          "${cfg.dataDir}/storage/framework/cache"
          "${cfg.dataDir}/storage/logs"
          "${cfg.dataDir}/cache"
        ]
        (n: {
          d = {
            inherit user group;
            mode = "0750";
          };
        });

    services.redis.servers.pterodactyl = {
      enable = true;
      port = cfg.redisPort;
    };

    # MySQL/MariaDB for the panel database.
    services.mysql = lib.mkIf cfg.mysql.enable {
      enable = true;
      package = lib.mkDefault pkgs.mariadb;
      ensureDatabases = [ cfg.mysql.database ];
      ensureUsers = [
        {
          name = cfg.user;
          ensurePermissions."${cfg.mysql.database}.*" = "ALL PRIVILEGES";
        }
      ];
    };

    services.phpfpm.pools.pterodactyl = {
      inherit user group;
      phpPackage = php;
      phpOptions = {
        log_errors = "on";
        upload_max_filesize = "100M";
        post_max_size = "100M";
      };
      settings = {
        "listen.owner" = user;
        "listen.group" = group;
        "listen.mode" = "0660";
        "clear_env" = "no";
        "pm" = lib.mkDefault "dynamic";
        "pm.max_children" = lib.mkDefault 64;
        "pm.start_servers" = lib.mkDefault 4;
        "pm.min_spare_servers" = lib.mkDefault 4;
        "pm.max_spare_servers" = lib.mkDefault 16;
        "pm.max_requests" = lib.mkDefault 256;
      }
      // cfg.poolConfig;
    };

    # Panel configuration and secrets reach php-fpm workers through the master
    # process environment (the pool sets `clear_env = no`).
    systemd.services.phpfpm-pterodactyl = {
      inherit environment path;
      serviceConfig.EnvironmentFile = lib.mkIf (cfg.environmentFile != null) cfg.environmentFile;
    };

    systemd.services.pterodactyl-setup = {
      inherit environment path;
      description = "Pterodactyl Panel setup";
      after = [
        "redis-pterodactyl.service"
      ]
      ++ lib.optional cfg.mysql.enable "mysql.service";
      requires = lib.mkIf cfg.mysql.enable [ "mysql.service" ];
      requiredBy = [ "phpfpm-pterodactyl.service" ];
      before = [ "phpfpm-pterodactyl.service" ];
      wantedBy = [ "multi-user.target" ];
      serviceConfig = {
        Type = "oneshot";
        User = user;
        Group = group;
        WorkingDirectory = pkg;
        ReadWritePaths = [ cfg.dataDir ];
        ExecStart = pkgs.writeShellScript "pterodactyl-setup" ''
          ${php}/bin/php ${artisan} package:discover
          ${lib.optionalString cfg.migrations.enable "${php}/bin/php ${artisan} migrate --seed --force"}
        '';
        EnvironmentFile = lib.mkIf (cfg.environmentFile != null) cfg.environmentFile;
      };
      restartTriggers = [ pkg ];
      unitConfig.StartLimitIntervalSec = 0;
    };

    systemd.services.pterodactyl-queue = {
      inherit environment path;
      description = "Pterodactyl Panel queue worker";
      after = [
        "pterodactyl-setup.service"
        "redis-pterodactyl.service"
      ]
      ++ lib.optional cfg.mysql.enable "mysql.service";
      wants = [ "pterodactyl-setup.service" ];
      wantedBy = [ "multi-user.target" ];
      serviceConfig = {
        User = user;
        Group = group;
        WorkingDirectory = pkg;
        ReadWritePaths = [ cfg.dataDir ];
        Restart = "always";
        RestartSec = "5s";
        ExecStart = artisanScript "queue" "queue:work --queue=high,standard,low --sleep=${toString cfg.queue.sleep} --tries=${toString cfg.queue.tries}";
        EnvironmentFile = lib.mkIf (cfg.environmentFile != null) cfg.environmentFile;
      };
      unitConfig = {
        StartLimitIntervalSec = 180;
        StartLimitBurst = 30;
      };
      restartTriggers = [ pkg ];
    };

    systemd.services.pterodactyl-schedule = lib.mkIf cfg.schedule.enable {
      inherit environment path;
      description = "Pterodactyl Panel scheduler";
      after = [ "pterodactyl-queue.service" ];
      wantedBy = [ "timers.target" ];
      serviceConfig = {
        Type = "oneshot";
        User = user;
        Group = group;
        WorkingDirectory = pkg;
        ReadWritePaths = [ cfg.dataDir ];
        ExecStart = artisanScript "schedule" "schedule:run --no-interaction";
        EnvironmentFile = lib.mkIf (cfg.environmentFile != null) cfg.environmentFile;
      };
      restartTriggers = [ pkg ];
    };

    systemd.timers.pterodactyl-schedule = lib.mkIf cfg.schedule.enable {
      description = "Run the Pterodactyl Panel scheduler every minute";
      wantedBy = [ "timers.target" ];
      timerConfig = {
        OnCalendar = "*:*:0";
        Persistent = true;
        Unit = "pterodactyl-schedule.service";
      };
      restartTriggers = [ pkg ];
    };

    users.users.${config.services.nginx.user}.extraGroups = lib.mkIf cfg.nginx.enable [ cfg.group ];
    services.nginx = lib.mkIf cfg.nginx.enable {
      enable = true;
      recommendedTlsSettings = lib.mkDefault true;
      recommendedOptimisation = lib.mkDefault true;
      recommendedGzipSettings = lib.mkDefault true;
      virtualHosts.${cfg.hostname} = {
        root = "${pkg}/public";
        locations = {
          "/" = {
            tryFiles = "$uri $uri/ /index.php?$query_string";
            index = "index.php";
            extraConfig = ''
              sendfile off;
            '';
          };
          "~ \\.php$" = {
            extraConfig = ''
              include ${config.services.nginx.package}/conf/fastcgi_params;
              fastcgi_param SCRIPT_FILENAME $request_filename;
              fastcgi_param modHeadersAvailable true;
              fastcgi_param PHP_VALUE "upload_max_filesize = 100M${"\n"}post_max_size = 100M";
              fastcgi_pass unix:${config.services.phpfpm.pools.pterodactyl.socket};
            '';
          };
        };
        extraConfig = ''
          client_max_body_size 100m;
          client_body_timeout 120s;

          add_header X-Frame-Options "SAMEORIGIN";
          add_header X-Content-Type-Options "nosniff";
          add_header X-XSS-Protection "1; mode=block";
        '';
      };
    };
  };
}

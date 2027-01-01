# The app as a NixOS service: nginx in front, the backend behind it, and a database.
{ backend, frontend }:
{
  config,
  lib,
  pkgs,
  ...
}:
let
  cfg = config.services.revenue-booking;
  name = "revenue-booking"; # Of the service, its user and its database.
  ownDatabase = cfg.databaseUrlFile == null;
in
{
  options.services.revenue-booking = {
    enable = lib.mkEnableOption "the revenue booking app";

    databaseUrlFile = lib.mkOption {
      type = lib.types.nullOr lib.types.path;
      default = null;
      description = ''
        A file with the line `DATABASE_URL=postgres://…`, readable by root only. The
        password can also have a line of its own, `PGPASSWORD=…`.
        Without one, this machine gets a database of its own.
      '';
    };
  };

  config = lib.mkIf cfg.enable {
    networking.firewall.allowedTCPPorts = [ 80 ];

    services.nginx = {
      enable = true;
      recommendedGzipSettings = true;
      recommendedProxySettings = true;
      virtualHosts.${name} = {
        default = lib.mkDefault true;
        root = frontend;
        locations."/api/".proxyPass = "http://127.0.0.1:8080";
        # The app reads the address itself, so every other address gets the same page.
        locations."/".tryFiles = "$uri /index.html";
      };
    };

    services.postgresql = lib.mkIf ownDatabase {
      enable = true;
      package = lib.mkDefault pkgs.postgresql_16;
      ensureDatabases = [ name ];
      ensureUsers = [
        {
          inherit name;
          ensureDBOwnership = true;
        }
      ];
    };

    systemd.services.${name} = {
      description = "Revenue booking";
      wantedBy = [ "multi-user.target" ];
      # Wanted and not required, or stopping Postgres would stop the app for good.
      wants = [ "network-online.target" ] ++ lib.optional ownDatabase "postgresql.target";
      after = [ "network-online.target" ] ++ lib.optional ownDatabase "postgresql.target";

      # Over the socket, Postgres knows who is asking, so there is no password.
      environment = lib.mkIf ownDatabase { DATABASE_URL = "postgres:///${name}?host=/run/postgresql"; };

      # The database may not be there yet. It is tried again until it is.
      startLimitIntervalSec = 0;

      serviceConfig = {
        ExecStart = lib.getExe' backend name;
        WorkingDirectory = "${backend}/share/${name}";
        EnvironmentFile = lib.mkIf (!ownDatabase) cfg.databaseUrlFile;
        Restart = "on-failure";
        RestartSec = 2;

        # A user that exists only while the service runs, and that can write nowhere.
        DynamicUser = true;
        User = name;
        CapabilityBoundingSet = "";
        LockPersonality = true;
        PrivateDevices = true;
        PrivateUsers = true;
        ProcSubset = "pid";
        ProtectClock = true;
        ProtectControlGroups = true;
        ProtectHome = true;
        ProtectHostname = true;
        ProtectKernelLogs = true;
        ProtectKernelModules = true;
        ProtectKernelTunables = true;
        ProtectProc = "invisible";
        RestrictAddressFamilies = [
          "AF_INET"
          "AF_INET6"
          "AF_UNIX"
        ];
        RestrictNamespaces = true;
        RestrictRealtime = true;
        SystemCallArchitectures = "native";
        SystemCallFilter = [
          "@system-service"
          "~@privileged"
        ];
        UMask = "0077";
      };
    };
  };
}

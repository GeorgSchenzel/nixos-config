{ den, lib, ... }:
{
  den.aspects.activitywatch = { host, ... }: {
    persist-server.directories = [
      "/var/lib/aw-server"
    ];

    nixos = { config, pkgs, ... }: {
      users.users.activitywatch = {
        isSystemUser = true;
        group = "activitywatch";
      };
      users.groups.activitywatch = { };

      sops.secrets."activitywatch/api_token" = { };
      sops.templates."caddy-aw.env" = {
        owner = "caddy";
        restartUnits = [ "caddy.service" ];
        content = ''
          AW_API_TOKEN=${config.sops.placeholder."activitywatch/api_token"}
        '';
      };

      # Feed AW_API_TOKEN into Caddy for bearer-token verification on aw.${host.domain}.
      services.caddy.environmentFile = config.sops.templates."caddy-aw.env".path;

      # Custom hardened systemd service for aw-server-rust (no upstream NixOS module).
      systemd.services.aw-server = {
        description = "ActivityWatch Server (aw-server-rust)";
        wantedBy = [ "multi-user.target" ];
        after = [ "network.target" ];
        environment = {
          XDG_DATA_HOME = "/var/lib/aw-server";
          XDG_CONFIG_HOME = "/var/lib/aw-server/config";
          XDG_CACHE_HOME = "/var/cache/aw-server";
        };
        serviceConfig = {
          User = "activitywatch";
          Group = "activitywatch";
          StateDirectory = "aw-server";
          StateDirectoryMode = "0700";
          CacheDirectory = "aw-server";
          UMask = "0077";
          ExecStart = "${pkgs.aw-server-rust}/bin/aw-server --host 127.0.0.1 --port 5600";
          Restart = "on-failure";
          RestartSec = 5;
          # Hardening: localhost-only, no outbound internet or LAN access needed.
          IPAddressDeny = "any";
          IPAddressAllow = "localhost";
          ProtectSystem = "strict";
          ProtectHome = true;
          PrivateTmp = true;
          NoNewPrivileges = true;
          CapabilityBoundingSet = "";
          LockPersonality = true;
          RestrictRealtime = true;
        };
      };

      # Bearer-token protected API endpoint; rewrite Host header for aw-server-rust's host check
      # and strip the Authorization header before forwarding upstream.
      services.caddy.virtualHosts."aw.${host.domain}" = {
        useACMEHost = host.domain;
        extraConfig = ''
          @unauthorized not header Authorization "Bearer {$AW_API_TOKEN}"
          respond @unauthorized 401
          reverse_proxy 127.0.0.1:5600 {
            header_up Host localhost:5600
            header_up -Authorization
          }
        '';
      };

      # Only Caddy and root may connect to aw-server on loopback.
      networking.nftables.tables.loopback-isolation.content = lib.mkAfter ''
        chain output {
          oifname "lo" tcp dport 5600 meta skuid != { ${toString config.users.users.caddy.uid}, 0 } reject
        }
      '';
    };
  };
}

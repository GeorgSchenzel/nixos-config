{ den, ... }:
{
  den.aspects.dawarich = { host, ... }: {
    persist-server.directories = [
      "/var/lib/dawarich"
      "/var/lib/postgresql"
      "/var/lib/redis-dawarich"
    ];

    nixos = { config, ... }: {
      sops.secrets."dawarich/secret_key_base" = {
        owner = "dawarich";
        mode = "0400";
      };

      services.dawarich = {
        enable = true;
        configureNginx = false;
        localDomain = "dawarich.${host.domain}";
        unixSocket = "/run/dawarich/web.sock";
        secretKeyBaseFile = config.sops.secrets."dawarich/secret_key_base".path;
        database.createLocally = true;
        redis.createLocally = true;
        # Serve Rails static assets when nginx is disabled.
        environment.RAILS_SERVE_STATIC_FILES = "true";
        # Modest concurrency for the HP t630/t640 thin client
        sidekiqThreads = 2;
      };

      # Grant Caddy access ONLY to the web socket (not the full dawarich group / /var/lib/dawarich).
      systemd.sockets.dawarich-web.socketConfig.SocketGroup = "caddy";

      services.caddy.virtualHosts."dawarich.${host.domain}" = {
        useACMEHost = host.domain;
        extraConfig = ''
          reverse_proxy unix//run/dawarich/web.sock
        '';
      };
    };
  };
}

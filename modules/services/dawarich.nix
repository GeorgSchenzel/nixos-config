{ den, ... }:
{
  den.aspects.dawarich = { host, ... }: {
    persist-server.directories = [
      "/var/lib/dawarich"
      "/var/lib/postgresql"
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
        # Modest concurrency for the HP t630/t640 thin client
        sidekiqThreads = 2;
      };

      # Dawarich serves over a Unix socket (/run/dawarich/web.sock) by default:
      # grant Caddy group access so no TCP loopback port is exposed at all.
      users.users.caddy.extraGroups = [ "dawarich" ];

      services.caddy.virtualHosts."dawarich.${host.domain}".extraConfig = ''
        tls /var/lib/acme/${host.domain}/fullchain.pem /var/lib/acme/${host.domain}/key.pem
        reverse_proxy unix//run/dawarich/web.sock
      '';
    };
  };
}

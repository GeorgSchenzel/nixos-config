{ den, lib, ... }:
{
  den.aspects.reverse-proxy = { host, ... }: {
    persist-server.directories = [
      "/var/lib/acme"
      "/var/lib/caddy"
    ];

    nixos = { config, ... }: {
      sops.secrets."acme/dns_env" = { };

      # Wildcard TLS cert for *.${host.domain} via ACME DNS-01 (Lego).
      # Keeps DNS API credentials isolated to the short-lived ACME renewal unit;
      # Caddy itself never sees the DNS token and stays stock binary-cached.
      # For a scoped Hetzner sub-zone (home.schenzel.at), use dnsProvider = "hetzner".
      # If using _acme-challenge CNAME delegation, switch to dnsProvider = "acme-dns".
      security.acme = {
        acceptTerms = true;
        defaults.email = "acme@${host.domain}";
        certs.${host.domain} = {
          domain = host.domain;
          extraDomainNames = [ "*.${host.domain}" ];
          dnsProvider = "hetzner";
          # Query public DNS directly so local AdGuard wildcard rewrites don't interfere with Lego.
          dnsResolver = "1.1.1.1:53";
          environmentFile = config.sops.secrets."acme/dns_env".path;
          group = "caddy";
          reloadServices = [ "caddy.service" ];
        };
      };

      services.caddy = {
        enable = true;
        # admin off disables localhost:2019 (required by `caddy reload`), so use restart
        # instead of reload for both nixos-rebuild switch and ACME cert renewals.
        enableReload = false;
        # Disable localhost:2019 admin API and port 80 HTTP redirects (VPN-only, 443 only).
        globalConfig = ''
          admin off
          auto_https disable_redirects
        '';
      };

      # Allow HTTPS only from trusted LAN and WireGuard VPN (IoT VLAN blocked).
      networking.firewall.extraInputRules = ''
        ip saddr { ${host.lanCidr}, ${host.vpnCidr} } tcp dport 443 accept
      '';

      # Base nftables table for per-service loopback (127.0.0.1) UID isolation.
      # Individual service aspects append their port rules into this same chain.
      networking.nftables.tables.loopback-isolation = {
        family = "inet";
        content = lib.mkBefore ''
          chain output {
            type filter hook output priority 0; policy accept;
          }
        '';
      };
    };
  };
}

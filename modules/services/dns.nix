{ den, lib, ... }:
{
  den.aspects.dns = { host, ... }: {
    # services.adguardhome runs with DynamicUser=true, so state lives in /var/lib/private/AdGuardHome.
    persist-server.directories = [
      "/var/lib/private/AdGuardHome"
    ];

    nixos = {
      services.adguardhome = {
        enable = true;
        openFirewall = false;
        mutableSettings = false;
        settings = {
          http.address = "127.0.0.1:3000";
          dns = {
            bind_hosts = [ "0.0.0.0" ];
            port = 53;
            upstream_dns = [
              "https://dns.quad9.net/dns-query"
              "https://cloudflare-dns.com/dns-query"
            ];
            bootstrap_dns = [
              "9.9.9.9"
              "1.1.1.1"
            ];
          };
          filtering = {
            protection_enabled = true;
            filtering_enabled = true;
            rewrites = [
              {
                domain = "*.${host.domain}";
                answer = host.lanIp;
              }
            ];
          };
          filters = [
            {
              enabled = true;
              url = "https://cdn.jsdelivr.net/gh/hagezi/dns-blocklists@latest/adblock/pro.txt";
              name = "HaGeZi Pro";
              id = 1;
            }
          ];
        };
      };

      services.caddy.virtualHosts."dns.${host.domain}".extraConfig = ''
        tls /var/lib/acme/${host.domain}/fullchain.pem /var/lib/acme/${host.domain}/key.pem
        reverse_proxy 127.0.0.1:3000
      '';

      networking.firewall.extraInputRules = ''
        ip saddr { ${host.lanCidr}, ${host.vpnCidr}, ${host.iotCidr} } tcp dport 53 accept
        ip saddr { ${host.lanCidr}, ${host.vpnCidr}, ${host.iotCidr} } udp dport 53 accept
      '';

      # Only Caddy and root may connect to the AdGuard Home UI on loopback.
      networking.nftables.tables.loopback-isolation.content = lib.mkAfter ''
        chain output {
          oifname "lo" tcp dport 3000 meta skuid != { "caddy", "root" } reject
        }
      '';
    };
  };
}

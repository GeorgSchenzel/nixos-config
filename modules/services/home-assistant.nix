{ den, lib, ... }:
{
  den.aspects.home-assistant = { host, ... }: {
    persist-server.directories = [
      "/var/lib/hass"
    ];

    nixos = {
      services.home-assistant = {
        enable = true;
        extraComponents = [
          "default_config"
          "esphome"
          "isal"
          "met"
          "mobile_app"
          "mqtt"
          "wled"
        ];
        config = {
          default_config = { };
          homeassistant = {
            name = "Home";
            time_zone = "Europe/Vienna";
            unit_system = "metric";
          };
          http = {
            server_host = "127.0.0.1";
            server_port = 8123;
            use_x_forwarded_for = true;
            trusted_proxies = [
              "127.0.0.1"
              "::1"
            ];
          };
        };
      };

      services.caddy.virtualHosts."ha.${host.domain}".extraConfig = ''
        tls /var/lib/acme/${host.domain}/fullchain.pem /var/lib/acme/${host.domain}/key.pem
        reverse_proxy 127.0.0.1:8123
      '';

      # Only Caddy and root may connect to Home Assistant HTTP on loopback.
      networking.nftables.tables.loopback-isolation.content = lib.mkAfter ''
        chain output {
          oifname "lo" tcp dport 8123 meta skuid != { "caddy", "root" } reject
        }
      '';
    };
  };
}

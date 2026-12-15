{ den, lib, ... }:
{
  den.aspects.zigbee2mqtt = { host, ... }: {
    persist-server.directories = [
      "/var/lib/zigbee2mqtt"
    ];

    nixos = { config, ... }: {
      services.zigbee2mqtt = {
        enable = true;
        settings = {
          homeassistant.enabled = true;
          permit_join = false;
          serial = {
            port = host.zigbeeSerialPort or "/dev/serial/by-id/TODO-zigbee-dongle";
          };
          mqtt = {
            server = "mqtt://127.0.0.1:1883";
            user = "z2m";
            password = "!secret mqtt_password";
          };
          frontend = {
            enabled = true;
            host = "127.0.0.1";
            port = 8080;
          };
        };
      };

      # Render Z2M's secret.yaml from sops before zigbee2mqtt starts so the
      # MQTT password never enters the Nix store.
      systemd.services.zigbee2mqtt = {
        after = [ "mosquitto.service" "sops-nix.service" ];
        preStart = lib.mkAfter ''
          if [ -r "${config.sops.secrets."mosquitto/passwords/z2m".path}" ]; then
            pw=$(cat "${config.sops.secrets."mosquitto/passwords/z2m".path}")
            printf 'mqtt_password: "%s"\n' "$pw" > /var/lib/zigbee2mqtt/secret.yaml
            chmod 0600 /var/lib/zigbee2mqtt/secret.yaml
          fi
        '';
        serviceConfig = {
          # Z2M only talks to the USB dongle and localhost (Mosquitto + Caddy).
          IPAddressDeny = "any";
          IPAddressAllow = "localhost";
        };
      };

      services.caddy.virtualHosts."z2m.${host.domain}".extraConfig = ''
        tls /var/lib/acme/${host.domain}/fullchain.pem /var/lib/acme/${host.domain}/key.pem
        reverse_proxy 127.0.0.1:8080
      '';

      # Only Caddy and root may connect to the Zigbee2MQTT web UI on loopback.
      networking.nftables.tables.loopback-isolation.content = lib.mkAfter ''
        chain output {
          oifname "lo" tcp dport 8080 meta skuid != { "caddy", "root" } reject
        }
      '';
    };
  };
}

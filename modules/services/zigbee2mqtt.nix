{ den, lib, ... }:
{
  den.aspects.zigbee2mqtt = { host, ... }: {
    persist-server.directories = [
      "/var/lib/zigbee2mqtt"
    ];

    nixos = { config, ... }: {
      sops.secrets."zigbee2mqtt/auth_token" = { };
      sops.templates."zigbee2mqtt-secret.yaml" = {
        owner = "zigbee2mqtt";
        mode = "0400";
        restartUnits = [ "zigbee2mqtt.service" ];
        content = ''
          mqtt_password: ${builtins.toJSON config.sops.placeholder."mosquitto/passwords/z2m"}
          auth_token: ${builtins.toJSON config.sops.placeholder."zigbee2mqtt/auth_token"}
        '';
      };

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
            auth_token = "!secret auth_token";
          };
        };
      };

      # Copy the sops-rendered secret.yaml into Z2M's data dir before start.
      systemd.services.zigbee2mqtt = {
        after = [ "mosquitto.service" ];
        preStart = lib.mkAfter ''
          install -m 0400 "${config.sops.templates."zigbee2mqtt-secret.yaml".path}" /var/lib/zigbee2mqtt/secret.yaml
        '';
        serviceConfig = {
          # Z2M only talks to the USB dongle and localhost (Mosquitto + Caddy).
          IPAddressDeny = "any";
          IPAddressAllow = "localhost";
        };
      };

      services.caddy.virtualHosts."z2m.${host.domain}" = {
        useACMEHost = host.domain;
        extraConfig = ''
          reverse_proxy 127.0.0.1:8080
        '';
      };

      # Only Caddy and root may connect to the Zigbee2MQTT web UI on loopback.
      networking.nftables.tables.loopback-isolation.content = lib.mkAfter ''
        chain output {
          oifname "lo" tcp dport 8080 meta skuid != { ${toString config.users.users.caddy.uid}, 0 } reject
        }
      '';
    };
  };
}

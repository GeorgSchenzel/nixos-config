{ den, lib, ... }:
{
  den.aspects.mqtt = { host, ... }: {
    # mosquitto.service does not set StateDirectory=, so declare explicit ownership.
    persist-server.directories = [
      { directory = "/var/lib/mosquitto"; user = "mosquitto"; group = "mosquitto"; mode = "0700"; }
    ];

    nixos = { config, ... }:
      let
        sops = config.sops.secrets;
      in
      {
        sops.secrets."mosquitto/passwords/hass" = {
          owner = "mosquitto";
          mode = "0400";
          restartUnits = [ "mosquitto.service" ];
        };
        sops.secrets."mosquitto/passwords/z2m" = {
          owner = "mosquitto";
          mode = "0400";
          restartUnits = [ "mosquitto.service" ];
        };
        sops.secrets."mosquitto/passwords/wled" = {
          owner = "mosquitto";
          mode = "0400";
          restartUnits = [ "mosquitto.service" ];
        };

        services.mosquitto = {
          enable = true;
          # Split listeners so IoT VLAN devices can never attempt auth as hass/z2m.
          listeners = [
            {
              address = "127.0.0.1";
              port = 1883;
              users = {
                hass = {
                  passwordFile = sops."mosquitto/passwords/hass".path;
                  acl = [
                    "readwrite zigbee2mqtt/#"
                    "readwrite wled/#"
                    "readwrite homeassistant/#"
                  ];
                };
                z2m = {
                  passwordFile = sops."mosquitto/passwords/z2m".path;
                  acl = [
                    "readwrite zigbee2mqtt/#"
                    "readwrite homeassistant/#"
                  ];
                };
              };
            }
            {
              address = host.lanIp;
              port = 1883;
              users = {
                wled = {
                  passwordFile = sops."mosquitto/passwords/wled".path;
                  acl = [
                    "readwrite wled/#"
                  ];
                };
              };
            }
          ];
        };

        # Allow MQTT from LAN and IoT VLAN only.
        networking.firewall.extraInputRules = ''
          ip saddr { ${host.lanCidr}, ${host.iotCidr} } tcp dport 1883 accept
        '';

        # On loopback, only Home Assistant, Zigbee2MQTT, and root may talk to Mosquitto.
        networking.nftables.tables.loopback-isolation.content = lib.mkAfter ''
          chain output {
            oifname "lo" tcp dport 1883 meta skuid != { ${toString config.users.users.hass.uid}, ${toString config.users.users.zigbee2mqtt.uid}, 0 } reject
          }
        '';
      };
  };
}

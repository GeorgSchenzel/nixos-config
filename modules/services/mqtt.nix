{ den, lib, ... }:
{
  den.aspects.mqtt = { host, ... }: {
    persist-server.directories = [
      "/var/lib/mosquitto"
    ];

    nixos = { config, ... }:
      let
        sops = config.sops.secrets;
      in
      {
        sops.secrets."mosquitto/passwords/hass" = {
          owner = "mosquitto";
          mode = "0400";
        };
        sops.secrets."mosquitto/passwords/z2m" = {
          owner = "mosquitto";
          group = if config.users.groups ? zigbee2mqtt then "zigbee2mqtt" else "mosquitto";
          mode = "0440";
        };
        sops.secrets."mosquitto/passwords/wled" = {
          owner = "mosquitto";
          mode = "0400";
        };

        services.mosquitto = {
          enable = true;
          listeners = [
            {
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
            oifname "lo" tcp dport 1883 meta skuid != { "hass", "zigbee2mqtt", "root" } reject
          }
        '';
      };
  };
}

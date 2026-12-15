{ den, lib, ... }:
let
  homelabSecretsFile = ../../../secrets/homelab.yaml;
  hasHomelabSecrets = builtins.pathExists homelabSecretsFile;
in
{
  den.hosts.x86_64-linux.homelab = {
    mainDiskDevice = "/dev/TODO";
    zigbeeSerialPort = "/dev/serial/by-id/TODO-zigbee-dongle";
    hasNas = true;
    domain = "home.schenzel.at";
    # TODO: verify exact VLAN IDs (10.10.<vlan>.<device>) on OpenWrt before deploying
    lanIp = "10.10.10.10";
    lanCidr = "10.10.10.0/24";
    iotCidr = "10.10.20.0/24";
    vpnCidr = "10.10.30.0/24";
  };

  den.aspects.homelab = { host, ... }: {
    includes = [
      den.aspects.bootloader
      den.aspects.disko
      den.aspects.nix
      den.aspects.system-defaults
      den.aspects.homeManager
      den.aspects.secrets
      den.aspects.impermanence
      den.aspects.ssh
      den.aspects.firmware
      den.aspects.vm
      den.aspects.cli-tools
      den.aspects.neovim
      den.aspects.zellij
      den.aspects.reverse-proxy
      den.aspects.dns
      den.aspects.nas
      den.aspects.backups
      den.aspects.mqtt
      den.aspects.zigbee2mqtt
      den.aspects.home-assistant
      den.aspects.activitywatch
      den.aspects.dawarich
      # TODO: uncomment on a host with SSH access to github.com/GeorgSchenzel/ois (or when migrating ois from mbp)
      # den.aspects.ois
    ];

    nixos = { pkgs, ... }: {
      time.timeZone = "Europe/Vienna";

      sops.defaultSopsFile = lib.mkIf hasHomelabSecrets homelabSecretsFile;
      sops.validateSopsFiles = lib.mkIf (!hasHomelabSecrets) false;

      networking.useDHCP = lib.mkDefault true;
      networking.nftables.enable = true;
      networking.firewall.enable = true;

      # Restrict SSH to trusted LAN + WireGuard VPN (override ssh.nix openFirewall).
      services.openssh.openFirewall = lib.mkForce false;
      networking.firewall.extraInputRules = ''
        ip saddr { ${host.lanCidr}, ${host.vpnCidr} } tcp dport 22 accept
      '';

      # Do not inherit the dev placeholder password on the server;
      # access is SSH key-only, and passwordless sudo enables remote nixos-rebuild --sudo.
      users.users.georg.password = lib.mkForce null;
      security.sudo.wheelNeedsPassword = false;

      # xterm-ghostty & co: ssh clients carry their $TERM over, so the
      # server needs matching terminfo entries for sane line editing
      environment.enableAllTerminfo = true;
    };

    provides.to-users.homeManager = { pkgs, ... }: {
    };
  };
}

{ den, lib, ... }:
let
  nasHost = "nas.home.schenzel.at";
  nasShare = "nas";
in
{
  # Client-side SMB3 mount for the homelab NAS:
  # - NixOS (desktop): on-demand systemd automount at /mnt/nas (credentials via sops)
  # - macOS (mbp): native Finder/Keychain mount at /Volumes/nas via `nas-mount`
  #
  # Prerequisite on NixOS clients: add `samba.georg_password` to secrets/example.yaml.
  den.aspects.nas-client = {
    nixos = { config, pkgs, ... }: {
      environment.systemPackages = [ pkgs.cifs-utils ];

      sops.secrets."samba/georg_password" = { };
      sops.templates."nas-cifs-credentials" = {
        mode = "0400";
        content = ''
          username=georg
          password=${config.sops.placeholder."samba/georg_password"}
        '';
      };

      fileSystems."/mnt/nas" = {
        device = "//${nasHost}/${nasShare}";
        fsType = "cifs";
        options = [
          "x-systemd.automount"
          "noauto"
          "x-systemd.idle-timeout=60"
          "x-systemd.device-timeout=5s"
          "x-systemd.mount-timeout=5s"
          "vers=3.0"
          "seal"
          "credentials=${config.sops.templates."nas-cifs-credentials".path}"
          "uid=georg"
          "gid=users"
          "file_mode=0640"
          "dir_mode=0750"
        ];
      };
    };

    provides.to-users.homeManager = { pkgs, ... }: {
      home.packages = lib.optionals pkgs.stdenv.hostPlatform.isDarwin [
        (pkgs.writeShellScriptBin "nas-mount" ''
          exec /usr/bin/osascript -e 'mount volume "smb://georg@${nasHost}/${nasShare}"'
        '')
      ];
    };
  };
}

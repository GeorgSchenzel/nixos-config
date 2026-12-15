{ den, ... }:
{
  den.aspects.nas = { host, ... }: {
    persist-server.directories = [
      "/var/lib/samba"
    ];

    nixos = { config, pkgs, ... }: {
      # Single-SSD health & maintenance
      services.btrfs.autoScrub = {
        enable = true;
        interval = "monthly";
        fileSystems = [ "/" ];
      };
      services.fstrim.enable = true;
      services.smartd.enable = true;

      systemd.tmpfiles.rules = [
        "d /nas 0750 georg users -"
      ];

      sops.secrets."samba/georg_password" = {
        restartUnits = [ "samba-init-password.service" ];
      };

      services.samba = {
        enable = true;
        openFirewall = false;
        nmbd.enable = false;
        winbindd.enable = false;
        settings = {
          global = {
            "workgroup" = "WORKGROUP";
            "server string" = "homelab";
            "security" = "user";
            "server min protocol" = "SMB3_00";
            "smb encrypt" = "required";
            "hosts allow" = "${host.lanCidr} ${host.vpnCidr}";
            "hosts deny" = "ALL";
            "guest account" = "nobody";
            "map to guest" = "never";
            # macOS Finder / SMB compatibility
            "vfs objects" = "catia fruit streams_xattr";
            "fruit:metadata" = "stream";
            "fruit:model" = "MacSamba";
            "fruit:posix_rename" = "yes";
            "fruit:veto_appledouble" = "no";
            "fruit:wipe_intentionally_left_blank_rfork" = "yes";
            "fruit:delete_empty_adfiles" = "yes";
          };
          nas = {
            "path" = "/nas";
            "valid users" = "georg";
            "browseable" = "yes";
            "read only" = "no";
            "create mask" = "0640";
            "directory mask" = "0750";
          };
        };
      };

      # Seed Samba user password declaratively from sops before smbd starts.
      systemd.services.samba-init-password = {
        description = "Sync Samba password for georg from sops";
        wantedBy = [ "multi-user.target" ];
        before = [ "samba-smbd.service" ];
        serviceConfig = {
          Type = "oneshot";
          RemainAfterExit = true;
        };
        script = ''
          if [ -r "${config.sops.secrets."samba/georg_password".path}" ]; then
            pw=$(cat "${config.sops.secrets."samba/georg_password".path}")
            printf '%s\n%s\n' "$pw" "$pw" | ${pkgs.samba}/bin/smbpasswd -s -a georg
          fi
        '';
      };

      networking.firewall.extraInputRules = ''
        ip saddr { ${host.lanCidr}, ${host.vpnCidr} } tcp dport 445 accept
      '';
    };
  };
}

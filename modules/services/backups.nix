{ den, ... }:
{
  den.aspects.backups = { ... }: {
    nixos = { config, pkgs, ... }:
      let
        btrfs = "${pkgs.btrfs-progs}/bin/btrfs";
        snapServer = "/backups/restic-snap-server";
        snapNas = "/backups/restic-snap-nas";
        sops = config.sops.secrets;
      in
      {
        sops.secrets."restic/repository" = { };
        sops.secrets."restic/password" = { };
        sops.secrets."restic/known_hosts" = { };
        sops.secrets."restic/ssh_key" = {
          mode = "0400";
        };

        # Logical PostgreSQL dumps (portable across major PG upgrades), run before Restic.
        services.postgresqlBackup = {
          enable = config.services.postgresql.enable;
          location = "/persist/server/var/backup/postgresql";
          startAt = "03:00";
        };

        # Dedicated Hetzner Storage Box sub-account & Restic repo for homelab only.
        # Atomic read-only Btrfs snapshots of /persist/server and /nas provide
        # consistent backups (including SQLite db + WAL) without stopping services.
        services.restic.backups.homelab = {
          initialize = true;
          repositoryFile = sops."restic/repository".path;
          passwordFile = sops."restic/password".path;
          # Single-quote sftp.args value so systemd/bash do not split it on spaces.
          extraOptions = [
            "sftp.args='-F /dev/null -p 23 -i ${sops."restic/ssh_key".path} -o IdentitiesOnly=yes -o StrictHostKeyChecking=yes -o GlobalKnownHostsFile=/dev/null -o UserKnownHostsFile=${sops."restic/known_hosts".path}'"
          ];
          paths = [
            snapServer
            snapNas
          ];
          backupPrepareCommand = ''
            set -euo pipefail
            for snap in "${snapServer}" "${snapNas}"; do
              if [ -d "$snap" ]; then
                ${btrfs} subvolume delete "$snap"
              fi
            done
            ${btrfs} subvolume snapshot -r /persist/server "${snapServer}"
            ${btrfs} subvolume snapshot -r /nas "${snapNas}"
          '';
          backupCleanupCommand = ''
            set -euo pipefail
            for snap in "${snapServer}" "${snapNas}"; do
              if [ -d "$snap" ]; then
                ${btrfs} subvolume delete "$snap"
              fi
            done
          '';
          timerConfig = {
            OnCalendar = "03:30";
            RandomizedDelaySec = "30m";
            Persistent = true;
          };
          pruneOpts = [
            "--keep-daily 7"
            "--keep-weekly 4"
            "--keep-monthly 12"
          ];
          checkOpts = [
            "--with-cache"
            "--read-data-subset=5%"
          ];
        };
      };
  };
}

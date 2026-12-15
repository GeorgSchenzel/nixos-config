{ den, lib, inputs, ... }: {

    flake-file.inputs.impermanence.url = "github:nix-community/impermanence";

    den.aspects.impermanence = { host, ... }: {
        
        persist-system = {
            directories = [
                "/var/log"
                "/var/lib/nixos"
                "/var/lib/systemd/coredump"
                "/etc/NetworkManager/system-connections"
            ];
            files = [
                "/etc/machine-id"
            ];
        };
        
        nixos = { config, pkgs, utils, persist-system, persist-home, persist-server, ... }: {
            imports = [ inputs.impermanence.nixosModules.impermanence ];

            # minimum system level persists
            environment.persistence."/persist/system" = {
                hideMounts = true;
                directories = lib.concatMap (f: f.directories or []) persist-system;
                files = lib.concatMap (f: f.files or []) persist-system;
            };

            # server/service level persists (backed by @persist_server)
            environment.persistence."/persist/server" = {
                hideMounts = true;
                directories = lib.concatMap (f: f.directories or []) persist-server;
                files = lib.concatMap (f: f.files or []) persist-server;
            };

            # home-level persists (host + exposed user quirks)
            home-manager.sharedModules = [{
                home.persistence."/persist/home" = {
                    hideMounts = true;
                    directories = lib.concatMap (f: f.directories or []) persist-home;
                    files = lib.concatMap (f: f.files or []) persist-home;
                };
            }];

            # On a live switch, newly added persist mounts start only after
            # home-manager has run, hiding the links it created underneath.
            # RequiresMountsFor pulls the mounts in first, at boot and on switch.
            # Paths are quoted since systemd splits this setting on whitespace.
            systemd.services = lib.mapAttrs' (name: hm: lib.nameValuePair "home-manager-${name}" {
                unitConfig.RequiresMountsFor = lib.concatMap
                    (p: map (d: "\"${hm.home.homeDirectory}/${d.directory}\"") p.directories)
                    (lib.attrValues hm.home.persistence);
            }) config.home-manager.users;

            programs.fuse.userAllowOther = true;

            # rollback service

            boot.initrd.systemd =
            let
                btrfsDevice = "/dev/disk/by-label/nixos";
                deviceUnit = "${utils.escapeSystemdPath btrfsDevice}.device";
            in
            {
                services.rollback = {
                    description = "Rollback BTRFS root subvolume";
                    wantedBy = [ "initrd.target" ];
                    before = [ "sysroot.mount" ];
                    after = [ deviceUnit ];
                    requires = [ deviceUnit ];
                    unitConfig.DefaultDependencies = "no";
                    serviceConfig.Type = "oneshot";
                    script = ''
                    mkdir /btrfs_tmp
                    mount -t btrfs ${btrfsDevice} /btrfs_tmp

                    # Delete nested subvolumes first (root)
                    btrfs subvolume list -o /btrfs_tmp/@ | cut -f9 -d' ' | while read subvolume; do
                        btrfs subvolume delete "/btrfs_tmp/$subvolume"
                    done

                    # Delete nested subvolumes first (home)
                    btrfs subvolume list -o /btrfs_tmp/@home | cut -f9 -d' ' | while read subvolume; do
                        btrfs subvolume delete "/btrfs_tmp/$subvolume"
                    done

                    if [[ -e /btrfs_tmp/@ ]]; then
                        mkdir -p /btrfs_tmp/old_roots
                        timestamp=$(date --date="@$(stat -c %Y /btrfs_tmp/@)" "+%Y-%m-%-d_%H:%M:%S")
                        mv /btrfs_tmp/@ "/btrfs_tmp/old_roots/$timestamp"
                    fi

                    delete_subvolume_recursively() {
                        IFS=$'\n'
                        for i in $(btrfs subvolume list -o "$1" | cut -f 9- -d ' '); do
                        delete_subvolume_recursively "/btrfs_tmp/$i"
                        done
                        btrfs subvolume delete "$1"
                    }

                    for i in $(find /btrfs_tmp/old_roots/ -maxdepth 1 -mtime +30); do
                        delete_subvolume_recursively "$i"
                    done

                    btrfs subvolume create /btrfs_tmp/@

                    if [[ -e /btrfs_tmp/@home ]]; then
                        mkdir -p /btrfs_tmp/old_roots
                        timestamp=$(date --date="@$(stat -c %Y /btrfs_tmp/@home)" "+%Y-%m-%-d_%H:%M:%S")
                        mv /btrfs_tmp/@home "/btrfs_tmp/old_roots/$timestamp-home"
                    fi

                    btrfs subvolume create /btrfs_tmp/@home
                    umount /btrfs_tmp
                    '';
                };
            };

            # show changes script
            environment.systemPackages = [
                (pkgs.writeShellApplication {
                    name = "show-changed";
                    runtimeInputs = [ pkgs.coreutils pkgs.findutils pkgs.gnugrep pkgs.gnused ];
                    bashOptions = [ ];
                    text = ''
                    echo "=== Home - unpersisted files (3-level summary) ==="
                    find /home -xdev -type f ! -type l 2>/dev/null \
                        | grep -v '^/persist' \
                        | sed 's|^/home/[^/]*/||' \
                        | cut -d'/' -f1-3 \
                        | sort | uniq -c | sort -rn

                    echo ""
                    echo "=== System - unpersisted files (3-level summary) ==="
                    find / -xdev -type f ! -type l 2>/dev/null \
                        | grep -v '^/persist\|^/proc\|^/sys\|^/dev\|^/home' \
                        | sed 's|^/||' \
                        | cut -d'/' -f1-3 \
                        | sort | uniq -c | sort -rn

                    echo ""
                    echo "=== Home - unpersisted directories (3-level summary) ==="
                    find /home -xdev -type d ! -type l 2>/dev/null \
                        | grep -v '^/persist' \
                        | sed 's|^/home/[^/]*/||' \
                        | cut -d'/' -f1-3 \
                        | sort | uniq -c | sort -rn

                    echo ""
                    echo "=== System - unpersisted directories (3-level summary) ==="
                    find / -xdev -type d ! -type l 2>/dev/null \
                        | grep -v '^/persist\|^/proc\|^/sys\|^/dev\|^/home' \
                        | sed 's|^/||' \
                        | cut -d'/' -f1-3 \
                        | sort | uniq -c | sort -rn
                    '';
                })
            ];
        };

    };
}
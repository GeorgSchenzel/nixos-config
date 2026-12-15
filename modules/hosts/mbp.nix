{ den, ... }:
{
  # this machine's stew hub (see modules/hosts/desktop/desktop.nix): its node name,
  # the bento site's box and the host site's dir
  den.hosts.aarch64-darwin.mbp.stew = {
    settings = {
      node = "mbp";
      default_site = "bento";
      sites = {
        bento = { driver = "bento"; box = "stews"; };
        host = { driver = "host"; root = "~/projects/stews"; };
      };
    };
  };

  # host aspect
  den.aspects.mbp = {

    includes = [
      den.aspects.nix
      den.aspects.system-defaults
      den.aspects.homeManager
      den.aspects.secrets
      den.aspects.cli-tools-desktop
      den.aspects.ai-tools
      den.aspects.vibecoding
      den.aspects.stew
      den.aspects.herdr-app
      den.aspects.ois
      den.aspects.ois-remote
      # TODO: uncomment once homelab is live
      # den.aspects.nas-client
      den.aspects.desktop-apps
      den.aspects.podman
      den.aspects.aerospace
      den.aspects.keybinds
      den.aspects.neovim
      den.aspects.zellij
      den.aspects.yazi
      den.aspects.brew
    ];

    darwin = {
      # bento's box addresses (instance.loopback, 127.77.0.0/24): macOS
      # answers only on loopback addresses configured on lo0
      launchd.daemons.bento-loopback = {
        script = ''
          for i in $(seq 1 254); do
            /sbin/ifconfig lo0 alias 127.77.0.$i up
          done
        '';
        serviceConfig = {
          RunAtLoad = true;
          KeepAlive = false;
        };
      };
      # *.stew → the stews box (writes /etc/resolver/stew: only .stew names come here)
      services.dnsmasq = {
        enable = true;
        addresses.stew = "127.77.0.10";
      };
      # port 80 of the stews box's address → its proxy's 7080 (macOS lets no user bind
      # port 80 there); in an anchor of Apple's pf.conf, which stays as it is
      launchd.daemons.bento-port80 = {
        script = ''
          if ! /sbin/pfctl -s nat 2>/dev/null | /usr/bin/grep -q 'rdr-anchor "com.apple/\*"'; then
            /sbin/pfctl -f /etc/pf.conf
          fi
          echo 'rdr pass on lo0 inet proto tcp from any to 127.77.0.10 port 80 -> 127.77.0.10 port 7080' \
            | /sbin/pfctl -a com.apple/bento -f -
          /sbin/pfctl -E
        '';
        serviceConfig = {
          RunAtLoad = true;
          KeepAlive = false;
        };
      };
    };

    # host NixOS configuration
    nixos =
      { pkgs, ... }:
      {
        environment.systemPackages = [ pkgs.hello ];
      };

    # host provides default home environment for its users
    provides.to-users.homeManager =
      { pkgs, ... }:
      {
        targets.darwin.copyApps.enable = true;

        # the stews box's fixed address, as on the desktop: *.stew and its port 80 point here
        programs.bento.settings.boxes.stews.ip = "127.77.0.10";
        programs.bento.settings.url_port = 80;

        # reads ~/.git-credentials (sops, cli-tools-desktop) for stew's https remotes,
        # after osxkeychain (git's own gitconfig)
        programs.git = {
          enable = true;
          settings.credential.helper = "store";
        };
      };
  };
}

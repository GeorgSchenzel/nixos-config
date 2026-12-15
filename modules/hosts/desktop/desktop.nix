{ den, ... }: {
  den.hosts.x86_64-linux.desktop.windowsBootDrive = "HD1f65535a2";
  den.hosts.x86_64-linux.desktop.mainDiskDevice = "/dev/nvme0n1";

  # this machine's stew hub: the node name (its site's full name is
  # `desktop/<site>`), where stews are placed by default, and its sites:
  # the `bento` site's box (the one site bento wires) and the `host`
  # site's dir. The shared repos are in the stew aspect
  # (modules/cli/stew.nix); stew.bento defaults to true there.
  den.hosts.x86_64-linux.desktop.stew = {
    settings = {
      node = "desktop";
      default_site = "bento";
      sites = {
        bento = { driver = "bento"; box = "stews"; };
        host = { driver = "host"; root = "~/projects/stews"; };
      };
    };
  };

  den.aspects.desktop = {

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
      den.aspects.audio
      den.aspects.vm
      den.aspects.cli-tools-desktop
      den.aspects.ai-tools
      den.aspects.vibecoding
      den.aspects.stew
      den.aspects.wok
      den.aspects.herdr-app
      den.aspects.ois-remote
      # TODO: uncomment once homelab is live and samba/georg_password is in secrets/example.yaml
      # den.aspects.nas-client
      den.aspects.desktop-apps
      den.aspects.game-dev
      den.aspects.desktop-environment
      den.aspects.waybar
      den.aspects.podman
      den.aspects.neovim
      den.aspects.microsandbox
      den.aspects.dictation
      den.aspects.keybinds
      den.aspects.logseq
      den.aspects.photography
      den.aspects.zellij
      den.aspects.yazi
    ];

    # host NixOS configuration
    nixos =
      { pkgs, ... }:
      {
        environment.systemPackages = [ pkgs.hello ];

        # Clean URLs for stews: http://<port>.<stew>.stew/ in a browser
        # (bento's README, Install). bento's side is in
        # provides.to-users.homeManager below (url_port, the pinned box
        # address); this is the host's: *.stew resolves to the box, port 80
        # of the box's address goes to the proxy's 7080.

        # *.stew → 127.77.0.10, everything else to the router, so .lan
        # names keep resolving. The module puts 127.0.0.1 first in
        # /etc/resolv.conf itself (resolveLocalQueries → resolvconf's
        # name_servers, above the DHCP-provided router servers), so the
        # host's queries go through this dnsmasq. no-resolv: the module's
        # resolv-file default is ignored, the router is the only upstream.
        services.dnsmasq = {
          enable = true;
          settings = {
            address = "/stew/127.77.0.10";
            server = [ "10.10.10.1" ];
            no-resolv = true;
            listen-address = "127.0.0.1";
            bind-interfaces = true;
          };
        };

        # The host's own connections to the box's port 80 → the proxy's
        # 7080 (nat OUTPUT; a redirect would send them to 127.0.0.1, where
        # nothing listens). The iptables firewall is what this host runs
        # (networking.firewall, the NixOS default; nftables is off), so the
        # rule rides its init script rather than switching to nftables.
        # The stop rule keeps reloads from stacking duplicates.
        networking.firewall = {
          extraCommands = ''
            iptables -t nat -A OUTPUT -d 127.77.0.10 -p tcp --dport 80 -j DNAT --to-destination 127.77.0.10:7080
          '';
          extraStopCommands = ''
            iptables -t nat -D OUTPUT -d 127.77.0.10 -p tcp --dport 80 -j DNAT --to-destination 127.77.0.10:7080 2>/dev/null || true
          '';
        };
      };

    # host provides default home environment for its users
    provides.to-users.homeManager =
      { pkgs, ... }:
      {
        # the bento side of the clean URLs: the box's pinned address
        # (127.77.0.10, of the default instance loopback 127.77.0.0/24 —
        # a box made before moves to its pin at its next boot, so
        # `bento restart stews` after a switch) and url_port 80: the port
        # is dropped from the URLs `bento cell ports` prints, the host
        # sends 80 to the proxy itself (the nat rule above)
        programs.bento.settings = {
          url_port = 80;
          boxes.stews.ip = "127.77.0.10";
        };
      };
  };
}

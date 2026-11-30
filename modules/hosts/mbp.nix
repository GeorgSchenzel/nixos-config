{ den, ... }:
{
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
      den.aspects.ois
      den.aspects.ois-remote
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
      };
  };
}

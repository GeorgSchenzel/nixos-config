{ den, pkgs, ... }: {

    den.aspects.audio = { host, ... }: {
        nixos = { pkgs, ... }: {
          security.rtkit.enable = true;

          services.pipewire = {
            enable = true;
            alsa.enable = true;
            alsa.support32Bit = true;
            pulse.enable = true;
            jack.enable = true;
            # x11-bell segfaults when sway's on-demand Xwayland exits
            extraConfig.pipewire."99-no-x11-bell"."context.properties"."module.x11.bell" = false;
          };

          environment.systemPackages = [ pkgs.pavucontrol ];
        };
    };
}

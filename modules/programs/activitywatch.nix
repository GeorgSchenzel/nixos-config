{ den, ... }:

{
  # ActivityWatch time tracker. Web UI: http://localhost:5600
  # Browser tracking needs the "ActivityWatch Web Watcher" Firefox add-on
  # (installed by hand; Firefox Sync carries it to the other machines).
  den.aspects.activitywatch = {
    # Linux (sway/Wayland): aw-server-rust + awatcher as user services.
    # awatcher replaces aw-watcher-window/afk, which only work on X11.
    provides.to-users.homeManager = { pkgs, lib, ... }:
      lib.mkIf pkgs.stdenv.hostPlatform.isLinux {
        services.activitywatch = {
          enable = true;
          package = pkgs.aw-server-rust;
          watchers.awatcher.package = pkgs.awatcher;
        };

        # the module starts watchers with default.target, before sway has
        # exported WAYLAND_DISPLAY; tie awatcher to the graphical session
        systemd.user.services.activitywatch-watcher-awatcher = {
          Unit = {
            After = [ "graphical-session.target" ];
            PartOf = [ "graphical-session.target" ];
          };
          Service = {
            Restart = "on-failure";
            RestartSec = 5;
          };
          Install.WantedBy = [ "graphical-session.target" ];
        };
      };

    persist-home = {
      directories = [
        ".local/share/activitywatch"
      ];
    };

    # macOS: the official app bundle (server, window/afk watchers, tray icon)
    # casks don't autostart: launch aw-qt (it spawns server + watchers) at login
    darwin = {
      homebrew.casks = [ "activitywatch" ];

      launchd.user.agents.activitywatch.serviceConfig = {
        ProgramArguments = [ "/Applications/ActivityWatch.app/Contents/MacOS/aw-qt" ];
        RunAtLoad = true;
        KeepAlive = false;
        ProcessType = "Interactive";
      };
    };
  };
}

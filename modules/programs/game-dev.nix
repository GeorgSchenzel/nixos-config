{ den, ... }:
{
  den.aspects.game-dev = {
    includes = [ den.aspects.fmod ];

    # Host Steam (FHS env, 32-bit driver stack via hardware.graphics.enable32Bit).
    # Also used by the Outrunner two-slot Steam test wrapper (game/scripts/steam-test/).
    nixos = { ... }: {
      programs.steam.enable = true;
    };

    provides.to-users.homeManager = { pkgs, lib, ... }:
      {
        # blender is cross-platform; unityhub is Linux x86_64 only in nixpkgs
        # (FHS env, bundles Editor deps). Guarded so the aspect is safe to
        # include on darwin later (unityhub is a no-op there).
        home.packages = [ pkgs.blender ] ++ lib.optionals pkgs.stdenv.hostPlatform.isLinux [ pkgs.unityhub ];
      };

    # Unity editors + projects (downloaded by Hub), license file, Hub config.
    # Note: the Hub uses lowercase XDG dirs (unityhub/unity3d).
    # Blender user prefs, add-ons and saved layouts live in ~/.config/blender.
    persist-home = {
      directories = [
        ".config/blender"
        "Unity"
        ".config/unityhub"
        ".config/unity3d"
        # EditorPrefs (incl. the accepted "Terms-<hash>" key, layouts, prefs)
        ".local/share/unity3d"
        ".local/share/unityhub"
        # Outrunner two-slot Steam test clients (HOME per slot: 1/, 2/)
        ".local/share/outrunner-steam"
      ];
    };
  };
}

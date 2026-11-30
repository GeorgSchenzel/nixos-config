{ den, inputs, ... }:

{
  den.aspects.herdr-app = {
    provides.to-users.homeManager = { config, pkgs, lib, ... }:
    let
      # the official release tarballs (manifest: releases.herdr.dev/app/latest.json), the
      # same pattern stew uses for herdr-core. Linux: the binary links fontconfig, libxcb and
      # libxkbcommon directly; GPUI dlopens the graphics/font/audio stack at runtime, so
      # those join LD_LIBRARY_PATH instead of RPATH. macOS: a notarized Herdr.app, copied untouched
      # (patching it would break its signature).
      version = "0.1.18";
      assets = {
        x86_64-linux = {
          os = "linux";
          cpu = "x86_64";
          hash = "sha256-ihHt153UCzSfcobPUZELYuIRNtr48DAFqf0sTcWDD4M=";
        };
        aarch64-linux = {
          os = "linux";
          cpu = "aarch64";
          hash = "sha256-O/UVBcsefWHmPM3CZV6IGfS0Urq+rZki/ku2/mnpE1A=";
        };
        aarch64-darwin = {
          os = "macos";
          cpu = "aarch64";
          hash = "sha256-/WRrSm2yw+m0cAvn0QFTRAy3mclgsILUq2Cl/WP5Nyo=";
        };
      };
      asset =
        assets.${pkgs.stdenv.hostPlatform.system}
        or (throw "herdr-app: no release build for ${pkgs.stdenv.hostPlatform.system}");
      isDarwin = pkgs.stdenv.hostPlatform.isDarwin;

      herdr-app = pkgs.stdenv.mkDerivation ({
        pname = "herdr-app";
        inherit version;
        src = pkgs.fetchurl {
          url = "https://releases.herdr.dev/app/${version}/herdr-app-${asset.os}-${asset.cpu}.tar.gz";
          inherit (asset) hash;
        };
        sourceRoot = ".";

        nativeBuildInputs = lib.optionals (!isDarwin) (with pkgs; [
          autoPatchelfHook
          makeWrapper
        ]);
        buildInputs = lib.optionals (!isDarwin) (with pkgs; [
          fontconfig
          libgcc
          libxcb
          libxkbcommon
        ]);

        dontConfigure = true;
        dontBuild = true;

        installPhase =
          if isDarwin then
            ''
              runHook preInstall
              mkdir -p $out/Applications $out/bin
              cp -R Herdr.app $out/Applications/
              # the app's binary is its CLI too
              printf '#!/bin/sh\nexec "%s" "$@"\n' "$out/Applications/Herdr.app/Contents/MacOS/Herdr" > $out/bin/herdr-app
              chmod +x $out/bin/herdr-app
              runHook postInstall
            ''
          else
            ''
              runHook preInstall
              install -Dm 0755 herdr-app/herdr-app $out/bin/herdr-app
              install -Dm 0644 herdr-app/herdr-app.svg $out/share/icons/hicolor/scalable/apps/herdr-app.svg
              install -Dm 0644 herdr-app/LICENSE herdr-app/THIRD-PARTY-NOTICES -t $out/share/doc/herdr-app/
              runHook postInstall
            '';

        postFixup = lib.optionalString (!isDarwin) ''
          wrapProgram $out/bin/herdr-app --prefix LD_LIBRARY_PATH : ${
            lib.makeLibraryPath (with pkgs; [
              vulkan-loader
              wayland
              fontconfig
              alsa-lib
            ])
          }
        '';

        meta = {
          description = "Herdr: an app for running coding agents, built on herdr-core";
          homepage = "https://herdr.dev";
          mainProgram = "herdr-app";
          platforms = builtins.attrNames assets;
        };
      }
      // lib.optionalAttrs isDarwin {
        dontFixup = true;
      });
    in
    {
      home.packages = [ herdr-app ];

      # the + menu's second claude account. Only usable inside boxes, where
      # bento's env_files provide CLAUDE_ACCOUNT_SECOND_TOKEN (ai-tools
      # aspect); on the host the variable is empty and claude just fails auth.
      xdg.configFile."herdr-app/programs.json".text = builtins.toJSON {
        programs.claude-second = {
          name = "Claude (second)";
          icon = "icons/claude.svg";
          run = [
            "sh"
            "-c"
            ''CLAUDE_CODE_OAUTH_TOKEN="$CLAUDE_ACCOUNT_SECOND_TOKEN" exec claude''
          ];
        };
      };

      # Linux only (home-manager asserts it); on the Mac, targets.darwin.copyApps puts
      # Herdr.app into ~/Applications/Home Manager Apps
      xdg.desktopEntries.herdr-app = lib.mkIf (!isDarwin) {
        name = "Herdr";
        comment = "Terminals and coding agents that keep running";
        exec = "herdr-app";
        icon = "${herdr-app}/share/icons/hicolor/scalable/apps/herdr-app.svg";
        terminal = false;
        categories = [ "Development" ];
      };
    };

    persist-home = {
      directories = [
        # settings, keys, layouts, own mods and their state; Herdr's shipped
        # mods/layouts are rewritten on every start anyway, and the declarative
        # links (programs.json, stew's panel) re-land here on every activation
        ".config/herdr-app"
      ];
    };
  };
}

{ den, inputs, lib, ... }:

let
  # Karabiner runs shell_command with a bare system PATH. Prefer a local dev
  # build in ~/.cargo/bin, fall back to the nix-installed mise.
  # console_user_server leaks its pid-file lock fd into shell_command children;
  # a long-lived mise daemon would then hold the lock and keep the restarted
  # server (after a rebuild) exiting with "another process is running".
  mise = cmd: ''exec 3>&- 4>&- 5>&- 6>&- 7>&- 8>&- 9>&-; PATH="$HOME/.cargo/bin:/etc/profiles/per-user/$USER/bin:/run/current-system/sw/bin:$PATH" mise ${cmd}'';
in
{
  # nixpkgs pinned (rev in the URL, so `nix flake update` leaves it) for the
  # Karabiner 14.x override below: its store path depends on nixpkgs' build
  # tools, and every new path makes macOS re-ask for input monitoring and
  # re-notify "Background Items Added". Drop together with the override.
  flake-file.inputs.nixpkgs-karabiner.url =
    "github:NixOS/nixpkgs/d9479961b0aad699cf4ab2f6b5b4d8751dabeaea";

  # Per-host keyboard customization. Currently: caps = ctrl+alt+cmd (hold
  # only; a tap does nothing) — same chord as the silakka54's WM thumb key
  # (swap-invariant under macOS's ctrl↔cmd modifier swap).
  # The darwin part (Karabiner) applies wherever this aspect is included on a
  # mac; the nixos part (keyd) applies on linux.
  den.aspects.keybinds = {
    nixos = {
      services.keyd = {
        enable = true;
        keyboards.default = {
          ids = [ "*" ];
          settings = {
            # hold caps for the hyper chord; tap does nothing
            main.capslock = "layer(hyper)";
            "hyper:C-M-A" = { };
          };
        };
      };
    };

    darwin =
      { pkgs, ... }:
      let
        karabinerPkgs = inputs.nixpkgs-karabiner.legacyPackages.${pkgs.stdenv.hostPlatform.system};
      in
      {
        # 14.x: nix-darwin's module doesn't support the 15.x app architecture
        # (nix-darwin#1041, fix pending in #1679). Revisit when that lands.
        # Built from the pinned nixpkgs-karabiner (see the input above).
        services.karabiner-elements = {
          enable = true;
          package = karabinerPkgs.karabiner-elements.overrideAttrs (old: {
            version = "14.13.0";
            src = karabinerPkgs.fetchurl {
              url = "https://github.com/pqrs-org/Karabiner-Elements/releases/download/v14.13.0/Karabiner-Elements-14.13.0.dmg";
              hash = "sha256-gmJwoht/Tfm5qMecmq1N6PSAIfWOqsvuHU8VDJY8bLw=";
            };
          });
        };
      };

    provides.to-users.homeManager =
      { pkgs, lib, ... }:
      lib.mkIf pkgs.stdenv.hostPlatform.isDarwin {
        # NB: managed declaratively — edits made in Karabiner's GUI cannot be
        # saved back (the file is a read-only symlink into the store).
        xdg.configFile."karabiner/karabiner.json".text = builtins.toJSON {
          profiles = [
            {
              name = "Default";
              selected = true;
              complex_modifications.rules = [
                {
                  description = "Caps Lock: hold = ctrl+alt+cmd";
                  manipulators = [
                    {
                      type = "basic";
                      from = {
                        key_code = "caps_lock";
                        modifiers.optional = [ "any" ];
                      };
                      # mise overlay stays up while the WM modifier is held.
                      # Only the last `to` event is held while caps is down,
                      # so the chord goes last.
                      to = [
                        { shell_command = mise "overlay show --close-on none"; }
                        {
                          key_code = "left_control";
                          modifiers = [ "left_option" "left_command" ];
                        }
                      ];
                      to_after_key_up = [
                        { shell_command = mise "overlay hide"; }
                      ];
                    }
                  ];
                }
                # silakka54 only: HRM ctrl (f/j) acts as ⌘ for copy/paste
                # etc. WM chord is left ctrl+alt+gui — the modifier set is
                # invariant under this swap, so AeroSpace binds match either
                # way.
                {
                  description = "Swap ctrl and cmd on silakka54";
                  manipulators = [
                    {
                      type = "basic";
                      from = {
                        key_code = "left_control";
                        modifiers.optional = [ "any" ];
                      };
                      to = [ { key_code = "left_command"; } ];
                      conditions = [
                        {
                          type = "device_if";
                          identifiers = [ { vendor_id = 65261; } ];
                        }
                      ];
                    }
                    {
                      type = "basic";
                      from = {
                        key_code = "left_command";
                        modifiers.optional = [ "any" ];
                      };
                      to = [ { key_code = "left_control"; } ];
                      conditions = [
                        {
                          type = "device_if";
                          identifiers = [ { vendor_id = 65261; } ];
                        }
                      ];
                    }
                  ];
                }
                # Keyboard is misdetected as ANSI, so the ISO <> key and the
                # ^° key (grave_accent_and_tilde) report swapped key codes.
                # Excluded for the silakka54 split (vendor 0xFEED): it sends
                # correct PC/ISO usages and is typed ISO in macOS, so the
                # swap would double-remap it.
                {
                  description = "Swap <> and ^° keys (fix ANSI/ISO mismatch)";
                  manipulators = [
                    {
                      type = "basic";
                      from = {
                        key_code = "grave_accent_and_tilde";
                        modifiers.optional = [ "any" ];
                      };
                      to = [ { key_code = "non_us_backslash"; } ];
                      conditions = [
                        {
                          type = "device_unless";
                          identifiers = [ { vendor_id = 65261; } ];
                        }
                      ];
                    }
                    {
                      type = "basic";
                      from = {
                        key_code = "non_us_backslash";
                        modifiers.optional = [ "any" ];
                      };
                      to = [ { key_code = "grave_accent_and_tilde"; } ];
                      conditions = [
                        {
                          type = "device_unless";
                          identifiers = [ { vendor_id = 65261; } ];
                        }
                      ];
                    }
                  ];
                }
              ];
            }
          ];
        };
      };
  };
}

{ den, inputs, ... }:

{
  flake-file.inputs.bento = {
    url = "git+ssh://git@github.com/GeorgSchenzel/bento";
    # bento builds against this flake's nixpkgs, and so do the boxes' agent
    # tools (the module's defaults pin its nixpkgs input's rev): the host's
    # channel release, whose packages are in cache.nixos.org, so boxes never
    # compile an agent. (A tip of nixpkgs-unstable can lack a cached build.)
    inputs.nixpkgs.follows = "nixpkgs";
  };

  den.aspects.ai-tools = {
    provides.to-users.homeManager = { config, pkgs, lib, ... }:
    let
      # the claude accounts, each one's host login dir and its box token
      # together: the host's `claude-<name>` runs with `dir`, a box's
      # `claude-<name>` with `secret`, which must be a `setup-token` made
      # from that same login (`claude-<name> setup-token` on the host).
      # The old ~/.claude-2 login is gone; its dir only stays persisted for
      # the history in it.
      claudeAccounts = {
        personal = { dir = ".claude"; secret = "bento/claude-token-personal"; };
        work = { dir = ".claude-3"; secret = "bento/claude-token-work"; };
      };
      # older host command names, kept as aliases: name -> account
      claudeAliases = { claude2 = "work"; };
      # every host claude command -> its config dir
      claudeWrappers =
        lib.mapAttrs' (name: a: lib.nameValuePair "claude-${name}" a.dir) claudeAccounts
        // lib.mapAttrs (_: account: claudeAccounts.${account}.dir) claudeAliases;
      # the login dirs other than ~/.claude, which share its history
      extraClaudeDirs = lib.remove ".claude"
        (lib.unique (map (a: a.dir) (lib.attrValues claudeAccounts)));
      # Claude Code sweeps session transcripts (projects/, todos/ ...) older
      # than cleanupPeriodDays (default 30) shortly after startup, eating
      # history; there is no "never" value, so keep them ten years instead
      claudeRetentionDays = 3650;
      # settings.json is per account, and every account's sweep deletes from
      # the shared ~/.claude/projects: all config dirs need the key
      claudeConfigDirs = [ ".claude" ] ++ extraClaudeDirs;
      jq = lib.getExe pkgs.jq;
      # the one shared skills dir: stew links its skills in
      # (services.stew.hostSkills.dir), bento copies it into every box
      # (programs.bento.skillsFrom), the host's harnesses read it through
      # their skills dirs, which are symlinks to it
      sharedSkillsDir = ".agents/skills";
      harnessSkillsDirs =
        map (dir: "${dir}/skills") claudeConfigDirs
        ++ [ ".config/opencode/skills" ".gemini/antigravity-cli/skills" ];
    in
    {
      # bento via its home-manager module: puts bento on PATH (the stew
      # units' login shell finds it there). The wok and stew channels are
      # set by their own modules (wok, stew aspects) with this one
      # imported; git hosts get the token files from the vault; claude
      # accounts point at their token files (every box gets every token,
      # the default one active), opencode providers at their API key
      # files. Runs on Linux (KVM) and Apple Silicon alike; the module has
      # no systemd parts.
      imports = [ inputs.bento.homeManagerModules.bento ];

      programs.bento = {
        enable = true;
        # box tools follow the flake inputs, so `nix flake update` updates
        # them; the agents (claude, opencode) too: their tool refs default
        # to bento's nixpkgs, which follows this flake's nixpkgs input
        settings.tools = {
          wok = "github:GeorgSchenzel/wok/${inputs.wok.rev}#wok";
          # what the host's agents run (cli-tools-desktop) in every box too
          just = "github:NixOS/nixpkgs/${inputs.nixpkgs.rev}#just";
          uv = "github:NixOS/nixpkgs/${inputs.nixpkgs.rev}#uv";
          devenv = "github:NixOS/nixpkgs/${inputs.nixpkgs.rev}#devenv";
        };
        settings.git = {
          "github.com" = config.sops.secrets."git/github-com".path;
          "gitlab.com" = config.sops.secrets."git/gitlab-com".path;
          "gitlab.tuwien.ac.at" = config.sops.secrets."git/gitlab-tuwien".path;
        };
        # every enabled agent preset gets a copy of the shared skills dir in
        # its own guest skills dir at each boot; bento writes its generated
        # box-agents skill into the shared dir too
        skillsFrom = "~/${sharedSkillsDir}";
        # claude: every box gets every account's token as
        # CLAUDE_ACCOUNT_<NAME>_TOKEN, the default account's as the active
        # login. `model`: with a token alone claude doesn't know the
        # account's plan and starts on its plain default.
        agents.claude = {
          enable = true;
          accounts = lib.mapAttrs (_: a: config.sops.secrets.${a.secret}.path) claudeAccounts;
          defaultAccount = "personal";
          model = "opus";
          # `claude --model fable` runs on the work account
          modelAccounts.fable = "work";
        };
        # antigravity (agy): sign in with `agy` inside the box (a Gemini
        # API key doesn't cover the Google subscription). antigravity-cli is
        # unfree; bento builds box tools with NIXPKGS_ALLOW_UNFREE=1 itself
        agents.antigravity = {
          enable = true;
        };
        # opencode: each provider's key lands in the box environment and the
        # generated box opencode.json points at it. `settings` carry the
        # host's (model); boxes' permissions are forced to allow anyway.
        agents.opencode = {
          enable = true;
          apiKeyFiles = {
            zai-coding-plan = config.sops.secrets.zai-api-key.path;
            aqueduct = config.sops.secrets.aqueduct-api-key.path;
          };
          settings = config.programs.opencode.settings;
        };
        # the boxes' global instructions: stew's and bento's parts come from
        # their modules; my own text goes after them
        instructions = lib.mkAfter "";
      };

      # installs claude-code (the account wrappers below exec its
      # finalPackage) and writes ~/.claude/CLAUDE.md from `context` (stew
      # adds its part; mine goes after it). The other accounts' config dirs
      # link their CLAUDE.md to it (home.file below). configDir is pinned so
      # the stateVersion default (~/.config/claude) never applies.
      programs.claude-code = {
        enable = true;
        configDir = "${config.home.homeDirectory}/.claude";
        context = lib.mkAfter "";
      };

      home.packages = [
        pkgs.lima
        # Google's Antigravity agent TUI (`agy`); state lives in ~/.gemini
        pkgs.antigravity-cli
      ] ++ lib.mapAttrsToList (name: dir: pkgs.writeShellScriptBin name ''
        export CLAUDE_CONFIG_DIR="$HOME/${dir}"
        exec "${lib.getExe config.programs.claude-code.finalPackage}" "$@"
      '') claudeWrappers ++ [
        # $HOME expands at runtime: nix only splices the literal into the script.
        (pkgs.writeShellScriptBin "bento-dev" ''
          exec "$HOME/.cargo/bin/bento" "$@"
        '')
      ];

      # Keep ~/.claude.json inside ~/.claude so a single persisted directory
      # covers auth, history and settings. Claude rewrites .claude.json via
      # atomic rename, which breaks on a bind-mounted single file.
      home.sessionVariables.CLAUDE_CONFIG_DIR = "${config.home.homeDirectory}/.claude";

      # Share prompt history and session transcripts between all accounts.
      # Auth (.claude.json), settings and live session state stay per-account.
      # paste-cache holds pasted text referenced from history.jsonl; CLAUDE.md
      # is the one programs.claude-code writes into ~/.claude.
      home.file = lib.mergeAttrsList (map (dir: lib.genAttrs
        (map (name: "${dir}/${name}") [ "history.jsonl" "projects" "file-history" "paste-cache" "plans" "CLAUDE.md" ])
        (path: {
          source = config.lib.file.mkOutOfStoreSymlink
            "${config.home.homeDirectory}/.claude/${lib.removePrefix "${dir}/" path}";
        })) extraClaudeDirs)
        # every host harness's skills dir is the shared one
        // lib.genAttrs harnessSkillsDirs (_: {
          source = config.lib.file.mkOutOfStoreSymlink
            "${config.home.homeDirectory}/${sharedSkillsDir}";
        });

      # The host accounts' settings.json: claude rewrites the file itself
      # (/config changes), so merge the retention key and auto-memory off
      # (autoMemoryEnabled = false) in with jq at every activation rather
      # than manage it with home.file -- claude's rewrite
      # would clobber a symlink (the same reason .claude.json stays out of
      # home.file above). Everything an account set itself (theme, model,
      # marketplaces) is left alone, and so is a broken settings.json, for
      # claude to complain about.
      home.activation.claudeRetention = lib.hm.dag.entryAfter [ "writeBoundary" ]
        (lib.concatMapStrings (dir: ''
          f="${config.home.homeDirectory}/${dir}/settings.json"
          if [ ! -f "$f" ]; then
            mkdir -p "$(dirname "$f")"
            printf '{}' > "$f"
          elif ! ${jq} -e . "$f" > /dev/null 2>&1; then
            echo "claudeRetention: $f is not valid JSON, leaving it alone" >&2
          elif ${jq} '.cleanupPeriodDays = ${toString claudeRetentionDays} | .autoMemoryEnabled = false' "$f" > "$f.tmp"; then
            mv "$f.tmp" "$f"
          else
            rm -f "$f.tmp"
            echo "claudeRetention: could not update $f" >&2
          fi
        '') claudeConfigDirs);

      # also writes ~/.config/opencode/AGENTS.md from `context` (stew's part,
      # then mine)
      programs.opencode = {
        enable = true;
        context = lib.mkAfter "";
        settings = {
          model = "zai-coding-plan/glm-5.3";
          permission = {
            "*" = "allow";
            doom_loop = "ask";
            external_directory."*" = "ask";
            read = {
              "*" = "allow";
              "*.env" = "deny";
              "*.env.*" = "deny";
              "*.env.example" = "allow";
            };
          };
        };
      };

      sops.secrets = {
        zai-api-key = { };
        aqueduct-api-key = { };
      }
      # claude accounts' token files (agents.claude.accounts)
      // lib.listToAttrs (map (a: lib.nameValuePair a.secret { })
        (lib.attrValues claudeAccounts));

      sops.templates."opencode-auth.json" = {
        path = "${config.home.homeDirectory}/.local/share/opencode/auth.json";
        content = builtins.toJSON {
          zai-coding-plan = {
            type = "api";
            key = config.sops.placeholder.zai-api-key;
          };
          aqueduct = {
            type = "api";
            key = config.sops.placeholder.aqueduct-api-key;
          };
        };
      };
    };

    persist-home = {
      directories = [
        ".local/share/opencode"
        ".local/state/opencode"
        ".claude"
        ".claude-2"
        ".claude-3"
        ".gemini"
        ".local/share/bento"
        # the shared skills dir: the harness links point here, so whatever an
        # agent writes into its skills dir (claude's synced/) lands in it
        ".agents/skills"
        # hc cores' state (the hub's machines, each stew's terminals): with it
        # a reboot reconnects the stews and brings their shells back by itself
        ".local/state/herdr-core"
      ];
    };
  };
}

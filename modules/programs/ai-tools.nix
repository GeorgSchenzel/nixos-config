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
      # host-side extra claude logins: `claude<n>` runs with ~/.claude-<n>
      extraClaudeAccounts = [ "2" "3" ];
    in
    {
      # bento via its home-manager module: puts bento on PATH and lets
      # stew's services.stew pick the package up for its units (extraPackages).
      # The wok channel points boxes at the GPU job daemon (wok aspect);
      # git hosts get the token files from the vault; claude accounts point
      # at their token files (every box gets every token, the default one
      # active), opencode providers at their API key files.
      imports = [ inputs.bento.homeManagerModules.bento ];

      programs.bento = {
        enable = true;
        settings.channels.wok.socket = "~/.local/share/wok/wok.sock";
        # box tools follow the flake inputs, so `nix flake update` updates them
        settings.tools.wok = "github:GeorgSchenzel/wok/${inputs.wok.rev}#wok";
        git = {
          "github.com" = config.sops.secrets."git/github-com".path;
          "gitlab.com" = config.sops.secrets."git/gitlab-com".path;
        };
        # claude: every box gets every account's token as
        # CLAUDE_ACCOUNT_<NAME>_TOKEN, the default account's as the active
        # login. `model`: with a token alone claude doesn't know the
        # account's plan and starts on its plain default.
        agents.claude = {
          enable = true;
          accounts = {
            main = config.sops.secrets."bento/claude-token".path;
            second = config.sops.secrets."bento/claude-token-2".path;
          };
          defaultAccount = "main";
          model = "opus";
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
      };

      home.packages = [
        pkgs.lima
        pkgs.claude-code
        # Google's Antigravity agent TUI (`agy`); state lives in ~/.gemini
        pkgs.antigravity-cli
      ] ++ map (n: pkgs.writeShellScriptBin "claude${n}" ''
        export CLAUDE_CONFIG_DIR="$HOME/.claude-${n}"
        exec "${lib.getExe pkgs.claude-code}" "$@"
      '') extraClaudeAccounts ++ [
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
      # paste-cache holds pasted text referenced from history.jsonl.
      home.file = lib.mergeAttrsList (map (n: lib.genAttrs
        (map (name: ".claude-${n}/${name}") [ "history.jsonl" "projects" "file-history" "paste-cache" "plans" ])
        (path: {
          source = config.lib.file.mkOutOfStoreSymlink
            "${config.home.homeDirectory}/.claude/${lib.removePrefix ".claude-${n}/" path}";
        })) extraClaudeAccounts);

      programs.opencode = {
        enable = true;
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
        # claude accounts' token files (agents.claude.accounts)
        "bento/claude-token" = { };
        "bento/claude-token-2" = { };
      };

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
      ];
    };
  };
}

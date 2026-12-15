{ den, lib, inputs, ... }:

{
  flake-file.inputs.sops-nix = {
    url = "github:Mic92/sops-nix";
    inputs.nixpkgs.follows = "nixpkgs";
  };

  den.aspects.secrets = {
    nixos = { config, ... }: {
      imports = [ inputs.sops-nix.nixosModules.sops ];
      sops = {
        defaultSopsFile = lib.mkDefault ../../secrets/example.yaml;
        age.sshKeyPaths = [
          (if (config.environment.persistence or { }) ? "/persist/system"
           then "/persist/system/etc/ssh/ssh_host_ed25519_key"
           else "/etc/ssh/ssh_host_ed25519_key")
        ];
      };
    };

    darwin = {
      imports = [ inputs.sops-nix.darwinModules.sops ];
      sops = {
        defaultSopsFile = lib.mkDefault ../../secrets/example.yaml;
        age.sshKeyPaths = [ "/etc/ssh/ssh_host_ed25519_key" ];
      };
    };


    provides.to-users.homeManager = { config, pkgs, ... }: {
      imports = [ inputs.sops-nix.homeManagerModules.sops ];
      home.packages = [ pkgs.sops pkgs.ssh-to-age ];
      # .sops.yaml lists ssh-to-age converted recipients; sops would treat
      # ~/.ssh/id_ed25519 as an ssh identity (no match), and on darwin it looks
      # for keys.txt under ~/Library. Derive the age key from the ssh key instead.
      # Resolve ssh-to-age via PATH, not a store path: session vars are only
      # sourced once per login, so a baked store path goes stale after GC.
      home.sessionVariables.SOPS_AGE_KEY_CMD =
        "ssh-to-age -private-key -i ${config.home.homeDirectory}/.ssh/id_ed25519";
      sops = {
        defaultSopsFile = lib.mkDefault ../../secrets/example.yaml;
        age.sshKeyPaths = [ "${config.home.homeDirectory}/.ssh/id_ed25519" ];
      };
    };
  };
}

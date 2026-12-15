{ den, lib, inputs, ... }:
{
  imports = [
    (inputs.flake-file.flakeModules.dendritic or { })
    (inputs.den.flakeModules.dendritic or { })
  ];

  # other inputs may be defined at a module using them.
  flake-file.inputs = {
    den.url = "github:vic/den";
    darwin = {
      url = "github:nix-darwin/nix-darwin";
      inputs.nixpkgs.follows = "nixpkgs";
    };
    flake-file.url = "github:vic/flake-file";
    home-manager = {
      url = "github:nix-community/home-manager";
      inputs.nixpkgs.follows = "nixpkgs";
    };
  };

  # enable hm by default
  den.schema.user.classes = lib.mkDefault [ "homeManager" ];

  # host<->user provides
  den.policies.expose-persist-home = { host, user, ... }:
    let inherit (den.lib.policy) pipe; in
    [ (pipe.from "persist-home" [ pipe.expose ]) ];

  den.schema.host.includes = [
    den.batteries.hostname
    den.batteries.mutual-provider
  ];

  den.schema.user.includes = [
    den.provides.mutual-provider
    den.policies.expose-persist-home
  ];

  # quirks
  den.quirks.persist-system = {
    description = "Files and directories to persist in the system.";
  };

  den.quirks.persist-home = {
    description = "Files and directories to persist in the user home.";
  };

  den.quirks.persist-server = {
    description = "Files and directories to persist for server services.";
  };
}

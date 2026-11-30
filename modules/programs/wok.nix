{ den, inputs, ... }:

{
  flake-file.inputs.wok.url = "git+ssh://git@github.com/GeorgSchenzel/wok";

  den.aspects.wok = {
    provides.to-users.homeManager = { config, pkgs, lib, ... }: {
      imports = [ inputs.wok.homeManagerModules.default ];

      # socket-activated GPU job daemon on ~/.local/share/wok/wok.sock.
      # With bento's module imported (ai-tools aspect) the module sets the
      # boxes' wok channel to the socket itself; the jail's tools
      # (sway, grim, tar, find, coreutils, bash) are the module's own.
      # Nothing persisted: the socket dir is recreated per boot, job
      # results are downloaded by clients, and ~/.local/state/wok (scratch:
      # job dirs, the lanes' locks) sits on /home's btrfs — real disk, not
      # tmpfs, so the 4 GiB uploads and 8 GiB results never live in RAM.
      services.wok.enable = true;
    };
  };
}

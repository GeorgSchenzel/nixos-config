{ den, lib, ... }: {
  den.hosts.x86_64-linux.homelab.mainDiskDevice = "/dev/TODO";

  den.aspects.homelab = {
    includes = [
      den.aspects.bootloader
      den.aspects.disko
      den.aspects.nix
      den.aspects.system-defaults
      den.aspects.homeManager
      den.aspects.secrets
      den.aspects.impermanence
      den.aspects.ssh
      den.aspects.firmware
      den.aspects.vm
      den.aspects.cli-tools
      den.aspects.podman
      den.aspects.neovim
      den.aspects.zellij
    ];

    nixos = { pkgs, ... }: {
      time.timeZone = "Europe/Vienna";

      networking.useDHCP = lib.mkDefault true;
      networking.firewall.enable = true;

      # Do not inherit the dev placeholder password on the server;
      # access is SSH key-only, and passwordless sudo enables remote nixos-rebuild --sudo.
      users.users.georg.password = lib.mkForce null;
      security.sudo.wheelNeedsPassword = false;

      # xterm-ghostty & co: ssh clients carry their $TERM over, so the
      # server needs matching terminfo entries for sane line editing
      environment.enableAllTerminfo = true;
    };

    provides.to-users.homeManager = { pkgs, ... }: {
    };
  };
}

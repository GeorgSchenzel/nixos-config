{ den, ... }:
{
  # Not included anywhere; add `den.aspects.ide` to a host or user to install.
  den.aspects.ide = {
    provides.to-users.homeManager = { pkgs, ... }: {
      home.packages = with pkgs; [
        jetbrains.pycharm
        jetbrains.idea
      ];
    };
  };
}

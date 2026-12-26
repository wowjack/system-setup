# Every module in this repository. The flake adds this to every system
# (flake.nix, mkNixos), so hosts never import modules themselves:
# - core/ applies to every host.
# - features/ declare `local.<feature>.enable` options, all off by default;
#   a host turns on the ones it wants in hosts/<host>/default.nix.
{
  imports = [
    ./core
    ./features/desktop
    ./features/development
    ./features/gaming
    ./features/server
    ./features/virtualisation
    ./features/vpn
  ];
}

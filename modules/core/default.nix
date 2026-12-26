# Configuration every host gets, headless or not.
{
  imports = [
    ./nix.nix
    ./boot.nix
    ./locale.nix
    ./networking.nix
    ./storage.nix
    ./secrets.nix
    ./wireguard
    ./users.nix
    ./shell.nix
    ./tailscale.nix
  ];

  # The user's Home Manager configuration shared by every host. Features add
  # their own Home Manager modules the same way (home-manager.sharedModules).
  home-manager.sharedModules = [ ./home ];
}

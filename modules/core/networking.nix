# Network connections are managed by NetworkManager on every host: the
# WireGuard VPN profiles (./wireguard) are loaded into it, and `user` may manage
# connections without a password prompt (the `networkmanager` group, users.nix).
{
  networking.networkmanager.enable = true;
}

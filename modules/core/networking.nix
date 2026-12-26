# Network connections are managed by NetworkManager on every host. `user` may
# manage them without a password prompt (the `networkmanager` group, users.nix),
# and local.vpn loads its profiles into it.
{
  networking.networkmanager.enable = true;
}

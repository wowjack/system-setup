# The installer for a new machine (README.md, "Installing on a new machine"):
# `nix run .#install -- <host>`. Every tool it runs is pinned by flake.lock.
{ pkgs, disko }:
pkgs.writeShellApplication {
  name = "install";
  runtimeInputs = with pkgs; [
    disko
    git
    age
    coreutils
    gnused
    gawk
    util-linux # lsblk, mountpoint
    nixos-install-tools # nixos-install, nixos-generate-config, nixos-enter
  ];
  text = builtins.readFile ./install.sh;
}

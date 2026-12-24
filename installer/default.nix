# The installer for a new machine (README.md, "Installing on a new machine"):
# `nix run .#install -- <host>`. Every tool it runs is pinned by flake.lock.
# The NixOS install tools are an argument so checks/installer-disks.nix can
# replace them with stubs.
{
  pkgs,
  disko,
  nixosInstallTools ? pkgs.nixos-install-tools,
}:
pkgs.writeShellApplication {
  name = "install";
  runtimeInputs = with pkgs; [
    disko
    git
    age
    jq
    coreutils
    gnused
    gawk
    util-linux # lsblk, wipefs, blockdev, findmnt, mountpoint
    nixosInstallTools # nixos-install, nixos-generate-config, nixos-enter
  ];
  # Checks hosts/<host>/disko.nix before any disk is touched.
  runtimeEnv.INSTALLER_LAYOUT_CHECK = "${./layout.nix}";
  text = builtins.readFile ./install.sh;
}

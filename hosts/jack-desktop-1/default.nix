# Settings specific to this machine. Everything in modules/core applies to it
# automatically; `local` below picks the optional features (modules/features).
# The disk layout is in ./disko.nix; other hardware (kernel modules, CPU
# microcode) is in ./hardware-configuration.nix, generated on the machine itself.
# Its NixOS release is the `nixpkgs` input in flake.nix.
{ pkgs, ... }:
{
  imports = [
    ./power.nix
    # The disk is only chosen (and erased) when installing; afterwards filesystems
    # are found by partition label, so this device path is never used.
    (import ./disko.nix { device = "/dev/disk/by-id/chosen-at-install"; })
  ];

  networking.hostName = "jack-desktop-1";

  local = {
    desktop = {
      enable = true;
      hyprland.enable = true;
      apps = {
        office.enable = true;
        #research.enable = true; nixpkgs zotero wants an insecure package, using flatpak instead
        communication.enable = true;
        media.enable = true;
      };
      flatpak.enable = true;
    };
    gaming.enable = true;
    virtualisation.enable = true;
  };

  services.flatpak.packages = [ "org.zotero.Zotero" ];

  # GPU monitor for this machine's AMD graphics card.
  home-manager.users.user.home.packages = [ pkgs.amdgpu_top ];

  # The NixOS release this machine was first installed with. It controls the
  # defaults for stateful data (databases, etc.), NOT the package versions.
  # Do not change it after installation. Home Manager uses the same value.
  system.stateVersion = "26.05";
}

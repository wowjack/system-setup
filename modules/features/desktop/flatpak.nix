# Flatpak apps from Flathub: `local.desktop.flatpak.enable`. For applications
# nixpkgs can't provide (or can't provide safely); prefer nixpkgs otherwise
# (ARCHITECTURE.md, "Design decisions"; risks in SECURITY.md, "Flatpak").
#
# App groups list theirs in ./apps.nix. A host can add more, by Flathub ID, with
# nix-flatpak's option (flake.nix):
#   services.flatpak.packages = [ "org.example.App" ];
# On every switch, a system service installs the listed apps and uninstalls
# ones that were removed from the list. Apps installed by hand with
# `flatpak install` are left alone.
{ config, lib, ... }:
let
  cfg = config.local.desktop.flatpak;
in
{
  options.local.desktop.flatpak.enable =
    lib.mkEnableOption "Flatpak apps from Flathub (requires local.desktop)";

  config = {
    assertions = [
      {
        assertion = cfg.enable -> config.local.desktop.enable;
        message = "local.desktop.flatpak.enable requires local.desktop.enable.";
      }
      {
        assertion = config.services.flatpak.packages != [ ] -> cfg.enable;
        message = "services.flatpak.packages lists apps, but local.desktop.flatpak.enable is off, so they would not be installed.";
      }
    ];

    services.flatpak = lib.mkIf cfg.enable {
      enable = true;
      # Flatpak apps aren't pinned by flake.lock, so update them weekly to get
      # their security fixes. A switch itself only installs and uninstalls.
      update.auto = {
        enable = true;
        onCalendar = "weekly";
      };
    };
  };
}

# A Hyprland session, offered by GDM next to GNOME: `local.desktop.hyprland.enable`.
# Both sessions share the same apps, settings (dconf), keyring and audio; the
# Hyprland-only helpers are configured in ./home.nix and only start inside a
# Hyprland session.
{ config, lib, ... }:
let
  cfg = config.local.desktop.hyprland;
in
{
  options.local.desktop.hyprland.enable =
    lib.mkEnableOption "the Hyprland session (requires local.desktop)";

  config = lib.mkIf cfg.enable {
    assertions = [
      {
        assertion = config.local.desktop.enable;
        message = "local.desktop.hyprland.enable requires local.desktop.enable.";
      }
    ];

    programs.hyprland.enable = true;

    # hyprlock (Hyprland's lock screen) authenticates through PAM.
    # Not using `programs.hyprlock.enable`: it also enables a system-wide hypridle
    # service that would start in GNOME sessions too.
    security.pam.services.hyprlock = {
      # On hosts with a fingerprint reader (services.fprintd), keep hyprlock from
      # waiting for a finger before accepting a password.
      fprintAuth = false;
    };

    home-manager.sharedModules = [ ./home.nix ];
  };
}

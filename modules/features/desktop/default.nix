# Graphical desktop: `local.desktop.enable`.
# GDM with the GNOME session, the hardware services a desktop needs (audio,
# Bluetooth), and the user's desktop settings and base applications (./home).
# Optional extras on top of it, each with its own switch:
# - ./hyprland: a Hyprland session next to GNOME (`local.desktop.hyprland.enable`)
# - ./apps.nix: groups of applications (`local.desktop.apps.<group>.enable`)
# - ./flatpak.nix: Flatpak apps from Flathub (`local.desktop.flatpak.enable`)
{
  config,
  lib,
  pkgs,
  ...
}:
let
  cfg = config.local.desktop;
in
{
  imports = [
    ./hyprland
    ./apps.nix
    ./flatpak.nix
  ];

  options.local.desktop.enable = lib.mkEnableOption "the graphical desktop (GDM, GNOME, audio, Bluetooth, desktop apps)";

  config = lib.mkIf cfg.enable {
    services.displayManager.gdm.enable = true;
    services.desktopManager.gnome.enable = true;

    # Ghostty (./home) replaces GNOME Console, also for terminal programs
    # started from the app grid.
    environment.gnome.excludePackages = [ pkgs.gnome-console ];
    xdg.terminal-exec = {
      enable = true;
      settings.default = [ "com.mitchellh.ghostty.desktop" ];
    };

    hardware.bluetooth.enable = true;

    services.pulseaudio.enable = false;
    security.rtkit.enable = true;
    services.pipewire = {
      enable = true;
      alsa.enable = true;
      alsa.support32Bit = true;
      pulse.enable = true;
      wireplumber.enable = true;
    };

    # VS Code (./home), its FHS wrapper (vscode.fhs) should it be used instead,
    # and its Claude Code extension.
    nixpkgs.config.allowUnfreePackages = [
      "code"
      "vscode"
      "vscode-extension-anthropic-claude-code"
    ];

    home-manager.sharedModules = [ ./home ];
  };
}

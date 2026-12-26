# Groups of desktop applications, each switched on separately:
# `local.desktop.apps.<group>.enable`. They need `local.desktop.enable`.
# The applications every desktop gets are in ./home/default.nix.
#
# To add a group, add an entry to `groups`; it gets its option automatically.
# `flatpaks` (optional) lists apps to install from Flathub (./flatpak.nix).
{
  config,
  lib,
  pkgs,
  ...
}:
let
  cfg = config.local.desktop.apps;

  groups = {
    office = {
      description = "office and writing apps (Obsidian, LibreOffice, TeX Live, Okular)";
      packages = with pkgs; [
        obsidian
        libreoffice
        texliveMedium
        kdePackages.okular
      ];
      unfree = [ "obsidian" ];
    };
    # On NixOS 26.11, nixpkgs' Zotero bundles Firefox ESR 140, which is past its
    # end of life and refused as insecure, so it comes from Flathub. Once it
    # bundles a supported Firefox, use `packages = [ pkgs.zotero ];` instead.
    research = {
      description = "research apps (Zotero; requires local.desktop.flatpak)";
      packages = [ ];
      flatpaks = [ "org.zotero.Zotero" ];
      unfree = [ ];
    };
    communication = {
      description = "communication apps (Discord, Slack, Zoom)";
      packages = with pkgs; [
        discord
        slack
        zoom-us
      ];
      unfree = [
        "discord"
        "discord-unwrapped" # split out of `discord` in NixOS 26.11
        "slack"
        "zoom"
      ];
    };
    media = {
      description = "media apps (VLC, OBS Studio, EasyEffects, qBittorrent, ffmpeg)";
      packages = with pkgs; [
        vlc
        obs-studio
        easyeffects
        qbittorrent
        ffmpeg
      ];
      unfree = [ ];
    };
  };

  enabled = lib.filterAttrs (name: _: cfg.${name}.enable) groups;
in
{
  options.local.desktop.apps = lib.mapAttrs (_: group: {
    enable = lib.mkEnableOption "${group.description} (requires local.desktop)";
  }) groups;

  config = {
    assertions = lib.mapAttrsToList (name: _: {
      assertion = config.local.desktop.enable;
      message = "local.desktop.apps.${name}.enable requires local.desktop.enable.";
    }) enabled;

    nixpkgs.config.allowUnfreePackages = lib.concatMap (group: group.unfree) (lib.attrValues enabled);

    services.flatpak.packages = lib.concatMap (group: group.flatpaks or [ ]) (lib.attrValues enabled);

    home-manager.sharedModules = lib.mapAttrsToList (_: group: {
      home.packages = group.packages;
    }) enabled;
  };
}

# Gaming: `local.gaming.enable`.
{ config, lib, ... }:
{
  options.local.gaming.enable = lib.mkEnableOption "Steam";

  config = lib.mkIf config.local.gaming.enable {
    # Steam needs system-level integration (32-bit graphics drivers, udev rules for
    # controllers), so it is enabled here instead of as a user package.
    programs.steam.enable = true;
    nixpkgs.config.allowUnfreePackages = [
      "steam"
      "steam-unwrapped"
    ];
  };
}

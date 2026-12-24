# EXPERIMENTAL: switches on the laptop's two woofers, which Linux leaves off.
#
# A small root service from https://github.com/rg422/xps9520-linux-woofers sends
# their amplifiers (TI TAS2770) the same start-up values as Dell's Windows driver.
# It only acts on this model (audio subsystem 1028:0b19).
#
# RISK: the values were reverse-engineered by one person on one laptop, and Linux
# has no speaker protection like Windows. Keep the EasyEffects preset below on for
# the speakers (it cuts the deepest bass), and avoid loud bass at full volume.
#
# To undo: remove this file's import from ./default.nix, rebuild and power off.
{ pkgs, ... }:
let
  # Pinned, so later upstream changes can't arrive unreviewed.
  src = pkgs.fetchFromGitHub {
    owner = "rg422";
    repo = "xps9520-linux-woofers";
    rev = "b64e01c858b6c4c9c9822fec023ede07d2b6dfd3";
    hash = "sha256-mdN+4SMumHIL2hNKbCPGXUHET/M7qaxAhTPqrLyWqrs=";
  };
in
{
  systemd.services.xps-woofers = {
    description = "Keep the XPS 15 9520 woofer amplifiers on during playback";
    wantedBy = [ "multi-user.target" ];
    after = [ "sound.target" ];
    serviceConfig = {
      ExecStart = "${pkgs.python3}/bin/python3 -I ${src}/tools/woofer_daemon.py";
      Restart = "on-failure";
      RestartSec = 2;
      # It only needs the sound devices and permission to send codec commands.
      CapabilityBoundingSet = [
        "CAP_SYS_RAWIO"
        "CAP_DAC_OVERRIDE"
      ];
      DevicePolicy = "closed";
      DeviceAllow = [ "char-alsa rw" ];
      NoNewPrivileges = true;
      PrivateNetwork = true;
      PrivateTmp = true;
      ProtectHome = true;
      ProtectSystem = "strict";
    };
  };

  # EasyEffects in the background, with the project's matching speaker preset.
  home-manager.sharedModules = [
    {
      services.easyeffects.enable = true;
      xdg.dataFile."easyeffects/output/XPS 15 Woofers.json".source =
        "${src}/easyeffects/XPS 15 Woofers.json";
    }
  ];
}

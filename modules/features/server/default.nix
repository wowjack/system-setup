# A machine that is always on and reachable: `local.server.enable`.
# Works with or without a desktop. To move the role to another machine, enable
# it there and remove it here.
{ config, lib, ... }:
{
  options.local.server.enable = lib.mkEnableOption "the server role (never sleeps, recovers from freezes and failed boots)";

  config = lib.mkIf config.local.server.enable {
    # Never sleep, so the machine stays reachable over Tailscale.
    services.displayManager.gdm.autoSuspend = false;
    systemd.targets = {
      sleep.enable = false;
      suspend.enable = false;
      hibernate.enable = false;
      hybrid-sleep.enable = false;
    };

    # Wi-Fi power saving delays incoming packets, which makes SSH feel slow.
    networking.networkmanager.wifi.powersave = false;

    # If the system freezes, systemd stops resetting the hardware watchdog and
    # the machine restarts itself after 30 seconds.
    systemd.settings.Manager.RuntimeWatchdogSec = "30s";

    # A new generation that fails to boot 3 times is skipped for an older one.
    # A boot counts as good once systemd finishes starting, even without network.
    boot.loader.systemd-boot.bootCounting.enable = true;
  };
}

{
  # diable sleep and hibernation to ensure desktop stays accessible to tailscale

  services.displayManager.gdm.autoSuspend = false;

  systemd.targets.sleep.enable = false;
  systemd.targets.suspend.enable = false;
  systemd.targets.hibernate.enable = false;
  systemd.targets.hybrid-sleep.enable = false;
}

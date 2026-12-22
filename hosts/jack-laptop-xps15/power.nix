# On battery, a closed lid sleeps first, then hibernates to the swap partition.
{
  services.logind.settings.Login = {
    HandleLidSwitch = "suspend-then-hibernate";
    HandleLidSwitchExternalPower = "suspend";
  };
  systemd.sleep.settings.Sleep = {
    HibernateDelaySec = "45min";
    HibernateOnACPower = false;
  };

  services.upower.criticalPowerAction = "Hibernate";

  # Intel temperature management.
  services.thermald.enable = true;
}

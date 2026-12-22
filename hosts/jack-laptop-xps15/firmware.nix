{
  # `fwupdmgr refresh && fwupdmgr update` installs BIOS updates.
  services.fwupd.enable = true;

  # Once you run `fprintd-enroll`, a finger also works for login and sudo.
  services.fprintd.enable = true;
  # Keep hyprlock from waiting for a finger before accepting a password.
  security.pam.services.hyprlock.fprintAuth = false;
}
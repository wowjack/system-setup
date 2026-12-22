{
  # `fwupdmgr refresh && fwupdmgr update` installs BIOS updates.
  services.fwupd.enable = true;

  # Once you run `fprintd-enroll`, a finger also works for login and sudo
  # (not for hyprlock: modules/features/desktop/hyprland).
  services.fprintd.enable = true;
}

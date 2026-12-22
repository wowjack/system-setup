# Stand-in hosts that exercise the optional features (modules/features) apart
# from the real hosts' choices, evaluated by checks.nixos-eval-<name>:
# - minimal: no optional feature, like a headless server. Shows the core works
#   alone and nothing in it depends on a feature.
# - all-features: every feature on. Shows each feature evaluates even when no
#   host uses it, and that they combine. Add new features' switches here.
{ mkNixos }:
let
  release = "26.05";
  host = features: {
    imports = [ ./stub-hardware.nix ];
    networking.hostName = "check";
    system.stateVersion = release;
    # Real hosts get their filesystems from hosts/<host>/disko.nix.
    fileSystems = {
      "/" = {
        device = "/dev/disk/by-label/check-root";
        fsType = "btrfs";
      };
      "/persist" = {
        device = "/dev/disk/by-label/check-persist";
        fsType = "btrfs";
      };
    };
    local = features;
  };
in
{
  minimal = mkNixos release [ (host { }) ];

  all-features = mkNixos release [
    (host {
      desktop = {
        enable = true;
        hyprland.enable = true;
        apps = {
          office.enable = true;
          research.enable = true;
          communication.enable = true;
          media.enable = true;
        };
        flatpak.enable = true;
      };
      gaming.enable = true;
      virtualisation.enable = true;
    })
  ];
}

# Stand-in hosts that exercise the optional features (modules/features) apart
# from the real hosts' choices, evaluated by checks.nixos-eval-<name>:
# - minimal: no optional feature, like a headless server. Shows the core works
#   alone and nothing in it depends on a feature.
# - all-features: every feature on. Shows each feature evaluates even when no
#   host uses it, and that they combine. Add new features' switches here.
{ mkNixos }:
let
  host = features: {
    imports = [ ./stub-hardware.nix ];
    networking.hostName = "check";
    system.stateVersion = "26.11";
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
  minimal = mkNixos [ (host { }) ];

  all-features = mkNixos [
    (host {
      desktop = {
        enable = true;
        hyprland.enable = true;
        apps = {
          office.enable = true;
          # research: nixpkgs' Zotero is refused as insecure on NixOS 26.11
          # (modules/features/desktop/apps.nix). Re-enable when that is fixed.
          communication.enable = true;
          media.enable = true;
        };
        flatpak.enable = true;
      };
      gaming.enable = true;
      server.enable = true;
      virtualisation.enable = true;
    })
  ];
}

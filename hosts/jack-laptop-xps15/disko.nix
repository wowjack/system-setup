{ device, ... }:
let
  mountOptions = [
    "compress=zstd" # transparent compression
    "noatime" # don't write access times on every read
  ];
in
{
  disko.devices.disk.main = {
    type = "disk";
    inherit device;
    content = {
      type = "gpt";
      partitions = {
        ESP = {
          size = "1G";
          type = "EF00";
          content = {
            type = "filesystem";
            format = "vfat";
            mountpoint = "/boot";
            mountOptions = [ "umask=0077" ];
          };
        };
        root = {
          size = "100%";
          content = {
            type = "btrfs";
            extraArgs = [ "-f" ];
            subvolumes = {
              # The system root. Impermanence would recreate it empty on every boot.
              "/root" = {
                mountpoint = "/";
                inherit mountOptions;
              };
              # Hibernation writes RAM here, so keep it larger than the 16 GB installed.
              swap = {
                size = "20G";
                content = {
                  type = "swap";
                  resumeDevice = true;
                };
              };
              "/home" = {
                mountpoint = "/home";
                inherit mountOptions;
              };
              # Where snapper keeps /home's snapshots (modules/nixos/storage.nix).
              "/home/.snapshots" = { };
              # The Nix store: rebuilt-from-config software, must never be wiped.
              "/nix" = {
                mountpoint = "/nix";
                inherit mountOptions;
              };
              # Empty for now. With impermanence, the state to keep across
              # boots (network connections, Bluetooth pairings, VMs, ...) lives here.
              "/persist" = {
                mountpoint = "/persist";
                inherit mountOptions;
              };
              # System logs, kept across future root wipes.
              "/log" = {
                mountpoint = "/var/log";
                inherit mountOptions;
              };
            };
          };
        };
      };
    };
  };
}

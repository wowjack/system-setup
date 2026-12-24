# A small version of the hosts' disk layout (ESP, swap partition, btrfs with
# subvolumes) for checks/installer-disks.nix, sized for a 2 GB virtual disk.
{ device, ... }:
{
  disko.devices.disk.main = {
    type = "disk";
    inherit device;
    content = {
      type = "gpt";
      partitions = {
        ESP = {
          size = "100M";
          type = "EF00";
          content = {
            type = "filesystem";
            format = "vfat";
            mountpoint = "/boot";
          };
        };
        swap = {
          size = "100M";
          content.type = "swap";
        };
        root = {
          size = "100%";
          content = {
            type = "btrfs";
            extraArgs = [ "-f" ];
            subvolumes = {
              "/root".mountpoint = "/";
              "/home".mountpoint = "/home";
              "/persist".mountpoint = "/persist";
            };
          };
        };
      };
    };
  };
}

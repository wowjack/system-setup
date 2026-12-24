# VM test of hosts/jack-desktop-1/disko.nix, using disko's test harness (the
# `disko-tests` input, see flake.nix): formats a virtual disk with the layout
# (and destroys/recreates it to check that works), boots a minimal system from
# it, then checks the mounts, mount options, the snapshots subvolume and the
# swapfile. Needs KVM.
{ pkgs, diskoLib }:
diskoLib.testLib.makeDiskoTest {
  inherit pkgs;
  name = "disko-layout";
  # The harness replaces the device with a 4 GB virtual disk, too small for the
  # real 8 GB swapfile, so only the swapfile is shrunk for the test.
  disko-config =
    pkgs.lib.recursiveUpdate (import ../hosts/jack-desktop-1/disko.nix { device = "/dev/vdb"; })
      {
        disko.devices.disk.main.content.partitions.root.content.subvolumes."/swap".swap.swapfile.size =
          "1G";
      };
  extraTestScript = ''
    for m in ["/", "/boot", "/home", "/nix", "/persist", "/var/log", "/swap"]:
        machine.succeed(f"mountpoint {m}")
    for m in ["/", "/home", "/nix", "/persist", "/var/log"]:
        machine.succeed(f"findmnt -no OPTIONS {m} | grep -q compress=zstd")
        machine.succeed(f"findmnt -no OPTIONS {m} | grep -q noatime")
    machine.succeed("btrfs subvolume show /home/.snapshots")
    machine.succeed("swapon --show=NAME --noheadings | grep -qx /swap/swapfile")
  '';
}

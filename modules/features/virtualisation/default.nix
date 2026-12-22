# Containers and virtual machines: `local.virtualisation.enable`.
{ config, lib, ... }:
{
  options.local.virtualisation.enable = lib.mkEnableOption "rootless Docker and libvirt/QEMU virtual machines";

  config = lib.mkIf config.local.virtualisation.enable {
    # Rootless Docker: the daemon runs as your user, so being able to use Docker
    # does not mean being root-equivalent (as membership in the `docker` group would).
    virtualisation.docker.rootless = {
      enable = true;
      setSocketVariable = true;
    };

    # QEMU/KVM through libvirt, managed with virt-manager.
    virtualisation.libvirtd.enable = true;
    programs.virt-manager.enable = true;
    # Manage system VMs with virt-manager without a password prompt.
    users.users.user.extraGroups = [ "libvirtd" ];
  };
}

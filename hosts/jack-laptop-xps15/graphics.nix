# Hybrid graphics: Intel draws everything; NVIDIA stays off until a program is
# started with `nvidia-offload <program>`.
{ pkgs, ... }:
{
  # Video decoding on the Intel GPU.
  hardware.graphics.extraPackages = [ pkgs.intel-media-driver ];

  services.xserver.videoDrivers = [ "nvidia" ];
  # Merged with the unfree packages allowed by the modules (modules/core/nix.nix).
  nixpkgs.config.allowUnfreePackages = [
    "nvidia-settings"
    "nvidia-x11"
  ];

  hardware.nvidia = {
    open = true;
    powerManagement = {
      enable = true; # keep video memory intact across sleep
      finegrained = true; # power the GPU off when idle
    };
    # Support for this laptop's sleep type (s2idle) is off by default.
    moduleParams.nvidia.NVreg_EnableS0ixPowerManagement = 1;

    prime = {
      offload = {
        enable = true;
        enableOffloadCmd = true;
      };
      # `lspci` must show Intel at 00:02.0 and NVIDIA at 01:00.0.
      intelBusId = "PCI:0:2:0";
      nvidiaBusId = "PCI:1:0:0";
    };
  };
}

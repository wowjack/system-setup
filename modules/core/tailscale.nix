# For remote access
{
  services.tailscale = {
    enable = true;

    # Allow peer connections without relays
    openFirewall = true;

    extraSetFlags = [ "--ssh" ];
  };
}

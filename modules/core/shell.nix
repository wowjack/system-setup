# System side of the user's shell (./home/shell.nix).
{
  # fish itself is started from bash (./home/shell.nix). Enabling it here too adds
  # completions for system packages and the hint which package provides an
  # unknown command (./nix.nix).
  programs.fish.enable = true;

  # Descriptions of many terminals (kitty, Alacritty, WezTerm, ...), so logging
  # in over SSH works from any of them.
  environment.enableAllTerminfo = true;
}

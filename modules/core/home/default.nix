# Home Manager configuration every host gets for the account `user`: shell, tmux,
# git, SSH keys and command-line tools. Desktop applications and settings come from
# the features a host enables (modules/features/).
# Applied together with the system by `nixos-rebuild switch`.
{ osConfig, ... }:
{
  imports = [
    ./shell.nix
    ./tmux.nix
    ./git.nix
    ./ssh.nix
    ./packages.nix
  ];

  # The Home Manager release this config was first used with on this host. It
  # controls defaults for stateful data. Home Manager is installed together with
  # the system, so it is the host's system.stateVersion (hosts/<host>/default.nix).
  home.stateVersion = osConfig.system.stateVersion;
}

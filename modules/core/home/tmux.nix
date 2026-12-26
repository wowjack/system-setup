# tmux: plugins and the project switcher. Settings and keys are in ./tmux.conf.
{ osConfig, pkgs, ... }:
{
  programs.tmux = {
    enable = true;
    plugins = with pkgs.tmuxPlugins; [
      # Saves sessions (windows, panes, directories) every 15 minutes, and
      # restores them when tmux first starts after a reboot.
      resurrect
      {
        plugin = continuum;
        extraConfig = "set -g @continuum-restore 'on'";
      }
    ];
    # Read from this repository's checkout instead of the Nix store, so edits
    # apply without a rebuild.
    extraConfig = "source-file ${osConfig.programs.nh.flake}/modules/core/home/tmux.conf";
  };

  # Prefix, s: switch to or start a session, by project directory. Keep its icons
  # on: without them, Ctrl+D in the list ends the current session, not the
  # selected one.
  programs.sesh.enable = true;
}

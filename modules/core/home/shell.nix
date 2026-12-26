# Interactive shell: fish, with the tools that hook into it.
{ lib, pkgs, ... }:
{
  programs = {
    # bash stays the login shell and hands interactive sessions to fish, so a
    # broken fish can't prevent logging in (`ssh -t <host> bash --norc` skips it).
    # Not when started from fish (`bash`, `nix develop`) or to run a command.
    # Home Manager owns ~/.bashrc and ~/.profile.
    bash = {
      enable = true;
      initExtra = lib.mkBefore ''
        if [[ "$(</proc/$PPID/comm)" != fish && -z "$BASH_EXECUTION_STRING" ]]; then
          exec ${lib.getExe pkgs.fish}
        fi
      '';
    };
    fish.enable = true;

    # Prompt. Plain text symbols, because the terminal connecting over SSH may
    # not have a Nerd Font.
    starship = {
      enable = true;
      presets = [ "plain-text-symbols" ];
    };

    # Ctrl+R: history, Ctrl+T: files, Alt+C: directories.
    fzf = {
      enable = true;
      tmux.enableShellIntegration = true; # in a tmux popup; sesh (./tmux.nix) needs it
    };

    # `z <part of a path>` jumps to a directory used before.
    zoxide.enable = true;

    # Replaces ls, and adds ll, la, lt (tree) and lla.
    eza = {
      enable = true;
      git = true;
    };
  };
}

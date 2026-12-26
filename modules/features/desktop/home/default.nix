# The user's side of the desktop (Home Manager): applications every desktop host
# gets, the monospace font, and GNOME's settings (./gnome.nix).
{ pkgs, ... }:
let
  shared = import ./shared.nix { inherit pkgs; };
in
{
  imports = [ ./gnome.nix ];

  home.packages = with pkgs; [
    firefox
    bitwarden-desktop
    gnome-extension-manager
    shared.monospaceFont.package
  ];
  fonts.fontconfig.enable = true;

  programs.ghostty = {
    enable = true;
    settings = {
      font-family = shared.monospaceFont.name;
      font-size = shared.monospaceFont.size;
      # Other machines may not know Ghostty's terminal type, so ssh announces
      # a common one (xterm-256color) instead.
      shell-integration-features = "ssh-env";
    };
  };

  programs.vscode = {
    enable = true;
    # Not the FHS variant (vscode.fhs): extensions that download their own
    # binaries (language servers, debuggers) may need it, or a devShell.
    package = pkgs.vscode;
    # Extensions installed from within VS Code keep working next to these.
    profiles.default.extensions = with pkgs.vscode-extensions; [
      anthropic.claude-code
      bbenoist.nix
      mkhl.direnv # each project's devShell in the editor
      svelte.svelte-vscode
    ];
  };
}

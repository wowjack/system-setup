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
    # Not the FHS variant (vscode.fhs): extensions that download their own
    # binaries (language servers, debuggers) may need it, or a devShell.
    vscode
    bitwarden-desktop
    gnome-extension-manager
    shared.monospaceFont.package
  ];
  fonts.fontconfig.enable = true;
}

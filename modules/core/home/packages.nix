# Command-line tools every host gets. Development tools are in
# modules/features/development/, desktop applications in modules/features/desktop/. Removing a package from a list removes it from the
# system on the next switch; nothing is left behind except its data in ~.
{ pkgs, ... }:
{
  home.packages = with pkgs; [
    bat
    btop
    curl
    fd
    neovim
    ripgrep
    tree
    wget
  ];
}

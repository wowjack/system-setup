# Command-line tools every host gets. Desktop applications are in
# modules/features/desktop/. Removing a package from a list removes it from the
# system on the next switch; nothing is left behind except its data in ~.
#
# Language toolchains (Rust, Node, Go, Java, ...) are intentionally absent:
# declare them per project in a flake devShell and load them with direnv.
{ pkgs, ... }:
{
  home.packages = with pkgs; [
    # Terminal
    bat
    btop
    curl
    fd
    ffmpeg
    neovim
    ripgrep
    tree
    wget

    # Scratch Python for quick REPL work. Project dependencies belong in the
    # project's devShell; `pip install` into this interpreter is not possible.
    (python3.withPackages (ps: [ ps.ipython ]))

    # LLMs (allowed as unfree in modules/core/nix.nix)
    claude-code
  ];
}

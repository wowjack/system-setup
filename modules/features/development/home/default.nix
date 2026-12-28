# The user's side of development (Home Manager).
#
# Language toolchains (Rust, Node, Go, Java, ...) are intentionally absent:
# declare them per project in a flake devShell and load them with direnv.
{ pkgs, ... }:
{
  imports = [
    ./git.nix
    ./ssh.nix
  ];

  # direnv loads a project's environment when you cd into it. With nix-direnv, a
  # project's `.envrc` containing `use flake` gives you that project's devShell
  # (its own compilers, language servers, etc.) and caches it so it survives
  # garbage collection. Run `direnv allow` once per project to trust its .envrc.
  programs.direnv = {
    enable = true;
    nix-direnv.enable = true;
  };

  home.packages = [
    # Scratch Python for quick REPL work. Project dependencies belong in the
    # project's devShell; `pip install` into this interpreter is not possible.
    (pkgs.python3.withPackages (ps: [ ps.ipython ]))

    pkgs.claude-code
    pkgs.google-antigravity-cli
  ];
}

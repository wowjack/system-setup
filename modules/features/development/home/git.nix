# git identity, and tools for working with git and GitHub. git itself is on
# every host (modules/core/home/git.nix).
{
  programs = {
    git.settings.user = {
      name = "Jack Kingham";
      email = "jack.kingham02@gmail.com";
    };

    # Syntax-highlighted output for git diff, log and show.
    delta = {
      enable = true;
      enableGitIntegration = true;
    };

    # Terminal interface for git.
    lazygit.enable = true;

    # GitHub: pull requests, issues, CI. Sign in once per machine: `gh auth login`.
    gh = {
      enable = true;
      settings.git_protocol = "ssh";
    };
  };
}

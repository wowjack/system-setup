# git identity, and tools for working with git and GitHub.
{
  programs = {
    git = {
      enable = true;
      settings = {
        user = {
          name = "Jack Kingham";
          email = "wowknead@gmail.com";
        };
        init.defaultBranch = "main";
      };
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

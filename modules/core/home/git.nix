# git, to fetch this repository. The identity for making commits, and the tools
# around git, come with local.development.
{
  programs.git = {
    enable = true;
    settings.init.defaultBranch = "main";
  };
}

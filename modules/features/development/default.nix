# Writing software on this machine: `local.development.enable`.
# Git and GitHub tools, the user's SSH key, direnv, Python and Claude Code (all
# in ./home), and support for programs not built for NixOS.
{ config, lib, ... }:
{
  options.local.development.enable = lib.mkEnableOption "development tools and the user's SSH key";

  config = lib.mkIf config.local.development.enable {
    # SSH key pair, linked into ~/.ssh by ./home/ssh.nix. Only here and not in
    # core, so a machine that just runs services doesn't hold it. The public key
    # is a secret too so its comment (user/host name) stays out of the public
    # repository.
    sops.secrets = {
      ssh_id_ed25519 = {
        owner = "user";
        mode = "0400";
      };
      ssh_id_ed25519_pub = {
        owner = "user";
        mode = "0444";
      };
    };

    # Lets programs built for other Linux distributions run: the server that VS
    # Code's Remote-SSH installs here, tools that extensions or uv download, ...
    programs.nix-ld.enable = true;

    nixpkgs.config.allowUnfreePackages = [
      "claude-code"
      "google-antigravity-cli"
    ];

    home-manager.sharedModules = [ ./home ];
  };
}

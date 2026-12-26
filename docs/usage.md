# Usage

More than the everyday commands in [README.md](../README.md).

## Rebuilding

| Task | Command |
| --- | --- |
| Build without applying | `nh os build` |
| Upgrade to a newer NixOS release (all hosts) | change the release in the `nixpkgs` and `home-manager` input URLs (`flake.nix`), `nix flake update`, then `nh os boot` and reboot; keep each host's `stateVersion` |
| Build one check (e.g. evaluate one host) | `nix build .#checks.x86_64-linux.<check>`, e.g. `nixos-eval-jack-desktop-1` |

The `nh os` commands use this repository at `~/repos/system-setup` from any
directory, and build the configuration named after the machine's hostname
(`nixosConfigurations.<host>`). Pass `-H <host>` to pick another, e.g. for the
first switch after a host is renamed.

`nh os` builds unprivileged and uses sudo only to activate the result, so Nix never
reads this repository as root. Before switching, it shows which packages will
be added, removed or upgraded. Flakes only see files tracked by git: `git add`
new files before rebuilding.

## Finding packages

An unknown command prints which packages provide it; `nix-locate bin/<command>`
finds any file. Besides `nh search <name>`, packages and options can be
searched at <https://search.nixos.org> and
<https://home-manager-options.extranix.com>.

## Shell

Interactive shells are [fish](https://fishshell.com/docs/current/tutorial.html).
bash is still the login shell and starts it, so if fish ever breaks, log in with
`ssh -t <host> bash --norc`.

`zi` picks from the directories `z` knows. The GitHub CLI covers pull requests
(`gh pr create`, `gh pr checkout <n>`), issues and CI runs.

## tmux

The prefix is Ctrl+B. Prefix, S (or `s` outside tmux) lists the open sessions and
recent directories (sesh); Ctrl+D in the list ends the selected session. Prefix,
Ctrl+S and prefix, Ctrl+R save and restore all sessions by hand.

Sessions are saved every 15 minutes and restored when tmux first starts after a
reboot: their windows, panes and directories. Of the programs in them, only a few
simple ones (such as nvim, less and man) are started again.

tmux's settings are in `modules/core/home/tmux.conf`, read directly from
`~/repos/system-setup`: edits need a reload, not a rebuild, and are undone with
git, not `nh os rollback`. Copied text reaches the clipboard of the computer you
connect from if its terminal supports OSC 52; everything else works in any
terminal.

## Per-project toolchains with direnv

Put a `flake.nix` in the project with its tools, and an `.envrc` containing
`use flake` (`bash utils/flake-setup <directory>` creates both):

```nix
{
  inputs.nixpkgs.url = "github:NixOS/nixpkgs/nixos-26.11";
  outputs =
    { nixpkgs, ... }:
    let
      pkgs = nixpkgs.legacyPackages.x86_64-linux;
    in
    {
      devShells.x86_64-linux.default = pkgs.mkShell {
        packages = [ pkgs.cargo pkgs.rustc pkgs.rust-analyzer pkgs.clippy ];
      };
    };
}
```

```sh
echo "use flake" > .envrc
direnv allow   # trust this .envrc; repeat after you edit it
```

## Utilities

Standalone helper scripts that aren't part of the system configuration live in
`utils/`. Run them with `bash utils/<script>`.

| Script | Purpose |
| --- | --- |
| `flake-setup <directory>` | Starts a project with a devShell: creates the directory if needed, with an `.envrc` and an empty `flake.nix` (existing ones are kept). Add packages to it, then `direnv allow`. |
| `factorio-setup-symlinks.sh` | For a standalone Factorio install in `~/factorio`: moves its `config`, `mods`, `saves` and player-data files into `~/.factorio` and leaves symlinks in their place, so the data survives reinstalling the game. Run it again after a reinstall to link the kept data into the new install. It never deletes anything: if an item exists in both places (or is a symlink to somewhere else), it lists it and exits before changing anything; keep one copy and run it again. The standalone build is a generic Linux binary; on NixOS run it with `steam-run ~/factorio/bin/x64/factorio`. |

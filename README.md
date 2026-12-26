# system-setup

NixOS and Home Manager configuration for my machines.

| Host | Machine |
| --- | --- |
| `jack-desktop-1` | desktop workstation and home server |
| `jack-laptop-xps15` | Dell XPS 15 laptop |

## Everyday commands

| Task | Command |
| --- | --- |
| Apply the configuration | `nh os switch` |
| Try it until the next reboot | `nh os test` |
| Undo the last switch | `nh os rollback` (or pick an older entry in the boot menu) |
| Update all packages | `nix flake update`, `nh os switch`, then commit `flake.lock` |
| Update firmware | `fwupdmgr refresh && fwupdmgr update` |
| Run a program without installing it | `, <command>` |
| Find a package or option | `nh search <name>` |
| Restore a file from a snapshot | `snapper -c home list`, then copy it from `/home/.snapshots/<number>/snapshot/` |
| Turn a VPN profile on / off | `nmcli connection up <name>` / `nmcli connection down <name>` |
| Change the password, SSH key or a VPN profile | see [docs/secrets.md](docs/secrets.md) |
| Free disk space now | `nh clean all --keep-since 14d --keep 5 --keep-one` (also runs weekly) |

To work on this repository, `git add` new files before rebuilding:

| Task | Command |
| --- | --- |
| Development shell | `nix develop`, or `direnv allow` once |
| Run all checks | `nix flake check` |
| Format the Nix files | `nix fmt` |

### Terminal

| Keys or command | What it does |
| --- | --- |
| Ctrl+R / Ctrl+T / Alt+C | Search command history / files / directories |
| `z <part of a path>` | Jump to a directory you've been in before |
| `ls`, `ll`, `la`, `lt` | List files; with details; with hidden files; as a tree |
| `rg <text>`, `fd <name>`, `bat <file>` | Search in files, find files, show a file |
| `lg` | lazygit |
| `s`, or Ctrl+B then S in tmux | Switch project (tmux session) |
| Ctrl+B then D / `tmux attach` | Leave tmux running / come back to it |
| Ctrl+B then Shift+R | Reload `modules/core/home/tmux.conf` after editing it |

## What's installed

| Area | Contents |
| --- | --- |
| Shell | fish, Starship, fzf, zoxide, eza, tmux with sesh |
| Command line | bat, btop, curl, fd, git, neovim, ripgrep, tree, wget |
| Nix tools | nh, comma, nix-index |
| System | Tailscale, NetworkManager, hourly and daily snapshots of `/home` |
| Development | Claude Code, GitHub CLI, lazygit, delta, direnv, Python + ipython, nix-ld, the SSH key |
| Desktop | GNOME, Hyprland, Ghostty, Firefox, VS Code, Bitwarden |
| Office | Obsidian, LibreOffice, TeX Live, Okular, Zotero |
| Communication | Discord, Slack, Zoom |
| Media | VLC, OBS Studio, EasyEffects, qBittorrent, ffmpeg |
| Gaming | Steam |
| Virtualisation | rootless Docker, libvirt/QEMU, virt-manager |
| VPN | WireGuard profiles |

Everything from Development down is optional. Each host picks its features in
`hosts/<host>/default.nix` ([docs/features.md](docs/features.md)).

## Installing

**This erases the chosen disk.** A new machine needs a
[host entry](docs/installation.md#adding-a-host) first.

1. Boot the graphical ISO of the NixOS release in `flake.nix` (now 26.11),
   connect to the network and open a terminal. Don't start the graphical
   installer.
2. Copy the master key from Bitwarden (note "system-setup sops master key"),
   then run this, paste the key and choose the disk:

   ```sh
   sudo nix --extra-experimental-features "nix-command flakes" \
     run github:wowjack/system-setup#install -- <host>
   ```

3. Reboot, log in as `user`, then commit and push the new
   `hosts/<host>/hardware-configuration.nix` from `~/repos/system-setup`. On a
   host without the development feature, copy the file to one that has it and
   commit there.

Details and what to do afterwards: [docs/installation.md](docs/installation.md).

## Documentation

| File | Contents |
| --- | --- |
| [docs/usage.md](docs/usage.md) | Rebuilding, shell and tmux details, project toolchains, helper scripts |
| [docs/features.md](docs/features.md) | Choosing a host's features, what is configured where, Flatpak apps |
| [docs/installation.md](docs/installation.md) | Adding a host, installing, how the installer protects other disks |
| [docs/secrets.md](docs/secrets.md) | Passwords, SSH keys, VPN profiles and the master key |
| [docs/hyprland.md](docs/hyprland.md) | Hyprland keybindings and known problems |
| [ARCHITECTURE.md](ARCHITECTURE.md) | How the repository is built, and why |
| [SECURITY.md](SECURITY.md) | Security-relevant parts and their risks |
| [TESTING.md](TESTING.md) | The checks, and how to add one |

# Features

What each host gets, and where it is configured.

## Choosing features for a host

Everything in `modules/core/` applies to every host: Nix tooling, boot loader,
locale, NetworkManager, storage services, secrets, Tailscale, the user account,
and the user's shell, tmux, git and command-line tools. It holds only what every
machine needs, whatever it is for.
A host switches on the rest in the `local` block of its
`hosts/<host>/default.nix`; all are off unless set:

```nix
local = {
  desktop = {
    enable = true;            # GDM + GNOME, audio, Bluetooth, Ghostty, Firefox, VS Code, Bitwarden
    hyprland.enable = true;   # Hyprland session next to GNOME
    apps = {
      office.enable = true;         # Obsidian, LibreOffice, TeX Live, Okular
      research.enable = true;       # Zotero (needs flatpak.enable)
      communication.enable = true;  # Discord, Slack, Zoom
      media.enable = true;          # VLC, OBS Studio, EasyEffects, qBittorrent, ffmpeg
    };
    flatpak.enable = true;    # apps from Flathub
  };
  development.enable = true;      # Claude Code, git identity and tools, SSH key, direnv, Python, nix-ld
  gaming.enable = true;           # Steam
  server.enable = true;           # always on: never sleeps, recovers from freezes and failed boots
  virtualisation.enable = true;   # rootless Docker, libvirt/QEMU, virt-manager
  vpn.enable = true;              # WireGuard profiles from secrets/wireguard
};
```

A headless server sets only `server.enable`. The role can move to another
machine by switching it on there and off here. Everything under `desktop` needs
`desktop.enable`; evaluation fails otherwise. Switching a feature off removes
both its system and its user configuration on the next switch. To add a
feature, see "Core and features" in [ARCHITECTURE.md](../ARCHITECTURE.md).

## What is configured where

Every host (`modules/core/`):

| Area | Where | Contents |
| --- | --- | --- |
| Nix tooling | `modules/core/nix.nix` | nh, comma, nix-index (command-not-found, `nix-locate`) |
| Boot, locale, network | `modules/core/boot.nix`, `locale.nix`, `networking.nix`, `tailscale.nix` | systemd-boot, America/Denver + en_US.UTF-8, NetworkManager, Tailscale (with Tailscale SSH) |
| Secrets | `modules/core/secrets.nix` | sops-nix: login password (see [secrets.md](secrets.md)) |
| Storage | `hosts/<host>/disko.nix`, `modules/core/storage.nix` | btrfs subvolumes (zstd compression, noatime), zram + disk swap, monthly scrub, hourly/daily snapper snapshots of /home |
| Command-line tools | `modules/core/home/packages.nix` | bat, btop, curl, fd, neovim, ripgrep, tree, wget |
| Shell | `modules/core/shell.nix`, `modules/core/home/shell.nix` | fish (started from bash), Starship prompt, fzf, zoxide, eza |
| tmux | `modules/core/home/tmux.nix`, `tmux.conf` | tmux, session restore (resurrect, continuum), project switcher (sesh) |
| Git | `modules/core/home/git.nix` | git, without an identity |

Optional (`modules/features/`):

| Area | Where | Contents |
| --- | --- | --- |
| Desktop | `desktop/default.nix`, `desktop/home/` | GDM, GNOME, Bluetooth, PipeWire; Ghostty, Firefox, VS Code and its extensions, Bitwarden, Extension Manager, RobotoMono Nerd Font |
| GNOME settings | `desktop/home/gnome.nix` | dark style, blue accent, RobotoMono Nerd Font, wallpaper, Nautilus, input |
| Hyprland | `desktop/hyprland/` | see [hyprland.md](hyprland.md) |
| App groups | `desktop/apps.nix` | office: Obsidian, LibreOffice, TeX Live (medium), Okular; research: Zotero; communication: Discord, Slack, Zoom; media: VLC, OBS, EasyEffects, qBittorrent, ffmpeg |
| Flatpak | `desktop/flatpak.nix` | Flatpak + Flathub, weekly app updates; apps per host |
| Development | `development/` | Claude Code, git identity, delta (diffs), lazygit, GitHub CLI, SSH key pair (see [secrets.md](secrets.md)), direnv + nix-direnv, Python + ipython, nix-ld (runs programs built for other distributions, e.g. the VS Code Remote-SSH server) |
| Gaming | `gaming/` | Steam |
| Server | `server/` | never sleeps, no Wi-Fi power saving, restarts after a freeze, falls back to an older generation after 3 failed boots |
| Virtualisation | `virtualisation/` | rootless Docker, libvirt/QEMU/KVM, virt-manager |
| VPN | `vpn/` | WireGuard profiles loaded into NetworkManager (see [secrets.md](secrets.md)) |

## Flatpak apps

Flatpak apps are for what nixpkgs can't provide safely. App groups list theirs as
`flatpaks` in `modules/features/desktop/apps.nix`; a host can add its own by
Flathub ID: `services.flatpak.packages = [ "org.example.App" ];`. They are installed
(and ones removed from the list uninstalled) on the next switch and updated
weekly. They are not pinned by `flake.lock` and not rolled back
([SECURITY.md](../SECURITY.md#flatpak)).

The `research` group installs Zotero this way. nixpkgs' Zotero can't be used on
NixOS 26.11: it bundles Firefox ESR 140, which is past its end of life and
refused as insecure. When it moves to a supported Firefox, switch the group back
to `pkgs.zotero` in `apps.nix`.

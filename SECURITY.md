# Security

Security-relevant parts of this configuration and their risks.

## Secrets

Everything Nix evaluates ends up in `/nix/store`, which every user on the
machine can read. Secrets therefore never appear as plain Nix values. They are
stored sops-encrypted in `secrets/` (age encryption, one master key) and
decrypted on the machine by sops-nix (docs/secrets.md).

- **The master key opens everything.** Every secret, on every machine, is
  encrypted to the one age key in Bitwarden. Whoever has it can read all of
  them, including the copies in the public git history forever. Replacing the
  key (docs/secrets.md) protects future versions only; after a leak, the secrets
  themselves have to be changed.
- **Where the key is on disk.** `/persist/sops/age/keys.txt`, root-only. The
  disk is not encrypted (see [Disk](#disk)), so physical access to any one
  machine gives the key, and with it the secrets of all machines.
- **Losing the key locks you out.** The login password is one of the secrets:
  without the key it can't be decrypted, NixOS locks the account, and nobody
  can log in. Keep the Bitwarden note safe.
- **What is public.** The encrypted files reveal the secrets' names (keys in
  `secrets.yaml`, VPN profile file names), their approximate sizes, when they
  changed, and the master public key. Values are encrypted.
- **Plaintext is refused.** The system build and `nix flake check` fail if any
  file under `secrets/` isn't sops-encrypted (`modules/core/secrets.nix`), so
  a decrypted or never-encrypted file is caught by `nh os switch` before it is
  committed. Nothing stops a commit made without building first.
- **VPN DNS.** While a VPN profile is connected, only its DNS servers are used,
  so lookups can't fall back to the router's DNS server outside the tunnel.
  Traffic to the local network itself still bypasses the tunnel.
- **Decrypted copies.** sops-nix writes secrets to `/run/secrets`, which is
  `ramfs`: never written to disk, not even to swap. Owners: the password hash
  root-only, the SSH keys `user` (private key mode 0400). WireGuard profiles
  are converted into NetworkManager profiles in
  `/run/NetworkManager/system-connections` (root-only, mode 0600). That is a
  `tmpfs`, which the kernel may move to swap, and the disk swap (swapfile or
  partition) is unencrypted. (A profile imported the usual way would be stored on disk
  in `/etc`.)
- **The SSH private key has no passphrase.** Any program running as `user`
  can read and use it, as before. Only hosts with `local.development` decrypt
  it, so it isn't installed on a machine that just runs services. This doesn't
  protect it from someone with root there: the master key on that machine still
  opens it.
- **Installing.** The installer (`installer/install.sh`) reads the key
  without echoing it and checks it against `.sops.yaml` before it touches
  the disk. The key is held only in a shell variable and passed through pipes
  fed by `printf` (a shell builtin), so it never appears in a process's
  arguments or a temporary file. It is written only to
  `/mnt/persist/sops/age/keys.txt` (0600, in a 0700 directory). Running
  `nix run github:wowjack/system-setup#install` as root runs this repository's
  code from GitHub with full control of the live system. That is the same
  trust as installing the configuration itself.
- **Editing.** sops writes a temporary plaintext copy while editing; the
  documented commands put it in `/dev/shm` (RAM). The one-time setup put the
  master key in `/dev/shm` too, never on disk.
- **Users are fixed by the configuration** (`users.mutableUsers = false`).
  `passwd` changes are overwritten on the next switch; root has no password.

## Privileged access

Grants marked with a feature apply only to hosts that enable it
(`local.<feature>.enable` in `hosts/<host>/default.nix`).

| Grant | Where | Risk |
| --- | --- | --- |
| `wheel` group | `modules/core/users.nix` | Full root via sudo (with password), and with it the master key. |
| `networkmanager` group | `modules/core/users.nix` | Changes network connections without a password. |
| `libvirtd` group | `modules/features/virtualisation` (`local.virtualisation`) | Manages system VMs without a password, including passing host devices and storage to them. Close to root-equivalent. |
| Rootless Docker | `modules/features/virtualisation` (`local.virtualisation`) | Containers run with your user's privileges. Deliberately *not* the `docker` group, which is root-equivalent. |
| `Hyprland` security wrapper with `cap_sys_nice` | NixOS `programs.hyprland` (`local.desktop.hyprland`) | Lets the compositor raise its own scheduling priority. |
| Steam | `modules/features/gaming` (`local.gaming`) | Installs udev rules giving the logged-in user access to game controllers. Opens no firewall ports (Remote Play and the dedicated-server options are off). |
| Flatpak system installation | `modules/features/desktop/flatpak.nix` (`local.desktop.flatpak`) | A root service installs, removes and weekly updates the listed Flathub apps. See [Flatpak](#flatpak). |

The NixOS firewall is on. On hosts with `local.desktop`, UDP 5353 (mDNS) is
open: the GNOME module enables Avahi so the machine and others on the LAN
(printers, Chromecasts, file shares) can be discovered. To turn it off, set
`services.avahi.enable = false;` in `modules/features/desktop/default.nix`.

## Disk

- **Installing erases a disk.** The installer only writes to the disk you
  choose, shown in detail and confirmed by typing its name. It refuses
  layouts that could reach other disks, disks in use, and other disks with
  partitions labelled like the new layout's (disko finds partitions by
  label). It erases the disk itself instead of disko's `destroy` mode, which
  removes whole LVM volume groups and ZFS pools that may span other disks.
  See docs/installation.md, "How only the chosen disk is erased".
- **No encryption.** The disk is not encrypted (a deliberate choice), so
  anyone with physical access to the disk or machine can read all data on it,
  including `/home` and saved Wi-Fi/VPN credentials.
- **No boot-menu editor.** systemd-boot's kernel-parameter editor is off
  for every host (`modules/core/boot.nix`), so
  the boot menu can't be used for a passwordless
  root shell (`init=/bin/sh`). With an unencrypted disk this only adds
  protection together with a firmware password and a locked boot order;
  otherwise booting from a USB stick gives the same access.
- **Snapshots keep deleted files.** snapper snapshots `/home` hourly and daily,
  so a deleted or overwritten file stays readable in `/home/.snapshots` for up
  to 7 days. To remove something sensitive for good, also delete the snapshots
  that contain it (`snapper -c home delete <number>`). `user` may manage
  these snapshots without sudo (`ALLOW_USERS`).

## Proprietary software and loss of Flatpak sandboxing

Every unfree package is allowed by name in `nixpkgs.config.allowUnfreePackages`,
by the module that installs it (`modules/core/nix.nix`, each feature, and host
hardware files such as the NVIDIA driver). A new proprietary package fails
evaluation until it is listed. Insecure packages (known vulnerabilities,
end-of-life) are refused the same way; none are permitted.

The Debian setup ran apps as Flatpaks. Here most come from nixpkgs and run
unsandboxed with full access to your home directory and session. That applies
to Discord, Slack, Zoom, Steam, Obsidian, VS Code and the rest. VS Code's
extensions (those in `modules/features/desktop/home/default.nix` come from
nixpkgs, others from its marketplace) can download and run native binaries, as on other distros
(nix-ld lets programs not built for NixOS run with `local.development`). Treat
extensions and apps with the same trust as any program you run.

## Flatpak

Hosts with `local.desktop.flatpak` install the apps in
`services.flatpak.packages` (from their app groups, or added by the host) from
Flathub, with
[nix-flatpak](https://github.com/gmodena/nix-flatpak). This is used only where
nixpkgs can't provide an app safely: the `research` app group gets Zotero this way,
because nixpkgs' Zotero on NixOS 26.11 bundles Firefox ESR 140, which is past its end
of life.

- **Not pinned.** Flatpak apps are not covered by `flake.lock` or by NixOS
  rollbacks. A switch installs whatever version Flathub serves at that moment,
  and a timer updates them weekly (so they do get security fixes). Rolling back
  a generation does not roll back the apps.
- **Trust.** Flathub apps are built and signed by Flathub (its GPG key comes with
  the remote) but published by each app's maintainers, who are not reviewed like
  nixpkgs maintainers. The installation runs as a root system service.
- **Sandboxed, with exceptions.** Flatpak apps run in Flatpak's sandbox with the
  permissions their manifest requests, which can include your whole home
  directory. Check them with `flatpak info --show-permissions <id>`
  and restrict them with `flatpak override`, or Flatseal.

## Supply chain

- `flake.lock` pins nixpkgs and Home Manager to exact revisions. Nothing
  changes until `nix flake update` is run and the lock file is committed.
- The wallpaper is downloaded from a commit-pinned GitHub URL and checked
  against a fixed hash (`modules/features/desktop/home/shared.nix`).
- nix-flatpak is pinned by `flake.lock`; the Flatpak apps it installs are not
  (see [Flatpak](#flatpak)).
- sops-nix is pinned by `flake.lock` like the other inputs. It runs as root
  at boot and on every switch, with access to the master key.
- The nix-index database (for comma and command-not-found) is a prebuilt file
  from nix-community/nix-index-database's GitHub releases. Its URL and hash are
  pinned by `flake.lock`. It only maps commands to package names; the programs
  comma runs come from nixpkgs. comma asks which package to use when several
  provide a command.
- Binaries come from cache.nixos.org, signed by the NixOS infrastructure.
  Unfree packages are fetched from their vendors' URLs and hash-checked by
  nixpkgs.

## Terminal

- **Clipboard.** tmux lets programs running in it set the clipboard of the
  computer you connect from (`set-clipboard on` in `modules/core/home/tmux.conf`),
  so output from an untrusted program or file could replace what you paste
  next. They can't read it. `set-clipboard external` limits this to text copied
  in tmux itself.
- **Saved sessions.** tmux's session list (directories, window names and running
  command lines, not output) is saved in `~/.local/share/tmux/resurrect`.
- **GitHub token.** After `gh auth login`, any program running as `user` can use
  the token.

## Screen locking

GNOME locks the screen itself. In the Hyprland session, hypridle locks with
hyprlock after 5 minutes idle and before suspend. Hyprlock authenticates through
the `hyprlock` PAM service (`modules/features/desktop/hyprland/default.nix`). Without that service,
hyprlock could not unlock. The hypridle and lock services only run under
Hyprland, so a broken Hyprland helper cannot affect GNOME's locking. On
hosts with a fingerprint reader (`services.fprintd`), hyprlock accepts only the
password; the fingerprint works for GDM and sudo.

## Rollback window

On hosts with `local.server`, a generation that fails to boot 3 times is skipped
for an older one automatically, which may lack newer security fixes.

Old generations stay bootable until the weekly `nh clean all` removes those
older than 14 days. It always keeps at least the 5 most recent. An insecure or
broken change can be undone from the boot menu or with `nh os rollback` while
its predecessor still exists.

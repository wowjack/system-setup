Dotfiles and stuff for my machines: NixOS for the system and Home Manager
for my user. Each machine (host) has a directory under `hosts/` and is listed
in `hosts` in `flake.nix`. All hosts run the same NixOS release (the `nixpkgs`
input in `flake.nix`). Every host gets the
core configuration (`modules/core/`) and picks optional features
(`modules/features/`) in its `hosts/<host>/default.nix`.

| Host | Machine | NixOS |
| --- | --- | --- |
| `jack-desktop-1` | my desktop workstation | 26.11 |
| `jack-laptop-xps15` | Dell XPS 15 laptop | 26.11 |

## Choosing features for a host

Everything in `modules/core/` applies to every host: Nix tooling, boot loader,
locale, NetworkManager, storage services, secrets and VPN profiles, Tailscale,
the user account, and the user's shell, tmux, git, SSH keys and command-line tools.
A host switches on the rest in the `local` block of its
`hosts/<host>/default.nix`; all are off unless set:

```nix
local = {
  desktop = {
    enable = true;            # GDM + GNOME, audio, Bluetooth, Ghostty, Firefox, VS Code, Bitwarden
    hyprland.enable = true;   # Hyprland session next to GNOME
    apps = {
      office.enable = true;         # Obsidian, LibreOffice, TeX Live, Okular
      research.enable = true;       # Zotero
      communication.enable = true;  # Discord, Slack, Zoom
      media.enable = true;          # VLC, OBS Studio, EasyEffects, qBittorrent
    };
    flatpak.enable = true;    # Flathub apps listed in services.flatpak.packages
  };
  gaming.enable = true;           # Steam
  server.enable = true;           # always on: never sleeps, recovers from freezes and failed boots
  virtualisation.enable = true;   # rootless Docker, libvirt/QEMU, virt-manager
};
```

A headless server sets only `server.enable`. The role can move to another
machine by switching it on there and off here. Everything under `desktop` needs
`desktop.enable`; evaluation fails otherwise. Switching a feature off removes
both its system and its user configuration on the next switch. To add a
feature, see "Core and features" in [ARCHITECTURE.md](ARCHITECTURE.md).

Flatpak apps are for what nixpkgs can't provide safely; list them by Flathub
ID: `services.flatpak.packages = [ "org.zotero.Zotero" ];`. They are installed
(and ones removed from the list uninstalled) on the next switch and updated
weekly. They are not pinned by `flake.lock` and not rolled back (SECURITY.md,
"Flatpak").

## Everyday commands

The `nh os` commands work from any directory & use this repository at
`~/repos/system-setup`. They build the configuration named after the machine's
hostname (`nixosConfigurations.<host>`); pass `-H <host>` to pick another, e.g.
for the first switch after a host is renamed.

| Task                                                        | Command                                                                                           |
| ----------------------------------------------------------- | ------------------------------------------------------------------------------------------------- |
| Apply the configuration                                     | `nh os switch`                                                                                    |
| Apply until next reboot only (try something out)            | `nh os test`                                                                                      |
| Build without applying                                      | `nh os build`                                                                                     |
| Update all packages                                         | `nix flake update`, then `nh os switch`, then commit `flake.lock`                                 |
| Upgrade to a newer NixOS release (all hosts)                | change the release in the `nixpkgs` and `home-manager` input URLs (`flake.nix`), `nix flake update`, then `nh os boot` and reboot; keep each host's `stateVersion` |
| Undo the last switch                                        | `nh os rollback` (or pick an older entry in the boot menu)                                        |
| Run a program without installing it                         | `, <command>`                                                                                     |
| Find which package has a command or file                    | type the command, or `nix-locate bin/<command>`                                                   |
| Find a package or option                                    | `nh search <name>`, or <https://search.nixos.org> and <https://home-manager-options.extranix.com> |
| Restore a file from a /home snapshot                        | `snapper -c home list`, then copy it out of `/home/.snapshots/<number>/snapshot/`                  |
| Turn a WireGuard VPN profile on / off                       | `nmcli connection up <name>` / `nmcli connection down <name>`                                     |
| Change a secret (password, SSH key, VPN profile)            | see [Secrets](#secrets)                                                                           |
| Free disk space now                                         | `nh clean all --keep-since 14d --keep 5 --keep-one` (also runs weekly)                            |
| Run all checks                                              | `nix flake check`                                                                                 |
| Build one check (e.g. evaluate one host)                    | `nix build .#checks.x86_64-linux.<check>`, e.g. `nixos-eval-jack-desktop-1`                       |
| Update firmware                                             | `fwupdmgr refresh && fwupdmgr update`                                                             |
| Format the Nix files                                        | `nix fmt`                                                                                         |
| Development shell (formatter, linters, Nix language server, sops) | `nix develop`, or `direnv allow` once                                                        |

`nh os` builds unprivileged and uses sudo only to activate the result, so Nix never
reads this repository as root. Before switching, it shows which packages will
be added, removed or upgraded. Flakes only see files tracked by git: `git add`
new files before rebuilding.

## Terminal

Interactive shells are [fish](https://fishshell.com/docs/current/tutorial.html).
bash is still the login shell and starts it, so if fish ever breaks, log in with
`ssh -t <host> bash --norc`.

| Keys or command | What it does |
| --- | --- |
| Ctrl+R / Ctrl+T / Alt+C | Search the command history / files / directories (fzf) |
| `z <part of a path>`, `zi` | Jump to a directory you've been in before / pick one |
| `ls`, `ll`, `la`, `lt` | eza: list, details, hidden files, tree |
| `rg <text>`, `fd <name>`, `bat <file>` | Search in files, find files, show a file with highlighting |
| `lg` | lazygit, for the repository you are in |
| `gh pr create`, `gh pr checkout <n>`, … | GitHub from the terminal |

In tmux, the prefix is Ctrl+B:

| Keys or command | What it does |
| --- | --- |
| prefix, S (or `s` outside tmux) | Pick a session or directory to work in (sesh); Ctrl+D ends the selected session |
| prefix, D | Detach; everything keeps running. `tmux attach` comes back |
| prefix, Shift+R | Reload `tmux.conf` after editing it |
| prefix, Ctrl+S / prefix, Ctrl+R | Save / restore all sessions by hand |

Sessions are saved every 15 minutes and restored when tmux first starts after a
reboot: their windows, panes and directories. Of the programs in them, only a few
simple ones (such as nvim, less and man) are started again.

tmux's settings are in `modules/core/home/tmux.conf`, read directly from
`~/repos/system-setup`: edits need a reload, not a rebuild, and are undone with
git, not `nh os rollback`. Copied text reaches the clipboard of the computer you
connect from if its terminal supports OSC 52; everything else works in any
terminal.

## Installing on a new machine

The disk layout (btrfs subvolumes, swapfile) is created by
[disko](https://github.com/nix-community/disko) from `hosts/<host>/disko.nix`,
so install from a terminal in the live session instead of the graphical
installer. **This erases the chosen disk.** Back up anything on it first.

Below, `<host>` is the machine's name in this repository (e.g.
`jack-desktop-1`). To reinstall an existing host, go straight to
[Installing](#installing). A new machine needs a host first.

### Adding a host

Do this on a machine that already runs this configuration (so `nix flake check`
can check it), then push it:

1. Make `hosts/<host>/` with a `default.nix` and a `disko.nix`, copied from
   an existing host (`jack-desktop-1` has the plainest layout). Leave out
   `hardware-configuration.nix` (the installer generates it on each machine)
   and the other host's hardware files (power, graphics, firmware).
2. In `hosts/<host>/default.nix`, set `networking.hostName = "<host>";` (it must
   match the directory name; `checks.nixos-eval-<host>` enforces this), pick
   its features in `local` (see
   [Choosing features for a host](#choosing-features-for-a-host)), and set
   `time.timeZone` if it isn't in America/Denver. Set `system.stateVersion` to
   the NixOS release you install with. Adjust `hosts/<host>/disko.nix` if the
   machine needs a different disk layout (e.g. swapfile size, or a swap
   partition for hibernation as on `jack-laptop-xps15`).
3. Add `"<host>"` to `hosts` in `flake.nix`.
4. `git add hosts/<host>`, run `nix flake check`, commit and push.

Until its hardware file exists, the host has no `nixosConfigurations` entry;
`checks.nixos-eval-<host>` evaluates it against stub hardware instead.

### Installing

1. Boot the graphical ISO of the NixOS release in `flake.nix` (the `nixpkgs`
   input), connect to the network, and open a terminal. Don't start the
   graphical installer.
2. Open the Bitwarden web vault in Firefox and copy the master key from the
   note "system-setup sops master key" (see [Secrets](#secrets)), then run
   the installer:

   ```sh
   sudo nix --extra-experimental-features "nix-command flakes" \
     run github:wowjack/system-setup#install -- <host>
   ```

   Paste the key when asked (Ctrl+Shift+V, then Enter; it isn't shown), and
   pick the disk from the list. The installer then shows everything it knows
   about that disk (model, serial number, size, connection, `/dev/disk/by-id`
   names, and its current partitions, filesystems and labels). Check that it
   is the right one, then type its name (e.g. `nvme0n1`) to erase it. Anything
   else cancels without changing anything.
3. Reboot into the new system, log in as `user` with your usual password, then
   commit and push `hosts/<host>/hardware-configuration.nix` from
   `~/repos/system-setup` (it contains no secrets).

The installer (`installer/install.sh`) does what used to be done by hand, in
this order:

1. Clones this repository (`--repo <url or path>` and `--branch <name>` pick
   another) and stops if `hosts/<host>` doesn't exist.
2. Checks that `hosts/<host>/disko.nix` can only reach the one disk you
   choose, then checks the pasted key against the `age1…` public key in
   `.sops.yaml`. It stops if either fails; a wrong key would leave `user`'s
   password locked on the new system. Nothing has been touched up to here.
3. Lists the disks. Disks in use (anything mounted or used as swap, e.g. the
   live USB, or with LVM, RAID or encryption active on them), read-only disks
   and disks under 1 GiB are shown but can't be chosen. After you confirm the
   chosen disk by name, the installer erases it and only it, then lets disko
   partition, format and mount it at `/mnt` (see
   [How only the chosen disk is erased](#how-only-the-chosen-disk-is-erased)).
4. Generates `hosts/<host>/hardware-configuration.nix` for this machine
   (kernel modules, CPU microcode; `--no-filesystems`, because disko describes
   them) and `git add`s it. Until that file is tracked, the flake deliberately
   has no configuration for the host. Reinstalling an existing host replaces
   its file.
5. Writes the key to `/mnt/persist/sops/age/keys.txt` (root-only).
6. Copies the repository to `/mnt/home/user/repos/system-setup`, runs
   `nixos-install` (root gets no password; you use `sudo` as `user`), and
   gives `user` its home directory.

If it fails after the disk was erased (e.g. the network drops during
`nixos-install`), run it again: it erases and recreates the disk. Its tools
(disko, git, age, the NixOS install tools) are the versions pinned in
`flake.lock`. To try changes before pushing them, run it from a checkout with
`nix run .#install -- <host> --repo "$PWD"`. It installs the committed
state of the current branch.

#### How only the chosen disk is erased

- **The layout can only reach one disk.** Before anything else,
  `installer/layout.nix` checks `hosts/<host>/disko.nix`. It must define
  exactly one disk, whose device is the one you choose; name no `/dev/…`
  path of its own; and hold a GPT table whose partitions contain only
  filesystems, btrfs or swap. LVM, RAID, ZFS and encryption can involve other
  disks, so they are refused. `nix flake check` runs the same check for every
  host (`checks.nixos-eval-<host>`).
- **The installer erases the disk itself, not disko.** disko's `destroy`
  mode, when it finds part of an LVM volume group or ZFS pool on the disk,
  removes the whole group or pool, which can span other disks. So the
  installer erases the signatures of the chosen disk's partitions and of the
  disk itself (`wipefs`), and disko is only run to create and mount the new
  layout (`--mode format,mount`).
- **No other disk may carry the new partition labels.** disko finds the
  partitions it creates by their GPT labels (`/dev/disk/by-partlabel/disk-main-*`).
  If a partition on another disk had one of those labels (e.g. an older
  install on a second disk), disko could format or mount that one instead.
  The installer refuses to start until it is renamed
  (`sgdisk --change-name=<number>:<name> <disk>`) or the disk is
  disconnected.
- **Checked again at the last moment.** Right after you type the disk's name,
  the installer checks that it is still the same disk (size, model, serial,
  WWN, device number), still not in use, and that the labels still don't
  collide. After erasing, no partition and none of the labels may remain.
  After disko, every new partition and everything mounted at `/mnt` must be
  on the chosen disk, or it stops before installing.
- **Other disks are only read** (listed, and checked for labels).

### Finishing checklist

- Clone `obsidian_notes` and open `obsidian_notes/notes` as the vault in Obsidian.
- Sign in to GitHub's command-line tool: `gh auth login`.

## Secrets

Secrets are stored encrypted in this public repository with
[sops](https://github.com/getsops/sops) and decrypted on each machine by
[sops-nix](https://github.com/Mic92/sops-nix), on boot and on every switch.

| File | Contents |
| --- | --- |
| `secrets/secrets.yaml` | `user_password_hash` (login password), `ssh_id_ed25519` and `ssh_id_ed25519_pub` (SSH key pair, linked into `~/.ssh`) |
| `secrets/wireguard/<name>.conf` | One WireGuard VPN profile each, as downloaded from ProtonVPN (none yet; the folder is created with the first). Loaded into NetworkManager as profile `<name>`; never connects on its own. |
| `.sops.yaml` | The master key's public half. Anyone can encrypt with it; only the master key decrypts. |

**The master key** is a single age key (`AGE-SECRET-KEY-1…`). It is never in
this repository. It's kept in Bitwarden (secure note "system-setup sops master
key") and on each machine at `/persist/sops/age/keys.txt`, readable only by
root. Without it nothing can be decrypted, and because the password is a secret
too, **`user`'s password is locked: you can't log in**. If the Bitwarden note is
lost and no machine still has the key, the secrets are gone for good.

The commands below run from this repository with the development shell active
(`direnv allow` once), which provides `sops`, `age-keygen` and `mkpasswd`.
Editing needs the master key, so it runs as root. `TMPDIR=/dev/shm` keeps sops'
temporary plaintext copy in RAM.

| Task | Command |
| --- | --- |
| Edit `secrets/secrets.yaml` | `sudo env SOPS_AGE_KEY_FILE=/persist/sops/age/keys.txt TMPDIR=/dev/shm EDITOR=nano "$(command -v sops)" secrets/secrets.yaml` |
| Change the password | `mkpasswd -m yescrypt`, then edit `secrets/secrets.yaml` and replace `user_password_hash` with the output. `passwd` doesn't work: the configuration resets it. |
| Replace the SSH key | Edit `secrets/secrets.yaml` and paste the new keys into `ssh_id_ed25519` / `ssh_id_ed25519_pub`, each line indented by two spaces. |
| Add or replace a VPN profile (no master key needed) | `mkdir -p secrets/wireguard && sops encrypt --filename-override secrets/wireguard/<name>.conf <downloaded>.conf > secrets/wireguard/<name>.conf`, then delete the download. `<name>` is 1–15 characters of `a-z`, `0-9` and `-`. |
| Remove a VPN profile | `git rm secrets/wireguard/<name>.conf` (it is unloaded on the next switch) |
| Show a VPN profile | `sudo env SOPS_AGE_KEY_FILE=/persist/sops/age/keys.txt "$(command -v sops)" decrypt secrets/wireguard/<name>.conf` |

After any change: `git add` it, `nh os switch`, commit and push. Other machines
pick it up with `git pull` and `nh os switch`. `nh os switch` (and
`nix flake check`) refuses to build if any file under `secrets/` isn't
sops-encrypted, so a plaintext file is caught before it is committed.

A VPN profile's key may only be connected from one machine at a time (the
server would drop one of them). While connected, all internet traffic goes
through the VPN, and DNS lookups go only to the profile's DNS servers. The
local network (printers, the router) is still reached directly, but names
that only the router's DNS knows don't resolve until you disconnect. `nmcli connection modify --temporary <name> <setting> <value>` changes a
profile until the next reboot or until profiles are reloaded by a switch that
changes them.

### Putting the master key on a machine

When installing, the installer puts it there ([Installing](#installing)).
On an installed machine whose key is missing (deleted, or a reset), while you
are still logged in:

```sh
sudo install -d -m 700 /persist/sops/age
sudo sh -c 'umask 077; cat > /persist/sops/age/keys.txt'   # paste, Enter, Ctrl+D
sudo cat /persist/sops/age/keys.txt | age-keygen -y        # must print the age1… key in .sops.yaml
nh os switch
```

If you can no longer log in, boot a NixOS live USB, open Bitwarden's web vault
in Firefox and copy the key, then:

```sh
sudo mount -o subvol=/persist /dev/disk/by-partlabel/disk-main-root /mnt
sudo install -d -m 700 /mnt/sops/age
sudo sh -c 'umask 077; cat > /mnt/sops/age/keys.txt'       # paste, Enter, Ctrl+D
sudo umount /mnt
```

and reboot.

### Replacing the master key

Do this if the key may have leaked, or to retire it. Updating the secrets
requires the old key, so do it on a machine that has it.

1. Make a new key in RAM and save the file's contents to Bitwarden in place of
   the old note: `age-keygen -o /dev/shm/new-key.txt` (prints its public key).
2. Put the new public key on the `age:` line of `.sops.yaml`.
3. Re-encrypt every file to the new key, with a new data key (`rotate`):

   ```sh
   for f in secrets/secrets.yaml secrets/wireguard/*.conf; do
     sudo env SOPS_AGE_KEY_FILE=/persist/sops/age/keys.txt "$(command -v sops)" updatekeys -y "$f"
     SOPS_AGE_KEY_FILE=/dev/shm/new-key.txt sops rotate -i "$f"
   done
   ```

4. On every machine, replace `/persist/sops/age/keys.txt` with the new key
   (as in [Putting the master key on a machine](#putting-the-master-key-on-a-machine))
   before switching to the new files. Then `rm /dev/shm/new-key.txt`, commit,
   push, and `nh os switch` everywhere.
5. If the old key leaked, also replace the secrets themselves: the old
   encrypted files stay in the public git history and the old key still
   opens them. Change the password, make a new SSH key (and replace it on
   GitHub and servers), and revoke the WireGuard configurations in your Proton
   account and download new ones.

## Per-project toolchains with direnv

Put a `flake.nix` in the project with its tools, and an `.envrc` containing
`use flake`:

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

## What's installed

Every host (`modules/core/`):

| Area | Where | Contents |
| --- | --- | --- |
| Nix tooling | `modules/core/nix.nix` | nh, comma, nix-index (command-not-found, `nix-locate`) |
| Boot, locale, network | `modules/core/boot.nix`, `locale.nix`, `networking.nix`, `tailscale.nix` | systemd-boot, America/Denver + en_US.UTF-8, NetworkManager, Tailscale (with Tailscale SSH) |
| Secrets | `modules/core/secrets.nix`, `modules/core/wireguard/`, `modules/core/home/ssh.nix` | sops-nix: login password, SSH key pair, WireGuard VPN profiles (see [Secrets](#secrets)) |
| Storage | `hosts/<host>/disko.nix`, `modules/core/storage.nix` | btrfs subvolumes (zstd compression, noatime), zram + disk swap, monthly scrub, hourly/daily snapper snapshots of /home |
| Command-line tools | `modules/core/home/packages.nix` | bat, btop, curl, fd, ffmpeg, neovim, ripgrep, tree, wget, Python + ipython, Claude Code |
| Shell | `modules/core/shell.nix`, `modules/core/home/shell.nix` | fish (started from bash), Starship prompt, fzf, zoxide, eza, direnv + nix-direnv |
| tmux | `modules/core/home/tmux.nix`, `tmux.conf` | tmux, session restore (resurrect, continuum), project switcher (sesh) |
| Git | `modules/core/home/git.nix` | git identity, delta (diffs), lazygit, GitHub CLI |

Optional (`modules/features/`, see [Choosing features for a host](#choosing-features-for-a-host)):

| Area | Where | Contents |
| --- | --- | --- |
| Desktop | `desktop/default.nix`, `desktop/home/` | GDM, GNOME, Bluetooth, PipeWire; Ghostty, Firefox, VS Code and its extensions, Bitwarden, Extension Manager, RobotoMono Nerd Font |
| GNOME settings | `desktop/home/gnome.nix` | dark style, blue accent, RobotoMono Nerd Font, wallpaper, Nautilus, input |
| Hyprland | `desktop/hyprland/` | see below |
| App groups | `desktop/apps.nix` | office: Obsidian, LibreOffice, TeX Live (medium), Okular; research: Zotero; communication: Discord, Slack, Zoom; media: VLC, OBS, EasyEffects, qBittorrent |
| Flatpak | `desktop/flatpak.nix` | Flatpak + Flathub, weekly app updates; apps per host |
| Gaming | `gaming/` | Steam |
| Server | `server/` | never sleeps, no Wi-Fi power saving, restarts after a freeze, falls back to an older generation after 3 failed boots |
| Virtualisation | `virtualisation/` | rootless Docker, libvirt/QEMU/KVM, virt-manager |

### Hyprland session

Keybindings follow GNOME's defaults where an equivalent exists:

| Keys | Action |
| --- | --- |
| Super (tap), Super+A | App launcher (fuzzel) |
| Ctrl+Alt+T / Super+E | Terminal (GNOME Console) / Files |
| Super+L | Lock screen |
| Ctrl+Alt+Delete, ⏻ in the top bar | Lock / log out / suspend / restart / power off |
| Print / Shift+Print | Screenshot of an area / of the screen, saved to ~/Pictures/Screenshots and copied |
| Alt+F4 | Close window |
| Super+Up / Super+Down / Alt+F10 | Maximize / restore / toggle maximize |
| Super+Left / Super+Right | Move window within the tiling layout |
| Super+F | Toggle floating for a window (Hyprland-specific) |
| Alt+Tab, Super+Tab (+Shift) | Switch windows |
| Super+Page Up/Down, Ctrl+Alt+Left/Right | Previous/next workspace |
| Super+Shift+Page Up/Down | Move window to previous/next workspace |
| Super+1…9 / Super+Shift+1…9 | Go to / move window to workspace N |
| Super+drag / Super+right-drag | Move / resize window |

The top bar's network, Bluetooth and volume items open the matching GNOME
Settings panel. The screen locks after 5 minutes idle and turns off 30 seconds
later. Customise it all in `modules/features/desktop/hyprland/home.nix`; Hyprland's Lua API is
documented at <https://wiki.hypr.land/>.

## Impermanence (planned)

The disk layout is already prepared for wiping `/` on every boot. See
"Impermanence later" in [ARCHITECTURE.md](ARCHITECTURE.md) for what's in
place and the remaining steps.

## Utilities

Standalone helper scripts that aren't part of the system configuration live in
`utils/`. Run them with `bash utils/<script>`.

| Script | Purpose |
| --- | --- |
| `flake-setup <directory>` | Starts a project with a devShell: creates the directory if needed, with an `.envrc` and an empty `flake.nix` (existing ones are kept). Add packages to it, then `direnv allow`. |
| `factorio-setup-symlinks.sh` | For a standalone Factorio install in `~/factorio`: moves its `config`, `mods`, `saves` and player-data files into `~/.factorio` and leaves symlinks in their place, so the data survives reinstalling the game. Run it again after a reinstall to link the kept data into the new install. It never deletes anything: if an item exists in both places (or is a symlink to somewhere else), it lists it and exits before changing anything; keep one copy and run it again. The standalone build is a generic Linux binary; on NixOS run it with `steam-run ~/factorio/bin/x64/factorio`. |

## Problems

- Clicking Waybar's workspace buttons didn't work with Waybar 0.15, which didn't
  support Hyprland's Lua config. Waybar 0.16, now installed, has code for it,
  but it hasn't been tried yet.
- Having a dedicated gpu and iGPU sometimes confuses hyprland. If this happens, either
  disable the iGPU or point Hyprland at the right card
- Releasing Super after Super+scroll or Super+click sometimes opens the
  launcher as if Super had been tapped (Super+<key> doesn't). It happened in 1
  of 3 runs of a VM test that pressed real keys; the cause wasn't found, and
  the Hyprland session is unfinished for now.
- Zotero from nixpkgs can't be used on NixOS 26.11: it bundles Firefox ESR
  140, which is past its end of life and refused as insecure. Both hosts
  install it from Flathub instead. When nixpkgs' Zotero moves to a supported
  Firefox, switch them to `local.desktop.apps.research` (also re-enable it in
  `checks/feature-host.nix`) and drop the Flatpak.

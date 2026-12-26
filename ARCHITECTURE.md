# Architecture

This repository is a Nix flake whose main outputs are NixOS systems, one per
machine (host): `nixosConfigurations.<host>`. Every host gets the same core
configuration (`modules/core/`); optional features (`modules/features/`) are
switched on per host with `local.*` options; and each host's own directory
(`hosts/<host>/`) holds its hardware and its feature choices. All hosts run
the same NixOS release. `nixos-rebuild` evaluates a host into a single immutable
system closure in `/nix/store` and activates it. Nothing is installed
imperatively. Every rebuild produces a new generation, and older generations
remain bootable until garbage-collected.

```
flake.nix ── inputs (pinned in flake.lock): nixpkgs + home-manager (NixOS 26.11),
 │            nix-index-database, disko, sops-nix, nix-flatpak, claude-code (overlay)
 │
 ├─ hosts ───── [ "<host>" … ]
 ├─ nixosConfigurations.<host> = mkNixos [ hosts/<host> hardware-configuration.nix ]
 │   (only for hosts with a hardware file). mkNixos builds:
 │   nixosSystem [
 │     home-manager.nixosModules.home-manager
 │     nix-index-database, disko, sops-nix, nix-flatpak modules; claude-code overlay
 │     modules/ ──────────────────────── every module, on every host
 │       ├─ core/ ────────────────────── always on
 │       │    ├─ nix.nix               flakes, nh (rebuilds, cleanup), comma, store optimisation
 │       │    ├─ boot.nix              systemd-boot (10 entries, no editor)
 │       │    ├─ locale.nix            time zone (overridable), locale
 │       │    ├─ networking.nix        NetworkManager
 │       │    ├─ storage.nix           zram swap, btrfs scrub, snapper snapshots of /home
 │       │    ├─ secrets.nix           sops-nix: master key location, login password
 │       │    ├─ tailscale.nix         Tailscale (with Tailscale SSH)
 │       │    ├─ users.nix             user `user`, Home Manager settings
 │       │    ├─ shell.nix             fish system integration, terminal descriptions
 │       │    └─ home/ ─────────────── Home Manager core for `user` (home-manager.sharedModules)
 │       │         shell.nix (bash → fish, prompt), tmux.nix + tmux.conf, git.nix,
 │       │         packages.nix (command-line tools)
 │       └─ features/ ────────────────── off unless a host sets local.<feature>.enable
 │            ├─ desktop/              local.desktop: GDM + GNOME, PipeWire, Bluetooth
 │            │    ├─ home/            base desktop apps, font, GNOME dconf (gnome.nix),
 │            │    │                   preferences shared by both sessions (shared.nix)
 │            │    ├─ hyprland/        local.desktop.hyprland: session, hyprlock PAM; home.nix
 │            │    ├─ apps.nix         local.desktop.apps.<group>: office, research, communication, media
 │            │    └─ flatpak.nix      local.desktop.flatpak: Flathub apps (services.flatpak.packages)
 │            ├─ development/          local.development: SSH key secrets, nix-ld; home/: git identity
 │            │                        and tools, ssh.nix (~/.ssh → secrets), direnv, Python, Claude Code
 │            ├─ gaming/               local.gaming: Steam
 │            ├─ server/               local.server: always on, recovers from freezes and failed boots
 │            ├─ virtualisation/       local.virtualisation: rootless Docker, libvirt, virt-manager
 │            └─ vpn/                  local.vpn: profiles from secrets/wireguard → NetworkManager
 │     hosts/<host>/default.nix ──────── hostname, stateVersion, `local` feature switches
 │       ├─ disko.nix ───────────────── disk layout: ESP (+ swap) + btrfs subvolumes
 │       └─ power.nix, graphics.nix, … host hardware settings
 │     hosts/<host>/hardware-configuration.nix (generated on the machine)
 │   ]
 │
 │   secrets/ + .sops.yaml ───────────────── sops-encrypted secrets (docs/secrets.md)
 │
 ├─ checks.x86_64-linux ── checks/ (run by `nix flake check`; see TESTING.md)
 ├─ packages.install ───── installer/: installs a host on a new machine (`nix run .#install`)
 ├─ formatter ──────────── nixfmt-tree (`nix fmt`)
 └─ devShells.default ──── formatter, linters, Nix language server, sops tools (`nix develop` / direnv)
```

## Components

### Flake (`flake.nix`, `flake.lock`)

Declares the inputs and wires the modules together. One nixpkgs input and a
Home Manager input that follows it set the NixOS release every host runs, and
`hosts` lists the hosts. Home Manager uses the system's nixpkgs instance
(`useGlobalPkgs`), so a host has one package set and one unfree allowlist. The
other inputs (disko, sops-nix, nix-index-database, nix-flatpak, claude-code)
follow the same nixpkgs; their modules and overlay apply to the host's package
set. nixpkgs also provides the dev shell, formatter and the checks' tooling.
`flake.lock` pins exact
revisions. Packages change only when `nix flake update` is run and the new lock
file is committed.

`mkNixos <modules>` builds a system from every module
in `modules/` plus the given host modules. `nixosConfigurations.<host>` is
defined only for hosts in `hosts` whose `hosts/<host>/hardware-configuration.nix`
exists and is tracked by git. That file comes from `nixos-generate-config` on
the real machine. Without this guard, a system could be built against made-up
disks. The checks build every host with `checks/stub-hardware.nix` instead,
so a host is evaluated before it is installed.

### Hosts (`hosts/<host>/`)

Settings that belong to one particular machine. Each host directory has:

| File | Contents |
| --- | --- |
| `default.nix` | hostname, `system.stateVersion`, the `local` feature switches, imports of the files below |
| `disko.nix` | the disk layout (below) |
| `hardware-configuration.nix` | generated on the machine with `--no-filesystems`, because disko defines the filesystems; not linted |
| other files | hardware settings only this machine needs (power, graphics, firmware) |

`networking.hostName` must equal the directory name (and the name in `hosts`):
`nh os switch` picks the configuration by the running machine's hostname.
`checks.nixos-eval-<host>` enforces it. Home Manager's `home.stateVersion` is
the host's `system.stateVersion` (`modules/core/home/default.nix`), since both
are installed together. Adding a host is described in
docs/installation.md, "Adding a host".

| Host | Release | Features | Notes |
| --- | --- | --- | --- |
| `jack-desktop-1` | 26.11 | desktop (+ Hyprland, all app groups, Flatpak), development, gaming, server, virtualisation, VPN | AMD; its disk layout is the one tested by `checks.disko-layout` |
| `jack-laptop-xps15` | 26.11 | desktop (+ Hyprland, all app groups, Flatpak), development, gaming, virtualisation, VPN | Dell XPS 15: Intel + NVIDIA (PRIME offload), fingerprint reader, hibernation to a swap partition |

### Core and features (`modules/`)

`modules/default.nix` imports everything, and the flake adds it to every
system, so hosts never import modules. `modules/core/` is configuration every
host gets, a headless server included: only what every machine needs, whatever
it is for. Each feature in `modules/features/`
declares `local.<feature>.enable` (off by default) and wraps all of its
configuration in `lib.mkIf`:

```nix
{ config, lib, ... }:
{
  options.local.gaming.enable = lib.mkEnableOption "Steam";
  config = lib.mkIf config.local.gaming.enable {
    programs.steam.enable = true;
    nixpkgs.config.allowUnfreePackages = [ "steam" "steam-unwrapped" ];
    # home-manager.sharedModules = [ ./home.nix ];  # the feature's Home Manager half, if any
  };
}
```

- A feature's system and Home Manager parts live together and are switched by
  the same option: the system module adds the Home Manager module to
  `home-manager.sharedModules` only when enabled. Home Manager modules
  themselves therefore contain no conditions. The core does the same with
  `modules/core/home`.
- Sub-features (`local.desktop.hyprland`, `local.desktop.apps.<group>`,
  `local.desktop.flatpak`) assert that `local.desktop` is on, so an impossible
  combination fails evaluation instead of being silently ignored.
- Unfree packages are allowed by name next to the code that installs them
  (`nixpkgs.config.allowUnfreePackages`, which NixOS merges across modules).
- App groups are entries in `groups` in `modules/features/desktop/apps.nix`;
  each entry becomes an option.

Adding a feature: create `modules/features/<name>/default.nix` following the
pattern above, import it in `modules/default.nix`, switch it on in
`checks/feature-host.nix` (the all-features stand-in host), and document it in
docs/features.md and in README.md, "What's installed".

### Disk layout (`hosts/<host>/disko.nix`, `modules/core/storage.nix`)

Described here for `jack-desktop-1`; a new host starts from a copy of it.
`jack-laptop-xps15` differs only in its swap: a 20 GB swap partition before the
btrfs partition (large enough to hibernate to, and its resume device) instead
of the `/swap` subvolume.

One GPT disk. A 1 GB EFI system partition holds `/boot` (systemd-boot). The
rest is one btrfs filesystem split into subvolumes, all mounted with
`compress=zstd,noatime` except the swap subvolume:

| Subvolume | Mounted at | Holds |
| --- | --- | --- |
| `/root` | `/` | the system root: everything not listed below |
| `/home` | `/home` | user data; `/home/.snapshots` (nested) holds snapper's snapshots |
| `/nix` | `/nix` | the Nix store |
| `/persist` | `/persist` | empty, reserved for impermanence |
| `/log` | `/var/log` | system logs |
| `/swap` | `/swap` | an 8 GB swapfile |

The same file serves the installer and the running system. At install time the
installer runs the disko CLI with the chosen disk (`--argstr device …`), which
creates the layout.
The NixOS configuration imports the file to generate `fileSystems` and
`swapDevices`. Those refer to partitions by GPT label (`disk-main-ESP`,
`disk-main-root`), so the configuration doesn't record or depend on which disk
was chosen.

`storage.nix` adds zram swap (compressed RAM, up to half of it, used before the
disk swap), a monthly `btrfs scrub`, and snapper's timeline for `/home`: the
last 6 hourly snapshots and daily ones kept 7 days. Hourly snapshots are few
because `/home` holds large, often rewritten data (Steam games, Docker images,
downloads) on the same disk as `/` and `/nix`, and every snapshot pins the old
versions.

#### Impermanence later

Impermanence recreates `/` empty on every boot and keeps only declared state.
What's already in place: `/` is its own subvolume, separate from `/nix`,
`/home`, `/persist` and `/var/log`, so it can be discarded without touching
them. The remaining steps:

1. Add the [impermanence](https://github.com/nix-community/impermanence)
   flake input and module.
2. Add an initrd step that, on every boot, moves the `/root` subvolume aside
   (keeping recent ones for a while) and creates a fresh empty one. The btrfs
   filesystem is `/dev/disk/by-partlabel/disk-main-root`.
3. Mark `/var/log` `neededForBoot = true` (`/persist` already is, for the
   secrets' master key).
4. Declare the state to keep under `/persist`. Typical candidates are
   `/etc/machine-id`, `/var/lib/nixos` (user/group IDs), `/var/lib/systemd`,
   `/etc/NetworkManager/system-connections` (for networks added by hand; the
   VPN profiles are rebuilt from the secrets), `/var/lib/bluetooth` and
   `/var/lib/libvirt`.

Already done: the password comes from the secrets, not from `/etc/shadow`, and
the master key is in `/persist`.

Before switching, list what currently lives on `/` (for example with
`btrfs subvolume find-new`) to check nothing needed is missed.

### Secrets (`secrets/`, `.sops.yaml`, `modules/core/secrets.nix`, `modules/features/development/`, `modules/features/vpn/`)

Secrets are committed encrypted with sops, to one age public key
(`.sops.yaml`). The matching private key, the master key, lives in the
password manager and at `/persist/sops/age/keys.txt` on each machine. The Nix
configuration only refers to secrets by name and path, so no secret value ever
reaches the Nix store. Because the repository is public, `secrets.nix` adds a
build step (`system.checks`, also `checks.secrets-encrypted`) that fails if any
file under `secrets/` isn't sops-encrypted.

sops-nix decrypts them during activation, on boot and on every switch:

- `user_password_hash` is decrypted before users are created
  (`neededForUsers`) and becomes `user`'s password (`hashedPasswordFile`).
  Users are immutable (`users.mutableUsers = false`) so the same password
  applies on every machine.
- `ssh_id_ed25519` / `ssh_id_ed25519_pub` (`local.development`) go to
  `/run/secrets`, owned by `user`. Home Manager links `~/.ssh/id_ed25519{,.pub}` to them. (sops-nix's
  own `path` option is not used for this: at boot it runs before `/home` is
  mounted.)
- Each `secrets/wireguard/<name>.conf` (`local.vpn`) is a binary secret.
  `wireguard-profiles.service` runs after NetworkManager, and again whenever a
  profile changes (`restartUnits`). It converts each file with
  `vpn/nm_profile.py`, which calls NetworkManager's own WireGuard
  importer through libnm, then turns off autoconnect, sets a UUID derived from
  the name, makes the profile's DNS servers the only ones used while it is
  connected (negative `dns-priority`; otherwise the router's DNS server stays
  as a fallback outside the tunnel), and writes the profile to
  `/run/NetworkManager/system-connections`. That makes it an in-memory
  profile: it is rebuilt from the secret on every boot. The service exists
  even without profiles, so removing the last one still unloads it on the
  next switch. NixOS's `networking.networkmanager.ensureProfiles` isn't used,
  because it only fills secret values into fixed fields, and the downloaded
  files differ in structure (e.g. with or without IPv6).

Activation runs before ordinary filesystems are mounted, so `/persist` is
mounted in the initrd (`neededForBoot`).

### Home Manager (`modules/core/home/`, the features' Home Manager modules)

Everything that belongs to the user: applications, shell, git, desktop
settings. Whether something is system or user configuration decides which
kind of module it goes in: things that need system integration (services, PAM,
groups, udev rules, 32-bit graphics drivers) are NixOS options; plain
applications and dotfiles are Home Manager. Home Manager runs as part of every
system switch (the `home-manager-user.service` unit). Packages go to
`/etc/profiles/per-user/user`. Dotfiles are symlinks into the store, and dconf
values are loaded with `dconf load`. Removing an entry, or switching a feature
off, removes the file, package or dconf key on the next switch.

### Shell and tmux (`modules/core/shell.nix`, `modules/core/home/shell.nix`, `tmux.nix`, `tmux.conf`)

bash is the login shell and replaces itself with fish in interactive sessions.
It doesn't when it was started from fish (so `bash` and `nix develop` give a
bash) or to run a command (`bash -c`, `ssh <host> <command>`). fish is also
enabled system-wide, which adds completions for system packages and the
command-not-found hint.

`tmux.nix` installs tmux's plugins and the session picker. The settings are in
`tmux.conf`, which the generated configuration loads by path from the checkout
(`programs.nh.flake`), so an edit needs no rebuild. The continuum plugin saves
sessions through `status-right`, which `tmux.conf` therefore must not set
(`checks.shell` enforces it).

### Server role (`modules/features/server/`)

`local.server` keeps a machine running and reachable: it disables sleep and
Wi-Fi power saving, has the hardware watchdog restart a frozen system, and turns
on systemd-boot's boot counting, which skips a new generation after 3 failed
boots. It needs no desktop and runs no services. A service would be added as
its own switch, `local.server.<service>.enable`, with its data under
`/srv/<service>`, so it can move to another host by copying that directory.

### Desktop sessions (`modules/features/desktop/`)

With `local.desktop.hyprland` on, GDM lists two Wayland sessions that share the same apps, dconf database,
GNOME keyring (unlocked by GDM's PAM stack) and PipeWire:

- **GNOME**: the stock session, customised only through dconf (`home/gnome.nix`).
- **Hyprland**: `hyprland/home.nix` generates `~/.config/hypr/hyprland.lua`
  (Hyprland 0.55's Lua config) with GNOME-like keybindings. GNOME Shell
  provides some things itself that Hyprland needs as separate programs: a bar
  (waybar), a launcher (fuzzel), notifications (mako), the wallpaper (swaybg),
  a polkit agent, idle handling (hypridle) and a lock screen (hyprlock). All of
  them run as systemd user services wanted by `hyprland-session.target` and
  nothing else (Home Manager would also attach waybar to `tray.target`; that is
  overridden, and `checks.hyprland-session-services` enforces it). Only
  Hyprland starts that target at login, so none of them ever run under GNOME.
  This is also why the NixOS `programs.hyprlock` module and Home Manager's
  D-Bus-activated `services.mako` are deliberately not used.

Preferences both sessions should agree on are defined once in
`home/shared.nix`: the wallpaper (fetched by URL with a pinned hash),
the monospace font, keyboard repeat, mouse acceleration and touchpad. They are
then translated into each session's format (for example, GNOME's key-repeat
interval in ms becomes Hyprland's repeat rate per second).

### Checks (`checks/`)

Derivations that `nix flake check` builds. They evaluate every host against
`checks/stub-hardware.nix` (and build each partitioning script the way the
disko CLI does), and two stand-in hosts (`checks/feature-host.nix`): one with
no optional feature and one with all of them. They validate the dconf
settings and the Hyprland config and session services of every system that
has them, with that system's own packages. They also check that every secret
is encrypted, run the shell and tmux setup, test the disk layout and the secrets setup in VMs, test the
Factorio utility script, test the installer (its checks without root, and its
disk handling in a VM), and lint the repository. See TESTING.md.

### Installer (`installer/`)

`install.sh`, wrapped by `default.nix` with `writeShellApplication` (which
shellchecks it at build time and puts disko, git, age, jq, util-linux and the
NixOS install tools, all pinned by `flake.lock`, on its `PATH`;
`nix-instantiate` and `udevadm` come from the live system). It is
`packages.install`, run from the live ISO with
`nix run github:wowjack/system-setup#install -- <host>`;
docs/installation.md lists its steps. It runs in two phases:

1. **Checks, as any user, touching nothing:** clones the repository, finds
   `hosts/<host>`, checks its disk layout with `layout.nix`, and checks the
   pasted master key against `.sops.yaml`.
2. **Install, as root:** lists the disks (refusing those in use), shows the
   chosen one in detail, and erases it only after you type its name. Then
   disko creates and mounts the layout, and the installer generates and
   `git add`s `hosts/<host>/hardware-configuration.nix`, writes the key to
   `/mnt/persist`, copies the repository to `/mnt/home/user/repos/system-setup`,
   runs `nixos-install` from there and gives `user` its home directory.

`layout.nix` evaluates `hosts/<host>/disko.nix` with a placeholder device,
without a store or nixpkgs (`nix-instantiate --store dummy://`: the file is
plain data). It returns the problems that would let the layout reach other
disks, and the partition labels disko will create. Exactly one disk with the
given device, no `/dev/…` path anywhere else, GPT with only
filesystem/btrfs/swap contents, and labels of 1–36 characters of
`A-Za-z0-9_-`, which disko uses unchanged in `/dev/disk/by-partlabel`.
`checks.nixos-eval-<host>` asserts that every host passes, and that the labels
match the ones disko's NixOS module computes.

The installer erases the disk itself (`wipefs` on its partitions, then on the
disk) and runs disko with `--mode format,mount` only. disko's `destroy` mode
isn't used, because for LVM and ZFS members on the disk it removes the whole
volume group or pool, which can span other disks. disko addresses the new
partitions by GPT label, so the installer refuses while another disk has a
partition with one of those labels. After disko, it checks that every new
partition and every mount under `/mnt` is on the chosen disk. docs/installation.md,
"How only the chosen disk is erased", has the full list of safeguards.

The repository is cloned rather than taken from the flake's own source because
the installed system needs a git checkout (`nh os` and committing the new
hardware file use it). `checks.installer` tests the first phase.
`checks.installer-disks` tests the disk handling in a VM, with disko's real
format script but stubbed NixOS install tools. A full install is only tested by
installing (TESTING.md).

### Utilities (`utils/`)

Standalone helper scripts that you run by hand. Nothing in the system
configuration uses them; `checks.lint` shellchecks them, and
`checks.factorio-symlinks` tests the Factorio script.

## Design decisions

- **Flakes + Home Manager as a NixOS module.** One command rebuilds system and
  user together, and both roll back together.
- **Features as options, not imports.** Every module is always imported and
  hosts only flip `local.*` switches. A host file reads as a list of what the
  machine has, a feature can't be half-imported (system part without its Home
  Manager part), and the checks can evaluate every feature on a stand-in host
  even when no real host uses it.
- **One NixOS release for all hosts.** Every host runs the release of the
  `nixpkgs` input, so an upgrade changes the input URLs once for all hosts.
  Each host keeps the `system.stateVersion` it was installed with.
- **nixpkgs first, Flatpak as the exception.** Apps from nixpkgs are pinned by
  `flake.lock` and covered by rollbacks. The cost is Flatpak's sandbox (see
  SECURITY.md). Flatpak (`local.desktop.flatpak`) is only for apps nixpkgs
  can't provide safely on the current release.
- **No global language toolchains.** Each project declares its tools in a
  devShell, and direnv + nix-direnv load it per directory. That keeps toolchain
  versions per project and out of the global environment.
- **Only tmux.conf is read from the checkout.** It is meant to be adjusted
  often, so edits apply without a rebuild. The cost: `nh os rollback` doesn't
  undo them, git does. All other configuration goes through the Nix store.
- **Store hygiene.** A weekly `nh clean all` removes system and Home Manager
  generations older than 14 days (keeping at least 5), then garbage-collects.
  It also keeps every direnv project's current shell. On top of that: store
  optimisation, at most 10 boot entries, and no nix-channels.

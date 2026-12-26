# Testing

## Running the checks

On NixOS (or any machine with Nix and flakes enabled), from the repository root:

```sh
nix flake check      # evaluate everything and build all checks
nix fmt              # format the Nix files (fixes what the lint check reports)
```

New files must be `git add`ed first: flakes ignore untracked files.
The system can only be evaluated once `secrets/secrets.yaml` exists (sops-nix
checks that the files it decrypts are present). `checks.disko-layout` and
`checks.secrets` boot VMs, so they need KVM (`/dev/kvm`). NixOS enables that
automatically on machines with hardware virtualisation.

On a machine without Nix (e.g. the old Debian install), run the checks in a
throwaway container. The repository is mounted read-only and copied, so its git
index is not touched. `--device /dev/kvm` passes KVM in, and the `chmod` lets
Nix's build users open it. It changes only the container's own device node,
not the host's. Without it, QEMU silently falls back to software emulation,
which is so slow that the VM tests time out. The `system-features` option lets
the VM tests run at all:

```sh
docker run --rm --device /dev/kvm -v "$PWD":/src:ro nixos/nix:2.35.4 sh -c '
  chmod 666 /dev/kvm &&
  cp -r /src /work && cd /work &&
  git config --global --add safe.directory /work && git add -A &&
  nix --extra-experimental-features "nix-command flakes" --option sandbox false \
    --option system-features "kvm nixos-test big-parallel benchmark" flake check -L'
```

In the log, `failed to initialize kvm` from QEMU means the VMs ran without KVM.
Building as root instead (`--option build-users-group ""`) also gives QEMU
access, but without the sandbox some builds then fail Nix's purity check
(`/homeless-shelter exists`).

## What the checks cover

| Check | What it verifies |
| --- | --- |
| `nixosConfigurations.*` | `nix flake check` evaluates every defined system. A host's configuration only exists once its hardware file is committed (see README). |
| `checks.nixos-eval-<host>` | One per host in `hosts` (`flake.nix`). Evaluates the host's complete system (all NixOS and Home Manager modules, assertions, and every package's derivation) against `checks/stub-hardware.nix`, without building it. Catches option typos, type errors, removed or renamed options, and unfree packages missing from the allowlist. Also instantiates disko's partitioning script for `hosts/<host>/disko.nix`, both through the NixOS module and through disko's CLI exactly as the installer runs it (`format,mount`; the CLI passes extra arguments to the file). Asserts that the installer accepts the layout (`installer/layout.nix`: one disk, no device path of its own, no LVM/RAID/ZFS/encryption) and that the partition labels it expects are the ones disko's NixOS module computes. Fails if the host's `networking.hostName` isn't its directory name (`nh os switch` picks the configuration by hostname). Works before the host's real hardware file exists. |
| `checks.nixos-eval-minimal` | The same evaluation for a stand-in host with no optional feature (`checks/feature-host.nix`), like a headless server: the core works on its own and depends on no feature. |
| `checks.nixos-eval-all-features` | The same for a stand-in host with every feature switched on, so each feature is evaluated even when no real host uses it. |
| `checks.disko-layout` | VM test using disko's harness. Formats a virtual disk with `hosts/jack-desktop-1/disko.nix` (and destroys and recreates it), boots a minimal system from it, then checks that every subvolume is mounted where expected with `compress=zstd,noatime`, that `/home/.snapshots` is a subvolume, and that the swapfile is active. The virtual disk is 4 GB, so the test shrinks the swapfile to 1 GB; everything else is the real layout. |
| `checks.secrets` | VM test with throwaway secrets generated at build time (an age key, password hash, SSH key pair and WireGuard profile; nothing test-related is committed), encrypted like the real ones and decrypted with the key at `/persist/sops/age/keys.txt`. Checks that `user`'s password is the encrypted hash, that `~/.ssh` holds the SSH key pair with the private key owned by `user` and mode 0400 (and that `ssh-keygen` accepts it), and that the WireGuard profile is loaded root-only (0600), not autoconnecting and not connected. A second VM runs a WireGuard server whose endpoint is reached through the default gateway, like a provider's. `user` connects with `nmcli`, a ping crosses the tunnel and NixOS's (strict reverse-path) firewall, other traffic is routed into the tunnel, and disconnecting removes that route. With a LAN connection that has its own DNS server, `/etc/resolv.conf` lists only the VPN's DNS server while connected, and the LAN's again afterwards. A `nmcli --temporary` change is undone when the profiles reload, and nothing was written to `/etc/NetworkManager`. Finally, switching to the same system without the profile (a specialisation) unloads it and deletes its file. |
| `checks.secrets-encrypted` | Every file under `secrets/` is sops-encrypted (`sops filestatus`). The same derivation is part of the system build (`system.checks`), so `nh os switch` refuses a plaintext file too. |
| `checks.wireguard-profile` | `modules/core/wireguard/nm_profile.py` turns a Proton-style profile (IPv4 + IPv6) into a NetworkManager profile with the expected addresses, DNS, `dns-priority=-50` (exclusive DNS) in both IP sections, peer, `autoconnect=false`, mode 0600 and the same UUID on every run. A profile without DNS servers gets no DNS priority. Fails on a file NetworkManager can't import. Runs without a VM. |
| `checks.dconf-<system>` | One per system with `local.desktop` (hosts and `all-features`), using that system's packages. `checks/check_dconf.py` loads the GSettings schemas shipped by gsettings-desktop-schemas, GTK 3/4, Mutter and Nautilus. It then confirms every key in `modules/features/desktop/home/gnome.nix` exists, parses to exactly the type the schema expects (e.g. `uint32` vs `int32`), and is within the allowed range or choices. dconf would otherwise ignore such mistakes silently. |
| `checks.hyprland-config-<system>` | One per system with `local.desktop.hyprland`. Runs that system's `Hyprland --verify-config` on the generated `hyprland.lua`. Catches Lua syntax errors, unknown config keys and invalid dispatcher arguments. |
| `checks.hyprland-session-services-<system>` | One per system with `local.desktop.hyprland`. Every Home Manager user service started by `hyprland-session.target` is started by nothing else, so none of them can run in GNOME. |
| `checks.installer` | Runs `installer/install.sh` without root against a throwaway repository whose `.sops.yaml` holds the public half of a throwaway age key. A malformed command line prints the usage; an unknown host, a wrong key, a string that isn't an age key and an empty key are each refused. So are disk layouts that could reach other disks, before the key is asked for: two disks, a fixed device path, a device path among a filesystem's arguments, an LVM volume group, and an encrypted partition; a layout file that doesn't evaluate is refused too. The right key gets through every check and stops at "must run as root", before any disk is listed, and is never printed. Was shown to fail when the key comparison was disabled. (Where builds run as root, the right-key case is skipped: it would go on to list the disks.) The script is also shellchecked when it is built (`writeShellApplication`). |
| `checks.installer-disks` | VM test of the installer's disk handling, with three disks: the VM's root disk (`vda`, in use), `vdb` holding an old install, and `vdc` holding data that must survive. disko is a stub that checks its arguments and runs disko's real `format,mount` script for `vdb`; the NixOS install tools are stubs that record their arguments. Checks that the disk in use (and a mounted `vdc`) is listed but can't be chosen; that the chosen disk's details are shown; that `no`, `yes`, `VDB`, `/dev/vdb`, an empty answer and an invalid number all cancel; that a partition on `vdc` with one of the new layout's labels stops the installer; and that in each of those cases neither disk changed (checksums) and disko never ran. Finally, confirmed by name: `vdc` is byte-for-byte unchanged, the old install on `vdb` is gone, every new partition and every mount under `/mnt` is on `vdb`, the key is at `/mnt/persist/sops/age/keys.txt` with mode 0600, the hardware file is tracked and `nixos-install` got the right flake. The key is never printed. Each of these was shown to fail by a deliberately broken installer: the label check removed, `yes` accepted as confirmation, partitions of every disk erased, and mounted disks allowed. The test also found that QEMU's 4 KB floppy drive was offered as a disk, hence the 1 GiB minimum. |
| `checks.shell` | Runs the generated shell and tmux configuration in a throwaway home directory. A login shell becomes fish without errors, while `bash` started from fish, `bash --norc` and `bash -c` stay bash. `tmux.conf` is loaded from the checkout's path without errors, sessions are saved automatically, and a session comes back in its directory after the tmux server is killed. The plugins run from copies with patched `#!` lines, because the build sandbox has no `/usr/bin/env`. |
| `checks.factorio-symlinks` | Runs `utils/factorio-setup-symlinks.sh` in a throwaway home directory: the first run moves the game's data to `~/.factorio` and links it back, a second run changes nothing, a reinstalled game gets linked, and data in both places or a symlink to elsewhere stops the script before anything changes. |
| `checks.lint` | `nixfmt --check`, `statix` (anti-patterns; `statix.toml` disables only the repeated-keys rule), `deadnix` (unused code), `ruff check` + `ruff format --check` on all Python files, and `shellcheck` on all shell scripts. The machine-generated `hosts/*/hardware-configuration.nix` files are excluded from the Nix linters. |

Each check has been shown to fail on a deliberately broken input. These were
a uint32 key given as int32, an invalid enum value, a nonexistent key, an
invalid Hyprland dispatcher argument, a Lua syntax error, and a profile
converter that left autoconnect on (caught by both `wireguard-profile` and
`secrets`). Later additions were checked against the bugs they guard against:
`hosts/desktop/disko.nix` taking only `{ device }` (then `nixos-eval-desktop`), a plaintext
WireGuard profile and a decrypted `secrets.yaml` (`secrets-encrypted`), the
converter without DNS priority (`wireguard-profile`, and the DNS subtest of
`secrets`), the WireGuard service removed together with its last profile (the
last subtest of `secrets`), waybar without its `WantedBy` override
(`hyprland-session-services`), and the old delete-then-link Factorio script
(`factorio-symlinks`). `shell` was shown to fail on an invalid tmux option, on a `tmux.conf` that sets
`status-right` (which stops the automatic saving), and without the switch to fish.
`lint` was shown to pass with `nixos-generate-config`'s
real output as the hardware file. When hosts were introduced, `nixos-eval-desktop` (the desktop host's former name)
was shown to fail on a host whose `networking.hostName` didn't match its
directory, and a host without a hardware file was shown to get no
`nixosConfigurations` entry. At the same time, `deadnix` was found to have
checked nothing (its `--exclude` list swallowed the `.` after it); with that
fixed, it found an unused argument in `home/packages.nix`. The disk
layout test caught a real failure on its first run: an 8 GB swapfile that
didn't fit the test disk, which is why the test shrinks it. While writing the
secrets test, a manual run showed that turning off the profile's default route
(`ipv4.never-default`) stops all traffic through the tunnel, including from
apps bound to it, so that is not a usable "only some apps" mode.

## What is not covered

- **Building the full system.** `nixos-eval` instantiates every derivation but
  doesn't build or download them. `nh os build` does that on the real machine.
  Packages missing from the binary cache, such as the proprietary ones, are
  built locally at that point, so a broken one only shows up then (VS Code
  1.144.0 did; see README.md, "Problems").
- **Runtime behaviour.** Booting, GDM sessions, Hyprland keybindings (e.g.
  tapping Super; see README.md, "Problems"), the waybar layout and the
  idle/lock timing are not exercised.
  Try changes with `nh os test`: it activates the new configuration without
  creating a boot entry, so a reboot undoes it.
- **The server role.** `local.server` is only evaluated. That the watchdog
  restarts a frozen machine and that a failing generation is skipped is not
  tested. `systemctl show -p RuntimeWatchdogUSec` shows whether the watchdog is on.
- **Terminals.** Ghostty itself, clipboard support over SSH and the sesh picker
  are not tested.
- **Real secrets and the real VPN.** The checks use throwaway secrets. Whether
  your master key decrypts the real files, and whether a Proton server accepts
  your profiles, is only known on the machine.
- **GUI for VPN profiles.** Whether GNOME Settings shows the profiles is not
  tested; `nmcli` is.
- **The install itself.** `checks.installer-disks` covers choosing, erasing,
  partitioning and mounting the disk with stubbed install tools. On real
  hardware: the real `nixos-install` and `nixos-generate-config`, NVMe/SATA/USB
  disks (the VM has only virtio disks, without serial numbers), active LVM or
  RAID and imported ZFS pools on a disk (refused by the code, but not
  exercised), and disko building its script from the live ISO's nixpkgs are
  only tested by installing. To try it without a real
  machine, make a VM on a host with `local.virtualisation` (virt-manager): a
  blank 60 GB disk and the host release's graphical ISO, then run the
  installer as in README.md, with `--branch <branch>` for unmerged changes.
  Don't push the hardware file it generates for the VM.
- **Hardware.** `hardware-configuration.nix` is machine-generated and only
  evaluated once it exists. The disk layout test boots a minimal system, not
  this configuration, on a virtual disk, and only tests `jack-desktop-1`'s
  layout. `jack-laptop-xps15`'s layout (with its swap partition) is only
  evaluated and its partitioning script instantiated (`nixos-eval-jack-laptop-xps15`).
- **Feature combinations.** Every feature is evaluated alone with the core
  (per host) and all together (`nixos-eval-all-features`), not in every
  combination. The `research` app group is left out of `all-features` (and
  so isn't evaluated): nixpkgs' Zotero is refused as insecure on NixOS 26.11.
- **Flatpak apps.** Only the configuration is evaluated. Whether Flathub
  installs and updates the apps (network, Flathub's state) is only known on
  the machine: `systemctl status flatpak-managed-install`.

## Adding a check

Add an attribute to the set in `checks/default.nix`. It must be a derivation
that fails to build when the check fails. The module arguments give access to
every host's evaluated system (`systems.<host>.config`) and the stand-in hosts
(`featureSystems.minimal`, `featureSystems.all-features`). For a check of
something a feature configures, use `perSystem "<name>" <predicate> (system: …)`:
it makes one check per system where the predicate holds, and `homeOf system`
gives that system's Home Manager config for `user`. Build with `system.pkgs`
so each runs with that system's own packages. A new feature must also be switched
on in `checks/feature-host.nix`. Keep larger scripts in their own file under `checks/`. Python scripts
are linted by ruff as part of `checks.lint`.

## Development environment

`nix develop`, or `direnv allow` once to load it automatically (`.envrc`
contains `use flake`). It provides nixfmt/nixfmt-tree, statix, deadnix, ruff,
the `nil` Nix language server, and sops, age and mkpasswd for the secrets, at
the versions pinned by `flake.lock`.

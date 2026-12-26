# Installation

The disk layout (btrfs subvolumes, swapfile) is created by
[disko](https://github.com/nix-community/disko) from `hosts/<host>/disko.nix`,
so install from a terminal in the live session instead of the graphical
installer. **This erases the chosen disk.** Back up anything on it first.

Below, `<host>` is the machine's name in this repository (e.g.
`jack-desktop-1`). To reinstall an existing host, go straight to
[Installing](#installing). A new machine needs a host first.

## Adding a host

Do this on a machine that already runs this configuration (so `nix flake check`
can check it), then push it:

1. Make `hosts/<host>/` with a `default.nix` and a `disko.nix`, copied from
   an existing host (`jack-desktop-1` has the plainest layout). Leave out
   `hardware-configuration.nix` (the installer generates it on each machine)
   and the other host's hardware files (power, graphics, firmware).
2. In `hosts/<host>/default.nix`, set `networking.hostName = "<host>";` (it must
   match the directory name; `checks.nixos-eval-<host>` enforces this), pick
   its features in `local` (see [features.md](features.md)), and set
   `time.timeZone` if it isn't in America/Denver. Set `system.stateVersion` to
   the NixOS release you install with. Adjust `hosts/<host>/disko.nix` if the
   machine needs a different disk layout (e.g. swapfile size, or a swap
   partition for hibernation as on `jack-laptop-xps15`).
3. Add `"<host>"` to `hosts` in `flake.nix`.
4. `git add hosts/<host>`, run `nix flake check`, commit and push.

Until its hardware file exists, the host has no `nixosConfigurations` entry;
`checks.nixos-eval-<host>` evaluates it against stub hardware instead.

## Installing

1. Boot the graphical ISO of the NixOS release in `flake.nix` (the `nixpkgs`
   input), connect to the network, and open a terminal. Don't start the
   graphical installer.
2. Open the Bitwarden web vault in Firefox and copy the master key from the
   note "system-setup sops master key" (see [secrets.md](secrets.md)), then run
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
   `~/repos/system-setup` (it contains no secrets). The clone's remote is
   GitHub over HTTPS, so sign in with `gh auth login` before pushing. A host
   without `local.development` has neither `gh` nor your git identity: copy the
   file to a machine that does, and commit it there.

## After installing

- Clone `obsidian_notes` and open `obsidian_notes/notes` as the vault in Obsidian.
- Sign in to GitHub's command-line tool, on hosts with `local.development`:
  `gh auth login`.

## What the installer does

`installer/install.sh`, in this order:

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

## How only the chosen disk is erased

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

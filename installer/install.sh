# shellcheck shell=bash
# Installs a host of this repository on a new machine, from a NixOS live ISO
# (README.md, "Installing on a new machine"). Run as root:
#
#   nix --extra-experimental-features "nix-command flakes" \
#     run github:wowjack/system-setup#install -- <host>
#
# Everything that can be checked without touching a disk (the host exists, its
# disk layout can only reach one disk, the master key matches .sops.yaml) is
# checked first, as any user. Only then does it need root, ask for the disk
# and erase it.
#
# Only the chosen disk is ever written to. disko's own `destroy` mode is not
# used: for LVM volume groups and ZFS pools it finds on the disk it removes the
# whole group or pool, which can span other disks. Instead this script erases
# the chosen disk's partitions and partition table itself, and then has disko
# only create and mount the new layout (`format,mount`). disko finds the new
# partitions by their GPT labels (/dev/disk/by-partlabel/disk-main-*), so the
# script refuses to run while another disk has a partition with one of them.
#
# Wrapped by writeShellApplication (installer/default.nix): `set -euo pipefail`,
# and disko, git, age, jq, util-linux and the nixos-install tools on PATH.
# nix-instantiate and udevadm come from the live system.

usage() {
  cat >&2 <<'EOF'
Usage: install <host> [--repo <url or path>] [--branch <name>]

Erases a disk and installs hosts/<host> of this repository on it.
  --repo    repository to install from (default: https://github.com/wowjack/system-setup.git)
  --branch  branch to install (default: the repository's default branch)
EOF
  exit 2
}

die() {
  echo "error: $*" >&2
  exit 1
}

host=""
repo="https://github.com/wowjack/system-setup.git"
branch=""
while [[ $# -gt 0 ]]; do
  case "$1" in
  --repo)
    [[ $# -ge 2 ]] || usage
    repo="$2"
    shift 2
    ;;
  --branch)
    [[ $# -ge 2 ]] || usage
    branch="$2"
    shift 2
    ;;
  -h | --help) usage ;;
  -*) usage ;;
  *)
    [[ -z "$host" ]] || usage
    host="$1"
    shift
    ;;
  esac
done
[[ "$host" =~ ^[a-z0-9-]+$ ]] || usage

# --- Checks that need neither root nor the disk -----------------------------

work="$(mktemp -d)"
trap 'rm -rf "$work"' EXIT
clone="$work/system-setup"

echo "Getting $repo ..."
clone_args=(--quiet)
if [[ -n "$branch" ]]; then clone_args+=(--branch "$branch"); fi
git clone "${clone_args[@]}" -- "$repo" "$clone" || die "could not clone $repo"

[[ -f "$clone/hosts/$host/default.nix" ]] ||
  die "hosts/$host doesn't exist in $repo: add the host first (README.md, \"Adding a host\")"

# The disk layout may only reach the one disk the installer is given
# (installer/layout.nix, whose path the wrapper puts in INSTALLER_LAYOUT_CHECK).
layout_file="$clone/hosts/$host/disko.nix"
[[ -f "$layout_file" ]] || die "hosts/$host/disko.nix doesn't exist"
layout="$(nix-instantiate --store dummy:// --eval --strict --json \
  --argstr file "$layout_file" "$INSTALLER_LAYOUT_CHECK")" ||
  die "could not evaluate hosts/$host/disko.nix"
mapfile -t problems < <(jq -r '.problems[]' <<<"$layout")
if [[ ${#problems[@]} -gt 0 ]]; then
  echo "error: hosts/$host/disko.nix could reach more than the one disk you choose:" >&2
  printf '  - %s\n' "${problems[@]}" >&2
  exit 1
fi
# The labels of the partitions disko creates; it finds them by these.
mapfile -t labels < <(jq -r '.labels[]' <<<"$layout")

# The master key's public half, which every secret is encrypted to.
mapfile -t public_keys < <(sed -n 's/^[[:space:]]*age:[[:space:]]*\(age1[a-z0-9]*\).*$/\1/p' "$clone/.sops.yaml")
[[ ${#public_keys[@]} -eq 1 ]] || die ".sops.yaml must name exactly one age key, found ${#public_keys[@]}"
expected="${public_keys[0]}"

# The key is only ever in this variable and in pipes fed by printf (a shell
# builtin), so it never appears in a process's arguments or a temporary file.
echo "Paste the master key (AGE-SECRET-KEY-1..., from the Bitwarden note"
echo "\"system-setup sops master key\"), then press Enter. It isn't shown."
IFS= read -rs key || die "no master key given"
echo
key="${key//[[:space:]]/}"
actual="$(printf '%s\n' "$key" | age-keygen -y 2>/dev/null)" || die "that is not an age secret key"
[[ "$actual" == "$expected" ]] ||
  die "that key's public half is $actual, but .sops.yaml expects $expected: wrong key"
echo "Master key matches .sops.yaml."

# --- From here on: root, and the disk is erased -----------------------------

[[ "$(id -u)" -eq 0 ]] || die "must run as root (sudo) to partition the disk and install"
if mountpoint -q /mnt; then
  die "something is already mounted at /mnt: unmount it first (umount -R /mnt)"
fi

# One line per disk (all of them, or the given one): its name, then why it
# can't be erased, empty if it can. Disks under 1 GiB (e.g. a virtual floppy
# drive) are refused: no layout fits. A disk in use (anything mounted or used as
# swap, or something built on it such as LVM, RAID or encryption) is refused:
# erasing it would affect what uses it, possibly on other disks.
disk_status() {
  lsblk --json --bytes -o NAME,TYPE,SIZE,RO,FSTYPE,MOUNTPOINTS "$@" | jq -r '
    def nodes: ., ((.children // [])[] | nodes);
    .blockdevices[]
    | select(.type == "disk" and (.name | startswith("zram") | not))
    | [nodes | (.mountpoints // [])[] | select(. != null)] as $mounts
    | [nodes | select(.type != "disk" and .type != "part") | .type] as $holders
    | [.name,
       if .ro == true or .ro == "1" then "read-only"
       elif (.size | tonumber) == 0 then "no medium"
       elif (.size | tonumber) < 1073741824 then "too small (under 1 GiB)"
       elif ($mounts | length) > 0 then "in use: mounted or swap (\($mounts | join(", ")))"
       elif ($holders | length) > 0 then "in use by \($holders | unique | join(", ")) (LVM, RAID or encryption)"
       else "" end]
    | @tsv'
}

# Whether the disk holds a ZFS member while pools are imported. ZFS pools don't
# show up as holders in lsblk, so their members are refused this way.
in_imported_zpool() {
  command -v zpool >/dev/null && [[ -n "$(zpool list -H -o name 2>/dev/null)" ]] &&
    lsblk -rn -o FSTYPE "$1" | grep -qx zfs_member
}

# What identifies the disk; compared again just before erasing it.
fingerprint() {
  lsblk -dn --bytes -o MAJ:MIN,SIZE,MODEL,SERIAL,WWN "$1"
}

# Everything known about the disk, to tell it apart from the others.
describe_disk() {
  local disk="$1" link found=0 signatures line
  field() { lsblk -dn -o "$1" "$disk" | sed 's/^[[:space:]]*//; s/[[:space:]]*$//'; }
  echo
  echo "=== $disk ==="
  echo "Model:       $(field MODEL)"
  echo "Vendor:      $(field VENDOR)"
  echo "Serial:      $(field SERIAL)"
  echo "WWN:         $(field WWN)"
  echo "Size:        $(field SIZE) ($(lsblk -dn --bytes -o SIZE "$disk" | tr -d ' ') bytes)"
  echo "Connection:  $(field TRAN)"
  echo "Kind:        $(if [[ "$(field ROTA)" == 1 ]]; then echo "rotational (usually a hard disk)"; else echo "non-rotational (usually SSD or flash)"; fi)$(if [[ "$(field RM)" == 1 ]]; then echo ", removable"; fi)"
  echo "Stable names (/dev/disk/by-id):"
  for link in /dev/disk/by-id/*; do
    if [[ -e "$link" && "$(readlink -f "$link")" == "$disk" ]]; then
      echo "  ${link#/dev/disk/by-id/}"
      found=1
    fi
  done
  [[ $found -eq 1 ]] || echo "  (none)"
  echo "Current contents (partitions, filesystems, labels):"
  lsblk -o NAME,SIZE,TYPE,FSTYPE,LABEL,PARTLABEL,UUID "$disk" | sed 's/^/  /'
  echo "Signatures on the disk itself:"
  signatures="$(wipefs "$disk")" || die "can't read $disk: nothing was changed"
  if [[ -n "$signatures" ]]; then
    while IFS= read -r line; do echo "  $line"; done <<<"$signatures"
  else
    echo "  (none: the disk looks empty)"
  fi
  if lsblk -rn -o FSTYPE "$disk" | grep -qxE 'LVM2_member|zfs_member|linux_raid_member'; then
    echo
    echo "WARNING: this disk holds part of an LVM volume group, ZFS pool or RAID array,"
    echo "which may span other disks. Only this disk's part is erased; the parts on"
    echo "other disks are left alone, but the group, pool or array becomes incomplete."
  fi
}

# Refuses if a partition on another disk has a label of the new layout: disko
# finds the new partitions by label, so it could format or mount that one.
check_labels() {
  local disk="$1" path partlabel label conflicts=()
  local -A ours=()
  while IFS= read -r path; do ours["$path"]=1; done < <(lsblk -rn -o PATH "$disk")
  while IFS=' ' read -r path partlabel; do
    for label in "${labels[@]}"; do
      if [[ "$partlabel" == "$label" && -z "${ours[$path]:-}" ]]; then
        conflicts+=("$path (on another disk) has the partition label $label")
      fi
    done
  done < <(lsblk -rn -o PATH,PARTLABEL)
  if [[ ${#conflicts[@]} -gt 0 ]]; then
    echo "error: the new layout's partitions are found by their labels, and another disk has one:" >&2
    printf '  - %s\n' "${conflicts[@]}" >&2
    echo "Rename that partition (sgdisk --change-name=<number>:<name> <disk>) or disconnect" >&2
    echo "that disk, then run the installer again. Nothing was changed." >&2
    exit 1
  fi
}

# Is this block device a partition of $disk?
on_disk() {
  local parent
  parent="$(lsblk -dn -o PKNAME "$1" 2>/dev/null)" || return 1
  [[ "/dev/$parent" == "$disk" ]]
}

# --- Choose the disk ---

choices=()
choice_labels=()
echo
echo "Disks:"
while IFS=$'\t' read -r name reason; do
  if [[ -z "$reason" ]] && in_imported_zpool "/dev/$name"; then
    reason="in use: member of an imported ZFS pool"
  fi
  if [[ -n "$reason" ]]; then
    echo "  /dev/$name: can't be chosen, $reason"
  else
    choices+=("$name")
    choice_labels+=("$(lsblk -dn -o PATH,SIZE,TRAN,MODEL,SERIAL "/dev/$name" | sed 's/[[:space:]]\+/ /g')")
  fi
done < <(disk_status)
[[ ${#choices[@]} -gt 0 ]] || die "no disk can be chosen"

PS3="Which disk should $host be installed on (it will be ERASED; details follow)? "
select choice in "${choice_labels[@]}"; do
  [[ -n "$choice" ]] && break
  echo "Type one of the numbers."
done
[[ -n "${choice:-}" ]] || die "no disk chosen: nothing was changed"
name="${choices[REPLY - 1]}"
disk="/dev/$name"
before="$(fingerprint "$disk")"

describe_disk "$disk"
check_labels "$disk"

# --- Final confirmation ---

echo
echo "EVERYTHING on $disk (above) will be erased and replaced by hosts/$host/disko.nix."
echo "No other disk is written to."
read -rp "To erase it, type its name ($name); anything else cancels: " answer || answer=""
echo
[[ "$answer" == "$name" ]] || die "cancelled: nothing was changed"

# The same disk, still not in use, and still no conflicting labels.
[[ "$(fingerprint "$disk")" == "$before" ]] ||
  die "$disk changed since it was chosen (was a disk plugged in or out?): nothing was changed"
IFS=$'\t' read -r _ reason < <(disk_status "$disk")
if [[ -z "$reason" ]] && in_imported_zpool "$disk"; then reason="member of an imported ZFS pool"; fi
[[ -z "$reason" ]] || die "$disk is now $reason: nothing was changed"
check_labels "$disk"

# --- Erase the chosen disk, and only it ---

# Signatures of the partitions (filesystems, swap, LVM/RAID/ZFS members), then
# of the disk itself (both GPT headers and the protective MBR).
echo "Erasing $disk ..."
mapfile -t partitions < <(lsblk -rn -o PATH,TYPE "$disk" | awk '$2 == "part" { print $1 }')
for partition in "${partitions[@]}"; do
  wipefs --all --force "$partition" >/dev/null
done
wipefs --all --force "$disk" >/dev/null
blockdev --rereadpt "$disk" || die "the kernel still uses $disk's old partitions; reboot and run the installer again"
udevadm settle
[[ "$(lsblk -rn -o TYPE "$disk")" == disk ]] || die "$disk still has partitions after erasing it"
for label in "${labels[@]}"; do
  [[ ! -e "/dev/disk/by-partlabel/$label" ]] ||
    die "/dev/disk/by-partlabel/$label still exists after erasing $disk; stopping before disko could use it"
done

# Creates and mounts the new layout at /mnt. No `destroy`: the disk is empty.
cd "$clone" || die "could not enter $clone"
disko --mode format,mount --argstr device "$disk" "hosts/$host/disko.nix"

# Every new partition, and everything mounted at /mnt, is on the chosen disk.
for label in "${labels[@]}"; do
  link="/dev/disk/by-partlabel/$label"
  if [[ ! -e "$link" ]] || ! on_disk "$(readlink -f "$link")"; then
    die "partition $label isn't on $disk; stopping before installing"
  fi
done
while IFS= read -r source; do
  on_disk "${source%%\[*}" || die "$source is mounted under /mnt but isn't on $disk; stopping before installing"
done < <(findmnt -R -rn -o SOURCE /mnt)

# Kernel modules and CPU microcode of this machine; disko describes the
# filesystems. Flakes only see files git tracks, hence `git add`.
nixos-generate-config --no-filesystems --root /mnt --show-hardware-config \
  >"hosts/$host/hardware-configuration.nix"
git add "hosts/$host/hardware-configuration.nix"

# sops-nix decrypts the secrets (the login password too) with this key.
install -d -m 700 /mnt/persist/sops/age
(
  umask 077
  printf '%s\n' "$key" >/mnt/persist/sops/age/keys.txt
)
unset key

# The repository lives at ~/repos/system-setup, where `nh os` expects it.
target=/mnt/home/user/repos/system-setup
mkdir -p /mnt/home/user/repos
cp -a "$clone" "$target"

nixos-install --flake "$target#$host" --no-root-passwd
nixos-enter --root /mnt -c 'chown -R user:users /home/user'

cat <<EOF

Installed $host. Next:
  1. reboot, and log in as user with your usual password;
  2. cd ~/repos/system-setup and commit and push
     hosts/$host/hardware-configuration.nix (it contains no secrets).
EOF

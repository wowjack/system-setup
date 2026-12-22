# shellcheck shell=bash
# Installs a host of this repository on a new machine, from a NixOS live ISO
# (README.md, "Installing on a new machine"). Run as root:
#
#   nix --extra-experimental-features "nix-command flakes" \
#     run github:wowjack/system-setup#install -- <host>
#
# Everything that can be checked without touching the disk (the host exists,
# the master key matches .sops.yaml) is checked first, as any user. Only then
# does it need root, ask for the disk and erase it.
#
# Wrapped by writeShellApplication (installer/default.nix): `set -euo pipefail`,
# and disko, git, age, lsblk and the nixos-install tools on PATH.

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

mapfile -t disks < <(lsblk -dn -o NAME,TYPE | awk '$2 == "disk" { print $1 }')
[[ ${#disks[@]} -gt 0 ]] || die "no disks found"
labels=()
for name in "${disks[@]}"; do
  labels+=("$(lsblk -dn -o NAME,SIZE,MODEL "/dev/$name" | sed 's/[[:space:]]\+/ /g')")
done
echo
echo "Disks (the one you pick is ERASED):"
PS3="Install $host on which disk? "
select label in "${labels[@]}"; do
  [[ -n "$label" ]] && break
  echo "Type one of the numbers."
done
[[ -n "${label:-}" ]] || die "no disk chosen"
disk="/dev/${label%% *}"

# Partitions, formats and mounts at /mnt. disko asks before erasing.
cd "$clone" || die "could not enter $clone"
disko --mode destroy,format,mount --argstr device "$disk" "hosts/$host/disko.nix"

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

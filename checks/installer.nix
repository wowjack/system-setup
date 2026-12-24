# installer/install.sh refuses an unknown host, a malformed command line, a disk
# layout that could reach other disks and a wrong master key, all before it
# asks for root or touches a disk. Runs without
# root against a throwaway repository and age keys; nothing is erased.
{ pkgs, installer }:
pkgs.runCommand "check-installer"
  {
    nativeBuildInputs = with pkgs; [
      age
      git
      nix # nix-instantiate, which the installer takes from the live system
    ];
  }
  ''
    export HOME="$TMPDIR/home"
    mkdir -p "$HOME"
    fail() { echo "FAIL: $*" >&2; exit 1; }
    # Runs the installer on stdin "$1" with the remaining arguments; keeps its
    # output in `out` and fails unless it exits non-zero.
    expect_error() {
      local input="$1"; shift
      if printf '%s\n' "$input" | ${installer}/bin/install "$@" > out 2>&1; then
        cat out >&2; fail "installer succeeded with: $*"
      fi
    }
    expect_output() { grep -qF -- "$1" out || { cat out >&2; fail "expected '$1'"; }; }

    age-keygen -o right.txt 2> /dev/null
    age-keygen -o wrong.txt 2> /dev/null
    right="$(grep '^AGE-SECRET-KEY-' right.txt)"
    wrong="$(grep '^AGE-SECRET-KEY-' wrong.txt)"

    # A repository with secrets encrypted to the right key, a host with a real
    # layout, and hosts whose layouts reach beyond the chosen disk.
    repo="$TMPDIR/repo"
    mkdir -p "$repo"
    printf 'creation_rules:\n  - path_regex: (^|/)secrets/\n    age: %s\n' \
      "$(age-keygen -y right.txt)" > "$repo/.sops.yaml"
    host() {
      mkdir -p "$repo/hosts/$1"
      echo '{ }' > "$repo/hosts/$1/default.nix"
      cat > "$repo/hosts/$1/disko.nix"
    }
    host foo < ${../hosts/jack-laptop-xps15/disko.nix}
    host two-disks <<'EOF'
    { device, ... }: {
      disko.devices.disk.main = { type = "disk"; inherit device; content = { type = "gpt"; partitions = { }; }; };
      disko.devices.disk.other = { type = "disk"; device = "/dev/sdb"; content = { type = "gpt"; partitions = { }; }; };
    }
    EOF
    host fixed-device <<'EOF'
    { ... }: {
      disko.devices.disk.main = { type = "disk"; device = "/dev/nvme0n1"; content = { type = "gpt"; partitions = { }; }; };
    }
    EOF
    host device-in-args <<'EOF'
    { device, ... }: {
      disko.devices.disk.main = {
        type = "disk"; inherit device;
        content = { type = "gpt"; partitions.root = { size = "100%"; content = { type = "btrfs"; extraArgs = [ "-f" "/dev/sdb" ]; }; }; };
      };
    }
    EOF
    host lvm <<'EOF'
    { device, ... }: {
      disko.devices.disk.main = {
        type = "disk"; inherit device;
        content = { type = "gpt"; partitions.pv = { size = "100%"; content = { type = "lvm_pv"; vg = "pool"; }; }; };
      };
      disko.devices.lvm_vg.pool = { type = "lvm_vg"; lvs = { }; };
    }
    EOF
    host encrypted <<'EOF'
    { device, ... }: {
      disko.devices.disk.main = {
        type = "disk"; inherit device;
        content = { type = "gpt"; partitions.root = { size = "100%"; content = { type = "luks"; name = "crypted"; }; }; };
      };
    }
    EOF
    host not-nix <<'EOF'
    { device, ... }: {
    EOF
    git -C "$repo" init -q
    git -C "$repo" add -A
    git -C "$repo" -c user.name=t -c user.email=t@t commit -q -m fixture

    # Malformed command lines print the usage.
    expect_error "" ; expect_output "Usage: install <host>"
    expect_error "" Foo --repo "$repo" ; expect_output "Usage: install <host>"
    expect_error "" foo bar --repo "$repo" ; expect_output "Usage: install <host>"
    expect_error "" foo --repo ; expect_output "Usage: install <host>"

    # A host the repository doesn't have.
    expect_error "$right" bar --repo "$repo" ; expect_output "add the host first"

    # Layouts that could reach beyond the chosen disk, refused before the key
    # is asked for.
    for bad in two-disks fixed-device device-in-args lvm encrypted; do
      expect_error "$right" "$bad" --repo "$repo" ; expect_output "could reach more than the one disk"
      if grep -q "Master key matches" out; then fail "$bad: asked for the key"; fi
    done
    expect_output "partition root holds luks; only filesystem btrfs swap are allowed"
    expect_error "$right" not-nix --repo "$repo" ; expect_output "could not evaluate hosts/not-nix/disko.nix"

    # A wrong, a malformed and a missing master key.
    expect_error "$wrong" foo --repo "$repo" ; expect_output "wrong key"
    expect_error "not-a-key" foo --repo "$repo" ; expect_output "not an age secret key"
    expect_error "" foo --repo "$repo" ; expect_output "not an age secret key"

    # The right key passes every check and stops only at needing root, before
    # any disk is listed or touched. Skipped where builds run as root
    # (single-user Nix, e.g. in a container): there it would go on to the disks.
    if [ "$(id -u)" -ne 0 ]; then
      expect_error "$right" foo --repo "$repo"
      expect_output "Master key matches .sops.yaml."
      expect_output "must run as root"
      if grep -q "Disks" out; then fail "listed disks without root"; fi
      if grep -qF "$right" out; then fail "the master key was printed"; fi
    else
      echo "running as root: skipping the right-key case" >&2
    fi

    touch $out
  ''

# installer/install.sh refuses an unknown host, a malformed command line and a
# wrong master key, all before it asks for root or touches a disk. Runs without
# root against a throwaway repository and age keys; nothing is erased.
{ pkgs, installer }:
pkgs.runCommand "check-installer"
  {
    nativeBuildInputs = with pkgs; [
      age
      git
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

    # A repository with one host and secrets encrypted to the right key.
    repo="$TMPDIR/repo"
    mkdir -p "$repo/hosts/foo"
    printf 'creation_rules:\n  - path_regex: (^|/)secrets/\n    age: %s\n' \
      "$(age-keygen -y right.txt)" > "$repo/.sops.yaml"
    echo '{ }' > "$repo/hosts/foo/default.nix"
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

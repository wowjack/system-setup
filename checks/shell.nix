# The user's shell and tmux setup (modules/core/home/shell.nix, tmux.nix,
# tmux.conf) at run time, with the files and packages Home Manager generates.
{
  pkgs,
  home, # the user's Home Manager configuration
  checkout, # where that configuration expects this repository
}:
pkgs.runCommand "check-shell"
  {
    nativeBuildInputs = [
      home.home.path
      pkgs.procps
      pkgs.util-linux
    ];
  }
  ''
    export HOME="$TMPDIR/home" TMUX_TMPDIR="$TMPDIR" LANG=C.UTF-8 TERM=xterm-256color
    export SHELL=${pkgs.bashInteractive}/bin/bash
    mkdir -p "$HOME/project"
    cp -rs --no-preserve=mode ${home.home-files}/. "$HOME"
    fail() { echo "FAILED: $*" >&2; exit 1; }

    # Runs $1 in a terminal, types $2, and expects "is-<$3>" in the output.
    # (The typed text has a quote after "is-", so its echo doesn't match.)
    expect_shell() {
      echo "$2; exit" | timeout 30 script -qec "$1" /dev/null > typescript || true
      grep -q "is-$3" typescript || { cat typescript >&2; fail "'$1' did not run $3"; }
    }
    which='echo is-""$(test -n "$FISH_VERSION" && echo fish || echo bash)'
    expect_shell "$SHELL -li" "$which" fish
    expect_shell "fish -c '$SHELL -i'" "$which" bash
    expect_shell "$SHELL -c '$SHELL --norc -i'" "$which" bash
    [ "$($SHELL -ic 'echo "$BASH_EXECUTION_STRING"' 2>/dev/null)" ] || fail "bash -c was replaced by fish"

    # The configuration without an error in it starts fish silently.
    errors="$(fish -ic true 2>&1)"
    [ -z "$errors" ] || fail "fish: $errors"

    # tmux.conf is read from the checkout, which is not in the build sandbox.
    conf="$HOME/.config/tmux/tmux.conf"
    grep -q '^source-file ${checkout}/' "$conf" || fail "tmux.conf is not read from ${checkout}"
    # Neither is /usr/bin/env, which the plugins' scripts start with: use patched copies.
    mkdir "$TMPDIR/plugins"
    cp -r --no-preserve=ownership ${pkgs.tmuxPlugins.resurrect}/share/tmux-plugins/resurrect \
      ${pkgs.tmuxPlugins.continuum}/share/tmux-plugins/continuum "$TMPDIR/plugins"
    chmod -R u+w "$TMPDIR/plugins"
    patchShebangs "$TMPDIR/plugins" > /dev/null
    sed -e 's|^source-file ${checkout}/|source-file ${../.}/|' \
      -e "s|^run-shell /nix/store/.*/share/tmux-plugins/|run-shell $TMPDIR/plugins/|" "$conf" > "$TMPDIR/tmux.conf"
    rm "$conf" && mv "$TMPDIR/tmux.conf" "$conf"

    # Errors in a configuration file are only reported when it is loaded by command.
    tmux -f /dev/null new-session -d
    errors="$(tmux source-file "$conf" 2>&1)" || true
    [ -z "$errors" ] || fail "tmux.conf: $errors"
    [ "$(tmux show -gv history-limit)" = 50000 ] || fail "tmux.conf was not loaded"
    tmux kill-server

    # Sessions are saved automatically and come back when tmux starts again.
    tmux new-session -d -s project -c "$HOME/project"
    case "$(tmux show -gv status-right)" in
      *continuum_save.sh*) ;;
      *) fail "continuum does not save: status-right is $(tmux show -gv status-right)" ;;
    esac
    tmux run-shell "$TMPDIR/plugins/resurrect/scripts/save.sh quiet"
    tmux kill-server
    tmux new-session -d -s other
    for _ in $(seq 30); do
      if tmux has-session -t =project 2>/dev/null; then restored=1; break; fi
      sleep 1
    done
    [ "''${restored:-}" ] || fail "the session was not restored"
    [ "$(tmux display -pt =project: '#{pane_current_path}')" = "$HOME/project" ] || fail "restored in the wrong directory"
    tmux kill-server

    touch $out
  ''

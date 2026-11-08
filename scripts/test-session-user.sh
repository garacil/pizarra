#!/usr/bin/env bash
# A session launched as another user must keep job control.
#
# With `user=` set, the daemon wraps the launch in `su - <user> -c ...`.
# util-linux su runs that command in a NEW SESSION with no controlling terminal
# unless --pty is given, so an interactive launch came up printing "cannot set
# terminal process group (-1)" and "no job control in this shell" and stayed
# that way. Reported by the operator on a freshly configured team.
#
# Measured, not assumed: the pane's shell must be the terminal's foreground
# process group, i.e. tpgid == pgid. Only pztest-* sessions are touched, by
# exact name, on a private tmux socket.

set -Eeuo pipefail
IFS=$'\n\t'
umask 077

SCRIPT_DIR=$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd -P)
REPO_ROOT=$(cd -- "$SCRIPT_DIR/.." && pwd -P)
TIZA_BIN=${PIZARRA_TEST_TIZA_BIN:-$REPO_ROOT/tiza-debug}
TEST_ROOT=$(mktemp -d /tmp/pizarra-suser.XXXXXXXX)
DPID=''

fail() { printf 'not ok: %s\n' "$*" >&2; [[ -f $TEST_ROOT/out ]] && tail -15 "$TEST_ROOT/out" >&2; exit 1; }
ok() { printf 'ok: %s\n' "$*"; }
unset TMUX TMUX_PANE
export TMUX_TMPDIR="$TEST_ROOT/tmux"
# The daemon inherits TMUX_TMPDIR and uses tmux's DEFAULT socket inside it, so
# look at that exact path rather than inventing one: naming a different socket
# reports "no session" while the daemon is happily creating it elsewhere.
SOCK="$TMUX_TMPDIR/tmux-$(id -u)/default"
install -d -m 0700 "$TMUX_TMPDIR" "$TMUX_TMPDIR/tmux-$(id -u)"
T() { command tmux -S "$SOCK" "$@"; }
cleanup() {
  [[ -n ${DPID:-} ]] && kill "$DPID" 2>/dev/null || true
  T kill-session -t '=pztest-suser' 2>/dev/null || true
  case ${TEST_ROOT:-} in /tmp/pizarra-suser.*) rm -rf "$TEST_ROOT" 2>/dev/null || true ;; esac
}
trap cleanup EXIT
[[ -x $TIZA_BIN ]] || fail 'debug binary missing; run make debug'
[[ $(id -u) == 0 ]] || { echo "skip: needs root to su to another account"; exit 0; }

# An ordinary account with a real login shell, discovered rather than named.
ACCT=''
while IFS= read -r line; do
  n=${line%%:*}; u=$(printf '%s' "$line" | cut -d: -f3); sh=${line##*:}
  [[ $n == root ]] && continue
  [[ $u =~ ^[0-9]+$ ]] || continue
  ((u >= 1000 && u < 60000)) || continue
  case $sh in */nologin|*/false|'') continue ;; esac
  [[ -x $sh ]] || { continue; }
  ACCT=$n; break
done < <(getent passwd 2>/dev/null || cat /etc/passwd)
[[ -n $ACCT ]] || { echo "skip: no ordinary account with a login shell"; exit 0; }

printf '%s\n' '[pizarra]' 'host = 127.0.0.1' 'port = 29999' 'secret = synthetic' 'self = probe' \
  '[daemon]' 'listen = 127.0.0.1' 'port = 29996' 'secret = synthetic' \
  "state = $TEST_ROOT/state/tiza.state" \
  '[session:probe]' 'tmux_session = pztest-suser' "user = $ACCT" \
  'launch = bash -l' > "$TEST_ROOT/d.conf"
chmod 0600 "$TEST_ROOT/d.conf"

"$TIZA_BIN" daemon --config "$TEST_ROOT/d.conf" >"$TEST_ROOT/out" 2>&1 &
DPID=$!
for _ in {1..80}; do T has-session -t '=pztest-suser' 2>/dev/null && break; sleep 0.25; done
T has-session -t '=pztest-suser' 2>/dev/null || fail 'the daemon never created the session'
ok "the daemon created the session as $ACCT"

# Wait for the child to exist rather than sleeping a guessed amount: su spawns
# it, and reading too early reports an empty row that looks like a failure.
PANE=''; LEAF=''
for _ in {1..80}; do
  PANE=$(T list-panes -t '=pztest-suser' -F '#{pane_pid}' 2>/dev/null | head -1)
  [[ -n $PANE ]] && LEAF=$(pgrep -P "$PANE" 2>/dev/null | head -1)
  [[ -n $LEAF ]] && ps -o pid= -p "$LEAF" >/dev/null 2>&1 && break
  LEAF=''
  sleep 0.25
done
[[ -n $PANE ]] || fail 'no pane'
[[ -n $LEAF ]] || fail 'su never spawned the shell'
# Read each field on its own: this script runs with IFS=$'\n\t', so a single
# `read` of a space-separated ps row puts the whole line in the first variable
# and silently reports an empty user.
PGID=$(ps -o pgid= -p "$LEAF" | tr -d ' ')
TPGID=$(ps -o tpgid= -p "$LEAF" | tr -d ' ')
USER_=$(ps -o user= -p "$LEAF" | tr -d ' ')
[[ $USER_ == "$ACCT" ]] || fail "the shell runs as $USER_, expected $ACCT"
ok "the shell runs as $ACCT"

[[ $TPGID != "-1" ]] || fail 'the shell has NO controlling terminal (tpgid -1): job control is lost'
[[ $TPGID == "$PGID" ]] || fail "the shell is not the foreground process group (tpgid $TPGID, pgid $PGID)"
ok 'the shell owns its terminal: tpgid == pgid, so job control works'

printf '\nall session-user checks passed\n'

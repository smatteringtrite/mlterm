# Helpers for test/macos/test-*.sh. Source this file; don't run it.
# Written for the /bin/bash 3.2 that ships with macOS.

TEST_DIR=$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)
# shellcheck disable=SC2034 # used by the tests that source this
SRC_DIR=$(cd "$TEST_DIR/../.." && pwd)
MLTERM_APP=${MLTERM_APP:-$HOME/mlterm.app}
TMP=
MLTERM_PID=

log() { printf '%s\n' "$*"; }
pass() { printf 'PASS: %s\n' "$*"; exit 0; }
fail() { printf 'FAIL: %s\n' "$*"; exit 1; }
skip() { printf 'SKIP: %s\n' "$*"; exit 77; }

cleanup() {
  if [ -n "$MLTERM_PID" ]; then
    kill "$MLTERM_PID" 2>/dev/null
  fi
  if [ -n "$TMP" ]; then
    if [ -n "$KEEP_TMP" ]; then
      log "kept $TMP"
    else
      rm -rf "$TMP"
    fi
  fi
}
trap cleanup EXIT

# Scratch directory. It's under /tmp because the Cocoa app joins its command
# line arguments with spaces, so paths given to start_mlterm can't have any.
make_tmp() {
  TMP=$(mktemp -d /tmp/mlterm-test.XXXXXX) || fail "mktemp failed"
}

require_macos() {
  [ "$(uname -s)" = Darwin ] || skip "needs macOS"
}

require_app() {
  [ -x "$MLTERM_APP/Contents/MacOS/mlterm" ] ||
    skip "no mlterm app at $MLTERM_APP (set MLTERM_APP to the mlterm.app to test)"
}

# wait_for FILE SECONDS: wait until FILE exists. Returns 1 on timeout.
wait_for() {
  local n=0 max=$(($2 * 10))
  while [ ! -e "$1" ]; do
    [ $n -ge $max ] && return 1
    sleep 0.1
    n=$((n + 1))
  done
  return 0
}

# start_mlterm HELPER OUT [ARGS...]: open a new mlterm window running
# "/bin/bash HELPER OUT ARGS...". HELPER is copied to $TMP first. It must
# write mlterm's pid ($PPID) to OUT.pid; this function waits for that and
# sets MLTERM_PID, so the window is closed when the test exits.
start_mlterm() {
  local name helper out=$2 a
  name=$(basename "$1")
  helper=$TMP/$name
  shift
  cp "$TEST_DIR/$name" "$helper" || fail "can't copy $name"
  for a in "$helper" "$@"; do
    case $a in
      *" "*) fail "argument with a space: $a" ;;
    esac
  done
  open -n -a "$MLTERM_APP" --args -e /bin/bash "$helper" "$@" ||
    fail "can't open $MLTERM_APP"
  wait_for "$out.pid" 30 || fail "mlterm didn't run $name within 30 s"
  MLTERM_PID=$(cat "$out.pid")
}

# record NAME: save stdin as NAME in the --record directory, if any.
record() {
  if [ -n "$MLTERM_TEST_RECORD" ]; then
    mkdir -p "$MLTERM_TEST_RECORD" && cat > "$MLTERM_TEST_RECORD/$1"
  else
    cat > /dev/null
  fi
}

# baseline NAME: print the path of NAME in the --baseline directory, if it's there.
baseline() {
  if [ -n "$MLTERM_TEST_BASELINE" ] && [ -f "$MLTERM_TEST_BASELINE/$1" ]; then
    printf '%s\n' "$MLTERM_TEST_BASELINE/$1"
  else
    return 1
  fi
}

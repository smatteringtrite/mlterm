#!/bin/bash
# Control+key must send C0 control characters, and other keys must send what
# they always did.
#
# Opens a mlterm window running capture-keys.sh, types keys into it with
# System Events and checks the bytes mlterm sends for each:
#
#   fix   Control+letter etc. On macOS versions that drop Control (seen on
#         macOS 27.2.1 and 27.3), mlterm without the fix sends the plain
#         letter.
#   same  keys the fix must not change.
#
# With --baseline, "same" keys must also send what the baseline build sent.
#
# Needs: macOS, a built mlterm.app (MLTERM_APP), and permission for the app
# this runs in to control the Mac, under System Settings > Privacy & Security:
# "Accessibility" up to macOS 26, "Device Control and Data Access" on macOS
# 27.0-27.2, and "System & App Protection Override" from 27.3, where you
# choose which apps it may control (mlterm, "At Any Time": an "Ask First"
# prompt during the test would take the keys). macOS also asks once whether
# it may control "System Events". Expected bytes assume a US keyboard layout.

. "$(dirname "$0")/lib.sh"

require_macos
require_app
make_tmp

# name | AppleScript for the key | expected bytes (hex) | kind
KEYS='ctrl-a|keystroke "a" using control down|01|fix
ctrl-c|keystroke "c" using control down|03|fix
ctrl-u|keystroke "u" using control down|15|fix
ctrl-z|keystroke "z" using control down|1a|fix
ctrl-shift-u|keystroke "u" using {control down, shift down}|15|fix
ctrl-[|keystroke "[" using control down|1b|fix
ctrl-]|keystroke "]" using control down|1d|fix
a|keystroke "a"|61|same
shift-a|keystroke "a" using shift down|41|same
1|keystroke "1"|31|same
space|keystroke " "|20|same
return|key code 36|0d|same
tab|key code 48|09|same
delete|key code 51|7f|same
escape|key code 53|1b|same
up|key code 126|1b 5b 41|same'

out=$TMP/keys
start_mlterm capture-keys.sh "$out"
wait_for "$out.ready" 10 || fail "capture-keys.sh didn't start"

# Type each key followed by '.' (0x2e) to separate them, then '#' to finish.
script="tell application \"System Events\"
set frontmost of (first process whose unix id is $MLTERM_PID) to true
delay 1"
while IFS='|' read -r name cmd expect kind; do
  script="$script
$cmd
delay 0.1
keystroke \".\"
delay 0.1"
done << EOF
$KEYS
EOF
script="$script
keystroke \"#\"
end tell"

if ! osascript -e "$script" > /dev/null 2> "$TMP/osascript.err"; then
  err=$(cat "$TMP/osascript.err")
  case $err in
    *"not allowed"* | *ssistive* | *-1719* | *-1743* | *-25211* | *1002*)
      skip "System Events can't type here. Allow this app to control the Mac under System Settings > Privacy & Security (Accessibility; Device Control and Data Access on macOS 27.0-27.2; System & App Protection Override from 27.3). $err" ;;
  esac
  fail "osascript: $err"
fi

if ! wait_for "$out" 10; then
  fail "the end marker ('#') never arrived; bytes so far: $(cat "$out.part" 2> /dev/null)"
fi

# Split what arrived at the '.' separators: one group of bytes per key.
read -r -a bytes < "$out"
groups=()
cur=
for b in "${bytes[@]}"; do
  if [ "$b" = 2e ]; then
    groups+=("${cur% }")
    cur=
  else
    cur="$cur$b "
  fi
done

base=$(baseline ctrl-keys)
fix_bad='' same_bad='' i=0 table=''
printf '%-13s %-9s %-9s %-9s %s\n' key expected got baseline result
while IFS='|' read -r name cmd expect kind; do
  got=${groups[$i]-}
  [ -n "$got" ] || got=-
  before=-
  if [ -n "$base" ]; then
    before=$(awk -F'|' -v k="$name" '$1 == k { print $4 }' "$base")
    [ -n "$before" ] || before=-
  fi
  result=ok
  if [ "$got" != "$expect" ]; then
    result="FAIL ($kind)"
  elif [ "$kind" = same ] && [ -n "$base" ] && [ "$got" != "$before" ]; then
    result="FAIL (changed)"
  fi
  case $result in
    "FAIL (fix)") fix_bad="$fix_bad $name" ;;
    FAIL*) same_bad="$same_bad $name" ;;
  esac
  printf '%-13s %-9s %-9s %-9s %s\n' "$name" "$expect" "$got" "$before" "$result"
  table="$table$name|$kind|$expect|$got"$'\n'
  i=$((i + 1))
done << EOF
$KEYS
EOF
printf '%s' "$table" | record ctrl-keys

[ -z "$fix_bad$same_bad" ] && pass "all keys send the expected bytes"
msg=''
[ -n "$fix_bad" ] && msg="no control character for:$fix_bad"
if [ -n "$same_bad" ]; then
  [ -n "$msg" ] && msg="$msg; "
  msg="${msg}unexpected change for:$same_bad"
fi
fail "$msg"

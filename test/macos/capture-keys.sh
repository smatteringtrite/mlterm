#!/bin/bash
# Helper for test-ctrl-keys.sh. Runs inside mlterm: writes each byte mlterm
# sends as hex to OUT, until '#' (0x23) arrives.
#
#   capture-keys.sh OUT

out=$1
echo "$PPID" > "$out.pid"
stty raw -echo || exit 1
: > "$out.part"
: > "$out.ready"

while :; do
  b=$(dd bs=1 count=1 2> /dev/null | od -An -tx1 | tr -d ' \n')
  if [ -z "$b" ] || [ "$b" = 23 ]; then
    break
  fi
  printf '%s ' "$b" >> "$out.part"
done

stty sane
mv "$out.part" "$out"

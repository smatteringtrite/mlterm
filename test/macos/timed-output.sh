#!/bin/bash
# Helper for test-redraw-speed.sh. Runs inside mlterm: prints LINES lines
# PASSES times and writes how long each pass took (seconds) to OUT.
#
#   timed-output.sh OUT LINES PASSES

out=$1 lines=$2 passes=$3
echo "$PPID" > "$out.pid"
TIMEFORMAT=%R
: > "$out.part"

i=1
while [ $i -le "$passes" ]; do
  { time seq 1 "$lines"; } 2>> "$out.part"
  i=$((i + 1))
done

mv "$out.part" "$out"

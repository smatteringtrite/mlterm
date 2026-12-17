#!/bin/bash
# Output must not get slower the longer a mlterm window is open.
#
# Prints REDRAW_LINES lines REDRAW_PASSES times in one new window and times
# each pass. On macOS 14 and later, mlterm without the fix gets slower with
# every pass (its off-screen layer replays everything drawn so far); with
# the fix, the last pass may take at most twice as long as the first.
#
# With --baseline (what the unpatched build recorded), the first pass must
# not be slower than the unpatched build's first pass (allowing 50% + 0.5 s
# for noise). Without the fix this test can take many minutes; if it runs
# out of time, the passes that finished are still recorded for --baseline.
#
# Not checked here, so look at it by eye: text is sharp on Retina and
# non-Retina displays, also after moving the window between them, after
# resizing it, and after the visual bell (printf '\a' with bel_mode=visual).
#
# Needs: macOS and a built mlterm.app (MLTERM_APP).
# Settings: REDRAW_LINES (25000), REDRAW_PASSES (7), REDRAW_TIMEOUT (900 s).

. "$(dirname "$0")/lib.sh"

require_macos
require_app
make_tmp

lines=${REDRAW_LINES:-25000}
passes=${REDRAW_PASSES:-7}
timeout=${REDRAW_TIMEOUT:-900}

out=$TMP/times
echo "$lines" | record redraw-lines
start_mlterm timed-output.sh "$out" "$lines" "$passes"
if ! wait_for "$out" "$timeout"; then
  # Keep the passes that finished, for a later --baseline run.
  if [ -f "$out.part" ]; then
    record redraw-times < "$out.part"
  fi
  fail "not done after $timeout s; seconds per pass of $lines lines so far: $(paste -sd ' ' "$out.part" 2> /dev/null)"
fi

times=()
while read -r t; do
  times+=("$t")
done < "$out"
[ ${#times[@]} -gt 0 ] || fail "no timings in $out"
log "seconds per pass of $lines lines, this build: ${times[*]}"
record redraw-times < "$out"

first=${times[0]}
last=${times[$((${#times[@]} - 1))]}

# true if $1 <= $2 (decimal numbers)
le() { awk -v a="$1" -v b="$2" 'BEGIN { exit !(a <= b) }'; }

msg=''
limit=$(awk -v f="$first" 'BEGIN { printf "%.3f", 2 * (f < 0.5 ? 0.5 : f) }')
le "$last" "$limit" || msg="the last pass took $last s, more than twice the first ($first s)"

if base=$(baseline redraw-times); then
  blines=$(cat "$(baseline redraw-lines)" 2> /dev/null)
  bfirst=$(head -n 1 "$base")
  log "seconds per pass of ${blines:-?} lines, unpatched build (--baseline): $(paste -sd ' ' "$base")"
  if [ "$blines" != "$lines" ]; then
    log "not comparing with the unpatched build: it printed a different number of lines"
  elif [ -z "$bfirst" ]; then
    log "not comparing with the unpatched build: none of its passes finished"
  else
    blimit=$(awk -v b="$bfirst" 'BEGIN { printf "%.3f", 1.5 * b + 0.5 }')
    if ! le "$first" "$blimit"; then
      [ -n "$msg" ] && msg="$msg; "
      msg="${msg}the first pass took $first s, the unpatched build's first pass $bfirst s"
    fi
  fi
fi

[ -z "$msg" ] && pass "output speed stays the same (first pass $first s, last pass $last s)"
fail "$msg"

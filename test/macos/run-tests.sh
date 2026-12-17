#!/bin/bash
# Run the mlterm macOS tests.
#
#   test/macos/run-tests.sh [--record DIR] [--baseline DIR] [TEST...]
#
#   TEST            test-NAME.sh or NAME (default: every test-*.sh here)
#   --record DIR    save what the tests observe (key bytes, timings) in DIR
#   --baseline DIR  compare with what another build recorded in DIR
#
# See README in this directory.

cd "$(dirname "$0")" || exit 1

tests=()
while [ $# -gt 0 ]; do
  case $1 in
    --record)
      [ -n "$2" ] || { echo "--record needs a directory" >&2; exit 2; }
      mkdir -p "$2" && MLTERM_TEST_RECORD=$(cd "$2" && pwd) || exit 2
      export MLTERM_TEST_RECORD
      shift 2
      ;;
    --baseline)
      [ -d "$2" ] || { echo "--baseline: no directory $2" >&2; exit 2; }
      MLTERM_TEST_BASELINE=$(cd "$2" && pwd)
      export MLTERM_TEST_BASELINE
      shift 2
      ;;
    -h | --help)
      sed -n '2,10p' "$0"
      exit 0
      ;;
    test-*.sh) tests+=("$1"); shift ;;
    *) tests+=("test-$1.sh"); shift ;;
  esac
done
[ ${#tests[@]} -gt 0 ] || tests=(test-*.sh)

passed=0 failed=0 skipped=0 summary=
for t in "${tests[@]}"; do
  if [ ! -f "$t" ]; then
    echo "no such test: $t" >&2
    exit 2
  fi
  echo "=== $t"
  bash "$t"
  case $? in
    0) passed=$((passed + 1)); summary="$summary  PASS  $t"$'\n' ;;
    77) skipped=$((skipped + 1)); summary="$summary  SKIP  $t"$'\n' ;;
    *) failed=$((failed + 1)); summary="$summary  FAIL  $t"$'\n' ;;
  esac
  echo
done

printf '%s' "$summary"
echo "$passed passed, $failed failed, $skipped skipped"
[ $failed -eq 0 ]

#!/usr/bin/env bash
case ${1:-} in -h|--help) echo "usage: run.sh [--live]   the shared-copies check, the comment ratchet and the script tests; with --live also the claude -p tests (live-*.sh), which cost tokens"; exit 0 ;; esac
cd "$(dirname "$0")" || exit 1
rc=0
tests=(shared-copies.sh comment-ratchet.sh test-*.sh)
[ "${1:-}" = --live ] && tests+=(live-*.sh)
for t in "${tests[@]}"; do
  [ -f "$t" ] || continue
  echo "== $t"
  bash "$t"; code=$?
  [ $code -ne 3 ] || { echo "NO RESULT: $t stopped at a usage limit; the remaining tests did not run"; exit 3; }
  [ $code -eq 0 ] || rc=1
done
[ $rc -eq 0 ] && echo "PASS" || echo "FAILED"
exit $rc

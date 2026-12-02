#!/usr/bin/env bash
# run.sh: a test that exits 3 (a usage limit) stops the run with a no-result line, not FAILED;
# a plain failure goes on to the next test and ends with FAILED.
. "$(dirname "$0")/lib.sh"
fixture_new

mk() { mkdir -p "$FIX/$1"; cp "$TESTS_DIR/run.sh" "$FIX/$1/"; }
stub() { printf '#!/usr/bin/env bash\n%s\n' "$2" > "$FIX/$1"; }

mk limit
stub limit/test-a.sh 'exit 3'
stub limit/test-b.sh 'touch "$(dirname "$0")/b-ran"'
out=$(bash "$FIX/limit/run.sh"); code=$?
[ "$code" -eq 3 ] && pass "limit: exit 3" || fail "limit: exit 3: $code"
grep -q '^NO RESULT: test-a.sh' <<<"$out" && pass "limit: no-result line names the test" || fail "limit: no-result line names the test: $out"
! grep -qx FAILED <<<"$out" && pass "limit: no FAILED line" || fail "limit: no FAILED line"
[ ! -e "$FIX/limit/b-ran" ] && pass "limit: later tests do not start" || fail "limit: later tests do not start"

mk plain
stub plain/test-a.sh 'exit 1'
stub plain/test-b.sh 'touch "$(dirname "$0")/b-ran"'
out=$(bash "$FIX/plain/run.sh"); code=$?
[ "$code" -eq 1 ] && grep -qx FAILED <<<"$out" && pass "failure: FAILED, exit 1" || fail "failure: FAILED, exit 1: $code $out"
[ -e "$FIX/plain/b-ran" ] && pass "failure: later tests still run" || fail "failure: later tests still run"

done_testing

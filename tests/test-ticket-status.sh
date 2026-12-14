#!/usr/bin/env bash
. "$(dirname "$0")/lib.sh"
SK="$REPO_DIR/skills/work/ticket-status.sh"
fixture_new
export TICKET_STATUS_DIR="$FIX/status" CLAUDE_CODE_SESSION_ID=sess-1
s() { bash "$SK" "$@"; }
file="$TICKET_STATUS_DIR/sess-1.json"

expect "steps: five, in order" "$(s steps | tr '\n' ' ')" "claim build review send pr "

out=$(s set --ticket SKL-142 --step claim)
expect "set: title carries ticket and step" "$out" "title: SKL-142 · 1/5 claim"
expect "set: names the status file" "$out" "status: $file"
grep -q '^ticket-url:\|^pr-url:\|^proof:' <<<"$out" && fail "set: unset links print no line" || pass "set: unset links print no line"
expect "file: ticket" "$(jq -r .ticket "$file")" "SKL-142"
expect "file: the steps travel with it" "$(jq -c .steps "$file")" '["claim","build","review","send","pr"]'
expect "file: proof is recorded empty" "$(jq -c .proof "$file")" '""'

s set --ticket SKL-142 --step claim --ticket-url https://github.com/QuinnNei/acme/issues/142 >/dev/null
out=$(s set --ticket SKL-142 --step review)
expect "set: third step" "$out" "title: SKL-142 · 3/5 review"
expect "set: keeps the stored ticket link" "$out" "ticket-url: https://github.com/QuinnNei/acme/issues/142"
expect "file: index and total" "$(jq -c '[.index, .total]' "$file")" "[3,5]"

out=$(s set --step pr --pr-url https://github.com/QuinnNei/acme/pull/9)
expect "set: the stored ticket needs no --ticket" "$out" "title: SKL-142 · 5/5 pr"
expect "set: PR link" "$(jq -r .prUrl "$file")" "https://github.com/QuinnNei/acme/pull/9"

out=$(s set --proof /tmp/proof/index.html)
expect "set: a proof alone keeps ticket and step" "$out" "title: SKL-142 · 5/5 pr"
expect "set: proof stored" "$(jq -r .proof "$file")" "/tmp/proof/index.html"
expect "set: proof keeps the PR link" "$(jq -r .prUrl "$file")" "https://github.com/QuinnNei/acme/pull/9"

(cd "$FIX" && s set --proof proof/shot.png >/dev/null)
expect "set: a relative proof is stored as a full path" "$(jq -r .proof "$file")" "$FIX/proof/shot.png"
s set --proof https://example.test/proof/142 >/dev/null
expect "set: a proof link is stored as given" "$(jq -r .proof "$file")" "https://example.test/proof/142"
s set --proof /tmp/proof/index.html >/dev/null

out=$(s show)
expect "show: title" "$out" "title: SKL-142 · 5/5 pr"
expect "show: proof" "$out" "proof: /tmp/proof/index.html"
expect "show: status file" "$out" "status: $file"

out=$(s set --ticket SKL-142 --step pr --as closed)
expect "set: --as replaces the step's name" "$out" "title: SKL-142 · 5/5 closed"
expect "file: step stays pr" "$(jq -r .step "$file")" "pr"
expect "set: a later link keeps the --as word" "$(s set --pr-url https://github.com/QuinnNei/acme/pull/9)" "title: SKL-142 · 5/5 closed"

out=$(s set --ticket SKL-143 --step claim)
expect "set: another ticket" "$out" "title: SKL-143 · 1/5 claim"
expect "set: another ticket starts without links" "$(jq -c '[.ticketUrl, .prUrl, .proof]' "$file")" '["","",""]'
expect "set: an id without a key" "$(s set --ticket 12 --step build)" "title: 12 · 2/5 build"

out=$(s set --ticket SKL-142 --step ship) && fail "set: an unknown step fails" || pass "set: an unknown step fails"
expect "set: an unknown step names the steps" "$out" "error: set: ship is no step (steps: claim build review send pr)"

export CLAUDE_CODE_SESSION_ID=sess-2
expect "show: a session without status" "$(s show | head -1)" "ticket: none"
out=$(s set --step build) && fail "set: a first call without --ticket fails" || pass "set: a first call without --ticket fails"
expect "set: a first call without --ticket says so" "$out" "error: set: --ticket is required: this session has no status yet"
out=$(s set --ticket SKL-9) && fail "set: a first call without --step fails" || pass "set: a first call without --step fails"
[ ! -e "$TICKET_STATUS_DIR/sess-2.json" ] && pass "set: a failed call writes nothing" || fail "set: a failed call writes nothing"
s set --ticket SKL-9 --step build >/dev/null
expect "sessions keep apart" "$(jq -r .ticket "$TICKET_STATUS_DIR/sess-1.json") $(jq -r .ticket "$TICKET_STATUS_DIR/sess-2.json")" "12 SKL-9"

touch -t 202001010000 "$TICKET_STATUS_DIR/sess-1.json"
s set --step review >/dev/null
[ ! -e "$TICKET_STATUS_DIR/sess-1.json" ] && [ -f "$TICKET_STATUS_DIR/sess-2.json" ] \
  && pass "set: deletes a status file untouched for 30 days" || fail "set: deletes a status file untouched for 30 days"

unset CLAUDE_CODE_SESSION_ID
out=$(s set --ticket SKL-5 --step send)
expect "no session id: the title is still printed" "$out" "title: SKL-5 · 4/5 send"
expect "no session id: nothing stored" "$out" "status: none"
why="reason: CLAUDE_CODE_SESSION_ID names no session: it is unset, or holds more than letters, digits, - and _"
expect "no session id: show says why" "$(s show | sed -n 2p)" "$why"
expect "a session id that is no file name: nothing stored, and why" "$(CLAUDE_CODE_SESSION_ID=../x s set --ticket SKL-5 --step send | tail -2 | tr '\n' '|')" "status: none|$why|"
mkdir -p "$FIX/readonly" && chmod 500 "$FIX/readonly"
out=$(TICKET_STATUS_DIR="$FIX/readonly/status" CLAUDE_CODE_SESSION_ID=sess-9 s set --ticket SKL-5 --step send) && fail "set: a failed write fails" || pass "set: a failed write fails"
expect "set: a failed write prints the error alone" "$out" "error: cannot create $FIX/readonly/status"
chmod 700 "$FIX/readonly"
expect "no session id: no new file" "$(ls "$TICKET_STATUS_DIR" | tr '\n' ' ')" "sess-2.json "

unset TICKET_STATUS_DIR
export CLAUDE_CODE_SESSION_ID=sess-3 CLAUDE_CONFIG_DIR="$FIX/config"
expect "status dir: under the Claude config folder" "$(s set --ticket SKL-5 --step send | tail -1)" "status: $FIX/config/ticket-status/sess-3.json"
done_testing

#!/usr/bin/env bash
. "$(dirname "$0")/lib.sh"
PUSH="$REPO_DIR/skills/send/push.sh"
fixture_new; fixture_origin_url
export TICKET_STATUS_DIR="$FIX/status" CLAUDE_CODE_SESSION_ID=sess-1
status() { jq -r ".$1" "$TICKET_STATUS_DIR/sess-1.json" 2>/dev/null; }
g() { git -c user.name=t -c user.email=t@acme.test "$@"; }

fixture_project acme 'board: github' 'project: 4' 'repo: QuinnNei/acme' 'key: ACM'
acme="$PROJECTS_ROOT/acme/acme" remote="$FIX/acme.git"
git init -q --bare -b main --template= "$remote"
git -C "$acme" remote add origin "$remote"
git -C "$acme" push -q -u origin main 2>/dev/null
cd "$acme" || exit 1
p() { bash "$PUSH" "$@" 2>&1; }

git checkout -q -b bugfix/ACM-12
g commit -q --allow-empty -m "Add b"
out=$(p --ticket ACM-12); rc=$?
expect "no PR on the host: exit 0" "$rc" "0"
expect "no PR on the host: names the pushed branch and commit" "$(sed -n 1p <<<"$out")" "pushed: bugfix/ACM-12 $(git rev-parse --short HEAD)"
expect "no PR on the host: origin has HEAD" "$(git -C "$remote" rev-parse bugfix/ACM-12)" "$(git rev-parse HEAD)"
expect "no PR on the host: prints the title line" "$(sed -n 2p <<<"$out")" "title: ACM-12 · 5/5 pushed"
expect "no PR on the host: the status file ends on pushed" "$(status title)" "ACM-12 · 5/5 pushed"

g commit -q --amend --allow-empty -m "Add b, reworded"
out=$(p --ticket ACM-12); rc=$?
expect "rewritten commit: the lease lets it through" "$rc $(git -C "$remote" rev-parse bugfix/ACM-12)" "0 $(git rev-parse HEAD)"

rm -f "$TICKET_STATUS_DIR/sess-1.json"
g commit -q --allow-empty -m "Add c"
out=$(p); rc=$?
expect "no ticket: pushes and prints one line" "$rc $out" "0 pushed: bugfix/ACM-12 $(git rev-parse --short HEAD)"
[ ! -e "$TICKET_STATUS_DIR/sess-1.json" ] && pass "no ticket: records nothing" || fail "no ticket: records nothing"

echo https://github.com/QuinnNei/acme.git > "$ORIGIN_URL"
g commit -q --allow-empty -m "Add d"
out=$(p --ticket ACM-12); rc=$?
rm -f "$ORIGIN_URL"
expect "the host takes a PR: pushes and prints one line" "$rc $out" "0 pushed: bugfix/ACM-12 $(git rev-parse --short HEAD)"
[ ! -e "$TICKET_STATUS_DIR/sess-1.json" ] && pass "the host takes a PR: records nothing" || fail "the host takes a PR: records nothing"

git clone -q "$remote" "$FIX/elsewhere" 2>/dev/null
git -C "$FIX/elsewhere" checkout -q bugfix/ACM-12
g -C "$FIX/elsewhere" commit -q --allow-empty -m "Pushed from elsewhere"
git -C "$FIX/elsewhere" push -q origin bugfix/ACM-12 2>/dev/null
g commit -q --allow-empty -m "Add e"
out=$(p --ticket ACM-12); rc=$?
expect "a push origin refuses: exit 1" "$rc" "1"
expect "a push origin refuses: error line first" "$(sed -n 1p <<<"$out")" "error: git push failed"
grep -q 'rejected' <<<"$out" && pass "a push origin refuses: git's output follows" || { fail "a push origin refuses: git's output follows"; echo "$out"; }
[ ! -e "$TICKET_STATUS_DIR/sess-1.json" ] && pass "a push origin refuses: records nothing" || fail "a push origin refuses: records nothing"

git checkout -q --detach
out=$(p --ticket ACM-12); rc=$?
expect "detached HEAD: exit 1 and why" "$rc $out" "1 error: no branch is checked out here"
out=$(p --tickets ACM-12); rc=$?
expect "unknown argument: exit 1 and why" "$rc $out" "1 error: unknown argument --tickets"
done_testing

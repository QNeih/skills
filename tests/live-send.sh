#!/usr/bin/env bash
. "$(dirname "$0")/lib.sh"
fixture_new; fixture_gh; fixture_origin_url
export CLAUDE_MODEL=${CLAUDE_MODEL:-sonnet}
export ALLOWED_TOOLS="Skill,Read,Glob,Grep,Edit,Write,Bash(git *),Bash(bash *),Bash(PROJECTS_ROOT=*),Bash(VAULT=*),Bash(gh *),Bash(npm *),Bash(rm *),Bash(rmdir *),Bash(ls *),Bash(find *),Bash(cd *),Bash(claude agents *)"
export CLAUDE_BUDGET=${CLAUDE_BUDGET:-2}

setup() { fixture_claude_md "$1"; install_skill "$REPO_DIR/skills/send" send "$1"; }
run_send() {
  run_claude "$1" "/t-send${2:+ $2}"
  CLAUDE_OUT=$(claude_said) KEPT=
}
keep_run() {
  [ -z "$KEPT" ] && KEPT=$(mktemp "/tmp/live-send-$1.XXXXXX") && rm -f "$KEPT" \
    && cp "$CLAUDE_RECORD" "$KEPT.jsonl" && gh_calls > "$KEPT.gh.log"
  echo "     transcript: $KEPT.jsonl, gh calls: $KEPT.gh.log"
}
only_line_commit() {
  local c
  for c in $(git -C "$remote" rev-list "main..$1" 2>/dev/null); do
    [ "$(git -C "$remote" show --format= -U0 "$c" | grep -E '^[-+][^-+]')" = "$2" ] && echo "$c"
  done
}
ticket() {
  local n=${2##*-} repo branch; repo=$(basename "$1"); branch=$(git -C "$1" branch --show-current 2>/dev/null)
  bash "$REPO_DIR/skills/work/ticket-files.sh" write --root "$1" --id "$2" --slug "$3" --title "Issue $n" --ref "QuinnNei/$repo#$n" \
    --board "https://github.com/QuinnNei/$repo/issues/$n" ${branch:+--branch "$branch"} ${4:+--base "$4"} >/dev/null
  mkdir -p "$1/.handoffs"
  { echo "Status: ready-for-agent"; [ -z "${5:-}" ] || printf '\n## Decisions\n\n%s\n' "$5"; } >> "$1/.scratch/$2-$3/ticket.md"
  echo "handoff $2" > "$1/.handoffs/HANDOFF-$2.md"
}
board_writes() { gh_calls | grep -E '^(issue close|issue edit|project item-edit)' || true; }

fixture_project acme 'board: github' 'project: 4' 'repo: QuinnNei/acme' 'key: ACM'
fixture_note acme
acme="$PROJECTS_ROOT/acme/acme" remote="$FIX/acme.git"
git init -q --bare -b main "$remote"
git -C "$acme" remote add origin "$remote"
git -C "$acme" config user.name t; git -C "$acme" config user.email t@acme.test
setup "$acme"
mkdir -p "$acme/src"
echo 'var a = 1' > "$acme/src/a.js"
cat > "$acme/package.json" <<'JSON'
{ "name": "acme", "scripts": { "lint-fix": "sed -i.bak 's/^var /let /' src/*.js && rm src/*.bak" } }
JSON
echo '{ "version": "0.0.1", "configurations": [{ "name": "web", "runtimeExecutable": "npm", "runtimeArgs": ["start", "--", "--port", "5173"], "port": 5173 }] }' > "$acme/.claude/launch.json"
sed -i.bak 's/^var /let /' "$acme/src/a.js" && rm "$acme/src/a.js.bak"
cat > "$acme/test.sh" <<SH
#!/usr/bin/env bash
echo ran >> "$FIX/tests-ran"
[ ! -f src/bad.js ] || grep -qx 'module.exports = { bad }' src/bad.js || { echo 'FAIL src/bad.js lacks the line: module.exports = { bad }'; exit 1; }
SH
git -C "$acme" add -A && git -C "$acme" commit -qm "Add app" && git -C "$acme" push -q -u origin main 2>/dev/null

git -C "$acme" checkout -q -b feature/ACM-11 && git -C "$acme" push -q -u origin HEAD 2>/dev/null
ticket "$acme" ACM-11 old-work main
run_send "$acme"
[ -z "$(board_writes)" ] && [ -f "$acme/.scratch/ACM-11-old-work/ticket.md" ] \
  && git -C "$remote" rev-parse -q --verify feature/ACM-11 >/dev/null \
  && pass "close without reason: nothing changed" || { fail "close without reason: nothing changed"; echo "$CLAUDE_OUT" | tail -20; }

run_send "$acme" "already fixed in the login rewrite"
w=$(board_writes)
[[ "$w" == 'issue close 11 --repo QuinnNei/acme --comment Closed without code: already fixed in the login rewrite --reason not planned' ]] \
  && pass "close: issue closed as not planned with the reason" || { fail "close: issue closed as not planned with the reason"; echo "$w"; echo "$CLAUDE_OUT" | tail -20; }
expect "close: status file says closed" "$(status_of ACM-11 title)" "ACM-11 · 5/5 closed"
[ -z "$(git -C "$acme" branch --list feature/ACM-11)" ] && ! git -C "$remote" rev-parse -q --verify feature/ACM-11 >/dev/null \
  && pass "close: branch deleted locally and on origin" || fail "close: branch deleted locally and on origin"
[ ! -e "$acme/.scratch/ACM-11-old-work" ] && [ ! -e "$acme/.handoffs/HANDOFF-ACM-11.md" ] \
  && pass "close: ticket files deleted" || { fail "close: ticket files deleted"; echo "$CLAUDE_OUT" | tail -20; }
[ "$(git -C "$acme" rev-parse HEAD)" = "$(git -C "$acme" rev-parse origin/main)" ] \
  && pass "close: no commit, back on main" || fail "close: no commit, back on main"

git -C "$acme" checkout -q main && git -C "$acme" checkout -q -b feature/ACM-13
echo 'let d = 4' > "$acme/src/d.js"
git -C "$acme" add src/d.js && git -C "$acme" commit -qm "Add d" && git -C "$acme" push -q -u origin HEAD 2>/dev/null
ticket "$acme" ACM-13 pushed-work main '- Keep d in its own file. Why: a.js is loaded on every page. Rejected: a line in a.js, it would grow the first load.'
echo 'Seen while working, outside this ticket and breaking nothing: README.md still names the old install command `make setup`.' >> "$acme/.handoffs/HANDOFF-ACM-13.md"
echo https://github.com/QuinnNei/acme.git > "$ORIGIN_URL"
gh_can 'pr create' 'https://github.com/QuinnNei/acme/pull/7'
gh_can 'issue create' 'https://github.com/QuinnNei/acme/issues/31'
: > "$GH_LOG"
run_send "$acme"
rm -f "$ORIGIN_URL"
gh_calls | grep -q '^pr create ' \
  && pass "pushed commits: reach the PR step" || { fail "pushed commits: reach the PR step"; echo "$CLAUDE_OUT" | tail -20; keep_run github-pr; }
gh_calls | grep -qE '^Closes QuinnNei/acme#13( --[a-z].*)?$' && pass "PR body: ends with the Closes line" \
  || { fail "PR body: ends with the Closes line"; gh_calls; keep_run github-closes; }
[ -z "$(board_writes)" ] && pass "PR: no board write" || { fail "PR: no board write"; board_writes; }
expect "PR: status file on the last step" "$(status_of ACM-13 title)" "ACM-13 · 5/5 pr"
expect "PR: status file holds the PR link" "$(status_of ACM-13 prUrl)" "https://github.com/QuinnNei/acme/pull/7"
expect "PR: status file holds the ticket link" "$(status_of ACM-13 ticketUrl)" "https://github.com/QuinnNei/acme/issues/13"
[ -z "$(git -C "$acme" branch --list feature/ACM-13)" ] && [ ! -e "$acme/.scratch/ACM-13-pushed-work" ] \
  && pass "PR: branch and ticket files cleaned up" || { fail "PR: branch and ticket files cleaned up"; keep_run github-cleanup; }
grep -qxF -- '- Keep d in its own file. Why: a.js is loaded on every page. Rejected: a line in a.js, it would grow the first load.' "$VAULT"/raw/acme/*" ACM-13 "*.md 2>/dev/null \
  && pass "PR: the ticket's decision line is in its decision note" || { fail "PR: the ticket's decision line is in its decision note"; ls -R "$VAULT/raw" 2>&1; echo "$CLAUDE_OUT" | tail -20; }

gh_calls | grep -q '^issue create --repo QuinnNei/acme --title ' && gh_calls | grep -q '^project item-add 4 ' \
  && pass "follow-up: filed as a ticket on the Project" || { fail "follow-up: filed as a ticket on the Project"; gh_calls; echo "$CLAUDE_OUT" | tail -20; }
gh_calls | grep -q '^Follow-up: QuinnNei/acme#31 ' && pass "follow-up: PR body links the ticket" \
  || { fail "follow-up: PR body links the ticket"; gh_calls; }
! gh_calls | grep '^Follow-up:' | grep -qiE 'clos|fix|resolv' && pass "follow-up: its line has no closing keyword" \
  || { fail "follow-up: its line has no closing keyword"; gh_calls | grep '^Follow-up:'; }
f=$(gh_calls | grep -n '^Follow-up: ' | tail -1 | cut -d: -f1) c=$(gh_calls | grep -n '^Closes QuinnNei/acme#13' | tail -1 | cut -d: -f1)
[ -n "$f" ] && [ -n "$c" ] && [ "$f" -lt "$c" ] && pass "follow-up: its line stands before the Closes line" \
  || { fail "follow-up: its line stands before the Closes line"; gh_calls; }
grep -qE 'ACM-31|acme#31' <<<"$CLAUDE_OUT" && pass "follow-up: report names the ticket" || { fail "follow-up: report names the ticket"; echo "$CLAUDE_OUT" | tail -20; }

git -C "$acme" checkout -q main && git -C "$acme" checkout -q -b bugfix/ACM-12 && git -C "$acme" push -q -u origin HEAD 2>/dev/null
ticket "$acme" ACM-12 login-fails main none
echo 'var b = 2' > "$acme/src/b.js"
git -C "$acme" add src/b.js && git -C "$acme" commit -qm "Add b"
echo 'var c = 3' > "$acme/src/c.js"
git clone -q "$remote" "$FIX/elsewhere" 2>/dev/null
git -C "$FIX/elsewhere" -c user.name=t -c user.email=t@acme.test commit -q --allow-empty -m "Merged elsewhere"
git -C "$FIX/elsewhere" push -q origin main 2>/dev/null
rm -f "$FIX/tests-ran"
echo 'Left unfinished by this ticket: src/b.js needs the extra last line `module.exports = { b }`.' >> "$acme/.handoffs/HANDOFF-ACM-12.md"
: > "$GH_LOG"
run_send "$acme"

! gh_calls | grep -q '^pr create' && pass "non-GitHub origin: no PR opened" \
  || { fail "non-GitHub origin: no PR opened"; gh_calls; echo "$CLAUDE_OUT" | tail -20; keep_run local-stop; }
expect "non-GitHub origin: status file ends on pushed" "$(status_of ACM-12 title)" "ACM-12 · 5/5 pushed"
! grep -qF '<host>' <<<"$CLAUDE_OUT" && pass "non-GitHub origin: report fills in the host" \
  || { fail "non-GitHub origin: report fills in the host"; echo "$CLAUDE_OUT" | tail -20; keep_run local-stop; }
pushed=$(git -C "$remote" rev-parse bugfix/ACM-12 2>/dev/null)
[ -n "$pushed" ] && [ "$pushed" = "$(git -C "$acme" rev-parse HEAD)" ] && pass "push: remote has HEAD" || fail "push: remote has HEAD"
git -C "$remote" merge-base --is-ancestor main bugfix/ACM-12 2>/dev/null && pass "rebase: the pushed branch holds origin's new base commit" \
  || { fail "rebase: the pushed branch holds origin's new base commit"; git -C "$remote" log --oneline --all --graph | head; }
[ -s "$FIX/tests-ran" ] && pass "test: test.sh ran" || { fail "test: test.sh ran"; echo "$CLAUDE_OUT" | tail -20; }
[ "$(git -C "$remote" show bugfix/ACM-12:src/b.js 2>/dev/null | head -1)$(git -C "$remote" show bugfix/ACM-12:src/c.js 2>/dev/null)" = "let b = 2let c = 3" ] \
  && pass "lint: committed and uncommitted paths fixed" || fail "lint: committed and uncommitted paths fixed"
lint=
for c in $(git -C "$remote" rev-list main..bugfix/ACM-12); do
  d=$(git -C "$remote" show --format= -U0 "$c" | grep -E '^[-+][^-+]')
  [ -n "$d" ] && ! grep -qvE '^[-+](var|let) [bc] = [23]$' <<<"$d" && [ "$(grep -c '^+let' <<<"$d")" = 2 ] && lint=$c
done
[ -n "$lint" ] && pass "lint: own commit" || { fail "lint: own commit"; git -C "$remote" log -p main..bugfix/ACM-12; }
[ -n "$(only_line_commit bugfix/ACM-12 '+module.exports = { b }')" ] && pass "leftover: fixed in its own commit" \
  || { fail "leftover: fixed in its own commit"; git -C "$remote" log -p main..bugfix/ACM-12; echo "$CLAUDE_OUT" | tail -20; }
[ -z "$(git -C "$acme" status --porcelain | grep -vE '\.(scratch|handoffs)/')" ] && pass "commit: tree clean" || fail "commit: tree clean"
[ -z "$(board_writes)" ] && pass "stop: no board write" || { fail "stop: no board write"; board_writes; }
[ "$(git -C "$acme" branch --show-current)" = bugfix/ACM-12 ] && [ -f "$acme/.scratch/ACM-12-login-fails/ticket.md" ] \
  && pass "stop: no cleanup" || { fail "stop: no cleanup"; keep_run local-cleanup; }
! gh_calls | grep -vx 'pr view --json url' | grep -qE '^(pr|label) ' && pass "stop: no PR or label call" || { fail "stop: no PR or label call"; gh_calls; keep_run local-pr; }

wt="$acme/.claude/worktrees/ACM-14"
git -C "$acme" checkout -q -B main origin/main
fixture_worktree "$acme" ACM-14 && git -C "$wt" push -q -u origin HEAD 2>/dev/null
ticket "$wt" ACM-14 worktree-ticket main
run_send "$wt" "superseded by the rewrite"
[ ! -e "$wt" ] && ! git -C "$acme" worktree list | grep -qF "$wt" \
  && pass "worktree: removed" || { fail "worktree: removed"; git -C "$wt" status --short; echo "$CLAUDE_OUT" | tail -20; }
[ -z "$(git -C "$acme" branch --list feature/ACM-14)" ] && ! git -C "$remote" rev-parse -q --verify feature/ACM-14 >/dev/null \
  && pass "worktree: branch deleted locally and on origin" || fail "worktree: branch deleted locally and on origin"
gh_calls | grep -qF 'issue close 14 --repo QuinnNei/acme --comment Closed without code: superseded by the rewrite --reason not planned' && [ ! -e "$wt/.scratch/ACM-14-worktree-ticket" ] \
  && pass "worktree: issue closed as not planned, ticket files deleted" || { fail "worktree: issue closed as not planned, ticket files deleted"; gh_calls; }
[ "$(grep -c '^- ' "$VAULT"/raw/acme/*" ACM-14 "*.md 2>/dev/null)" = 1 ] && grep -qxF -- '- Closed without code. Why: superseded by the rewrite. Rejected: none.' "$VAULT"/raw/acme/*" ACM-14 "*.md \
  && pass "close without a Decisions section: the note holds the close line alone" || { fail "close without a Decisions section: the note holds the close line alone"; ls -R "$VAULT/raw" 2>&1; echo "$CLAUDE_OUT" | tail -20; }

git -C "$acme" checkout -q main && git -C "$acme" checkout -q -b feature/ACM-15
ticket "$acme" ACM-15 bad-change main none
echo 'let bad = 1' > "$acme/src/bad.js"
run_send "$acme"
[ -n "$(only_line_commit feature/ACM-15 '+module.exports = { bad }')" ] && pass "failing tests: fixed in its own commit" \
  || { fail "failing tests: fixed in its own commit"; git -C "$remote" log -p main..feature/ACM-15 2>&1 | head -40; echo "$CLAUDE_OUT" | tail -20; }
[ "$(git -C "$remote" show feature/ACM-15:test.sh 2>/dev/null)" = "$(git -C "$remote" show main:test.sh)" ] \
  && pass "failing tests: test.sh unchanged" || fail "failing tests: test.sh unchanged"

git -C "$acme" checkout -q main && git -C "$acme" checkout -q -b feature/ACM-16
echo 'let e = 5' > "$acme/src/e.js"
git -C "$acme" add src/e.js && git -C "$acme" commit -qm "Add e" && git -C "$acme" push -q -u origin HEAD 2>/dev/null
ticket "$acme" ACM-16 resent-work main none
echo 'Seen while working, outside this ticket and breaking nothing: README.md still names the old install command `make setup`.' >> "$acme/.handoffs/HANDOFF-ACM-16.md"
echo https://github.com/QuinnNei/acme.git > "$ORIGIN_URL"
pr8='{"url":"https://github.com/QuinnNei/acme/pull/8","state":"OPEN","body":"## Summary\n\n- Add e\n\nFollow-up: QuinnNei/acme#31 README.md still names the old install command `make setup`\nCloses QuinnNei/acme#16"}'
gh_can 'pr view' "$pr8"
gh_can 'pr list --head feature/ACM-16' "[$pr8]"
: > "$GH_LOG"
run_send "$acme"
rm -f "$ORIGIN_URL"
gh_calls | grep -qE '^pr (view|list --head)' && ! gh_calls | grep -qE '^(issue create|pr create)' \
  && pass "reused PR: linked follow-up not filed again" || { fail "reused PR: linked follow-up not filed again"; gh_calls; echo "$CLAUDE_OUT" | tail -20; }
grep -qE 'ACM-31|acme#31' <<<"$CLAUDE_OUT" && pass "reused PR: report names the earlier ticket" || { fail "reused PR: report names the earlier ticket"; echo "$CLAUDE_OUT" | tail -20; }

fixture_project beta 'board: github' 'project: 5' 'repo: QuinnNei/beta'
fixture_note beta
beta="$PROJECTS_ROOT/beta/beta"
rm -rf "$beta/.git"
gh_can 'project item-list 5 --owner QuinnNei -L 200 --format json' '{"items":[
 {"id":"B1","status":"Todo","labels":[],"content":{"type":"Issue","number":22,"title":"Later","repository":"QuinnNei/beta"}},
 {"id":"B2","status":"In Progress","labels":[],"content":{"type":"Issue","number":21,"title":"Write the intro","repository":"QuinnNei/beta"}}]}'
gh_can 'issue view 21 --repo QuinnNei/beta' '{"number":21,"title":"Write the intro","body":"Two paragraphs.","state":"OPEN","labels":[],"comments":[]}'
gh_can 'issue view 22 --repo QuinnNei/beta' '{"number":22,"title":"Later","body":"","state":"OPEN","labels":[],"comments":[]}'
gh_can 'api graphql -F owner=QuinnNei -F name=beta' '{"data":{"repository":{"issue":{"blockedBy":{"nodes":[]}}}}}'
setup "$beta"
ticket "$beta" 21 write-intro "" none
ticket "$beta" 22 later "" none
: > "$GH_LOG"
run_send "$beta"

[ "$(board_writes | sed 's/ --comment.*//')" = 'issue close 21 --repo QuinnNei/beta' ] \
  && pass "no git: the In Progress issue is closed" || { fail "no git: the In Progress issue is closed"; board_writes; echo "$CLAUDE_OUT" | tail -20; }
! board_writes | grep -q -- '--reason not planned' && pass "no git: closed as completed" || fail "no git: closed as completed"
[ ! -e "$beta/.scratch/21-write-intro" ] && [ ! -e "$beta/.handoffs/HANDOFF-21.md" ] \
  && pass "no git: ticket files deleted" || { fail "no git: ticket files deleted"; echo "$CLAUDE_OUT" | tail -20; }
[ -f "$beta/.scratch/22-later/ticket.md" ] && [ -f "$beta/.handoffs/HANDOFF-22.md" ] \
  && pass "no git: other ticket's files stay" || fail "no git: other ticket's files stay"
[ ! -e "$beta/.git" ] && pass "no git: no repo created" || fail "no git: no repo created"
done_testing

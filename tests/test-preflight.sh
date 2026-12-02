#!/usr/bin/env bash
# send/preflight.sh: decides /send's mode (pr, push-only, close, nothing, no-git) and prints the facts
# its steps read: host, branch, base, the run file's state, staged paths, change set, branch commits.
# Against fixture checkouts with a local bare origin, which reads as a GitHub URL while $ORIGIN_URL exists.
. "$(dirname "$0")/lib.sh"
PRE="$REPO_DIR/skills/send/preflight.sh"
fixture_new; fixture_origin_url
pre() { (cd "$1" && bash "$PRE" 2>&1); }
g() { git -c user.name=t -c user.email=t@acme.test "$@"; }
is() { [ "$2" = "$3" ] && pass "$1" || { fail "$1"; printf '     want:\n%s\n     got:\n%s\n' "$3" "$2"; }; }
exits() { [ "$2" -eq "$3" ] && pass "$1: exit $3" || fail "$1: exit $3, got $2"; }
# new_checkout <name> [branch]: checkout $c on the branch (main) with the bare origin $remote holding it
new_checkout() {
  c="$FIX/$1"; remote="$FIX/$1.git"
  mkdir -p "$c"; git -C "$c" init -q -b "${2:-main}" --template=
  g -C "$c" commit -q --allow-empty -m init
  git init -q --bare -b "${2:-main}" --template= "$remote"
  git -C "$c" remote add origin "$remote"; git -C "$c" push -q -u origin "${2:-main}"
}
# on <branch>: a new branch of $c cut from its first branch, pushed
on() { git -C "$c" checkout -q "${trunk:-main}" && git -C "$c" checkout -q -b "$1" && git -C "$c" push -q -u origin HEAD; }
# ticket <root> <id> [base]: the ticket files of the id for the branch <root> is on
ticket() {
  bash "$REPO_DIR/skills/work/ticket-files.sh" write --root "$1" --id "$2" --slug some-work --title "Issue $2" --ref "acme/app#${2##*-}" \
    --board "https://github.com/acme/app/issues/${2##*-}" --branch "$(git -C "$1" branch --show-current)" ${3:+--base "$3"} >/dev/null
  mkdir -p "$1/.handoffs"; echo "handoff $2" > "$1/.handoffs/HANDOFF-$2.md"
}

# --- no git, no origin ---
mkdir -p "$FIX/plain"
out=$(pre "$FIX/plain"); rc=$?
exits "no git" $rc 0
is "no git: the mode alone" "$out" "mode: no-git"

fixture_repo "$FIX/lone"
out=$(pre "$FIX/lone"); rc=$?
exits "no origin" $rc 1
is "no origin: nothing to push to" "$out" "error: no origin to push to"

# --- a checkout with an app and a run file, origin a local path ---
new_checkout app
mkdir -p "$c/src" "$c/.claude"; echo 'let a = 1' > "$c/src/a.js"
cat > "$c/.claude/launch.json" <<'JSON'
{
  "version": "0.0.1",
  "configurations": [
    { "name": "web", "runtimeExecutable": "npm", "runtimeArgs": ["start", "--", "--port", "5173"], "port": 5173 },
    { "name": "api", "runtimeExecutable": "npm", "runtimeArgs": ["run", "api"], "port": 5174 }
  ]
}
JSON
g -C "$c" add -A; g -C "$c" commit -q -m "Add app"; git -C "$c" push -q origin main
run_file="$c/.claude/launch.json"

# A ticket branch with nothing on it is a close; its untracked ticket files are no change
on feature/ACM-1; ticket "$c" ACM-1 main
out=$(pre "$c"); rc=$?
exits "empty ticket branch" $rc 0
is "empty ticket branch: a close, with every fact" "$out" "host: $remote
branch: feature/ACM-1
base: main
run-file: unchanged
changes: 0
commits: 0
mode: close"

# The id in the branch name makes a ticket, without ticket files
on bugfix/ACM-2
expect "hand-cut ticket branch with nothing on it: close" "$(pre "$c")" "mode: close"

# A ticket file the header cannot be read from: the error of ticket-files.sh is passed on
on feature/ACM-7; ticket "$c" ACM-7 main
sed -i.bak '1s/.*/Broken/' "$c/.scratch/ACM-7-some-work/ticket.md" && rm "$c/.scratch/ACM-7-some-work/ticket.md.bak"
out=$(pre "$c"); rc=$?
exits "unreadable ticket header" $rc 1
is "unreadable ticket header: the error alone" "$out" "error: the first line of $c/.scratch/ACM-7-some-work/ticket.md is not '# <id>: <title>'"
rm -rf "$c/.scratch/ACM-7-some-work"

# No ticket and nothing on the branch: nothing to send
on tidy-up
out=$(pre "$c"); rc=$?
exits "no ticket, empty branch" $rc 0
expect "no ticket, empty branch: nothing to send" "$out" "mode: nothing"

# Uncommitted work on a host that takes no PR: push only
echo 'let a = 2' > "$c/src/a.js"; echo 'let c = 3' > "$c/src/c.js"
out=$(pre "$c")
expect "uncommitted work: counted" "$out" "changes: 2"
expect "uncommitted work: the modified file" "$out" "change:  M src/a.js"
expect "uncommitted work: the untracked file" "$out" "change: ?? src/c.js"
expect "uncommitted work: no commits yet" "$out" "commits: 0"
expect "local path origin: push only" "$out" "mode: push-only"

# The same on github.com: a PR
echo https://github.com/QuinnNei/app.git > "$ORIGIN_URL"
out=$(pre "$c")
expect "github.com origin: host" "$out" "host: github.com"
expect "github.com origin: a PR" "$out" "mode: pr"

# Commits already on origin are branch commits: they still need their PR
g -C "$c" add -A; g -C "$c" commit -q -m "Add c"; git -C "$c" push -q origin HEAD
out=$(pre "$c")
expect "pushed commit, clean tree: no changes" "$out" "changes: 0"
expect "pushed commit: counted" "$out" "commits: 1"
expect "pushed commit: listed" "$out" "commit: $(git -C "$c" rev-parse --short HEAD) Add c"
expect "pushed commit, clean tree: still a PR" "$out" "mode: pr"
g -C "$c" commit -q --allow-empty -m "More"
expect "an unpushed commit counts too" "$(pre "$c")" "commits: 2"

# A close is the same on every host
git -C "$c" checkout -q feature/ACM-1
expect "empty ticket branch on github.com: close" "$(pre "$c")" "mode: close"
rm -f "$ORIGIN_URL"

# Origin's base moved since the branch was cut: the script fetches, the branch still has nothing on it
git clone -q --template= "$remote" "$FIX/elsewhere"
g -C "$FIX/elsewhere" commit -q --allow-empty -m "Merged elsewhere"; git -C "$FIX/elsewhere" push -q origin main
out=$(pre "$c")
[ "$(git -C "$c" rev-parse origin/main)" = "$(git -C "$remote" rev-parse main)" ] && pass "fetch: origin's base is fresh" || fail "fetch: origin's base is fresh"
expect "base moved on origin: an empty branch is still a close" "$out" "mode: close"

# Staged hunks are named; the mode is decided all the same
git -C "$c" checkout -q tidy-up
echo 'let a = 3' > "$c/src/a.js"; git -C "$c" add src/a.js; echo 'let d = 4' > "$c/src/d.js"
out=$(pre "$c"); rc=$?
exits "staged hunks" $rc 0
expect "staged hunks: the path is named" "$out" "staged: src/a.js"
[ "$(grep -c '^staged: ' <<<"$out")" = 1 ] && pass "staged hunks: an untracked file is not staged" || { fail "staged hunks: an untracked file is not staged"; echo "$out"; }
expect "staged hunks: mode decided" "$out" "mode: push-only"
git -C "$c" reset -q --hard; rm "$c/src/d.js"
! grep -q '^staged: ' <<<"$(pre "$c")" && pass "nothing staged: no staged line" || fail "nothing staged: no staged line"

# --- run file ---
# A port moved the way /start-project moves it is restored, so it is neither committed nor a reason to send
git -C "$c" checkout -q feature/ACM-1
new=$(python3 -I -B -c 'import sys; sys.path.insert(0, sys.argv[1]); import start; print(start.Project(sys.argv[2]).move(0, 5173))' "$REPO_DIR/skills/start-project" "$c")
grep -q "\"port\": $new " "$run_file" && ! git -C "$c" diff --quiet -- .claude/launch.json \
  && pass "port moved by /start-project: the run file differs" || { fail "port moved by /start-project: the run file differs"; git -C "$c" diff; }
out=$(pre "$c")
expect "port moved by /start-project: restored" "$out" "run-file: restored"
git -C "$c" diff --quiet -- .claude/launch.json && pass "port moved by /start-project: the run file is as committed" || fail "port moved by /start-project: the run file is as committed"
expect "port change: no part of the change set" "$out" "changes: 0"
expect "port change alone on a ticket branch: close" "$out" "mode: close"
# A number of another length
sed -i.bak 's/5173/80/g' "$run_file" && rm "$run_file.bak"
expect "port of another length: restored" "$(pre "$c")" "run-file: restored"
git -C "$c" diff --quiet && pass "port of another length: the run file is as committed" || fail "port of another length: the run file is as committed"

# More than a number changed: the file stays, and counts as a change
sed -i.bak 's/"name": "web"/"name": "site"/; s/5173/5180/g' "$run_file" && rm "$run_file.bak"
cp "$run_file" "$FIX/edited.json"
out=$(pre "$c")
expect "run file with another edit: said" "$out" "run-file: edited"
cmp -s "$FIX/edited.json" "$run_file" && pass "run file with another edit: left as it is" || fail "run file with another edit: left as it is"
expect "run file with another edit: in the change set" "$out" "change:  M .claude/launch.json"
expect "run file with another edit: not a close" "$out" "mode: push-only"
git -C "$c" checkout -q -- .claude/launch.json
awk '{ print } /"version"/ { print "  \"extra\": 5173," }' "$run_file" > "$FIX/more.json" && cp "$FIX/more.json" "$run_file"
expect "run file with a line added: edited" "$(pre "$c")" "run-file: edited"
rm "$run_file"
expect "run file deleted: edited" "$(pre "$c")" "run-file: edited"
git -C "$c" checkout -q -- .claude/launch.json

# --- a ticket worktree: the script reads the worktree it runs in, from a subfolder too ---
git -C "$c" checkout -q main
fixture_worktree "$c" ACM-14; wt="$c/.claude/worktrees/ACM-14"
git -C "$wt" push -q -u origin HEAD; ticket "$wt" ACM-14 main
sed -i.bak 's/5173/5175/g' "$wt/.claude/launch.json" && rm "$wt/.claude/launch.json.bak"
out=$(pre "$wt/src")
expect "ticket worktree: its branch" "$out" "branch: feature/ACM-14"
expect "ticket worktree: port change restored" "$out" "run-file: restored"
expect "ticket worktree: close" "$out" "mode: close"
[ -z "$(git -C "$wt" status --porcelain --untracked-files=no)" ] && pass "ticket worktree: no tracked file differs" || fail "ticket worktree: no tracked file differs"

# HEAD on no branch
git -C "$wt" checkout -q --detach
out=$(pre "$wt"); rc=$?
exits "detached HEAD" $rc 1
expect "detached HEAD: named" "$out" "error: HEAD is detached: check out the branch to send"

# --- base ---
# Without a base in the ticket header: develop when origin has it, but main for a hotfix
new_checkout flow
git -C "$c" checkout -q -b develop; g -C "$c" commit -q --allow-empty -m "develop work"; git -C "$c" push -q origin develop
git -C "$c" checkout -q main; git -C "$c" branch -q -D develop
on feature/9
expect "no base in the header, develop on origin: develop" "$(pre "$c")" "base: develop"
on hotfix/10
expect "hotfix branch: main, though origin has develop" "$(pre "$c")" "base: main"
ticket "$c" 10 develop
expect "the ticket header's base wins" "$(pre "$c")" "base: develop"
on feature/11; ticket "$c" 11 release
out=$(pre "$c"); rc=$?
exits "header base missing on origin" $rc 1
expect "header base missing on origin: named" "$out" "error: origin has no branch release, the base of feature/11"

# Neither develop nor main: master
trunk=master; new_checkout old master
on feature/3
expect "origin has master only: master" "$(pre "$c")" "base: master"
on hotfix/4
expect "hotfix branch, origin has master only: master" "$(pre "$c")" "base: master"

trunk=trunk; new_checkout odd trunk
on feature/5
out=$(pre "$c"); rc=$?
exits "no base branch on origin" $rc 1
expect "no base branch on origin: named" "$out" "error: origin has none of develop, main and master: no base for feature/5"

# Origin unreachable
git -C "$c" remote set-url origin "$FIX/missing.git"
out=$(pre "$c"); rc=$?
exits "fetch fails" $rc 1
grep -q '^error: fetch failed: .*missing.git' <<<"$out" && pass "fetch fails: git's message named" || { fail "fetch fails: git's message named"; echo "$out"; }

done_testing

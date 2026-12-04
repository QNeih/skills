#!/usr/bin/env bash
# worktree.sh ensure and finish, against fixture checkouts with a local bare origin.
# - ensure: the ticket worktree exists on the ticket branch, cut from the base, pushed; a session
#   already in a worktree stays there and runs every git command in it.
# - finish: the branch, the ticket files and the ticket worktree go once origin holds the commits;
#   a background session's worktree is handed to `claude rm`; stale session branches go, base
#   branches are fast-forwarded.
# Stand-ins: gh (merged PRs), claude (sessions) and a git that logs where each call ran.
# `worktree.sh prune` is covered by test-prune-worktrees.sh.
. "$(dirname "$0")/lib.sh"
fixture_new; fixture_gh; fixture_claude
ensure() { (cd "$1" && shift && bash "$REPO_DIR/skills/work/worktree.sh" ensure "$@" 2>&1); }
finish() { (cd "$1" && shift && bash "$REPO_DIR/skills/send/worktree.sh" finish "$@" 2>&1); }

# A git in front of the real one: while $GIT_LOG is set, each call is logged as `<folder> TAB <arguments>`
REAL_GIT=$(command -v git)
cat > "$FIX/bin/git" <<SH
#!/usr/bin/env bash
[ -z "\${GIT_LOG:-}" ] || printf '%s\t%s\n' "\$PWD" "\$*" >> "\$GIT_LOG"
exec "$REAL_GIT" "\$@"
SH
chmod +x "$FIX/bin/git"
# stays_in <log> <main checkout>: git ran, never in the main checkout and never with -C
stays_in() { [ -s "$1" ] && ! grep -q "^$2"$'\t' "$1" && ! grep -qE $'\t''(.* )?-C( |$)' "$1"; }
# A gh that fails, for PATH="$FIX/failbin:$PATH"
mkdir -p "$FIX/failbin"; printf '#!/usr/bin/env bash\necho "gh: not logged in" >&2; exit 1\n' > "$FIX/failbin/gh"; chmod +x "$FIX/failbin/gh"

g() { git -c user.name=t -c user.email=t@acme.test "$@"; }
# new_checkout <name> <origin dir>: checkout on main with an origin holding main.
# An origin under $FIX/github.com/ reads as a GitHub URL; any other folder as another host.
new_checkout() {
  fixture_repo "$PROJECTS_ROOT/$1"
  mkdir -p "$2"; git init -q --bare --template= "$2/$1.git"
  git -C "$PROJECTS_ROOT/$1" remote add origin "$2/$1.git"
  git -C "$PROJECTS_ROOT/$1" push -q -u origin main
}
# wt <checkout> <name> <branch | --detach>: linked worktree at .claude/worktrees/<name>
wt() {
  if [ "$3" = --detach ]; then git -C "$1" worktree add -q --detach "$1/.claude/worktrees/$2"
  else git -C "$1" worktree add -q "$1/.claude/worktrees/$2" -b "$3"; fi
}
# commit <worktree>: one commit of its own; push <worktree>: its branch to origin, as its upstream
N=0
commit() { N=$((N + 1)); echo "$N" > "$1/work.txt"; g -C "$1" add work.txt; g -C "$1" commit -q -m "work $N"; }
push() { git -C "$1" push -q -u origin HEAD; }
# origin_moves <checkout> <branch>: origin gets a commit on the branch that the checkout has not fetched
origin_moves() {
  local e="$FIX/elsewhere-$(basename "$1")"
  [ -d "$e" ] || git clone -q -b main "$(git -C "$1" remote get-url origin)" "$e"
  git -C "$e" fetch -q origin; git -C "$e" checkout -q -B "$2" "origin/$2"
  g -C "$e" commit -q --allow-empty -m "moved $2"; git -C "$e" push -q origin "$2"
}
# merged <worktree> <branch>: gh lists a merged PR whose head commit is the worktree's tip
merged() { gh_can "pr list --head $2 --state merged" "[{\"headRefOid\":\"$(git -C "$1" rev-parse HEAD)\"}]"; }
# ticket <root> <id> <branch>: the ticket files of the id under the root
ticket() {
  bash "$REPO_DIR/skills/work/ticket-files.sh" write --root "$1" --id "$2" --slug some-work --title "Issue $2" --ref "acme/app#1" \
    --board https://github.com/acme/app/issues/1 --branch "$3" --base main >/dev/null
  mkdir -p "$1/.handoffs"; echo "handoff $2" > "$1/.handoffs/HANDOFF-$2.md"
}
has_branch() { git -C "$c" rev-parse -q --verify "refs/heads/$1" >/dev/null; }
on_origin() { git -C "$remote" rev-parse -q --verify "refs/heads/$1" >/dev/null; }
is() { [ "$2" = "$3" ] && pass "$1" || { fail "$1"; printf '     want:\n%s\n     got:\n%s\n' "$3" "$2"; }; }
gh_can 'pr list --head' '[]'

# ===== ensure =====
new_checkout acme "$FIX/github.com"
c="$PROJECTS_ROOT/acme"; w="$c/.claude/worktrees"; remote="$FIX/github.com/acme.git"
printf '.scratch/\n.handoffs/\n' > "$c/.gitignore"; g -C "$c" add .gitignore; g -C "$c" commit -q -m ignore; git -C "$c" push -q origin main
# develop exists on origin only
git -C "$c" checkout -q -b develop; g -C "$c" commit -q --allow-empty -m "develop work"; git -C "$c" push -q origin develop
git -C "$c" checkout -q main; git -C "$c" branch -q -D develop

# From the main checkout: the ticket worktree is added on the new branch, the branch pushed
out=$(ensure "$c" --id ACM-1 --branch feature/ACM-1 --base main); rc=$?
[ $rc -eq 0 ] && pass "main checkout: exit 0" || fail "main checkout: exit 0, got $rc"
is "main checkout: worktree and branch created, branch pushed" "$out" "created: $w/ACM-1
created: branch feature/ACM-1 from origin/main
pushed: feature/ACM-1
worktree: $w/ACM-1"
expect "main checkout: the ticket worktree is on the ticket branch" "$(git -C "$w/ACM-1" branch --show-current 2>&1)" "feature/ACM-1"
expect "main checkout: its own branch is unchanged" "$(git -C "$c" branch --show-current)" "main"
expect "main checkout: the branch tracks origin's" "$(git -C "$w/ACM-1" rev-parse --abbrev-ref '@{u}' 2>&1)" "origin/feature/ACM-1"
[ "$(git -C "$remote" rev-parse feature/ACM-1 2>&1)" = "$(git -C "$c" rev-parse origin/main)" ] \
  && pass "main checkout: origin holds the branch, cut from origin's base" || fail "main checkout: origin holds the branch, cut from origin's base"

# A second run changes nothing
is "second run: only the worktree is named" "$(ensure "$c" --id ACM-1 --branch feature/ACM-1 --base main)" "pushed: feature/ACM-1
worktree: $w/ACM-1"

# A base that exists on origin only
out=$(ensure "$c" --id ACM-2 --branch bugfix/ACM-2 --base develop)
expect "base on origin only: cut from it" "$out" "created: branch bugfix/ACM-2 from origin/develop"
git -C "$c" merge-base --is-ancestor origin/develop bugfix/ACM-2 2>/dev/null && pass "base on origin only: the branch holds its commits" || fail "base on origin only: the branch holds its commits"

# The branch exists already: the worktree checks it out
git -C "$c" branch feature/ACM-3 main
out=$(ensure "$c" --id ACM-3 --branch feature/ACM-3 --base main)
expect "existing branch: said so" "$out" "reused: branch feature/ACM-3"
expect "existing branch: checked out in the ticket worktree" "$(git -C "$w/ACM-3" branch --show-current 2>&1)" "feature/ACM-3"

# The branch exists on origin only, as a send leaves it while its PR is open: rework goes on from origin's commits
# origin_only <name> <branch>: the branch with one commit, pushed, then gone locally; its tip in $tip
origin_only() {
  wt "$c" "$1" "$2"; commit "$w/$1"; push "$w/$1"; tip=$(git -C "$w/$1" rev-parse HEAD)
  git -C "$c" worktree remove "$w/$1"; git -C "$c" branch -q -D "$2"
}
origin_only tmp8 feature/ACM-8
out=$(ensure "$c" --id ACM-8 --branch feature/ACM-8 --base main); rc=$?
[ $rc -eq 0 ] && pass "branch on origin only: exit 0" || fail "branch on origin only: exit 0, got $rc"
is "branch on origin only: worktree added on it, said so" "$out" "created: $w/ACM-8
reused: branch feature/ACM-8
pushed: feature/ACM-8
worktree: $w/ACM-8"
[ "$(git -C "$w/ACM-8" rev-parse HEAD 2>&1)" = "$tip" ] && [ "$(git -C "$w/ACM-8" branch --show-current)" = feature/ACM-8 ] \
  && pass "branch on origin only: the worktree holds origin's commit" || fail "branch on origin only: the worktree holds origin's commit"
expect "branch on origin only: it tracks origin's" "$(git -C "$w/ACM-8" rev-parse --abbrev-ref '@{u}' 2>&1)" "origin/feature/ACM-8"
# The same from a session in a dashboard-made worktree
origin_only tmp12 feature/ACM-12
wt "$c" ACM-12 worktree-ACM-12
is "branch on origin only, in the ticket worktree: checked out from origin" "$(ensure "$w/ACM-12" --id ACM-12 --branch feature/ACM-12 --base main)" "reused: branch feature/ACM-12
removed: branch worktree-ACM-12
pushed: feature/ACM-12
worktree: $w/ACM-12"
[ "$(git -C "$w/ACM-12" rev-parse HEAD)" = "$tip" ] && pass "branch on origin only, in the ticket worktree: holds origin's commit" || fail "branch on origin only, in the ticket worktree: holds origin's commit"

# A session started in the ticket worktree, which the dashboard made on worktree-<id>:
# every git command runs in that worktree
wt "$c" ACM-4 worktree-ACM-4
rm -f "$FIX/git.log"
out=$(GIT_LOG="$FIX/git.log" ensure "$w/ACM-4" --id ACM-4 --branch feature/ACM-4 --base main); rc=$?
[ $rc -eq 0 ] && pass "in the ticket worktree: exit 0" || fail "in the ticket worktree: exit 0, got $rc"
is "in the ticket worktree: branch cut, the session branch deleted" "$out" "created: branch feature/ACM-4 from origin/main
removed: branch worktree-ACM-4
pushed: feature/ACM-4
worktree: $w/ACM-4"
expect "in the ticket worktree: on the ticket branch" "$(git -C "$w/ACM-4" branch --show-current)" "feature/ACM-4"
! has_branch worktree-ACM-4 && pass "in the ticket worktree: no worktree-<id> branch left" || fail "in the ticket worktree: no worktree-<id> branch left"
stays_in "$FIX/git.log" "$c" && pass "in the ticket worktree: no git call in or to the main checkout" \
  || { fail "in the ticket worktree: no git call in or to the main checkout"; cat "$FIX/git.log"; }
expect "in the ticket worktree: the main checkout's branch is unchanged" "$(git -C "$c" branch --show-current)" "main"

# The session branch holds a commit of its own: it stays and is named
wt "$c" ACM-5 worktree-ACM-5; commit "$w/ACM-5"
out=$(ensure "$w/ACM-5" --id ACM-5 --branch feature/ACM-5 --base main); rc=$?
[ $rc -eq 0 ] && pass "session branch with a commit: exit 0" || fail "session branch with a commit: exit 0, got $rc"
expect "session branch with a commit: kept with the reason" "$out" "kept: branch worktree-ACM-5 — commits on neither feature/ACM-5 nor origin"
has_branch worktree-ACM-5 && pass "session branch with a commit: still there" || fail "session branch with a commit: still there"
expect "session branch with a commit: the worktree is on the ticket branch" "$(git -C "$w/ACM-5" branch --show-current)" "feature/ACM-5"

# A modified tracked file stops before the branch changes; an untracked file does not
wt "$c" ACM-6 worktree-ACM-6; echo changed >> "$w/ACM-6/.gitignore"; echo new > "$w/ACM-6/notes.txt"
out=$(ensure "$w/ACM-6" --id ACM-6 --branch feature/ACM-6 --base main); rc=$?
[ $rc -eq 3 ] && pass "modified file: exit 3" || fail "modified file: exit 3, got $rc"
expect "modified file: named" "$out" "uncommitted:  M .gitignore"
expect "modified file: stop line" "$out" "stop: $w/ACM-6 has uncommitted changes: stash, commit or discard them"
[ "$(git -C "$w/ACM-6" branch --show-current)" = worktree-ACM-6 ] && ! has_branch feature/ACM-6 && pass "modified file: branch unchanged" || fail "modified file: branch unchanged"
git -C "$w/ACM-6" checkout -q .gitignore
out=$(ensure "$w/ACM-6" --id ACM-6 --branch feature/ACM-6 --base main); rc=$?
[ $rc -eq 0 ] && [ -f "$w/ACM-6/notes.txt" ] && pass "untracked file: no stop, file kept" || { fail "untracked file: no stop, file kept"; echo "$out"; }

# Another ticket's worktree: stop, nothing created
out=$(ensure "$w/ACM-1" --id ACM-7 --branch feature/ACM-7 --base main); rc=$?
[ $rc -eq 3 ] && pass "another ticket's worktree: exit 3" || fail "another ticket's worktree: exit 3, got $rc"
expect "another ticket's worktree: stop line" "$out" "stop: this session works in another ticket's worktree ($w/ACM-1): start ACM-7 in its own session"
[ ! -e "$w/ACM-7" ] && ! has_branch feature/ACM-7 && pass "another ticket's worktree: nothing created" || fail "another ticket's worktree: nothing created"

# A linked worktree of the session's own: the branch is cut right there
git -C "$c" worktree add -q -b wt "$FIX/acme-wt" main
is "own linked worktree: the session stays in it" "$(ensure "$FIX/acme-wt" --id ACM-9 --branch feature/ACM-9 --base main)" "created: branch feature/ACM-9 from origin/main
pushed: feature/ACM-9
worktree: $FIX/acme-wt"
has_branch wt && [ ! -e "$w/ACM-9" ] && pass "own linked worktree: its old branch stays, no ticket worktree" || fail "own linked worktree: its old branch stays, no ticket worktree"

# No start point: stop, nothing created
out=$(ensure "$c" --id ACM-10 --branch feature/ACM-10 --base nope); rc=$?
[ $rc -eq 3 ] && pass "no start point: exit 3" || fail "no start point: exit 3, got $rc"
expect "no start point: stop line" "$out" "stop: neither origin/nope nor nope exists: no start point for feature/ACM-10"
[ ! -e "$w/ACM-10" ] && pass "no start point: no worktree" || fail "no start point: no worktree"

# From the main checkout, with the ticket worktree already there on worktree-<id>
wt "$c" ACM-11 worktree-ACM-11
is "main checkout, worktree exists: branch cut in it" "$(ensure "$c" --id ACM-11 --branch feature/ACM-11 --base main)" "created: branch feature/ACM-11 from origin/main
removed: branch worktree-ACM-11
pushed: feature/ACM-11
worktree: $w/ACM-11"
expect "main checkout, worktree exists: its own branch is unchanged" "$(git -C "$c" branch --show-current)" "main"

# A plain folder where the ticket worktree belongs: refused, the main checkout untouched
mkdir -p "$w/ACM-20"
out=$(ensure "$c" --id ACM-20 --branch feature/ACM-20 --base main); rc=$?
[ $rc -eq 1 ] && grep -q '^error: ' <<<"$out" && pass "folder that is no worktree: exit 1 with an error" || { fail "folder that is no worktree: exit 1 with an error"; echo "$out"; }
[ "$(git -C "$c" branch --show-current)" = main ] && ! has_branch feature/ACM-20 && pass "folder that is no worktree: no branch cut" || fail "folder that is no worktree: no branch cut"

# No origin: cut from the local base, nothing pushed
fixture_repo "$PROJECTS_ROOT/local"
c="$PROJECTS_ROOT/local"; w="$c/.claude/worktrees"
git -C "$c" checkout -q -b develop; g -C "$c" commit -q --allow-empty -m "develop work"; git -C "$c" checkout -q main
is "no origin: cut from the local base, no push" "$(ensure "$c" --id 2 --branch bugfix/2 --base develop)" "created: $w/2
created: branch bugfix/2 from develop
worktree: $w/2"
git -C "$c" merge-base --is-ancestor develop bugfix/2 2>/dev/null && pass "no origin: the branch holds the base's commits" || fail "no origin: the branch holds the base's commits"

# Origin unreachable: an error, nothing created
new_checkout gone "$FIX/github.com"
c="$PROJECTS_ROOT/gone"; w="$c/.claude/worktrees"
git -C "$c" remote set-url origin "$FIX/github.com/missing.git"
out=$(ensure "$c" --id GON-1 --branch feature/GON-1 --base main); rc=$?
[ $rc -eq 1 ] && grep -q '^error: fetch failed: .*missing.git' <<<"$out" && pass "fetch fails: exit 1, git's message named" || { fail "fetch fails: exit 1, git's message named"; echo "$out"; }
[ ! -e "$w/GON-1" ] && ! has_branch feature/GON-1 && pass "fetch fails: nothing created" || fail "fetch fails: nothing created"

out=$(ensure "$c" --id GON-1 --branch feature/GON-1); rc=$?
[ $rc -eq 1 ] && pass "missing argument: exit 1" || fail "missing argument: exit 1, got $rc"
expect "missing argument: named" "$out" "error: ensure needs --id, --branch and --base"
out=$(ensure "$FIX" --id X-1 --branch feature/X-1 --base main); rc=$?
[ $rc -eq 1 ] && pass "no git checkout: exit 1" || fail "no git checkout: exit 1, got $rc"
expect "no git checkout: named" "$out" "error: $FIX is not in a git checkout"
out=$(cd "$c" && bash "$REPO_DIR/skills/work/worktree.sh" remove 2>&1); rc=$?
[ $rc -eq 1 ] && grep -q '^error: ' <<<"$out" && pass "unknown subcommand: exit 1 with an error" || fail "unknown subcommand: exit 1 with an error"

# ===== finish =====
# The checkout ignores nothing, so ticket files are untracked files of their worktree
new_checkout ship "$FIX/github.com"
c="$PROJECTS_ROOT/ship"; w="$c/.claude/worktrees"; remote="$FIX/github.com/ship.git"

# Ticket worked in the main checkout, PR open: the local branch and the ticket files go, origin keeps the branch
git -C "$c" checkout -q -b feature/SHP-13; commit "$c"; push "$c"; ticket "$c" SHP-13 feature/SHP-13
origin_moves "$c" main
out=$(finish "$c" --id SHP-13 --base main --root "$c"); rc=$?
[ $rc -eq 0 ] && pass "main checkout: exit 0" || { fail "main checkout: exit 0, got $rc"; echo "$out"; }
expect "main checkout: branch deleted" "$out" "removed: branch feature/SHP-13"
expect "main checkout: back on the base" "$out" "head: main"
expect "main checkout: ticket folder removed" "$out" "removed: $c/.scratch/SHP-13-some-work"
expect "main checkout: handoff removed" "$out" "removed: $c/.handoffs/HANDOFF-SHP-13.md"
! has_branch feature/SHP-13 && on_origin feature/SHP-13 && pass "main checkout: local branch gone, origin's stays for the PR" || fail "main checkout: local branch gone, origin's stays for the PR"
[ ! -e "$c/.scratch" ] && [ ! -e "$c/.handoffs" ] && pass "main checkout: ticket files gone" || fail "main checkout: ticket files gone"
[ "$(git -C "$c" branch --show-current)" = main ] && [ "$(git -C "$c" rev-parse HEAD)" = "$(git -C "$remote" rev-parse main)" ] \
  && pass "main checkout: on the base, fast-forwarded to origin's" || fail "main checkout: on the base, fast-forwarded to origin's"

# Close in the main checkout: the branch goes on origin too
git -C "$c" checkout -q -b feature/SHP-11; push "$c"; ticket "$c" SHP-11 feature/SHP-11
out=$(finish "$c" --id SHP-11 --base main --close); rc=$?
[ $rc -eq 0 ] && pass "close: exit 0" || { fail "close: exit 0, got $rc"; echo "$out"; }
expect "close: local branch deleted" "$out" "removed: branch feature/SHP-11"
expect "close: origin's branch deleted" "$out" "removed: branch origin/feature/SHP-11"
! has_branch feature/SHP-11 && ! on_origin feature/SHP-11 && pass "close: branch gone locally and on origin" || fail "close: branch gone locally and on origin"
[ ! -e "$c/.scratch" ] && [ ! -e "$c/.handoffs/HANDOFF-SHP-11.md" ] && pass "close: ticket files gone, found without --root" || fail "close: ticket files gone, found without --root"
[ "$(git -C "$c" rev-parse HEAD)" = "$(git -C "$c" rev-parse origin/main)" ] && pass "close: no commit, back on the base" || fail "close: no commit, back on the base"

# Session branches and base branches, as a finish in a ticket worktree finds them
git -C "$c" branch claude/old main                                                   # no worktree, on origin
wt "$c" tmp worktree-agent-x; commit "$w/tmp"; git -C "$c" worktree remove --force "$w/tmp"   # no worktree, own commit
wt "$c" live worktree-live                                                           # checked out
git -C "$c" branch develop main; git -C "$c" push -q origin develop
git -C "$c" branch master main; git -C "$c" push -q origin master
origin_moves "$c" develop; origin_moves "$c" master; origin_moves "$c" main
git -C "$c" update-ref refs/heads/master "$(g -C "$c" commit-tree -p main -m "local only" 'main^{tree}')"
main_before=$(git -C "$c" rev-parse main)

# Close in a ticket worktree no session works in: the worktree goes with its untracked ticket files
wt "$c" SHP-14 feature/SHP-14; push "$w/SHP-14"; ticket "$w/SHP-14" SHP-14 feature/SHP-14
: > "$CLAUDE_LOG"
out=$(finish "$w/SHP-14" --id SHP-14 --base main --close --root "$w/SHP-14"); rc=$?
[ $rc -eq 0 ] && pass "ticket worktree: exit 0" || { fail "ticket worktree: exit 0, got $rc"; echo "$out"; }
expect "ticket worktree: removed" "$out" "removed: $w/SHP-14"
expect "ticket worktree: left the branch for origin's base" "$out" "head: detached at origin/main"
[ ! -e "$w/SHP-14" ] && ! git -C "$c" worktree list | grep -qF "$w/SHP-14" && pass "ticket worktree: folder and entry gone" || fail "ticket worktree: folder and entry gone"
! has_branch feature/SHP-14 && ! on_origin feature/SHP-14 && pass "ticket worktree: branch gone locally and on origin" || fail "ticket worktree: branch gone locally and on origin"
expect "ticket worktree: sessions read for the main checkout" "$(cat "$CLAUDE_LOG")" "agents --json --all --cwd $c"
expect "ticket worktree: the main checkout's branch is unchanged" "$(git -C "$c" branch --show-current)" "main"
expect "stale session branch on origin: deleted" "$out" "removed: branch claude/old"
expect "stale session branch with a commit of its own: kept" "$out" "kept: branch worktree-agent-x — commits not on origin"
expect "session branch of a worktree: kept" "$out" "kept: branch worktree-live — checked out in $w/live"
! has_branch claude/old && has_branch worktree-agent-x && has_branch worktree-live && pass "session branches: only the stale one on origin is gone" || fail "session branches: only the stale one on origin is gone"
expect "base branch behind origin: fast-forwarded" "$out" "updated: branch develop"
[ "$(git -C "$c" rev-parse develop)" = "$(git -C "$remote" rev-parse develop)" ] && pass "base branch behind origin: at origin's commit" || fail "base branch behind origin: at origin's commit"
expect "base branch with a commit of its own: kept" "$out" "kept: branch master — not a fast-forward of origin/master"
[ "$(git -C "$c" rev-parse main)" = "$main_before" ] && ! grep -q 'branch main' <<<"$out" && pass "base branch checked out in a worktree: untouched" || fail "base branch checked out in a worktree: untouched"

# A background session works in the ticket worktree: the worktree is handed to `claude rm`,
# files in its way are named, and every git command runs in that worktree
wt "$c" SHP-15 feature/SHP-15; commit "$w/SHP-15"; push "$w/SHP-15"; ticket "$w/SHP-15" SHP-15 feature/SHP-15
printf '[{"id":"s15","cwd":"%s","kind":"background","state":"working"},{"id":"s0","cwd":"%s","kind":"background","state":"blocked"}]\n' "$w/SHP-15" "$c" > "$CLAUDE_AGENTS"
echo new > "$w/SHP-15/notes.txt"
rm -f "$FIX/git.log"
out=$(GIT_LOG="$FIX/git.log" finish "$w/SHP-15" --id SHP-15 --base main); rc=$?
[ $rc -eq 0 ] && pass "background session: exit 0" || { fail "background session: exit 0, got $rc"; echo "$out"; }
expect "background session: the command that removes worktree and session" "$out" "claude rm s15 — $w/SHP-15"
expect "background session: a file in the way is named" "$out" "uncommitted: ?? notes.txt"
! grep -q "^removed: $w/SHP-15$" <<<"$out" && [ -d "$w/SHP-15" ] && pass "background session: worktree left" || fail "background session: worktree left"
[ -z "$(git -C "$w/SHP-15" branch --show-current)" ] && [ "$(git -C "$w/SHP-15" rev-parse HEAD)" = "$(git -C "$c" rev-parse origin/main)" ] \
  && pass "background session: detached at origin's base" || fail "background session: detached at origin's base"
! has_branch feature/SHP-15 && [ ! -e "$w/SHP-15/.scratch" ] && pass "background session: branch and ticket files gone" || fail "background session: branch and ticket files gone"
stays_in "$FIX/git.log" "$c" && pass "background session: no git call in or to the main checkout" \
  || { fail "background session: no git call in or to the main checkout"; cat "$FIX/git.log"; }

# A session of another kind does not hold the worktree
wt "$c" SHP-16 feature/SHP-16; push "$w/SHP-16"
printf '[{"id":"i16","cwd":"%s","kind":"interactive"}]\n' "$w/SHP-16" > "$CLAUDE_AGENTS"
expect "session of another kind: worktree removed" "$(finish "$w/SHP-16" --id SHP-16 --base main)" "removed: $w/SHP-16"
echo '[]' > "$CLAUDE_AGENTS"

# No session and a file left in the worktree: stop, the file named
wt "$c" SHP-17 feature/SHP-17; push "$w/SHP-17"; echo new > "$w/SHP-17/notes.txt"
out=$(finish "$w/SHP-17" --id SHP-17 --base main); rc=$?
[ $rc -eq 3 ] && pass "file left in the worktree: exit 3" || { fail "file left in the worktree: exit 3, got $rc"; echo "$out"; }
expect "file left in the worktree: named" "$out" "uncommitted: ?? notes.txt"
expect "file left in the worktree: stop line" "$out" "stop: $w/SHP-17 has uncommitted changes"
[ -f "$w/SHP-17/notes.txt" ] && pass "file left in the worktree: worktree and file kept" || fail "file left in the worktree: worktree and file kept"
# The file gone, a second run finishes what the stop left: the branch is already left and deleted
rm "$w/SHP-17/notes.txt"
out=$(finish "$w/SHP-17" --branch feature/SHP-17 --id SHP-17 --base main); rc=$?
[ $rc -eq 0 ] && pass "second run after the stop: exit 0" || { fail "second run after the stop: exit 0, got $rc"; echo "$out"; }
expect "second run after the stop: worktree removed" "$out" "removed: $w/SHP-17"
[ ! -e "$w/SHP-17" ] && pass "second run after the stop: folder gone" || fail "second run after the stop: folder gone"

# A commit origin does not hold: stop before anything is deleted
wt "$c" SHP-18 feature/SHP-18; push "$w/SHP-18"; commit "$w/SHP-18"; ticket "$w/SHP-18" SHP-18 feature/SHP-18
out=$(finish "$w/SHP-18" --id SHP-18 --base main); rc=$?
[ $rc -eq 3 ] && pass "unpushed commit: exit 3" || { fail "unpushed commit: exit 3, got $rc"; echo "$out"; }
is "unpushed commit: only the stop line" "$out" "stop: feature/SHP-18 has commits that are not on origin"
[ "$(git -C "$w/SHP-18" branch --show-current)" = feature/SHP-18 ] && [ -f "$w/SHP-18/.scratch/SHP-18-some-work/ticket.md" ] && [ -f "$w/SHP-18/.handoffs/HANDOFF-SHP-18.md" ] \
  && pass "unpushed commit: branch, worktree and ticket files untouched" || fail "unpushed commit: branch, worktree and ticket files untouched"
expect "unpushed commit, PR lookup fails: the cause is named" "$(PATH="$FIX/failbin:$PATH" finish "$w/SHP-18" --id SHP-18 --base main)" \
  "stop: feature/SHP-18 has commits that are not on origin (PR lookup failed: gh: not logged in)"

# Merged on send from a linked worktree, where the merge could not leave the branch: origin's branch
# is gone and the commit is in a squash, the merged PR's head is the tip
wt "$c" SHP-19 feature/SHP-19; commit "$w/SHP-19"; push "$w/SHP-19"; git -C "$c" push -q origin --delete feature/SHP-19
merged "$w/SHP-19" feature/SHP-19
out=$(finish "$w/SHP-19" --id SHP-19 --base main); rc=$?
[ $rc -eq 0 ] && ! has_branch feature/SHP-19 && [ ! -e "$w/SHP-19" ] && pass "merged PR at the tip: branch and worktree gone" || { fail "merged PR at the tip: branch and worktree gone"; echo "$out"; }
# A merged PR of an older tip does not cover the commits after it
wt "$c" SHP-20 feature/SHP-20; commit "$w/SHP-20"
gh_can 'pr list --head feature/SHP-20 --state merged' '[{"headRefOid":"0000000000000000000000000000000000000000"}]'
out=$(finish "$w/SHP-20" --id SHP-20 --base main); rc=$?
[ $rc -eq 3 ] && pass "commits after the merged PR: exit 3" || fail "commits after the merged PR: exit 3, got $rc"
expect "commits after the merged PR: named" "$out" "stop: feature/SHP-20 has commits that are not on origin (commits after the merged PR)"

# Sessions unreadable: the worktree stays, the rest is finished
wt "$c" SHP-21 feature/SHP-21; push "$w/SHP-21"
out=$(CLAUDE_FAIL=1 finish "$w/SHP-21" --id SHP-21 --base main); rc=$?
[ $rc -eq 0 ] && pass "sessions unreadable: exit 0" || fail "sessions unreadable: exit 0, got $rc"
expect "sessions unreadable: worktree kept" "$out" "kept: $w/SHP-21 — sessions unknown"
[ -d "$w/SHP-21" ] && ! has_branch feature/SHP-21 && pass "sessions unreadable: worktree there, branch gone" || fail "sessions unreadable: worktree there, branch gone"
expect "sessions unreadable: the error is shown" "$out" "sessions error: no sessions"

# One failed read of the sessions does not keep the worktree: the read is tried again
wt "$c" SHP-23 feature/SHP-23; push "$w/SHP-23"
: > "$FIX/fail-once"
out=$(CLAUDE_FAIL_ONCE="$FIX/fail-once" finish "$w/SHP-23" --id SHP-23 --base main); rc=$?
[ $rc -eq 0 ] && pass "sessions read fails once: exit 0" || fail "sessions read fails once: exit 0, got $rc"
expect "sessions read fails once: worktree removed" "$out" "removed: $w/SHP-23"

# A linked worktree of the session's own stays, detached
git -C "$c" worktree add -q -b feature/SHP-22 "$FIX/ship-wt" main; push "$FIX/ship-wt"; ticket "$FIX/ship-wt" SHP-22 feature/SHP-22
out=$(finish "$FIX/ship-wt" --id SHP-22 --base main); rc=$?
[ $rc -eq 0 ] && [ -d "$FIX/ship-wt" ] && ! grep -qE "^(removed|kept): $FIX/ship-wt( |$)" <<<"$out" && pass "own linked worktree: kept without a line" || { fail "own linked worktree: kept without a line"; echo "$out"; }
! has_branch feature/SHP-22 && [ ! -e "$FIX/ship-wt/.scratch" ] && [ -z "$(git -C "$FIX/ship-wt" branch --show-current)" ] \
  && pass "own linked worktree: branch and ticket files gone, detached" || fail "own linked worktree: branch and ticket files gone, detached"

# The branch was finished in the main checkout while a worktree of the id exists: that worktree stays
wt "$c" SHP-23 worktree-SHP-23
git -C "$c" checkout -q -b feature/SHP-23; push "$c"
out=$(finish "$c" --id SHP-23 --base main)
expect "branch finished elsewhere: the id's worktree is kept" "$out" "kept: $w/SHP-23 — feature/SHP-23 was not finished in it"
[ -d "$w/SHP-23" ] && pass "branch finished elsewhere: worktree still there" || fail "branch finished elsewhere: worktree still there"

# Without an id: only the branch is finished
git -C "$c" checkout -q -b tidy-up; commit "$c"; push "$c"
is "no ticket: branch deleted, back on the base" "$(finish "$c" --base main | grep -v '^kept: branch ')" "head: main
removed: branch tidy-up"

# Merged on send in the main checkout: the merge switched to the base and deleted the branch locally
# and on origin. The rest of the cleanup still runs.
git -C "$c" checkout -q -b feature/SHP-24; commit "$c"; push "$c"; ticket "$c" SHP-24 feature/SHP-24
git -C "$c" checkout -q main; git -C "$c" branch -q -D feature/SHP-24; git -C "$c" push -q origin --delete feature/SHP-24
origin_moves "$c" main; origin_moves "$c" develop
git -C "$c" branch claude/after-merge main
out=$(finish "$c" --branch feature/SHP-24 --id SHP-24 --base main --root "$c"); rc=$?
[ $rc -eq 0 ] && pass "merged, branch already left and deleted: exit 0" || { fail "merged, branch already left and deleted: exit 0, got $rc"; echo "$out"; }
expect "merged, branch already left and deleted: on the base" "$out" "head: main"
[ "$(git -C "$c" rev-parse HEAD)" = "$(git -C "$remote" rev-parse main)" ] && pass "merged, branch already left and deleted: base fast-forwarded to the merge" || fail "merged, branch already left and deleted: base fast-forwarded to the merge"
expect "merged, branch already left and deleted: ticket folder removed" "$out" "removed: $c/.scratch/SHP-24-some-work"
[ ! -e "$c/.scratch" ] && [ ! -e "$c/.handoffs/HANDOFF-SHP-24.md" ] && pass "merged, branch already left and deleted: ticket files gone" || fail "merged, branch already left and deleted: ticket files gone"
expect "merged, branch already left and deleted: stale session branch deleted" "$out" "removed: branch claude/after-merge"
expect "merged, branch already left and deleted: other base branch fast-forwarded" "$out" "updated: branch develop"
! grep -q 'branch feature/SHP-24' <<<"$out" && pass "merged, branch already left and deleted: no line for the branch" || fail "merged, branch already left and deleted: no line for the branch"

# The named branch is left but still there: it is checked like a checked-out one, then deleted
wt "$c" tmp26 feature/SHP-26; commit "$w/tmp26"; git -C "$c" worktree remove "$w/tmp26"
out=$(finish "$c" --branch feature/SHP-26 --base main); rc=$?
[ $rc -eq 3 ] && has_branch feature/SHP-26 && pass "left branch with an unpushed commit: exit 3, branch kept" || { fail "left branch with an unpushed commit: exit 3, branch kept"; echo "$out"; }
expect "left branch with an unpushed commit: stop line" "$out" "stop: feature/SHP-26 has commits that are not on origin"
git -C "$c" push -q origin feature/SHP-26
expect "left branch on origin: deleted" "$(finish "$c" --branch feature/SHP-26 --base main)" "removed: branch feature/SHP-26"
! has_branch feature/SHP-26 && pass "left branch on origin: gone" || fail "left branch on origin: gone"

# A named branch that this folder cannot finish
wt "$c" SHP-25 feature/SHP-25; push "$w/SHP-25"
out=$(finish "$c" --branch feature/SHP-25 --id SHP-25 --base main); rc=$?
[ $rc -eq 1 ] && pass "branch checked out in another worktree: exit 1" || fail "branch checked out in another worktree: exit 1, got $rc"
expect "branch checked out in another worktree: named" "$out" "error: feature/SHP-25 is checked out in $w/SHP-25: run finish there"
[ -d "$w/SHP-25" ] && has_branch feature/SHP-25 && pass "branch checked out in another worktree: nothing removed" || fail "branch checked out in another worktree: nothing removed"
git -C "$c" checkout -q -b other
out=$(finish "$c" --branch feature/gone --id SHP-25 --base main); rc=$?
[ $rc -eq 1 ] && pass "HEAD on a third branch: exit 1" || fail "HEAD on a third branch: exit 1, got $rc"
expect "HEAD on a third branch: named" "$out" "error: HEAD is on other, neither on feature/gone nor on main"
git -C "$c" checkout -q main; git -C "$c" branch -q -D other

wt "$c" det --detach
out=$(finish "$w/det" --base main); rc=$?
[ $rc -eq 1 ] && pass "detached HEAD, no branch named: exit 1" || fail "detached HEAD, no branch named: exit 1, got $rc"
expect "detached HEAD, no branch named: named" "$out" "error: HEAD is detached: name the branch to finish with --branch"
out=$(finish "$c" --base main); rc=$?
[ $rc -eq 1 ] && pass "on the base branch: exit 1" || fail "on the base branch: exit 1, got $rc"
expect "on the base branch: named" "$out" "error: main is the base branch: nothing to finish"
out=$(finish "$c" --id SHP-1); rc=$?
[ $rc -eq 1 ] && pass "no base: exit 1" || fail "no base: exit 1, got $rc"
expect "no base: named" "$out" "error: finish needs --base"

# Origin on another host: no PR lookup, so an unpushed commit always stops
new_checkout devops "$FIX/dev.azure.test"
c="$PROJECTS_ROOT/devops"; w="$c/.claude/worktrees"
wt "$c" 77 feature/77; commit "$w/77"
: > "$GH_LOG"
out=$(PATH="$FIX/failbin:$PATH" finish "$w/77" --id 77 --base main); rc=$?
[ $rc -eq 3 ] && pass "other host, unpushed commit: exit 3" || fail "other host, unpushed commit: exit 3, got $rc"
is "other host, unpushed commit: stop line without a lookup" "$out" "stop: feature/77 has commits that are not on origin"

done_testing

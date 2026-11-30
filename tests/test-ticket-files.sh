#!/usr/bin/env bash
# work/ticket-files.sh: finds a session's ticket (worktree first, then the main checkout, id from
# the branch, hand-cut branches, no git), reads and writes the ticket header, removes ticket files.
. "$(dirname "$0")/lib.sh"
TF="$REPO_DIR/skills/work/ticket-files.sh"
fixture_new
tf() { (cd "$1" && bash "$TF" "${@:2}" 2>&1); }
absent() { grep -q "^$2:" <<<"$1" && fail "$3: no $2 line" || pass "$3: no $2 line"; }
# ticket_md <root> <id> <slug> <branch> [base]: a ticket.md with a header and a handoff
ticket_md() {
  mkdir -p "$1/.scratch/$2-$3" "$1/.handoffs"
  { echo "# $2: Title of $2"; echo; echo "ref: acme/app#${2##*-}"; echo "branch: $4"
    [ -z "${5:-}" ] || echo "base: $5"
    echo "board: https://github.com/acme/app/issues/${2##*-}"; echo "Status: ready-for-agent"; echo; echo "## Summary"; echo; echo "branch: not a header line"
  } > "$1/.scratch/$2-$3/ticket.md"
  echo "handoff $2" > "$1/.handoffs/HANDOFF-$2.md"
}

fixture_repo "$FIX/app"
app="$FIX/app"
fixture_worktree "$app" SKL-5
wt="$app/.claude/worktrees/SKL-5"

# --- find: ticket files in the worktree, matched by the branch line ---
ticket_md "$wt" SKL-5 login-bug feature/SKL-5 main
out=$(tf "$wt" find); rc=$?
expect "worktree: id" "$out" "id: SKL-5"
expect "worktree: title" "$out" "title: Title of SKL-5"
expect "worktree: ref" "$out" "ref: acme/app#5"
expect "worktree: branch" "$out" "branch: feature/SKL-5"
expect "worktree: base" "$out" "base: main"
expect "worktree: board link" "$out" "board: https://github.com/acme/app/issues/5"
expect "worktree: root" "$out" "root: $wt"
expect "worktree: folder" "$out" "folder: $wt/.scratch/SKL-5-login-bug"
expect "worktree: ticket" "$out" "ticket: $wt/.scratch/SKL-5-login-bug/ticket.md"
expect "worktree: handoff" "$out" "handoff: $wt/.handoffs/HANDOFF-SKL-5.md"
[ $rc -eq 0 ] && pass "worktree: exit 0" || fail "worktree: exit 0 (got $rc)"
expect "a subfolder finds the same ticket" "$(tf "$wt" find | head -1)" "id: SKL-5"
mkdir -p "$wt/src" && expect "a subfolder of the worktree" "$(tf "$wt/src" find | head -1)" "id: SKL-5"

# The branch line decides, not the branch name: a ticket whose branch line differs is not the one
git -C "$wt" switch -q -c feature/other
out=$(tf "$wt" find)
expect "branch with no id and no ticket: no ticket" "$(head -1 <<<"$out")" "id: none"
grep -q '^reason: ' <<<"$out" && pass "no ticket: reason line" || fail "no ticket: reason line"
ticket_md "$wt" SKL-9 odd-name feature/other main
expect "a branch line beats the branch name" "$(tf "$wt" find | head -1)" "id: SKL-9"
git -C "$wt" switch -q feature/SKL-5

# --- find: no ticket.md names the branch, so the id in the branch name picks the folder ---
rm -rf "$wt/.scratch" "$wt/.handoffs"
ticket_md "$wt" SKL-5 login-bug none main
out=$(tf "$wt" find)
expect "id from the branch name: id" "$out" "id: SKL-5"
expect "id from the branch name: folder" "$out" "folder: $wt/.scratch/SKL-5-login-bug"
expect "id from the branch name: ticket header read as written" "$out" "branch: none"

# A dashboard-made worktree is still on worktree-<id>
git -C "$wt" switch -q -c worktree-SKL-5
expect "worktree-<id> branch: id" "$(tf "$wt" find | head -1)" "id: SKL-5"
git -C "$wt" switch -q feature/SKL-5
git -C "$wt" branch -q -D worktree-SKL-5

# A branch id with no folder prints the id alone
rm -rf "$wt/.scratch" "$wt/.handoffs"
out=$(tf "$wt" find)
expect "id without folder: id" "$out" "id: SKL-5"
absent "$out" folder "id without folder"
absent "$out" ticket "id without folder"
absent "$out" root "id without folder"

# --- find: the main checkout's ticket files, when the worktree holds none ---
ticket_md "$app" SKL-5 login-bug none main
out=$(tf "$wt" find)
expect "main checkout fallback: folder" "$out" "folder: $app/.scratch/SKL-5-login-bug"
expect "main checkout fallback: root" "$out" "root: $app"
expect "main checkout fallback: handoff" "$out" "handoff: $app/.handoffs/HANDOFF-SKL-5.md"
# the worktree's own files win over the main checkout's
ticket_md "$wt" SKL-5 worktree-copy feature/SKL-5 main
expect "worktree first: folder" "$(tf "$wt" find | grep '^folder:')" "folder: $wt/.scratch/SKL-5-worktree-copy"
rm -rf "$wt/.scratch" "$wt/.handoffs" "$app/.scratch" "$app/.handoffs"

# a ticket.md in the main checkout whose branch line names the current branch (Jira-style, started there)
ticket_md "$app" SKL-5 jira-style feature/SKL-5 main
out=$(tf "$wt" find)
expect "main checkout, branch line: folder" "$out" "folder: $app/.scratch/SKL-5-jira-style"
expect "main checkout, branch line: root" "$out" "root: $app"
rm -rf "$app/.scratch" "$app/.handoffs"

# a ticket.md with an unreadable title line is an error, whichever rule reaches it
ticket_md "$wt" SKL-5 broken feature/SKL-5 main
printf 'no title line\nbranch: feature/SKL-5\n' > "$wt/.scratch/SKL-5-broken/ticket.md"
out=$(tf "$wt" find); rc=$?
grep -q "^error: the first line of .* is not '# <id>: <title>'" <<<"$out" && [ $rc -eq 1 ] && pass "find: unreadable title line is an error, exit 1" || { fail "find: unreadable title line"; echo "$out"; }
out=$(tf "$wt" find SKL-5); rc=$?
grep -q '^error: the first line' <<<"$out" && [ $rc -eq 1 ] && pass "find <id>: unreadable title line is an error, exit 1" || fail "find <id>: unreadable title line"
rm -rf "$wt/.scratch" "$wt/.handoffs"

# an id with a glob or slash is refused by find too
out=$(tf "$wt" find 'SKL-*'); rc=$?
grep -q '^error: id ' <<<"$out" && [ $rc -eq 1 ] && pass "find: a glob id is refused" || fail "find: a glob id is refused"

# --- find: hand-cut branches ---
git -C "$app" switch -q -c hotfix/ACM-12-quick
mkdir -p "$app/.scratch/ACM-12-quick-fix"
expect "hand-cut branch with a key id anywhere in its name" "$(tf "$app" find | head -1)" "id: ACM-12"
expect "hand-cut branch: folder" "$(tf "$app" find | grep '^folder:')" "folder: $app/.scratch/ACM-12-quick-fix"
absent "$(tf "$app" find)" ref "folder without ticket.md"
git -C "$app" switch -q -c bugfix/34
expect "trailing digits after a slash are the id" "$(tf "$app" find | head -1)" "id: 34"
git -C "$app" switch -q -c feature/login-page
expect "a branch name without id has no ticket" "$(tf "$app" find | head -1)" "id: none"
git -C "$app" switch -q -c "feature/v2"
expect "a digit inside a word is no id" "$(tf "$app" find | head -1)" "id: none"
rm -rf "$app/.scratch"

# --- find <id> ---
ticket_md "$wt" SKL-7 other-ticket feature/SKL-7 main
out=$(tf "$wt" find SKL-7)
expect "id argument: id" "$out" "id: SKL-7"
expect "id argument: ticket" "$out" "ticket: $wt/.scratch/SKL-7-other-ticket/ticket.md"
expect "id argument that has no folder: the id alone" "$(tf "$wt" find SKL-70)" "id: SKL-70"
ticket_md "$wt" SKL-70 seventy feature/SKL-70 main
expect "an id is not a prefix of a longer id" "$(tf "$wt" find SKL-7 | grep '^folder:')" "folder: $wt/.scratch/SKL-7-other-ticket"
rm -rf "$wt/.scratch" "$wt/.handoffs"

# --- find without git ---
mkdir -p "$FIX/plain"
plain="$FIX/plain"
out=$(tf "$plain" find); rc=$?
expect "no git, no files: no ticket" "$(head -1 <<<"$out")" "id: none"
[ $rc -eq 0 ] && pass "no git, no files: exit 0" || fail "no git, no files: exit 0 (got $rc)"
ticket_md "$plain" 21 write-intro none
out=$(tf "$plain" find)
expect "no git, one ticket: id" "$out" "id: 21"
expect "no git, one ticket: root" "$out" "root: $plain"
mkdir -p "$plain/.scratch/22-later" && printf '# 22: Later\n\nref: acme/app#22\nboard: x\n' > "$plain/.scratch/22-later/ticket.md"
out=$(tf "$plain" find); rc=$?
expect "no git, two tickets: first candidate" "$out" "candidate: 21"
expect "no git, two tickets: second candidate" "$out" "candidate: 22"
[ $rc -eq 3 ] && pass "no git, two tickets: exit 3" || fail "no git, two tickets: exit 3 (got $rc)"
expect "no git, id argument picks one" "$(tf "$plain" find 22 | head -1)" "id: 22"
ticket_md "$plain" 23 branched feature/23 main
expect "no git: a ticket with a branch is no candidate" "$(tf "$plain" find | grep -c candidate)" "2"
rm -rf "$plain/.scratch" "$plain/.handoffs"

# --- read ---
t="$FIX/t.md"
printf '# SKL-5: Title: with a colon\n\nref: acme/app#5\nbranch: feature/SKL-5\nbase: develop\nboard: https://x.test/5\nType: bug\n\n## Summary\n\nref: ignored\n' > "$t"
out=$(tf "$FIX" read "$t"); rc=$?
expect "read: id" "$out" "id: SKL-5"
expect "read: title keeps its colon" "$out" "title: Title: with a colon"
expect "read: ref" "$out" "ref: acme/app#5"
expect "read: branch" "$out" "branch: feature/SKL-5"
expect "read: base" "$out" "base: develop"
expect "read: board" "$out" "board: https://x.test/5"
expect "read: lines below the first heading are not the header" "$(grep -c '^ref:' <<<"$out")" "1"
[ $rc -eq 0 ] && pass "read: exit 0" || fail "read: exit 0"
printf '# no id here\n' > "$t"
out=$(tf "$FIX" read "$t"); rc=$?
grep -q "^error: the first line of .* is not '# <id>: <title>'" <<<"$out" && [ $rc -eq 1 ] && pass "read: title line without id is an error" || { fail "read: title line without id"; echo "$out"; }
out=$(tf "$FIX" read "$FIX/missing.md"); rc=$?
grep -q '^error: ticket file .* not found' <<<"$out" && [ $rc -eq 1 ] && pass "read: missing file is an error" || fail "read: missing file"
printf '# 5: T\n\nref: r\nboard: b\n' > "$t"
absent "$(tf "$FIX" read "$t")" branch "read: header without a branch line"

# --- write ---
w="$FIX/w"; mkdir -p "$w"
out=$(tf "$w" write --id SKL-3 --slug export-csv --title "Export: as CSV" --ref acme/app#3 --board https://github.com/acme/app/issues/3 --branch feature/SKL-3 --base main --root "$w"); rc=$?
expect "write: folder" "$out" "folder: $w/.scratch/SKL-3-export-csv"
expect "write: ticket" "$out" "ticket: $w/.scratch/SKL-3-export-csv/ticket.md"
expect "write: root" "$out" "root: $w"
expect "write: file holds only the header" "$(cat "$w/.scratch/SKL-3-export-csv/ticket.md")" "$(printf '# SKL-3: Export: as CSV\n\nref: acme/app#3\nbranch: feature/SKL-3\nbase: main\nboard: https://github.com/acme/app/issues/3')"
[ $rc -eq 0 ] && pass "write: exit 0" || fail "write: exit 0"
expect "what write wrote reads back" "$(tf "$w" read "$w/.scratch/SKL-3-export-csv/ticket.md" | tr '\n' '|')" "id: SKL-3|title: Export: as CSV|ref: acme/app#3|branch: feature/SKL-3|base: main|board: https://github.com/acme/app/issues/3|"
printf '\nType: bug\nStatus: ready-for-agent\n\n## Summary\n\nBody text.\n' >> "$w/.scratch/SKL-3-export-csv/ticket.md"
out=$(tf "$w" write --id SKL-3 --slug other-slug --title "Export CSV" --ref acme/app#3 --board https://b.test/3 --branch feature/SKL-3 --root "$w")
expect "write: an existing folder is reused" "$out" "folder: $w/.scratch/SKL-3-export-csv"
expect "write: a rewrite replaces the header and keeps the body" "$(cat "$w/.scratch/SKL-3-export-csv/ticket.md")" "$(printf '# SKL-3: Export CSV\n\nref: acme/app#3\nbranch: feature/SKL-3\nboard: https://b.test/3\n\nType: bug\nStatus: ready-for-agent\n\n## Summary\n\nBody text.')"
tf "$w" write --id 8 --slug no-git --title "No git" --ref r --board b --root "$w" >/dev/null
out=$(tf "$w" read "$w/.scratch/8-no-git/ticket.md")
expect "write: no branch given writes none" "$out" "branch: none"
absent "$out" base "write: no base given"
out=$(tf "$w" write --id 9 --slug x --title T --ref r); rc=$?
grep -q '^error: write needs' <<<"$out" && [ $rc -eq 1 ] && pass "write: missing option is an error" || fail "write: missing option"
out=$(tf "$w" write --id ../9 --slug x --title T --ref r --board b); rc=$?
grep -q '^error: id ' <<<"$out" && [ $rc -eq 1 ] && [ ! -e "$w/../9" ] && pass "write: an id with a slash is refused" || fail "write: id with a slash"
# write defaults to the worktree of the current folder
out=$(tf "$wt" write --id SKL-5 --slug login-bug --title T --ref r --board b --branch feature/SKL-5 --base main)
expect "write: default root is the worktree" "$out" "root: $wt"

# --- remove ---
rm -rf "$wt/.scratch" "$wt/.handoffs"
ticket_md "$wt" SKL-5 login-bug feature/SKL-5 main
ticket_md "$wt" SKL-6 keep-me feature/SKL-6 main
touch "$wt/.scratch/SKL-5-login-bug/extra.md"
out=$(tf "$wt" remove SKL-5)
expect "remove: the folder" "$out" "removed: $wt/.scratch/SKL-5-login-bug"
expect "remove: the handoff" "$out" "removed: $wt/.handoffs/HANDOFF-SKL-5.md"
[ ! -e "$wt/.scratch/SKL-5-login-bug" ] && [ ! -e "$wt/.handoffs/HANDOFF-SKL-5.md" ] && pass "remove: both gone" || fail "remove: both gone"
[ -f "$wt/.scratch/SKL-6-keep-me/ticket.md" ] && [ -f "$wt/.handoffs/HANDOFF-SKL-6.md" ] && pass "remove: another ticket's files stay" || fail "remove: another ticket's files stay"
out=$(tf "$wt" remove SKL-6)
expect "remove: an emptied .scratch goes" "$out" "removed: $wt/.scratch"
expect "remove: an emptied .handoffs goes" "$out" "removed: $wt/.handoffs"
[ ! -e "$wt/.scratch" ] && [ ! -e "$wt/.handoffs" ] && pass "remove: empty folders gone" || fail "remove: empty folders gone"
expect "remove: nothing to remove" "$(tf "$wt" remove SKL-6)" "removed: none"
# a ticket whose files are in the main checkout is removed from there, from the worktree
ticket_md "$app" SKL-5 login-bug none main
touch "$app/keep"
out=$(tf "$wt" remove SKL-5)
expect "remove: the main checkout's files, found from the worktree" "$out" "removed: $app/.scratch/SKL-5-login-bug"
[ -f "$app/keep" ] && pass "remove: nothing else touched" || fail "remove: nothing else touched"
# an explicit root
ticket_md "$w" SKL-3 x none
out=$(tf "$wt" remove SKL-3 --root "$w")
expect "remove: explicit root" "$out" "removed: $w/.scratch/SKL-3-export-csv"
# the id is not a glob
mkdir -p "$w/.scratch/SKL-3-a" "$w/.scratch/SKL-30-b"
tf "$w" remove "SKL-3*" 2>&1 | grep -q '^error: id ' && pass "remove: a glob is refused" || fail "remove: a glob is refused"
tf "$w" remove SKL-3 >/dev/null
[ -d "$w/.scratch/SKL-30-b" ] && pass "remove: SKL-3 leaves SKL-30" || fail "remove: SKL-3 leaves SKL-30"

# a title with quotes, a dollar sign, a backtick and an apostrophe survives write and read
tf "$w" write --id 11 --slug quotes --title 'Say "hi" $HOME `x` it'\''s' --ref r --board b --root "$w" >/dev/null
expect "write then read: special characters in the title" "$(tf "$w" read "$w/.scratch/11-quotes/ticket.md" | sed -n 2p)" 'title: Say "hi" $HOME `x` it'\''s'

# a root with glob characters in its name stays literal
g="$FIX/pro[j]ect*"; mkdir -p "$g"
ticket_md "$g" SKL-4 globbed none
mkdir -p "$FIX/projectx/.scratch/SKL-4-decoy"
out=$(tf "$g" remove SKL-4)
expect "remove: root with glob characters, folder" "$out" "removed: $g/.scratch/SKL-4-globbed"
expect "remove: root with glob characters, handoff" "$out" "removed: $g/.handoffs/HANDOFF-SKL-4.md"
[ -d "$FIX/projectx/.scratch/SKL-4-decoy" ] && pass "remove: a root pattern does not reach another folder" || fail "remove: a root pattern does not reach another folder"
ticket_md "$g" SKL-4 globbed none
expect "remove: root with glob characters, explicit --root" "$(tf "$wt" remove SKL-4 --root "$g" | head -1)" "removed: $g/.scratch/SKL-4-globbed"

# --- other ---
grep -q '^error: unknown subcommand' <<<"$(tf "$FIX" nope)" && pass "unknown subcommand: error" || fail "unknown subcommand: error"
done_testing

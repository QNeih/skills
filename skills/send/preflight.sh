#!/usr/bin/env bash
# Decides /send's mode and prints the facts its steps read. Run it in the folder the send works
# in: the ticket worktree, the main checkout, or the project folder without git. No arguments.
# The host comes from project.sh and the ticket from ticket-files.sh, the scripts beside this one.
#
# Lines, in this order; `mode:` is always the last:
#   host: <host>                the origin's host, as project.sh reads it
#   branch: <branch>            the checked-out branch
#   base: <base>                the ticket header's `base:`. Without one: main or master
#                               (whichever origin has) for a hotfix/ branch, else develop when
#                               origin has it, else main or master
#   run-file: unchanged | restored | edited
#                               `.claude/launch.json` against the index. restored: its lines
#                               differed only in numbers (a dev server's port moved for this
#                               session, as /start-project writes it), and the script put the file
#                               back. edited: it differs in more, and stays as it is
#   staged: <path>              one per path with staged hunks
#   changes: <n>                the change set: `git status --porcelain --untracked-files=all`
#   change: <status line>       without the paths under .scratch/ and .handoffs/, one line each
#   commits: <n>                the branch commits: what HEAD has and origin/<base> lacks,
#   commit: <short sha> <subject>   pushed or not, one line each
#   mode: <mode>
# Modes:
#   no-git      the folder is no git checkout; printed alone
#   close       a ticket, and neither a change nor a branch commit
#   nothing     no ticket, and neither a change nor a branch commit
#   pr          something to send, and the host takes a PR (project.sh's `pr: yes`)
#   push-only   something to send, and the host takes none
# A ticket is an id from `ticket-files.sh find`, with ticket files or from the branch name alone.
# The script fetches origin first, so base and branch commits are read from fresh refs.
# Exit: 0; 1 with a last line `error: <cause>` (no origin, detached HEAD, a failed fetch, no base
# on origin, or an error of ticket-files.sh).
set -u
here=$(cd "$(dirname "$0")" && pwd)

fail() { echo "error: $1"; exit 1; }
# first <output>: its `fatal:` or `error:` line, else its first line
first() { local l; l=$(grep -m1 -E '^(fatal|error): ' <<<"$1") || l=$(head -1 <<<"$1"); echo "${l:-no message}"; }
on_origin() { git rev-parse -q --verify "refs/remotes/origin/$1" >/dev/null; }
main_or_master() { if on_origin main; then echo main; elif on_origin master; then echo master; fi; }
# line <key> <lines>: the value of the first `<key>: ` line
line() { sed -n "s/^$1: //p" <<<"$2" | head -1; }
# count <lines>: how many lines, 0 for none
count() { if [ -z "$1" ]; then echo 0; else wc -l <<<"$1" | tr -d ' '; fi; }
# numbers masked, so two texts that differ only in numbers read the same
mask() { sed 's/[0-9][0-9]*/N/g'; }

top=$(git rev-parse --show-toplevel 2>/dev/null) || { echo "mode: no-git"; exit 0; }
cd "$top" || fail "cannot enter $top"

lookup=$(bash "$here/project.sh")
host=$(line host "$lookup")
[ -n "$host" ] || fail "no origin to push to"
branch=$(git branch --show-current)
[ -n "$branch" ] || fail "HEAD is detached: check out the branch to send"
found=$(bash "$here/ticket-files.sh" find) || { grep -m1 '^error: ' <<<"$found" || echo "error: ticket-files.sh find failed"; exit 1; }
id=$(line id "$found")
echo "host: $host"
echo "branch: $branch"

err=$(git fetch -q origin 2>&1) || fail "fetch failed: $(first "$err")"
base=$(line base "$found")
if [ -z "$base" ]; then
  case $branch in
    hotfix/*) base=$(main_or_master) ;;
    *) if on_origin develop; then base=develop; else base=$(main_or_master); fi ;;
  esac
  [ -n "$base" ] || fail "origin has none of develop, main and master: no base for $branch"
fi
on_origin "$base" || fail "origin has no branch $base, the base of $branch"
echo "base: $base"

run_file=.claude/launch.json
state=unchanged
if ! git diff --quiet -- "$run_file"; then
  if [ -f "$run_file" ] && cmp -s <(git show ":$run_file" | mask) <(mask < "$run_file"); then
    err=$(git restore -- "$run_file" 2>&1) || fail "could not restore $run_file: $(first "$err")"
    state=restored
  else
    state=edited
  fi
fi
echo "run-file: $state"

staged=$(git diff --cached --name-only)
[ -z "$staged" ] || sed 's/^/staged: /' <<<"$staged"

# A status line is two status letters, a space and the path, quoted when it holds special characters
changes=$(git status --porcelain --untracked-files=all |
  awk '{ p = substr($0, 4); sub(/^"/, "", p) } p !~ /^\.(scratch|handoffs)\//')
echo "changes: $(count "$changes")"
[ -z "$changes" ] || sed 's/^/change: /' <<<"$changes"
commits=$(git log --format='%h %s' "origin/$base..HEAD")
echo "commits: $(count "$commits")"
[ -z "$commits" ] || sed 's/^/commit: /' <<<"$commits"

if [ -z "$changes" ] && [ -z "$commits" ]; then
  if [ -n "$id" ] && [ "$id" != none ]; then echo "mode: close"; else echo "mode: nothing"; fi
elif [ "$(line pr "$lookup")" = yes ]; then echo "mode: pr"
else echo "mode: push-only"; fi

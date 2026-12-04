#!/usr/bin/env bash
# The one owner of a ticket worktree's life: makes sure it exists on the ticket's branch, finishes
# it when the ticket ships or closes, and prunes the project's finished worktrees.
#   worktree.sh ensure --id <id> --branch <branch> --base <base>
#   worktree.sh finish --base <base> [--branch <branch>] [--id <id>] [--root <folder>] [--close]
#   worktree.sh prune [--dry-run]
# The **ticket worktree** of <id> is `<main checkout>/.claude/worktrees/<id>`. ensure and finish
# run every git command in the folder they work in, so a session started in a worktree never
# reaches into the main checkout; only the removal of a worktree runs from the main checkout.
#
# Two rules are written once here and used by all three:
# - Commits are safe (a) when every one of them is on an `origin` ref (`unpushed`), or (b) when
#   the branch tip is the head commit of a merged PR (`merged_pr`, looked up with gh, only when
#   origin's URL is on github.com).
# - A session holds a worktree when its cwd, as `claude agents --json --all` lists it, is the
#   worktree or a folder in it (`session_ids`).
#
# ensure: run from the folder the session works in.
#   - the ticket worktree, or another linked worktree of the session's own: it stays there
#   - the main checkout: the ticket worktree is added when missing, and the work happens in it
#   - another ticket's worktree: stop
#   Then, in that worktree: a branch that exists is checked out, the local one or else origin's
#   (an earlier finish leaves it there while its PR is open); a new one is cut from `origin/<base>`
#   (else the local <base>). A left `worktree-<id>` branch is deleted when its commits are on
#   <branch> or safe by (a); with an origin the branch is pushed and tracks origin's.
#   Lines, in order:
#     created: <path>                               the ticket worktree was added
#     created: branch <branch> from <start point> | reused: branch <branch>
#     removed: branch worktree-<id> | kept: branch worktree-<id> — <reason>
#     pushed: <branch>
#     worktree: <path>                              last line: where the ticket's work happens
#   Stops: no start point, another ticket's worktree, a modified tracked file (one
#   `uncommitted: <status line>` each).
#
# finish: run in the worktree the ticket's branch was worked in, after its PR is open or merged,
#   or on a close. <branch> defaults to the checked-out branch. Naming it lets finish run when it
#   is already left (HEAD on <base> or detached) and maybe deleted, as a merge on send or an
#   earlier run leaves it: what is done already is skipped. Stops unless the commits of a branch
#   that still exists are safe by (a) or (b). Then:
#   leaves the branch (a linked worktree detaches at `origin/<base>`; the main checkout switches to
#   <base> and fast-forwards it), deletes it (with --close on origin too), deletes the session
#   branches (`claude/*`, `worktree-*`) that no worktree has checked out and that are safe by (a),
#   fast-forwards each of main, master and develop that no worktree has checked out, removes the
#   ticket files of <id> (`ticket-files.sh remove <id> [--root <folder>]`, the script beside this
#   one, whose `removed:` lines are passed on), and removes the ticket worktree when it ran in it.
#   Lines:
#     head: <base> | head: detached at origin/<base>
#     removed: branch <name> | kept: branch <name> — <reason> | updated: branch <name>
#     removed: <path>
#     claude rm <session id> — <path>   a background session works in the ticket worktree, which
#                                       cannot remove its own folder: that command removes both
#     uncommitted: <status line>        a file left in the ticket worktree; git and `claude rm`
#                                       refuse to remove it while the file exists
#     kept: <path> — <reason>           `sessions unknown` when `claude agents` can't be read after 3 tries;
#                                       a `sessions error: <msg>` line follows (as in prune)
#   Stops: commits that are not safe (nothing changed yet), a file left in the ticket worktree
#   that no session holds.
#
# prune [--dry-run]: removes the project's finished worktrees and their local branches; lists every
#   other one. --dry-run fetches and prints the same lines, and removes nothing. Run from inside
#   the project (main checkout, a worktree or a subfolder). Which worktree is a **finished
#   worktree** is defined in the skills repo's GLOSSARY.md; `verdict` applies that rule. A ticket
#   branch is hotfix/*, bugfix/* or feature/*.
#   Always kept: the main checkout (never listed), the worktree this script runs in, a locked
#   worktree, and a worktree a session holds.
#   One line per linked worktree:
#     removed: <path>
#     kept: <path> — <reason>
#     claude rm <id> — <path>      finished, but session <id> works in it: that command removes both
#   When `claude agents` can't be read after 3 tries, finished worktrees are kept, since any could
#   hold a session, and one last line follows the list:
#     sessions error: <msg>        the last try's first stderr line, `exit <code>, no message`, or
#                                  `not a JSON list`
#   A lookup that fails is the keep reason: `fetch failed: <msg>` (only where the worktree would be
#   finished by its commits on origin alone) and `PR lookup failed: <msg>`.
#
# Exit: 0; 1 with an `error: <cause>` line, or when a removal failed (its `kept:` line says why);
# 3 with a last line `stop: <reason>`, for Quinn to decide.
set -u
here=$(cd "$(dirname "$0")" && pwd)
rc=0
why=

fail() { echo "error: $1"; exit 1; }
stop() { echo "stop: $1"; exit 3; }
# first <output>: its `fatal:` or `error:` line, else its first line
first() { local l; l=$(grep -m1 -E '^(fatal|error): ' <<<"$1") || l=$(head -1 <<<"$1"); echo "${l:-no message}"; }
# shell_path <path>: a path git printed, in the form pwd prints (git for Windows prints C:/...)
shell_path() { if command -v cygpath >/dev/null 2>&1; then cygpath -u "$1"; else printf '%s\n' "$1"; fi; }

# layout: sets dir (the main checkout), top (the worktree this runs in), origin=1 when there is
# an origin and github=1 when it is on github.com (https, ssh and scp-like URLs)
layout() {
  local common url
  common=$(git rev-parse --path-format=absolute --git-common-dir 2>/dev/null) || fail "$PWD is not in a git checkout"
  dir=$(cd "$(dirname "$common")" && pwd -P)
  top=$(cd "$(git rev-parse --show-toplevel)" && pwd -P)
  origin=0; github=0
  url=$(git remote get-url origin 2>/dev/null) && origin=1
  case ${url:-} in *github.com[:/]*) github=1 ;; esac
  errf=$(mktemp); trap 'rm -f "$errf"' EXIT
}

has_branch() { git rev-parse -q --verify "refs/heads/$1" >/dev/null; }
on_origin() { git rev-parse -q --verify "refs/remotes/origin/$1" >/dev/null; }
# branch_worktree <branch>: the worktree that has the branch checked out; nothing when none has
branch_worktree() {
  git worktree list --porcelain | awk -v b="branch refs/heads/$1" '/^worktree / { p = substr($0, 10) } $0 == b { print p; exit }' |
    while IFS= read -r p; do shell_path "$p"; done
}

# unpushed <rev> [<ref>…]: a commit of <rev> that is on no origin ref and on none of the refs;
# nothing when every commit is. Reads the current folder's repo.
unpushed() { local rev=$1; shift; git rev-list -1 "$rev" --not "$@" --remotes=origin 2>/dev/null; }

# merged_pr <branch> <tip>: succeeds when <tip> is the head commit of a merged PR of <branch>.
# Else `why` says what the lookup found beyond "no such PR", empty when nothing.
merged_pr() {
  local prs
  why=
  if prs=$(cd "$dir" && gh pr list --head "$1" --state merged --json headRefOid 2>"$errf") &&
     jq -e 'type == "array"' <<<"$prs" >/dev/null 2>&1; then
    [ "$(jq --arg tip "$2" 'any(.[]; .headRefOid == $tip)' <<<"$prs")" != true ] || return 0
    [ "$(jq 'length' <<<"$prs")" -eq 0 ] || why="commits after the merged PR"
  else
    why="PR lookup failed: $(head -1 "$errf" | grep . || echo "unreadable answer")"
  fi
  return 1
}

# read_sessions: the project's sessions as `<id> TAB <kind> TAB <cwd>` lines in `sessions`;
# sessions_ok=0 when they can't be read. A background session has no claude on its PATH.
read_sessions() {
  local claude raw try code errfile
  claude=$(bash "$here/find-claude.sh")
  sessions_ok=0; sessions=; sessions_err=
  errfile=$(mktemp)
  # A failed read is tried again, up to 3 times; `sessions_err` keeps the last failure's cause.
  for try in 1 2 3; do
    raw=$(cd "$dir" && "$claude" agents --json --all --cwd "$dir" 2>"$errfile"); code=$?
    if [ "$code" -eq 0 ] && jq -e 'type == "array"' <<<"$raw" >/dev/null 2>&1; then
      sessions_ok=1; sessions=$(jq -r '.[] | "\(.id)\t\(.kind // "")\t\(.cwd)"' <<<"$raw")
      break
    fi
    sessions_err=$(head -1 "$errfile")
    if [ -z "$sessions_err" ]; then
      if [ "$code" -ne 0 ]; then sessions_err="exit $code, no message"; else sessions_err="not a JSON list"; fi
    fi
    [ "$try" -eq 3 ] || sleep 1
  done
  rm -f "$errfile"
}
# session_ids <path> [<kind>]: ids of the sessions (of that kind) that hold the worktree
session_ids() {
  [ -n "$sessions" ] || return 0
  awk -F'\t' -v p="$1" -v k="${2:-}" '(k == "" || $2 == k) && ($3 == p || index($3, p "/") == 1) { print $1 }' <<<"$sessions"
}

cmd_ensure() {
  local id= branch= base= wt work err start cur dirty have=
  while [ $# -gt 0 ]; do
    [ $# -ge 2 ] || fail "$1 needs a value"
    case $1 in --id) id=$2 ;; --branch) branch=$2 ;; --base) base=$2 ;; *) fail "unknown argument $1" ;; esac
    shift 2
  done
  [ -n "$id" ] && [ -n "$branch" ] && [ -n "$base" ] || fail "ensure needs --id, --branch and --base"
  [[ $id =~ ^[A-Za-z0-9-]+$ ]] || fail "id $id holds characters other than letters, digits and hyphens"
  layout
  wt="$dir/.claude/worktrees/$id"
  case $top in
    "$wt") work=$top ;;
    "$dir/.claude/worktrees/"*) stop "this session works in another ticket's worktree ($top): start $id in its own session" ;;
    "$dir") work=$wt ;;
    *) work=$top ;;
  esac
  if [ "$origin" -eq 1 ]; then err=$(git fetch -q origin 2>&1) || fail "fetch failed: $(first "$err")"; fi
  if on_origin "$base"; then start="origin/$base"
  elif has_branch "$base"; then start=$base
  else stop "neither origin/$base nor $base exists: no start point for $branch"; fi

  # Where the branch exists already: local, or on origin only, where an earlier finish left it for its open PR
  if has_branch "$branch"; then have=local; elif on_origin "$branch"; then have=origin; fi
  # took_branch: the line for the branch the worktree is now on
  took_branch() { [ -n "$have" ] && echo "reused: branch $branch" || echo "created: branch $branch from $start"; }

  # Only the ticket worktree can be missing, and only the main checkout adds it
  if [ ! -e "$work" ]; then
    case $have in
      local) err=$(git worktree add -q "$work" "$branch" 2>&1) ;;
      origin) err=$(git worktree add -q --track -b "$branch" "$work" "origin/$branch" 2>&1) ;;
      *) err=$(git worktree add -q --no-track -b "$branch" "$work" "$start" 2>&1) ;;
    esac || fail "could not add $work: $(first "$err")"
    echo "created: $work"; took_branch
  fi
  cd "$work" 2>/dev/null || fail "cannot enter $work"
  # A plain folder inside the main checkout would pass every git command on to the main checkout
  [ "$(cd "$(git rev-parse --show-toplevel 2>/dev/null)" && pwd -P)" = "$work" ] || fail "$work exists but is no worktree of $dir"

  dirty=$(git status --porcelain --untracked-files=no)
  if [ -n "$dirty" ]; then
    sed 's/^/uncommitted: /' <<<"$dirty"
    stop "$work has uncommitted changes: stash, commit or discard them"
  fi
  cur=$(git branch --show-current)
  if [ "$cur" != "$branch" ]; then
    case $have in
      local) err=$(git checkout -q "$branch" 2>&1) ;;
      origin) err=$(git checkout -q --track -b "$branch" "origin/$branch" 2>&1) ;;
      *) err=$(git checkout -q --no-track -b "$branch" "$start" 2>&1) ;;
    esac || fail "could not check out $branch: $(first "$err")"
    took_branch
    # The branch a dashboard-made worktree starts on
    if [ "$cur" = "worktree-$id" ]; then
      if [ -n "$(unpushed "$cur" "$branch")" ]; then echo "kept: branch $cur — commits on neither $branch nor origin"
      elif err=$(git branch -q -D "$cur" 2>&1); then echo "removed: branch $cur"
      else echo "kept: branch $cur — could not delete: $(first "$err")"; rc=1; fi
    fi
  fi
  if [ "$origin" -eq 1 ]; then
    err=$(git push -q -u origin HEAD 2>&1) || fail "push failed: $(first "$err")"
    echo "pushed: $branch"
  fi
  echo "worktree: $work"
  exit $rc
}

cmd_finish() {
  local id= base= branch= root= close=0 cur tip err wt name path dirty ids sid
  while [ $# -gt 0 ]; do
    case $1 in
      --close) close=1; shift; continue ;;
      --id|--base|--branch|--root) [ $# -ge 2 ] || fail "$1 needs a value" ;;
      *) fail "unknown argument $1" ;;
    esac
    case $1 in --id) id=$2 ;; --base) base=$2 ;; --branch) branch=$2 ;; --root) root=$2 ;; esac
    shift 2
  done
  [ -n "$base" ] || fail "finish needs --base"
  [ -z "$id" ] || [[ $id =~ ^[A-Za-z0-9-]+$ ]] || fail "id $id holds characters other than letters, digits and hyphens"
  layout
  cur=$(git branch --show-current)
  [ -n "$branch" ] || branch=$cur
  [ -n "$branch" ] || fail "HEAD is detached: name the branch to finish with --branch"
  [ "$branch" != "$base" ] || fail "$branch is the base branch: nothing to finish"
  # A named branch may be left already, by a merge on send or an earlier run: HEAD is then on the base or detached
  if [ "$cur" != "$branch" ]; then
    [ -z "$cur" ] || [ "$cur" = "$base" ] || fail "HEAD is on $cur, neither on $branch nor on $base"
    path=$(branch_worktree "$branch")
    [ -z "$path" ] || fail "$branch is checked out in $path: run finish there"
  fi
  if [ "$origin" -eq 1 ]; then err=$(git fetch -q --prune origin 2>&1) || fail "fetch failed: $(first "$err")"; fi

  # Nothing is deleted before the branch's commits are safe; a branch already deleted has none to check
  if has_branch "$branch" && [ -n "$(unpushed "refs/heads/$branch")" ]; then
    tip=$(git rev-parse "refs/heads/$branch")
    { [ "$github" -eq 1 ] && merged_pr "$branch" "$tip"; } ||
      stop "$branch has commits that are not on origin${why:+ ($why)}"
  fi

  # Leave the branch. The base is usually checked out in the main checkout, so a linked worktree detaches.
  if [ "$cur" = "$branch" ]; then
    if [ "$top" != "$dir" ]; then
      err=$(git switch -q --detach "origin/$base" 2>&1) || fail "could not leave $branch: $(first "$err")"
      echo "head: detached at origin/$base"
    else
      err=$(git switch -q "$base" 2>&1) || fail "could not leave $branch: $(first "$err")"
      cur=$base
    fi
  fi
  if [ "$cur" = "$base" ]; then
    echo "head: $base"
    ! on_origin "$base" || git merge -q --ff-only "origin/$base" >/dev/null 2>&1 ||
      echo "kept: branch $base — not a fast-forward of origin/$base"
  fi

  # -D: an open PR's commits are on origin/<branch>, not on the base
  if has_branch "$branch"; then
    err=$(git branch -q -D "$branch" 2>&1) || fail "could not delete branch $branch: $(first "$err")"
    echo "removed: branch $branch"
  fi
  if [ "$close" -eq 1 ] && on_origin "$branch"; then
    if err=$(git push -q origin --delete "$branch" 2>&1); then echo "removed: branch origin/$branch"
    else echo "kept: branch origin/$branch — could not delete: $(first "$err")"; rc=1; fi
  fi

  # Session branches whose worktree is gone
  while IFS= read -r name; do
    name=${name#refs/heads/}
    case $name in claude/*|worktree-*) ;; *) continue ;; esac
    path=$(branch_worktree "$name")
    if [ -n "$path" ]; then echo "kept: branch $name — checked out in $path"
    elif [ -n "$(unpushed "$name")" ]; then echo "kept: branch $name — commits not on origin"
    elif err=$(git branch -q -D "$name" 2>&1); then echo "removed: branch $name"
    else echo "kept: branch $name — could not delete: $(first "$err")"; rc=1; fi
  done < <(git for-each-ref --format='%(refname)' refs/heads)

  # Base branches no worktree has checked out follow origin
  for name in main master develop; do
    has_branch "$name" && on_origin "$name" || continue
    [ "$(git rev-parse "refs/heads/$name")" != "$(git rev-parse "refs/remotes/origin/$name")" ] || continue
    [ -z "$(branch_worktree "$name")" ] || continue
    if git fetch -q . "refs/remotes/origin/$name:refs/heads/$name" 2>/dev/null; then echo "updated: branch $name"
    else echo "kept: branch $name — not a fast-forward of origin/$name"; fi
  done

  [ -n "$id" ] || exit $rc
  # Before the worktree: untracked ticket files would block its removal
  if [ -n "$root" ]; then bash "$here/ticket-files.sh" remove "$id" --root "$root" || rc=1
  else bash "$here/ticket-files.sh" remove "$id" || rc=1; fi

  wt="$dir/.claude/worktrees/$id"
  [ -d "$wt" ] || exit $rc
  [ "$top" = "$wt" ] || { echo "kept: $wt — $branch was not finished in it"; exit $rc; }
  read_sessions
  [ "$sessions_ok" -eq 1 ] || { echo "kept: $wt — sessions unknown"; echo "sessions error: $sessions_err"; exit $rc; }
  dirty=$(git status --porcelain)
  [ -z "$dirty" ] || sed 's/^/uncommitted: /' <<<"$dirty"
  ids=$(session_ids "$wt" background)
  if [ -n "$ids" ]; then
    for sid in $ids; do echo "claude rm $sid — $wt"; done
    exit $rc
  fi
  [ -z "$dirty" ] || stop "$wt has uncommitted changes"
  cd "$dir" || fail "cannot enter $dir"
  if err=$(git worktree remove "$wt" 2>&1); then echo "removed: $wt"
  else echo "kept: $wt — could not remove: $(first "$err")"; rc=1; fi
  exit $rc
}

cmd_prune() {
  local dry=0 current fetch_err= err path branch locked line unknown=0
  case ${1:-} in
    '') ;;
    --dry-run) dry=1 ;;
    *) fail "usage: worktree.sh prune [--dry-run]" ;;
  esac
  layout
  current=$top
  # Fresh origin refs, so "on origin" reads what origin holds now. Without an origin nothing is on it.
  err=$(git -C "$dir" fetch -q --prune origin 2>&1) || fetch_err=$(head -1 <<<"${err:-no message}")
  read_sessions

  # verdict <path> <branch or empty>: sets `why` to the reason the worktree is not finished,
  # empty when it is finished
  verdict() {
    local path=$1 branch=$2 tip pushed=0
    tip=$(git -C "$path" rev-parse -q --verify HEAD 2>/dev/null) || { why="not finished"; return; }
    [ -n "$(cd "$path" && unpushed HEAD)" ] || pushed=1
    case $branch in hotfix/*|bugfix/*|feature/*) pushed=0 ;; esac
    why=
    # (a) every commit on an origin ref, read from refs the fetch just refreshed; no ticket branch
    [ "$pushed" -eq 0 ] || [ -n "$fetch_err" ] || return 0
    # (b) the branch tip is the head commit of a merged PR
    if [ -n "$branch" ] && [ "$github" -eq 1 ]; then ! merged_pr "$branch" "$tip" || return 0; fi
    [ "$pushed" -eq 0 ] || why="fetch failed: $fetch_err"
    [ -n "$why" ] || why="not finished"
  }

  # judge <path> <branch or empty> <locked 0|1>: prints the worktree's line, removes it when due
  judge() {
    local path=$1 branch=$2 locked=$3 ids id err
    [ "$path" != "$dir" ] || return 0
    [ "$locked" -eq 0 ] || { echo "kept: $path — locked"; return 0; }
    [ "$path" != "$current" ] || { echo "kept: $path — current worktree"; return 0; }
    [ -d "$path" ] || { echo "kept: $path — folder missing"; return 0; }
    [ -z "$(git -C "$path" status --porcelain 2>/dev/null)" ] || { echo "kept: $path — uncommitted changes"; return 0; }
    verdict "$path" "$branch"
    [ -z "$why" ] || { echo "kept: $path — $why"; return 0; }
    [ "$sessions_ok" -eq 1 ] || { echo "kept: $path — sessions unknown"; unknown=1; return 0; }
    ids=$(session_ids "$path")
    if [ -n "$ids" ]; then
      for id in $ids; do echo "claude rm $id — $path"; done
      return 0
    fi
    if [ "$dry" -eq 0 ]; then
      err=$(git -C "$dir" worktree remove "$path" 2>&1) ||
        { echo "kept: $path — could not remove: $(head -1 <<<"$err")"; rc=1; return 0; }
      [ -z "$branch" ] || git -C "$dir" branch -q -D "$branch" 2>/dev/null ||
        { echo "removed: $path"; echo "error: could not delete branch $branch"; rc=1; return 0; }
    fi
    echo "removed: $path"
  }

  path=; branch=; locked=0
  while IFS= read -r line; do
    case $line in
      'worktree '*) path=$(shell_path "${line#worktree }") ;;
      'branch refs/heads/'*) branch=${line#branch refs/heads/} ;;
      locked*) locked=1 ;;
      '') [ -z "$path" ] || judge "$path" "$branch" "$locked"; path=; branch=; locked=0 ;;
    esac
  done < <(git -C "$dir" worktree list --porcelain; echo)
  [ "$unknown" -eq 0 ] || echo "sessions error: $sessions_err"
  exit $rc
}

[ $# -ge 1 ] || fail "usage: worktree.sh ensure|finish|prune"
sub=$1; shift
case $sub in
  ensure) cmd_ensure "$@" ;; finish) cmd_finish "$@" ;; prune) cmd_prune "$@" ;;
  *) fail "unknown subcommand $sub" ;;
esac

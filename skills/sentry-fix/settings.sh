#!/usr/bin/env bash
print_help() {
  cat <<'HELP'
The settings file of a project, <main checkout>/.claude/project.md: the one script that reads
and writes its front matter. DIR is the checkout, or any folder inside it (a worktree included).
  settings.sh get DIR KEY
      prints the value of KEY, quotes at its ends stripped; prints nothing when the file or the
      line is missing. Exits 0. A board state (progress, review, close, done) or `followups`
      without a line prints the usual value for the kind of board, where there is one:
                    github        issues        jira          any other tracker
        progress    In Progress   In Progress   In Progress   -
        review      In Progress   In Progress   Code Review   -
        close       Done          Done          -             -
        done        Done          Done          Done          -
        followups   file          file          ask           ask
      The kind comes from the `board` line: none or `github` → github; `issues` (the code repo's
      issues, no Project) → issues; `jira` or a link on atlassian.net → jira; anything else →
      another tracker. No settings file → no usual value. GitHub's `followups` is `file` only
      with a `project` line (the Project a new ticket joins), else `ask`.
  settings.sh set DIR KEY VALUE
      sets one line of the front matter (replaced, or added at its end); creates the file and
      its front matter when missing. Commits nothing. Prints `saved: KEY in FILE`.
  settings.sh publish DIR [KEY VALUE]
      with KEY VALUE, sets the line first; then commits the settings file alone and pushes it,
      so every worktree and colleague reads the same settings; in a customer repo it only saves.
      Prints one line and exits 0 on:
        published: FILE                           committed and pushed
        nothing to publish: FILE                  the file has no uncommitted change
        not published: DIR is no git repository   the file is saved, nothing to commit to
        not published: DIR is a customer repo (owner OWNER); FILE stays on this machine
                                                  origin's owner (the `owner:` line of origin.sh,
                                                  next to this script) is not one of OWN_OWNERS
                                                  (default `QNeih QuinnNei`); the file is saved
                                                  and never committed, so the customer's repo
                                                  holds no `.claude` file
      Prints `could not fix: CAUSE` and exits 1, leaving the file saved and uncommitted, when
      the checkout is on a branch other than the default branch, or the commit or the push fails.
      KEY and VALUE must each be one line; a newline is refused and the file stays as it was.
HELP
}
case ${1:-} in -h|--help) print_help; exit 0 ;; esac
set -eu
here=$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)

main_dir() {
  local common
  if common=$(git -C "$1" rev-parse --path-format=absolute --git-common-dir 2>/dev/null); then
    (cd "$(dirname "$common")" && pwd -P)
  else
    (cd "$1" && pwd -P)
  fi
}

get_line() {
  awk -v k="$1" 'NR == 1 && $0 != "---" { exit } NR > 1 && $0 == "---" { exit }
    index($0, k ":") == 1 { v = substr($0, length(k) + 2); gsub(/^[ \t"\x27]+|[ \t"\x27]+$/, "", v); print v; exit }' "$settings" 2>/dev/null || true
}

usual() {
  [ -f "$settings" ] || return 0
  local kind
  case $(get_line board) in
    ''|github) kind=github ;;
    issues) kind=issues ;;
    jira|*atlassian.net*) kind=jira ;;
    *) kind=other ;;
  esac
  case $kind:$1 in
    github:progress|github:review|issues:progress|issues:review|jira:progress) echo "In Progress" ;;
    github:close|github:done|issues:close|issues:done|jira:done) echo Done ;;
    issues:followups) echo file ;;
    jira:review) echo "Code Review" ;;
    github:followups) if [ -n "$(get_line project)" ]; then echo file; else echo ask; fi ;;
    *:followups) echo ask ;;
  esac
}

set_line() {
  case $1$2 in *$'\n'*) echo "settings.sh: KEY and VALUE must each be one line" >&2; exit 1 ;; esac
  mkdir -p "$(dirname "$settings")"
  if [ "$(head -1 "$settings" 2>/dev/null)" != --- ]; then
    { printf -- '---\n---\n'; cat "$settings" 2>/dev/null || true; } > "$settings.tmp" && mv "$settings.tmp" "$settings"
  fi
  KEY=$1 LINE="$1: $2" awk '
    NR > 1 && !end && index($0, ENVIRON["KEY"] ":") == 1 { print ENVIRON["LINE"]; set = 1; next }
    NR > 1 && !end && $0 == "---" { if (!set) print ENVIRON["LINE"]; end = 1 }
    { print }' "$settings" > "$settings.tmp" && mv "$settings.tmp" "$settings"
}

default_branch() {
  local b
  if b=$(git -C "$dir" symbolic-ref --short refs/remotes/origin/HEAD 2>/dev/null); then echo "${b#origin/}"; return; fi
  for b in main master; do
    ! git -C "$dir" show-ref --verify --quiet "refs/heads/$b" || { echo "$b"; return; }
  done
}

customer_owner() {
  local owner own
  owner=$(bash "$here/origin.sh" "$dir" | sed -n 's/^owner: //p')
  [ -n "$owner" ] || return 0
  for own in ${OWN_OWNERS:-QNeih QuinnNei}; do
    [ "$(tr '[:upper:]' '[:lower:]' <<<"$own")" != "$(tr '[:upper:]' '[:lower:]' <<<"$owner")" ] || return 0
  done
  echo "$owner"
}
first_line_that_is_no_warning() { grep -vm1 '^warning: ' <<<"$1" || head -1 <<<"$1"; }

undo_last_commit() {
  if git -C "$dir" rev-parse -q --verify HEAD~1 >/dev/null; then
    git -C "$dir" reset -q --soft HEAD~1
  else
    git -C "$dir" update-ref -d HEAD
  fi
}

publish() {
  local branch default err customer
  git -C "$dir" rev-parse --git-dir >/dev/null 2>&1 || { echo "not published: $dir is no git repository"; return 0; }
  customer=$(customer_owner)
  [ -z "$customer" ] || { echo "not published: $dir is a customer repo (owner $customer); $settings stays on this machine"; return 0; }
  [ -n "$(git -C "$dir" status --porcelain -- .claude/project.md)" ] || { echo "nothing to publish: $settings"; return 0; }
  branch=$(git -C "$dir" symbolic-ref --short HEAD 2>/dev/null || true)
  default=$(default_branch)
  if [ -z "$branch" ] || [ "$branch" != "$default" ]; then
    echo "could not fix: $dir is on ${branch:-a detached HEAD}, not the default branch ${default:-(none found)}; $settings stays uncommitted"
    return 1
  fi
  git -C "$dir" add .claude/project.md
  if ! err=$(git -C "$dir" commit -q -m "Update project settings" -- .claude/project.md 2>&1); then
    git -C "$dir" reset -q -- .claude/project.md
    echo "could not fix: commit failed: $(first_line_that_is_no_warning "$err"); $settings stays uncommitted"
    return 1
  fi
  if ! err=$(git -C "$dir" push -q -u origin HEAD 2>&1); then
    undo_last_commit
    git -C "$dir" reset -q -- .claude/project.md
    echo "could not fix: push of $branch failed: $(first_line_that_is_no_warning "$err"); $settings stays uncommitted"
    return 1
  fi
  echo "published: $settings"
}

usage="usage: settings.sh get DIR KEY | set DIR KEY VALUE | publish DIR [KEY VALUE]"
cmd=${1:-}; dir=${2:?$usage}
case $cmd in
get|set|publish) ;;
*) echo "$usage" >&2; exit 2 ;;
esac
dir=$(main_dir "$dir"); settings="$dir/.claude/project.md"
case $cmd in
get)
  value=$(get_line "${3:?missing KEY}")
  [ -n "$value" ] || value=$(usual "$3")
  [ -z "$value" ] || echo "$value"
  ;;
set)
  set_line "${3:?missing KEY}" "${4:?missing VALUE}"
  echo "saved: $3 in $settings"
  ;;
publish)
  [ $# -eq 2 ] || set_line "${3:?missing KEY}" "${4:?missing VALUE}"
  publish
  ;;
esac

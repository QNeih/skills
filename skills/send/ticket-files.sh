#!/usr/bin/env bash
# The one owner of a ticket's files: finds which ticket a session is on, reads and writes the
# ticket header of `ticket.md`, and removes the ticket files. Prints `key: value` lines; a line
# with no value is not printed. Never calls a board.
#   ticket-files.sh find [<id>]                 the ticket of the current folder, or of <id>
#   ticket-files.sh read <ticket.md>            the ticket header of a file
#   ticket-files.sh write --id <id> --slug <slug> --title <title> --ref <ref> --board <board>
#                         [--branch <branch>] [--base <base>] [--root <folder>]
#   ticket-files.sh remove <id> [--root <folder>]
# Ticket files: `<root>/.scratch/<id>-<slug>/ticket.md` and `<root>/.handoffs/HANDOFF-<id>.md`.
# Ticket header: the title line `# <id>: <title>`, then the lines `ref:`, `branch:`, `base:` and
# `board:` above the first `## ` heading. `branch:` is `none` without git; no `base:` line
# without git.
# find: roots searched in order are the worktree the session works in, then the main checkout
# (without git: the folder). Rules, first that hits:
#   1. an <id> argument: the folder `.scratch/<id>-*`
#   2. the `ticket.md` whose `branch:` is the current branch
#   3. the id in the branch name (`[A-Z][A-Z0-9]+-[0-9]+` anywhere, such as in `worktree-SKL-12`,
#      else trailing `/<digits>`) and its folder `.scratch/<id>-*`
#   4. without git: the one `ticket.md` with `branch: none` or no `branch:` line
# Lines: id, title, ref, branch, base, board (the header), root (the folder holding `.scratch`),
# folder, ticket (the `ticket.md`), handoff (when the file exists). An id with no folder prints
# the id alone. No ticket: `id: none` plus `reason:`. Several candidates (rule 4): one
# `candidate: <id>` line each and exit 3.
# read: id, title, ref, branch, base, board.
# write: creates the folder and a `ticket.md` holding only the header (an existing folder
# `.scratch/<id>-*` is reused, and an existing `ticket.md` keeps everything below its header);
# prints root, folder and ticket. <root> defaults to the worktree (without git: the folder).
# remove: deletes the `.scratch/<id>-*` folders and `.handoffs/HANDOFF-<id>.md` under <root>
# (default: the first root that holds any), plus a `.scratch` or `.handoffs` folder left empty;
# prints `removed: <path>` per path, or `removed: none`.
# Exit: 0; 1 with `error: <cause>`; 3 for candidates.
set -u
export LC_ALL=C
shopt -s nullglob

err() { echo "error: $1"; exit 1; }

# Header property of a ticket.md, up to its first `## ` heading
prop() { awk -v k="$2" 'NR > 1 && /^## / { exit } index($0, k ":") == 1 { v = substr($0, length(k) + 2); sub(/^ +/, "", v); print v; exit }' "$1"; }

# The header properties after the title line, in the order they are printed
HEADER_KEYS="ref branch base board"

# An id or slug holds letters, digits and hyphens only; $1 names the kind
check_name() { [[ $2 =~ ^[A-Za-z0-9-]+$ ]] || err "$1 $2 holds characters other than letters, digits and hyphens"; }

# Sets TID and TITLE from the title line `# <id>: <title>` of file $1, or fails with the error text in $ERR
title_parts() {
  local head
  [ -f "$1" ] || { ERR="ticket file $1 not found"; return 1; }
  head=$(sed -n '1s/^# //p' "$1")
  [[ $head == ?*": "?* ]] || { ERR="the first line of $1 is not '# <id>: <title>'"; return 1; }
  TID=${head%%: *}; TITLE=${head#*: }
}

# Prints the header lines of file $1, or fails with the error text in $ERR
read_header() {
  title_parts "$1" || return 1
  echo "id: $TID"
  echo "title: $TITLE"
  local k v
  for k in $HEADER_KEYS; do
    v=$(prop "$1" "$k"); [ -z "$v" ] || echo "$k: $v"
  done
}

# Sets TOP (worktree, or the folder without git), MAIN, BRANCH, GIT and ROOTS
layout() {
  local common
  if TOP=$(git rev-parse --show-toplevel 2>/dev/null) && common=$(git rev-parse --path-format=absolute --git-common-dir 2>/dev/null); then
    GIT=1; MAIN=$(cd "$(dirname "$common")" && pwd -P); TOP=$(cd "$TOP" && pwd -P)
    BRANCH=$(git branch --show-current 2>/dev/null)
  else
    GIT=; TOP=$(pwd -P); MAIN=$TOP; BRANCH=
  fi
  ROOTS=("$TOP"); [ "$MAIN" = "$TOP" ] || ROOTS+=("$MAIN")
}

# The ticket id in a branch name, else nothing
branch_id() {
  if [[ $1 =~ [A-Z][A-Z0-9]+-[0-9]+ ]]; then echo "${BASH_REMATCH[0]}"
  elif [[ $1 =~ /([0-9]+)$ ]]; then echo "${BASH_REMATCH[1]}"; fi
}

# Prints the lines of the ticket in folder $1, and exits; $2 is the id when the folder has no ticket.md
emit() {
  local folder=$1 id=$2 root
  root=$(dirname "$(dirname "$folder")")
  if [ -f "$folder/ticket.md" ]; then
    read_header "$folder/ticket.md" || err "$ERR"
  else
    echo "id: $id"
  fi
  echo "root: $root"
  echo "folder: $folder"
  [ ! -f "$folder/ticket.md" ] || echo "ticket: $folder/ticket.md"
  [ ! -f "$root/.handoffs/HANDOFF-$id.md" ] || echo "handoff: $root/.handoffs/HANDOFF-$id.md"
  exit 0
}

# Prints the first folder `.scratch/<id>-*` ($1) under the roots that follow, else fails
folder_with_id() {
  local id=$1 r d; shift
  for r in "$@"; do
    for d in "$r"/.scratch/"$id"-*/; do echo "${d%/}"; return 0; done
  done
  return 1
}

cmd_find() {
  local want=${1:-} f r folder cands=()
  [ -z "$want" ] || check_name id "$want"
  layout
  if [ -z "$want" ] && [ -n "$BRANCH" ]; then
    for r in "${ROOTS[@]}"; do
      for f in "$r"/.scratch/*/ticket.md; do
        [ "$(prop "$f" branch)" = "$BRANCH" ] || continue
        title_parts "$f" || err "$ERR"
        emit "$(dirname "$f")" "$TID"
      done
    done
    want=$(branch_id "$BRANCH")
  fi
  if [ -z "$want" ] && [ -z "$GIT" ]; then
    for f in "$TOP"/.scratch/*/ticket.md; do
      case $(prop "$f" branch) in ""|none) title_parts "$f" || err "$ERR"; cands+=("$TID") ;; esac
    done
    if [ ${#cands[@]} -eq 1 ]; then want=${cands[0]}
    elif [ ${#cands[@]} -gt 1 ]; then printf 'candidate: %s\n' "${cands[@]}"; exit 3; fi
  fi
  if [ -z "$want" ]; then
    echo "id: none"
    echo "reason: no ticket file names ${BRANCH:+branch $BRANCH}${BRANCH:-this folder} and its name holds no id"
    exit 0
  fi
  if folder=$(folder_with_id "$want" "${ROOTS[@]}"); then emit "$folder" "$want"; fi
  echo "id: $want"
  exit 0
}

cmd_read() {
  [ $# -ge 1 ] || err "read needs a ticket.md path"
  read_header "$1" || err "$ERR"
}

cmd_write() {
  local id= slug= title= ref= board= branch= base= root= folder f
  while [ $# -gt 0 ]; do
    [ $# -ge 2 ] || err "$1 needs a value"
    case $1 in
      --id) id=$2 ;; --slug) slug=$2 ;; --title) title=$2 ;; --ref) ref=$2 ;; --board) board=$2 ;;
      --branch) branch=$2 ;; --base) base=$2 ;; --root) root=$2 ;;
      *) err "unknown argument $1" ;;
    esac
    shift 2
  done
  [ -n "$id" ] && [ -n "$slug" ] && [ -n "$title" ] && [ -n "$ref" ] && [ -n "$board" ] ||
    err "write needs --id, --slug, --title, --ref and --board"
  check_name id "$id"; check_name slug "$slug"
  [[ $title != *$'\n'* ]] || err "the title holds a line break"
  layout
  [ -n "$root" ] || root=$TOP
  [ -d "$root" ] || err "root $root not found"
  folder=$(folder_with_id "$id" "$root") || folder="$root/.scratch/$id-$slug"
  mkdir -p "$folder" || err "cannot create $folder"
  f="$folder/ticket.md"
  {
    printf '# %s: %s\n\n' "$id" "$title"
    printf 'ref: %s\nbranch: %s\n' "$ref" "${branch:-none}"
    [ -z "$base" ] || printf 'base: %s\n' "$base"
    printf 'board: %s\n' "$board"
    # A rewrite keeps what sits below the old header
    [ ! -f "$f" ] || awk 'NR == 1 || NR == 2 && $0 == "" { next }
      !body && /^## / { body = 1 } !body && /^(ref|branch|base|board):/ { next } { print }' "$f"
  } > "$f.new" && mv "$f.new" "$f" || err "cannot write $f"
  echo "root: $root"
  echo "folder: $folder"
  echo "ticket: $f"
}

cmd_remove() {
  local id=${1:-} root= r d removed=0
  [ -n "$id" ] || err "remove needs an id"
  shift
  while [ $# -gt 0 ]; do
    [ $# -ge 2 ] || err "$1 needs a value"
    case $1 in --root) root=$2 ;; *) err "unknown argument $1" ;; esac
    shift 2
  done
  check_name id "$id"
  layout
  if [ -z "$root" ]; then
    # Only the `<id>-*` part is a pattern; a root with `[` or `*` in its name stays literal
    for r in "${ROOTS[@]}"; do
      folder_with_id "$id" "$r" >/dev/null || [ -e "$r/.handoffs/HANDOFF-$id.md" ] || continue
      root=$r; break
    done
  fi
  if [ -n "$root" ]; then
    for d in "$root"/.scratch/"$id"-*/ "$root/.handoffs/HANDOFF-$id.md"; do
      [ -e "$d" ] || continue
      rm -rf "${d%/}" && echo "removed: ${d%/}" && removed=1
    done
    for d in "$root/.scratch" "$root/.handoffs"; do
      if [ -d "$d" ] && rmdir "$d" 2>/dev/null; then echo "removed: $d"; removed=1; fi
    done
  fi
  [ "$removed" = 1 ] || echo "removed: none"
}

[ $# -ge 1 ] || err "usage: ticket-files.sh find|read|write|remove"
sub=$1; shift
case $sub in
  find) cmd_find "$@" ;; read) cmd_read "$@" ;; write) cmd_write "$@" ;; remove) cmd_remove "$@" ;;
  *) err "unknown subcommand $sub" ;;
esac

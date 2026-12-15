#!/usr/bin/env bash
print_help() {
  cat <<'HELP'
The checkout a folder belongs to: the one script that finds a project's main checkout. Prints
`key: value` lines.
  checkout.sh [DIR]   DIR is a folder in the checkout, a worktree or a subfolder included (default: the
                      current folder)
Lines, in this order:
  git:  `yes` when DIR is inside a git work tree, else `no`
  dir:  the main checkout: the folder that holds the repository's common git directory, also when DIR
        is in a linked worktree. Without git: DIR itself. Real paths, symlinks resolved
  top:  the root of the work tree DIR is in: the same as dir in the main checkout, the worktree's own
        folder in a linked worktree. Without git: DIR itself
Exits 0. Prints `error: folder DIR not found` and exits 1 when DIR does not exist.
HELP
}
case ${1:-} in -h|--help) print_help; exit 0 ;; esac
set -u

dir=${1:-.}
cd "$dir" 2>/dev/null || { echo "error: folder $dir not found"; exit 1; }
if top=$(git rev-parse --show-toplevel 2>/dev/null) &&
  common=$(git rev-parse --path-format=absolute --git-common-dir 2>/dev/null); then
  echo "git: yes"
  echo "dir: $(cd "$(dirname "$common")" && pwd -P)"
  echo "top: $(cd "$top" && pwd -P)"
else
  echo "git: no"
  echo "dir: $(pwd -P)"
  echo "top: $(pwd -P)"
fi

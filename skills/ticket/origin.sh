#!/usr/bin/env bash
print_help() {
  cat <<'HELP'
The origin of a git checkout: the one script that reads its URL. Prints `key: value` lines; always
exits 0 so callers read the reason. A line with no value is not printed.
  origin.sh [DIR]   DIR is a folder in the checkout (default: the current folder)
The URL is the one `git remote get-url origin` prints, read in DIR. It splits into a host and a path:
  SCHEME://[USER@]HOST[:PORT]/PATH   any scheme but file
  [USER@]HOST:PATH                   scp-like; HOST can be an SSH alias
  a local path                       `/…`, `./…`, `C:/…` or `file://…`: no host, the path alone
Lines, in this order:
  host:    the host, lower case. A local path prints the path as the host (`C:/…` as `/c/…` where
           cygpath exists). `none` plus `reason:` when DIR is in no git checkout or the checkout
           has no origin; the lookup ends there
  owner:   the first part of the path: who holds the repo on the host. Only with a host and a path
           of two or more parts
  repo:    the last two parts of the path as <owner>/<name>, a trailing `.git` dropped. Only with
           a path of two or more parts
  github:  `yes` when the host is github.com, else `no`
HELP
}
case ${1:-} in -h|--help) print_help; exit 0 ;; esac
set -u

none() { echo "host: none"; echo "reason: $1"; exit 0; }

dir=${1:-.}
cd "$dir" 2>/dev/null || none "folder $dir not found"
git rev-parse --git-dir >/dev/null 2>&1 || none "$(pwd -P) is in no git checkout"
url=$(git remote get-url origin 2>/dev/null) || none "the checkout of $(pwd -P) has no origin"

host= path=$url
case $url in
  file://*) path=${url#file://} ;;
  *://*) path=${url#*://}; host=${path%%/*}; path=${path#"$host"}; host=${host##*@}; host=${host%%:*} ;;
  /*|.*) ;;
  [A-Za-z]:[/\\]*) if command -v cygpath >/dev/null 2>&1; then path=$(cygpath -u "$url"); fi ;;
  *:*) host=${url%%:*}; path=${url#*:}; host=${host##*@} ;;
esac
host=$(tr '[:upper:]' '[:lower:]' <<<"$host")
echo "host: ${host:-$path}"

path=${path%/}; path=${path%.git}
IFS=$'\t' read -r owner repo < <(awk -F/ '{
  n = 0; for (i = 1; i <= NF; i++) if ($i != "") part[++n] = $i
  if (n >= 2) print part[1] "\t" part[n - 1] "/" part[n] }' <<<"$path")
[ -z "$host" ] || [ -z "${owner:-}" ] || echo "owner: $owner"
[ -z "${repo:-}" ] || echo "repo: $repo"
if [ "$host" = github.com ]; then echo "github: yes"; else echo "github: no"; fi

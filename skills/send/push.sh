#!/usr/bin/env bash
print_help() {
  cat <<'HELP'
/send's push, and the step a send ends on where the host takes no PR.
  push.sh [--ticket <id>]
Run it in the folder the send works in. It pushes the current branch with
`git push --force-with-lease -u origin HEAD`: the lease is there because the rebase may have
rewritten commits that /work already pushed.
Where the project's host takes no PR (project.sh prints no `pr: yes`), the push is the send's last
step. With --ticket the script then records the step pr as pushed through ticket-status.sh and
prints that script's lines, so the session title can follow. On a host that takes a PR it records
nothing: there the step is recorded once the PR's URL is known.
Lines: `pushed: <branch> <short commit>`; then, where it records the step, ticket-status.sh's
lines (`title:` first).
Exit: 0; 1 with `error: <cause>`. A failed push prints git's output after the error line and
records nothing.
HELP
}
case ${1:-} in -h|--help) print_help; exit 0 ;; esac
set -eu
here=$(cd "$(dirname "$0")" && pwd)
fail() { echo "error: $1"; exit 1; }

ticket=
while [ $# -gt 0 ]; do
  case $1 in
    --ticket) ticket=${2?}; shift 2 ;;
    *) fail "unknown argument $1" ;;
  esac
done

branch=$(git branch --show-current 2>/dev/null) || branch=
[ -n "$branch" ] || fail "no branch is checked out here"

if ! out=$(git push --force-with-lease -u origin HEAD 2>&1); then
  echo "error: git push failed"
  printf '%s\n' "$out"
  exit 1
fi
echo "pushed: $branch $(git rev-parse --short HEAD)"

[ -n "$ticket" ] || exit 0
takes_pr=$(bash "$here/project.sh" | sed -n 's/^pr: //p')
[ "$takes_pr" != yes ] || exit 0
bash "$here/ticket-status.sh" set --ticket "$ticket" --step pr --as pushed

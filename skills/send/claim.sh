#!/usr/bin/env bash
print_help() {
  cat <<'HELP'
The claim on a GitHub issue: the label `in-progress` says a session is building it, so no other
session starts it. Every gh call is a REST call, so it also runs in a cloud session.
<repo> is owner/name, <n> the issue number.
  claim.sh take <repo> <n>      claims an open issue; prints `claim: <n>`. Already claimed:
                                `stop: <n> is claimed since <time>` and exit 3, nothing changed.
                                Creates the label in the repo when it is missing.
  claim.sh release <repo> <n>   removes the claim; prints `released: <n>`, or `claim: none`
  claim.sh stale <repo>         open issues claimed for more than 24 hours that no open pull
                                request closes, one per line: <n> TAB <claimed since> TAB <title>
Times are UTC. A failure prints an `error:` line and exits 1.
Two sessions that take the same issue in the same second can both get it.
HELP
}
case ${1:-} in -h|--help) print_help; exit 0 ;; esac
set -euo pipefail
LABEL=in-progress
die() { echo "error: $*"; exit 1; }

cmd=${1:-}; repo=${2:-}; n=${3:-}
case $repo in */*) ;; *) die "usage: claim.sh take|release <owner/name> <n> | stale <owner/name>" ;; esac
case $cmd in
  take|release) case $n in ''|*[!0-9]*) die "$cmd needs an issue number" ;; esac ;;
esac

read_issue() { gh api "repos/$repo/issues/$n" || die "issue $n of $repo could not be read"; }
is_claimed() { jq -e --arg l "$LABEL" 'any(.labels[]; .name == $l)' <<<"$1" >/dev/null; }

claimed_since() {
  gh api --paginate "repos/$repo/issues/$1/events?per_page=100" |
    jq -rs --arg l "$LABEL" 'add // [] | map(select(.event == "labeled" and .label.name == $l)) | last | .created_at // "an unknown time"' |
    tr -d '\r'
}

ensure_label() {
  gh api "repos/$repo/labels/$LABEL" >/dev/null 2>&1 ||
    gh api -X POST "repos/$repo/labels" -f name="$LABEL" -f color=FBCA04 \
      -f description="A session is building this right now" >/dev/null ||
    die "the label $LABEL could not be created in $repo"
}

case $cmd in
  take)
    issue=$(read_issue) || { echo "$issue"; exit 1; }
    [ "$(jq -r .state <<<"$issue" | tr -d '\r')" = open ] || die "issue $n of $repo is not open"
    if is_claimed "$issue"; then
      echo "stop: $n is claimed since $(claimed_since "$n")"
      exit 3
    fi
    ensure_label
    gh api -X POST "repos/$repo/issues/$n/labels" -f "labels[]=$LABEL" >/dev/null || die "issue $n of $repo could not be claimed"
    echo "claim: $n"
    ;;
  release)
    issue=$(read_issue) || { echo "$issue"; exit 1; }
    is_claimed "$issue" || { echo "claim: none"; exit 0; }
    gh api -X DELETE "repos/$repo/issues/$n/labels/$LABEL" >/dev/null || die "the claim on issue $n of $repo could not be removed"
    echo "released: $n"
    ;;
  stale)
    issues=$(gh api --paginate "repos/$repo/issues?state=open&labels=$LABEL&per_page=100") || die "the issues of $repo could not be read"
    pulls=$(gh api --paginate "repos/$repo/pulls?state=open&per_page=100") || die "the pull requests of $repo could not be read"
    jq -rs 'add // [] | .[] | select(.pull_request | not) | "\(.number)\t\(.title)"' <<<"$issues" | tr -d '\r' |
    while IFS=$'\t' read -r num title; do
      jq -es --arg n "$num" 'add // [] | any(.[]; (.body // "") | test("\\b(close[sd]?|fix(e[sd])?|resolve[sd]?):?\\s+([\\w./-]+)?#" + $n + "\\b"; "i"))' <<<"$pulls" >/dev/null && continue
      since=$(claimed_since "$num")
      jq -en --arg s "$since" '(try ($s | fromdateiso8601) catch 0) < now - 86400' >/dev/null || continue
      printf '%s\t%s\t%s\n' "$num" "$since" "$title"
    done
    ;;
  *) die "usage: claim.sh take|release <owner/name> <n> | stale <owner/name>" ;;
esac

#!/usr/bin/env bash
print_help() {
  cat <<'HELP'
Board operations on the project's GitHub board: every gh call the skills make on a ticket.
Run from inside the project (project.sh, next to this script, names the code repo, the Project's
owner and number, and the key). A ticket is an issue in the code repo; <n> is its issue number.
Wherever a ticket is named, <n>, #<n> and <KEY>-<n> (the board's key) all work; output is always <n>.
`board: issues` in the settings file: the board is the code repo's issues alone, with no Project.
Then list reads open issues, show prints an empty status, status changes nothing, create adds the
issue to no Project; every other command works as on a Project. Nothing on such a board says a
ticket is taken, so list leaves out an open issue whose ticket branch exists (feature/, bugfix/ or
hotfix/ plus its id, in the checkout or on origin as last fetched) or that carries the claim label
(claim.sh), and names it on stderr as `taken: <n> <branch>` or `taken: <n> in-progress`.
  tickets.sh list                      unblocked To do tickets (board: issues, the open issues
                                       without a ticket branch or a claim),
                                       urgent first, then lowest number;
                                       one per line: <n> TAB <labels, comma-joined> TAB <title>
  tickets.sh recent [count]            the newest issues, open or closed, pull requests left out (default 5),
                                       newest first; same line format as list
  tickets.sh show <n>                  one JSON object: number, title, body, state, status,
                                       labels (names), comments ({author, body}),
                                       blockers ({ref: owner/name#n, state})
  tickets.sh status <n> <status>       todo | in-progress | done (any case, spaces or hyphens), or any
                                       other option of the Project's Status field (any case);
                                       prints `<n>: <Status>`. board: issues: no gh call, prints
                                       `<n>: unchanged, board: issues has no status`
  tickets.sh create --title T [--body B] [--label a,b] [--blocked-by n,owner/name#n]
                                       creates the issue, adds it to the Project (board: issues:
                                       to none), prints <n>
  tickets.sh follow-up <n> <what, where>
                                       the two lines that name a filed follow-up, with no gh call:
                                       `line: Follow-up: <owner/name#n> <what, where>` for the PR body,
                                       `report: <id>: <what, where>` for the report; <id> is <KEY>-<n>,
                                       without a key #<n>
  tickets.sh block <n> <n|owner/name#n>
                                       marks ticket <n> as blocked by the other ticket; prints `<n>: blocked by <ref>`
  tickets.sh edit <n> [--title T] [--body B]
                                       replaces the title, the body or both (one is required);
                                       prints `<n>: edited`
  tickets.sh close <n> --comment TEXT [--not-planned]
                                       closes with the comment; --not-planned for a ticket with no code
The Project's first 200 items are read (board: issues, the first 200 open issues). A ticket
missing from a full Project list fails with that cause, never as "not on the Project".
HELP
}
case ${1:-} in -h|--help) print_help; exit 0 ;; esac
set -eu
here=$(cd "$(dirname "$0")" && pwd)
die() { echo "tickets.sh: $*" >&2; exit 1; }

lookup=$(bash "$here/project.sh")
field() { sed -n "s/^$1: //p" <<<"$lookup"; }
[ "$(field project)" != none ] && [ "$(field board)" != none ] || die "$(field reason)"
BOARD=$(field board)
case $BOARD in github|issues) ;; *) die "board is $BOARD, not github or issues" ;; esac
REPO=$(field repo); OWNER=$(field owner); NUM=$(field number); KEY=$(field key); DIR=$(field dir)
if [ "$BOARD" = issues ]; then
  [ -n "$REPO" ] || die "$(field dir)/.claude/project.md needs repo: the checkout has no origin"
else
  [ -n "$REPO" ] && [ -n "$OWNER" ] && [ -n "$NUM" ] ||
    die "$(field dir)/.claude/project.md needs project (the Project's number), and repo when the checkout has no origin"
fi

issue_number() {
  local t=${1#\#}
  case $t in
    '') die "missing ticket number" ;;
    *[!0-9]*)
      [ -n "$KEY" ] || die "$1 is no ticket of this board: its tickets are plain numbers"
      [ "${t%-*}" = "$KEY" ] || die "$1 is no ticket of this board (key $KEY)"
      t=${t##*-}
      case $t in ''|*[!0-9]*) die "$1 is no ticket id" ;; esac ;;
  esac
  echo "$t"
}

ticket_branch() {
  local id=${KEY:+$KEY-}$1 kind
  for kind in feature bugfix hotfix; do
    git -C "$DIR" for-each-ref --format='%(refname:short)' \
      "refs/heads/$kind/$id" "refs/remotes/origin/$kind/$id" 2>/dev/null
  done | head -1
}

items() { gh project item-list "$NUM" --owner "$OWNER" -L 200 --format json; }

todo_tickets() {
  if [ "$BOARD" = issues ]; then
    gh issue list --repo "$REPO" --state open -L 200 --json number,title,labels |
      jq -c 'map({n: .number, t: .title, l: [.labels[].name]})'
  else
    items | jq -c '.items | map(select(.status == "Todo" and .content.type == "Issue"))
      | map({n: .content.number, t: .content.title, l: (.labels // [])})'
  fi
}

add_to_project() {
  local err
  [ "$BOARD" != issues ] || return 0
  err=$(gh project item-add "$NUM" --owner "$OWNER" --url "$1" 2>&1 >/dev/null) && return 0
  case $err in *"already exists in this project"*) return 0 ;; esac
  echo "$err" >&2
  return 1
}

item_of() {
  local all; all=$(items)
  jq -c --argjson n "$1" '[.items[] | select(.content.number == $n)][0] // empty' <<<"$all" | {
    read -r found || found=
    if [ -z "$found" ] && [ "$(jq '.items | length' <<<"$all")" -ge 200 ]; then
      die "ticket $1 not found in the first 200 Project items: the board exceeds the item-list limit"
    fi
    printf '%s' "$found"
  }
}

issue_node_id() { gh issue view "$2" --repo "$1" --json id | jq -r .id; }

blockers() {
  gh api graphql -F owner="${REPO%%/*}" -F name="${REPO#*/}" -F number="$1" -f query='
query($owner:String!,$name:String!,$number:Int!){repository(owner:$owner,name:$name){issue(number:$number){blockedBy(first:50){nodes{number state repository{nameWithOwner}}}}}}' |
    jq -c '[.data.repository.issue.blockedBy.nodes[] | {ref: "\(.repository.nameWithOwner)#\(.number)", state}]'
}

block() {
  local b=$2 brepo bn
  case $b in
    */*#*) brepo=${b%#*}; bn=${b##*#} ;;
    *) brepo=$REPO; bn=$(issue_number "$b") ;;
  esac
  gh api graphql -F issueId="$(issue_node_id "$REPO" "$1")" -F blockingIssueId="$(issue_node_id "$brepo" "$bn")" -f query='
mutation($issueId:ID!,$blockingIssueId:ID!){addBlockedBy(input:{issueId:$issueId,blockingIssueId:$blockingIssueId}){clientMutationId}}' >/dev/null
}

cmd=${1:-}; [ $# -eq 0 ] || shift
case $cmd in
  list)
    todo_tickets | jq -r '
      sort_by([(if (.l | index("urgent")) then 0 else 1 end), .n])
      | .[] | "\(.n)\u001f\(.l | join(","))\u001f\(.t)"' |
    while IFS=$'\037' read -r n labels title; do
      if [ "$BOARD" = issues ]; then
        branch=$(ticket_branch "$n")
        case ",$labels," in *,in-progress,*) branch=${branch:-in-progress} ;; esac
        if [ -n "$branch" ]; then echo "taken: $n $branch" >&2; continue; fi
      fi
      [ "$(blockers "$n" | jq '[.[] | select(.state == "OPEN")] | length')" = 0 ] &&
        printf '%s\t%s\t%s\n' "$n" "$labels" "$title"
    done || true
    ;;
  recent)
    count=${1:-5}
    case $count in ''|*[!0-9]*|0) die "recent: the count must be a positive number" ;; esac
    issues=$(gh issue list --repo "$REPO" --state all -L "$count" --json number,title,labels)
    jq -r '.[] | "\(.number)\t\([.labels[].name] | join(","))\t\(.title)"' <<<"$issues"
    ;;
  show)
    n=$(issue_number "${1:?ticket number}")
    noissue="$n is not an issue of $REPO (a pull request, or it does not exist)"
    errf=$(mktemp)
    if ! issue=$(gh issue view "$n" --repo "$REPO" --json number,title,body,labels,comments,state,url 2>"$errf"); then
      err=$(cat "$errf"); rm -f "$errf"
      grep -qi 'could not resolve to an issue' <<<"$err" && die "$noissue"
      [ -z "$err" ] || echo "$err" >&2
      exit 1
    fi
    rm -f "$errf"
    case $(jq -r '.url // ""' <<<"$issue") in */pull/*) die "$noissue" ;; esac
    status=
    if [ "$BOARD" != issues ]; then
      item=$(item_of "$n") || exit 1
      status=$(jq -r '.status // ""' <<<"${item:-null}")
    fi
    jq --arg status "$status" --argjson blockers "$(blockers "$n")" '
      {number, title, body, state, status: $status,
       labels: [.labels[].name],
       comments: [.comments[] | {author: .author.login, body}],
       blockers: $blockers}' <<<"$issue"
    ;;
  status)
    n=$(issue_number "${1:?ticket number}"); want=${2:?status}
    [ "$BOARD" != issues ] || { echo "$n: unchanged, board: issues has no status"; exit 0; }
    case $(tr '[:upper:] _' '[:lower:]--' <<<"$want") in
      todo|to-do) name=Todo ;;
      in-progress) name="In Progress" ;;
      done) name=Done ;;
      *) name=$want ;;
    esac
    item=$(item_of "$n") || exit 1
    [ -n "$item" ] || die "ticket $n is not on the Project"
    item=$(jq -r .id <<<"$item")
    project=$(gh project view "$NUM" --owner "$OWNER" --format json | jq -r .id)
    fields=$(gh project field-list "$NUM" --owner "$OWNER" -L 200 --format json)
    fid=$(jq -r '.fields[] | select(.name == "Status") | .id' <<<"$fields")
    opt=$(jq -c --arg o "$name" 'first(.fields[] | select(.name == "Status") | .options[] | select((.name | ascii_downcase) == ($o | ascii_downcase)))' <<<"$fields")
    oid=$(jq -r '.id // empty' <<<"${opt:-null}"); [ -z "$oid" ] || name=$(jq -r .name <<<"$opt")
    [ -n "$fid" ] && [ -n "$oid" ] || die "Project has no Status option $name"
    gh project item-edit --id "$item" --project-id "$project" --field-id "$fid" --single-select-option-id "$oid" >/dev/null
    echo "$n: $name"
    ;;
  create)
    title=; body=; labels=; blocked=
    while [ $# -gt 0 ]; do
      case $1 in
        --title) title=${2?}; shift 2 ;;
        --body) body=${2?}; shift 2 ;;
        --label) labels=${2?}; shift 2 ;;
        --blocked-by) blocked=${2?}; shift 2 ;;
        *) die "create: unknown argument $1" ;;
      esac
    done
    [ -n "$title" ] || die "create: --title is required"
    args=(--repo "$REPO" --title "$title" --body "$body")
    IFS=, read -ra ls <<<"$labels"
    for l in ${ls[@]+"${ls[@]}"}; do args+=(--label "$l"); done
    url=$(gh issue create "${args[@]}")
    n=${url##*/}
    add_to_project "$url" || die "create: issue $n exists ($url) but was not added to Project $NUM"
    if [ -n "$blocked" ]; then
      IFS=, read -ra bs <<<"$blocked"
      for b in "${bs[@]}"; do
        block "$n" "$b" || die "create: issue $n exists ($url) but is not marked as blocked by $b"
      done
    fi
    echo "$n"
    ;;
  follow-up)
    n=$(issue_number "${1:?ticket number}")
    what=${2:?what and where}
    id=${KEY:+$KEY-$n}
    echo "line: Follow-up: $REPO#$n $what"
    echo "report: ${id:-#$n}: $what"
    ;;
  block)
    n=$(issue_number "${1:?ticket number}")
    block "$n" "${2:?blocking ticket}"
    echo "$n: blocked by $2"
    ;;
  edit)
    n=$(issue_number "${1:?ticket number}"); shift
    args=()
    while [ $# -gt 0 ]; do
      case $1 in
        --title) [ -n "${2?}" ] || die "edit: --title must not be empty"; args+=(--title "$2"); shift 2 ;;
        --body) args+=(--body "${2?}"); shift 2 ;;
        *) die "edit: unknown argument $1" ;;
      esac
    done
    [ ${#args[@]} -gt 0 ] || die "edit: give --title, --body or both"
    gh issue edit "$n" --repo "$REPO" "${args[@]}" >/dev/null
    echo "$n: edited"
    ;;
  close)
    n=$(issue_number "${1:?ticket number}"); shift
    comment=; reason=
    while [ $# -gt 0 ]; do
      case $1 in
        --comment) comment=${2?}; shift 2 ;;
        --not-planned) reason="not planned"; shift ;;
        *) die "close: unknown argument $1" ;;
      esac
    done
    [ -n "$comment" ] || die "close: --comment is required"
    gh issue close "$n" --repo "$REPO" --comment "$comment" ${reason:+--reason "$reason"} >/dev/null
    echo "closed: $n"
    ;;
  *) die "usage: tickets.sh list | recent [count] | show <n> | status <n> <status> | create --title T ... | follow-up <n> <what, where> | block <n> <ref> | edit <n> [--title T] [--body B] | close <n> --comment TEXT" ;;
esac

#!/usr/bin/env bash
print_help() {
  cat <<'HELP'
The one owner of a ticket session's status: the list of steps, the session title, and the
status file that says which ticket a session works on, its step and its links.
  ticket-status.sh steps                 the step names in order, one per line
  ticket-status.sh set [--ticket <id>] [--step <name>] [--as <word>]
                       [--ticket-url <url>] [--pr-url <url>] [--proof <file or url>]
  ticket-status.sh show                  the session's status
Steps: claim (the ticket is claimed, branched and imported), build (its route works on it),
review (the code review runs), send (commit, rebase, lint, test, push), pr (the PR stands).
set: records the given values and keeps every stored one it was not given, as long as the stored
ticket is the same; another ticket starts from empty. The first call of a session needs --ticket
and --step. --as is the word shown in place of the step's name, for a send that ends without a
PR: closed, done or pushed. --proof is where the evidence of a human-style test lies, a URL or a
file (a relative path is stored as a full one); empty until a verification skill sets it.
Status file: <dir>/<session id>.json, one per session. <dir> is $TICKET_STATUS_DIR, else
${CLAUDE_CONFIG_DIR:-$HOME/.claude}/ticket-status; the session id is $CLAUDE_CODE_SESSION_ID,
made of letters, digits, - and _.
Its keys: ticket, step, label, index, total, steps, title, ticketUrl, prUrl, proof. A status file
untouched for 30 days is deleted by the next set.
Lines of set and show: title (`<ticket> · <index>/<total> <label>`, the session title), ticket,
step, ticket-url, pr-url, proof (each only when set), and status (the status file's path).
Without a session id nothing is stored: `status: none` and `reason:`, and set still prints
`title:`. show without a status file: `ticket: none` and `reason:`.
Exit: 0; 1 with `error: <cause>`.
HELP
}
case ${1:-} in -h|--help) print_help; exit 0 ;; esac
set -u

STEPS="claim build review send pr"
NO_SESSION="CLAUDE_CODE_SESSION_ID names no session: it is unset, or holds more than letters, digits, - and _"

err() { echo "error: $1"; exit 1; }

status_dir() { printf '%s' "${TICKET_STATUS_DIR:-${CLAUDE_CONFIG_DIR:-$HOME/.claude}/ticket-status}"; }

status_file() {
  local id=${CLAUDE_CODE_SESSION_ID:-}
  [[ $id =~ ^[A-Za-z0-9_-]+$ ]] || return 1
  printf '%s/%s.json' "$(status_dir)" "$id"
}

stored() { [ -f "$1" ] && jq -r --arg k "$2" '.[$k] // ""' "$1" 2>/dev/null; }

full_path() {
  case $1 in
    ''|*://*|/*|[A-Za-z]:[\\/]*) printf '%s' "$1" ;;
    *) printf '%s/%s' "$PWD" "$1" ;;
  esac
}

step_index() {
  local i=0 s
  for s in $STEPS; do
    i=$((i + 1))
    [ "$s" = "$1" ] && { echo "$i"; return 0; }
  done
  return 1
}

print_status() {
  local key
  echo "title: $title"
  echo "ticket: $ticket"
  echo "step: $step"
  for key in ticket-url:"$ticket_url" pr-url:"$pr_url" proof:"$proof"; do
    [ -z "${key#*:}" ] || echo "${key%%:*}: ${key#*:}"
  done
}

cmd=${1:-}; [ $# -eq 0 ] || shift
case $cmd in
  steps)
    printf '%s\n' $STEPS
    ;;
  set)
    ticket=; step=; as=; ticket_url=; pr_url=; proof=; given=
    while [ $# -gt 0 ]; do
      case $1 in
        --ticket) ticket=${2?}; shift 2 ;;
        --step) step=${2?}; shift 2 ;;
        --as) as=${2?}; shift 2 ;;
        --ticket-url) ticket_url=${2?}; given="$given ticket_url"; shift 2 ;;
        --pr-url) pr_url=${2?}; given="$given pr_url"; shift 2 ;;
        --proof) proof=$(full_path "${2?}"); given="$given proof"; shift 2 ;;
        *) err "set: unknown argument $1" ;;
      esac
    done
    file=$(status_file) || file=
    if [ -n "$file" ] && [ -f "$file" ]; then
      [ -n "$ticket" ] || ticket=$(stored "$file" ticket)
      if [ "$(stored "$file" ticket)" = "$ticket" ]; then
        [ -n "$step" ] || { step=$(stored "$file" step); [ -n "$as" ] || as=$(stored "$file" label); }
        case " $given " in *" ticket_url "*) ;; *) ticket_url=$(stored "$file" ticketUrl) ;; esac
        case " $given " in *" pr_url "*) ;; *) pr_url=$(stored "$file" prUrl) ;; esac
        case " $given " in *" proof "*) ;; *) proof=$(stored "$file" proof) ;; esac
      fi
    fi
    [ -n "$ticket" ] || err "set: --ticket is required: this session has no status yet"
    [ -n "$step" ] || err "set: --step is required: this session has no step for $ticket yet"
    index=$(step_index "$step") || err "set: $step is no step (steps: $STEPS)"
    total=$(wc -w <<<"$STEPS" | tr -d ' ')
    label=${as:-$step}
    title="$ticket · $index/$total $label"
    if [ -z "$file" ]; then
      print_status
      echo "status: none"
      echo "reason: $NO_SESSION"
      exit 0
    fi
    dir=$(dirname "$file")
    mkdir -p "$dir" || err "cannot create $dir"
    find "$dir" -name '*.json' -mtime +30 -delete 2>/dev/null
    jq -n --arg ticket "$ticket" --arg step "$step" --arg label "$label" --arg title "$title" \
      --arg steps "$STEPS" --argjson index "$index" --argjson total "$total" \
      --arg ticketUrl "$ticket_url" --arg prUrl "$pr_url" --arg proof "$proof" \
      '{ticket: $ticket, step: $step, label: $label, index: $index, total: $total,
        steps: ($steps | split(" ")), title: $title, ticketUrl: $ticketUrl, prUrl: $prUrl, proof: $proof}' \
      > "$file.tmp" && mv "$file.tmp" "$file" || err "cannot write $file"
    print_status
    echo "status: $file"
    ;;
  show)
    file=$(status_file) || { echo "ticket: none"; echo "reason: $NO_SESSION"; exit 0; }
    [ -f "$file" ] || { echo "ticket: none"; echo "reason: no status file for this session ($file)"; exit 0; }
    ticket=$(stored "$file" ticket); step=$(stored "$file" step); title=$(stored "$file" title)
    ticket_url=$(stored "$file" ticketUrl); pr_url=$(stored "$file" prUrl); proof=$(stored "$file" proof)
    [ -n "$ticket" ] || err "$file holds no ticket"
    print_status
    echo "status: $file"
    ;;
  *) err "usage: ticket-status.sh steps | set [--ticket <id>] [--step <name>] [--as <word>] [--ticket-url <url>] [--pr-url <url>] [--proof <file or url>] | show" ;;
esac

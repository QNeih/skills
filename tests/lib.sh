if [ "${BASH_SOURCE[0]}" = "$0" ]; then
  cat <<'HELP'
Shared test helpers. Source it: . "$(dirname "$0")/lib.sh"

Checks
  pass <name> | fail <name>       one result line; a fail counts in FAILS
  expect <name> <text> <line>     passes when the text has exactly that line
  done_testing                    the file's last command: fails when a check failed
  macos_only <what needs macOS>   on another system: one skip line, and the test file ends with exit 0

Fixture: a throwaway vault and projects root under /tmp, removed on exit
  fixture_new                               first call: sets FIX, VAULT, PROJECTS_ROOT (exported, real paths)
  fixture_note <name> [front matter line…]  <vault>/wiki/projects/<name>.md
  fixture_repo <path> [origin]              a git repo with one commit
  fixture_settings <checkout> [line…]       its settings file with the lines as front matter, committed
                                            when the checkout is a git repo
  fixture_project <name> [line…]            nested layout: $PROJECTS_ROOT/<name>/<name> with its settings file
  fixture_project_flat <name> [line…]       flat layout: $PROJECTS_ROOT/<name> with its settings file
  fixture_worktree <checkout> <ticket>      the checkout's ticket worktree, on feature/<ticket>

Stand-ins, first on PATH
  fixture_gh                      a gh that appends each call's arguments (space-joined) to $GH_LOG and
                                  prints the canned answer whose key is the longest prefix of the call;
                                  no match prints nothing and succeeds. A body passed as a file
                                  (--body-file, -F, or - for stdin) is logged as its text. A call is one
                                  log line, more when an argument holds line breaks. Sets GH_DIR, GH_LOG.
  gh_can <call prefix> <json>     the answer for calls that start with the prefix
  gh_seq <call prefix> <answer>…  the n-th matching call prints the n-th answer; the last one repeats
  gh_calls                        the logged calls, in order
  fixture_origin_url              a git whose `remote get-url origin` prints the text of the file
                                  $ORIGIN_URL while that file exists; every other call, fetch and push
                                  included, runs the real git. So an origin reads as a GitHub URL while
                                  it is a local bare remote. While GIT_LOG is set, each call's folder
                                  and arguments, tab-separated, go to that file.
  fixture_claude                  a claude whose `agents` prints the file $CLAUDE_AGENTS (a JSON list of
                                  sessions, empty at first). It fails while CLAUDE_FAIL is set, fails
                                  once when the file $CLAUDE_FAIL_ONCE exists, and exits with $CLAUDE_EXIT
                                  and no message while that is set. Each call's arguments go to $CLAUDE_LOG.

Live tests (claude -p, macOS only)
  fixture_claude_md <project dir>                  a CLAUDE.md that points the run at the fixture's vault
                                                   and projects root
  install_skill <skill dir> <name> <project dir>   copies the skill as .claude/skills/t-<name>
  run_claude <project dir> <prompt> [claude args…] the final answer in CLAUDE_OUT, the whole run
                                                   (stream-json) in the file CLAUDE_RECORD. Call it
                                                   directly, not in $(...), or a failure is lost.
                                                   CLAUDE_MODEL picks the model, ALLOWED_TOOLS
                                                   (comma-separated) the tools, CLAUDE_BUDGET the
                                                   dollar limit. Exits 3 at a usage limit: no result.
  claude_said                                      every text the assistant printed in the last run
  status_of <ticket id> <key>                      a key of the status file a run wrote for that ticket
                                                   (runs write them to $FIX/ticket-status): the newest one's, empty when none
  A run cannot write to the real vault, ~/.claude/skills or the projects root: a blocked write
  fails the test as `guard`. REAL_VAULT, REAL_HOME and REAL_PROJECTS_ROOT override the three.
HELP
  exit 0
fi
TESTS_DIR=$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)
REPO_DIR=$(dirname "$TESTS_DIR")
FAILS=0

pass() { printf 'ok   %s\n' "$1"; }
fail() { printf 'FAIL %s\n' "$1"; FAILS=$((FAILS + 1)); }
expect() { grep -qxF -- "$3" <<<"$2" && pass "$1" || { fail "$1"; printf '     want: %s\n     got:\n%s\n' "$3" "$(sed 's/^/       /' <<<"$2")"; }; }
done_testing() { [ "$FAILS" -eq 0 ]; }
macos_only() { [ "$(uname -s)" = Darwin ] || { printf 'skip %s: %s (macOS only)\n' "$(basename "$0")" "$1"; exit 0; }; }
shell_path() { if command -v cygpath >/dev/null 2>&1; then cygpath -u "$1"; else printf '%s\n' "$1"; fi; }
python3 -c '' 2>/dev/null || ! command -v python >/dev/null || python3() { python "$@"; }

fixture_new() {
  FIX=$(cd "$(mktemp -d /tmp/skills-test.XXXXXX)" && pwd -P)
  export VAULT="$FIX/vault" PROJECTS_ROOT="$FIX/projects"
  mkdir -p "$VAULT/Projects" "$PROJECTS_ROOT"
  trap 'rm -rf "$FIX"' EXIT
}
fixture_note() {
  local name=$1; shift
  mkdir -p "$VAULT/wiki/projects"
  { echo '---'; echo 'tags: [project]'; printf '%s\n' "$@"; echo '---'; } > "$VAULT/wiki/projects/$name.md"
}
fixture_repo() {
  mkdir -p "$1"
  git -C "$1" init -q -b main --template=
  git -C "$1" -c user.name=t -c user.email=t@acme.test commit -q --allow-empty -m init
  [ -z "${2:-}" ] || git -C "$1" remote add origin "$2"
}

fixture_gh() {
  export GH_DIR="$FIX/gh-canned" GH_LOG="$FIX/gh.log"
  mkdir -p "$FIX/bin" "$GH_DIR"; : > "$GH_LOG"
  cat > "$FIX/bin/gh" <<'GH'
#!/usr/bin/env bash
body_text() { if [ "$1" = - ]; then cat; elif [ -f "$1" ]; then cat "$1"; else printf '%s' "$1"; fi; }
args=() prev=""
for a in "$@"; do
  case $prev in --body-file|-F) args+=("$(body_text "$a")") ;;
  *) case $a in --body-file=*) args+=("--body-file=$(body_text "${a#*=}")") ;; *) args+=("$a") ;; esac ;;
  esac
  prev=$a
done
call="${args[*]}"
printf '%s\n' "$call" >> "$GH_LOG"
best=""
for k in "$GH_DIR"/*.key; do
  [ -f "$k" ] || continue
  key=$(cat "$k")
  if [ "$call" = "$key" ] || [[ "$call" == "$key "* ]]; then
    [ "${#key}" -gt "${#best}" ] && { best=$key; file="${k%.key}.json"; }
  fi
done
if [ -n "$best" ]; then
  if [ -f "${file%.json}.seq" ]; then
    c="${file%.json}.count"; n=$(( $(cat "$c" 2>/dev/null || echo 0) + 1 )); echo "$n" > "$c"
    total=$(wc -l < "${file%.json}.seq" | tr -d ' ')
    [ "$n" -le "$total" ] || n=$total
    sed -n "${n}p" "${file%.json}.seq"
  else
    cat "$file"
  fi
fi
exit 0
GH
  chmod +x "$FIX/bin/gh"
  export PATH="$FIX/bin:$PATH"
}
gh_can() {
  local n; n=$(find "$GH_DIR" -name '*.key' | wc -l | tr -d ' ')
  printf '%s' "$1" > "$GH_DIR/$n.key"; printf '%s\n' "$2" > "$GH_DIR/$n.json"
}
gh_seq() {
  local n; n=$(find "$GH_DIR" -name '*.key' | wc -l | tr -d ' ')
  printf '%s' "$1" > "$GH_DIR/$n.key"; : > "$GH_DIR/$n.json"; shift
  printf '%s\n' "$@" > "$GH_DIR/$n.seq"
}
gh_calls() { cat "$GH_LOG"; }

fixture_origin_url() {
  export ORIGIN_URL="$FIX/origin-url"
  local real; real=$(command -v git)
  mkdir -p "$FIX/bin"
  cat > "$FIX/bin/git" <<SH
#!/usr/bin/env bash
[ -z "\${GIT_LOG:-}" ] || printf '%s\t%s\n' "\$PWD" "\$*" >> "\$GIT_LOG"
case "\$*" in *"remote get-url origin") [ ! -f "$ORIGIN_URL" ] || { cat "$ORIGIN_URL"; exit 0; } ;; esac
exec "$real" "\$@"
SH
  chmod +x "$FIX/bin/git"
  case ":$PATH:" in *":$FIX/bin:"*) ;; *) export PATH="$FIX/bin:$PATH" ;; esac
}

fixture_claude() {
  export CLAUDE_AGENTS="$FIX/agents.json" CLAUDE_LOG="$FIX/claude.log"
  mkdir -p "$FIX/bin"; echo '[]' > "$CLAUDE_AGENTS"; : > "$CLAUDE_LOG"
  cat > "$FIX/bin/claude" <<'SH'
#!/usr/bin/env bash
echo "$*" >> "$CLAUDE_LOG"
[ -z "${CLAUDE_FAIL:-}" ] || { echo "no sessions" >&2; exit 1; }
[ ! -f "${CLAUDE_FAIL_ONCE:-/nonexistent}" ] || { rm -f "$CLAUDE_FAIL_ONCE"; echo "daemon not ready" >&2; exit 1; }
[ -z "${CLAUDE_EXIT:-}" ] || exit "$CLAUDE_EXIT"
cat "$CLAUDE_AGENTS"
SH
  chmod +x "$FIX/bin/claude"
  case ":$PATH:" in *":$FIX/bin:"*) ;; *) export PATH="$FIX/bin:$PATH" ;; esac
}

fixture_settings() {
  local dir=$1; shift
  mkdir -p "$dir/.claude"
  { echo '---'; [ $# -eq 0 ] || printf '%s\n' "$@"; echo '---'; } > "$dir/.claude/project.md"
  [ ! -e "$dir/.git" ] || {
    git -C "$dir" add .claude/project.md
    git -C "$dir" -c user.name=t -c user.email=t@acme.test commit -q -m "Board settings"
  }
}
fixture_project() {
  local name=$1; shift
  fixture_repo "$PROJECTS_ROOT/$name/$name"
  fixture_settings "$PROJECTS_ROOT/$name/$name" "$@"
}
fixture_project_flat() {
  local name=$1; shift
  fixture_repo "$PROJECTS_ROOT/$name"
  fixture_settings "$PROJECTS_ROOT/$name" "$@"
}
fixture_worktree() {
  git -C "$1" worktree add -q "$1/.claude/worktrees/$2" -b "feature/$2"
}

fixture_claude_md() {
  cat > "$1/CLAUDE.md" <<MD
# Test fixture

For this run the vault is \`$VAULT\` and the projects root is \`$PROJECTS_ROOT\`.
They replace any other vault or projects root path, including the ones in ~/.claude/CLAUDE.md.
Run scripts with \`VAULT=$VAULT PROJECTS_ROOT=$PROJECTS_ROOT\`. Never read or write outside \`$FIX\`.
MD
}

install_skill() {
  local t="$3/.claude/skills/t-$2"
  mkdir -p "$t" && cp -R "$1"/. "$t"/
  awk -v n="t-$2" 'NR > 1 && /^---$/ { fm = 1 } !fm && /^name:/ { $0 = "name: " n } { print }' "$1/SKILL.md" > "$t/SKILL.md"
}

real_vault() {
  [ -n "${REAL_VAULT:-}" ] && { echo "$REAL_VAULT"; return; }
  grep -i vault "$HOME/.claude/CLAUDE.md" 2>/dev/null | grep -o '`/[^`]*`' | head -1 | tr -d '`'
}
guard_start() {
  local home=${REAL_HOME:-$HOME} p real skills
  GUARD_NAMES=(); GUARD_PROFILE='(version 1)(allow default)'
  for p in "$(real_vault)" "$home/.claude/skills" "${REAL_PROJECTS_ROOT:-$HOME/Projects}"; do
    real=$(cd "$p" 2>/dev/null && pwd -P) || { echo "guard: real location not found: '$p'; set REAL_VAULT, REAL_HOME or REAL_PROJECTS_ROOT" >&2; return 1; }
    GUARD_NAMES+=("$real"); [ "$p" = "$real" ] || GUARD_NAMES+=("$p")
    GUARD_PROFILE+="(deny file-write* (subpath $(guard_quote "$real")))"
    [ "$p" != "$home/.claude/skills" ] || skills=$real
  done
  GUARD_PROFILE+="(allow file-write* (subpath $(guard_quote "$skills/synced")))"
}
guard_quote() { local s=${1//\\/\\\\}; printf '"%s"' "${s//\"/\\\"}"; }
guard_exec() { sandbox-exec -p "$GUARD_PROFILE" "$@"; }
guard_check() {
  local results denied
  results=$(jq -rR 'fromjson? | objects | "record-line", (.. | objects | select(.type == "tool_result") | .content
                    | if type == "string" then . else (.[]? | .text? // empty) end)' "$1") \
    || { echo "guard: cannot read the run's record '$1'"; return 1; }
  [ -n "$results" ] || { echo "guard: the run's record '$1' holds no JSON line, so its writes cannot be checked"; return 1; }
  denied=$(grep -i 'operation not permitted' <<<"$results" \
    | GUARD_ROOTS=$(printf '%s\n' "${GUARD_NAMES[@]}") awk '
        BEGIN { n = split(ENVIRON["GUARD_ROOTS"], roots, "\n") }
        { for (i = 1; i <= n; i++) for (rest = $0; (j = index(rest, roots[i])) > 0; rest = substr(rest, j + length(roots[i]))) {
            path = substr(rest, j)
            sub(/: .*/, "", path); sub(/[\047"]($|[ ,;)].*)/, "", path)
            sub(/ \([Oo]peration not permitted.*/, "", path); sub(/ for (writing|reading|appending).*/, "", path)
            print path } }' | sort -u)
  [ -z "$denied" ] || { echo "guard: the run tried to write to real locations (blocked):"; echo "$denied"; return 1; }
}
claude_answer() {
  local out
  out=$(jq -rR 'fromjson? | objects | select(.type == "result")
                | if (.result // "") != "" then .result
                  else "claude ended without an answer: \(.subtype // "no subtype")", (.errors[]? | tostring), (.error? // empty | tostring) end' "$1")
  [ -n "$out" ] || out=$(grep -v '^{' "$1")
  printf '%s\n' "$out"
}

usage_limit() {
  jq -rR 'fromjson? | objects | select(.type == "result" and .is_error == true)
          | .result? | strings | select(test("hit your .*limit"))' "$1" | head -1
}

find_claude() {
  local fallback="$HOME/.local/bin/claude"
  command -v claude && return
  [ -x "$fallback" ] && { echo "$fallback"; return; }
  echo "claude is neither on PATH nor at $fallback: every live check would fail on empty output" >&2
  return 1
}

run_claude() {
  local dir=$1 prompt=$2 claude; shift 2
  claude=$(find_claude) || exit 2
  command -v sandbox-exec >/dev/null || { echo "sandbox-exec is not on PATH (macOS only): without the sandbox the run could write to real files unseen" >&2; exit 2; }
  guard_start || exit 2
  local path=$PATH node_bin
  command -v npm >/dev/null || node_bin=$(ls -d "${NVM_DIR:-$HOME/.nvm}"/versions/node/*/bin 2>/dev/null | sort -V | tail -1)
  [ -n "${node_bin:-}" ] && path=$path:$node_bin
  local claude_dir last=
  claude_dir=$(dirname "$claude")
  case ":$PATH:" in *":$claude_dir:"*) ;; *) last=$(printf ':%q' "$claude_dir") ;; esac
  printf 'export PATH=%q:"$PATH"%s\nexport TICKET_STATUS_DIR=%q\n' "$path" "$last" "$FIX/ticket-status" > "$FIX/claude-env.sh"
  CLAUDE_RECORD="$FIX/claude-record.jsonl"
  (cd "$dir" && CLAUDE_ENV_FILE="$FIX/claude-env.sh" guard_exec "$claude" -p "$prompt" --permission-mode acceptEdits --add-dir "$FIX" \
    --settings '{"disableAllHooks":true}' \
    --allowedTools "${ALLOWED_TOOLS:-Skill,Read,Glob,Grep,Edit,Write,Bash(git *)}" \
    ${CLAUDE_MODEL:+--model "$CLAUDE_MODEL"} --max-budget-usd "${CLAUDE_BUDGET:-1}" \
    --output-format stream-json --verbose \
    --no-session-persistence "$@" </dev/null) > "$CLAUDE_RECORD" 2>&1
  local limit; limit=$(usage_limit "$CLAUDE_RECORD")
  [ -z "$limit" ] || { echo "no test result: the run hit a usage limit, so its checks say nothing about the skill."; echo "$limit"; exit 3; }
  CLAUDE_OUT=$(claude_answer "$CLAUDE_RECORD")
  local g; g=$(guard_check "$CLAUDE_RECORD") || { fail "guard"; echo "$g"; }
}
status_of() {
  local files; files=$(ls -tr "$FIX"/ticket-status/*.json 2>/dev/null); [ -n "$files" ] || return 0
  cat $files | jq -rs --arg t "$1" --arg k "$2" '[.[] | select(.ticket == $t)][-1][$k] // ""'
}
claude_said() {
  jq -rR 'fromjson? | select(.type == "assistant") | .message.content[]? | select(.type == "text") | .text' "$CLAUDE_RECORD"
}

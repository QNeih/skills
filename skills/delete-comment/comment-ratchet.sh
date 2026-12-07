#!/usr/bin/env bash
print_help() {
  cat <<'HELP'
Comment ratchet: no tracked file may hold more comment lines than the baseline allows.
  comment-ratchet.sh          check; fails when a file's count rises above its baseline
  comment-ratchet.sh init     write the baseline from today's counts (first setup only)
  comment-ratchet.sh update   check, then rewrite the baseline to today's counts (only lowers it)
  comment-ratchet.sh list F   print the counted comment lines of file F with line numbers
Run from anywhere inside the repo. The baseline is .comment-baseline in the repo root
(lines "<count> <path>"); a file missing from it is allowed zero comments.
Paths matching a line of .comment-ratchet-ignore (shell globs) are skipped.
Tool directives (shebang, noqa, eslint-, @ts-, shellcheck, C# ///, ...) are not counted.
A line of a heredoc that starts with the comment marker is counted like any other line.
HELP
}
case ${1:-} in -h|--help) print_help; exit 0 ;; esac
set -eu
cd "$(git rev-parse --show-toplevel)"
baseline=.comment-baseline
ignore=.comment-ratchet-ignore

allowed='^[0-9]+:#!|noqa|type: ?ignore|pylint:|pyright:|fmt: ?(off|on|skip)|eslint-|@ts-|prettier-ignore|istanbul |c8 ignore|v8 ignore|biome-ignore|shellcheck |ReSharper |pragma |#(nullable|region|endregion|if|else|elif|endif|define)|^[0-9]+:[[:space:]]*///|SPDX-License|syntax='

count_file() {
  local f=$1 full trailing
  case $f in
    *.py) full='^[[:space:]]*#'; trailing='[^[:space:]][[:space:]]+#[[:space:]]' ;;
    *.sh|*.bash|*.zsh|Dockerfile|*/Dockerfile|*.dockerfile) full='^[[:space:]]*#'; trailing='' ;;
    *.ts|*.tsx|*.js|*.jsx|*.mjs|*.cjs|*.cs|*.groovy|Jenkinsfile|*/Jenkinsfile|*.css|*.scss)
      full='^[[:space:]]*(//|/\*|\{/\*|\*[[:space:]/]|\*$)'; trailing='([];,){}][[:space:]]*//[[:space:]]|[>)][[:space:]]*\{/\*)' ;;
    *.html|*.htm|*.svg|*.xml|*.xaml|*.csproj|*.fsproj|*.props|*.targets|*.vue|*.svelte)
      full='^[[:space:]]*<!--'; trailing='>[[:space:]]*<!--' ;;
    *.sql) full='^[[:space:]]*--'; trailing='' ;;
    *) return 0 ;;
  esac
  grep -nE "${full}${trailing:+|$trailing}" "$f" 2>/dev/null | grep -vE "$allowed" || true
}

files() {
  git ls-files | while IFS= read -r f; do
    [ -f "$f" ] || continue
    if [ -f "$ignore" ]; then
      skip=
      while IFS= read -r pat; do
        case $pat in ''|'#'*) continue ;; esac
        # shellcheck disable=SC2254
        case $f in $pat) skip=1; break ;; esac
      done < "$ignore"
      [ -n "$skip" ] && continue
    fi
    printf '%s\n' "$f"
  done
}

current() {
  files | while IFS= read -r f; do
    n=$(count_file "$f" | wc -l | tr -d ' ')
    if [ "$n" -gt 0 ]; then printf '%s %s\n' "$n" "$f"; fi
  done
}

if [ "${1:-}" = list ]; then count_file "$2"; exit 0; fi

now=$(current)
if [ "${1:-}" = init ]; then
  [ ! -s "$baseline" ] || { echo "comment-ratchet: $baseline exists; use update." >&2; exit 1; }
  printf '%s\n' "$now" | sed '/^$/d' | sort -k2 > "$baseline"
  echo "comment-ratchet: baseline allows $(awk '{s+=$1} END {print s+0}' "$baseline") comment lines."
  exit 0
fi
touch "$baseline"
rc=0
while read -r n f; do
  [ -n "${f:-}" ] || continue
  allowed_n=$(awk -v f="$f" '$2 == f { print $1 }' "$baseline")
  allowed_n=${allowed_n:-0}
  if [ "$n" -gt "$allowed_n" ]; then
    echo "comment-ratchet: $f has $n comment lines, baseline allows $allowed_n. Delete comments; 'comment-ratchet.sh list $f' shows them." >&2
    rc=1
  fi
done <<< "$now"
[ $rc -eq 0 ] || exit 1

if [ "${1:-}" = update ]; then
  printf '%s\n' "$now" | sed '/^$/d' | sort -k2 > "$baseline"
  echo "comment-ratchet: baseline now allows $(awk '{s+=$1} END {print s+0}' "$baseline") comment lines."
else
  total=$(printf '%s\n' "$now" | awk '{s+=$1} END {print s+0}')
  base=$(awk '{s+=$1} END {print s+0}' "$baseline")
  [ "$total" -lt "$base" ] && echo "comment-ratchet: $((base - total)) fewer comment lines than the baseline; run 'comment-ratchet.sh update' to lock it in."
  echo "comment-ratchet: ok ($total comment lines)"
fi

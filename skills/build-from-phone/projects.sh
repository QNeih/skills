#!/usr/bin/env bash
print_help() {
  cat <<'HELP'
The projects in the brain that have a code repo: one page each in `<vault>/wiki/projects/`
whose front matter carries `x-repo: <owner>/<name>`. Prints `key: value` lines. Never calls
GitHub.
  projects.sh list <vault>          one `project: <Name> | repo: <owner>/<name>` line per page
  projects.sh find <vault> <name>   the one project <name> names
find matches <name>, case ignored, against the page name and the repo name (the part after
the slash), dashes, underscores and spaces counting as the same: first exactly, then as the
start, then anywhere. The first rule with a match decides.
  one match: `project:`, `page:` (absolute path) and `repo:`, exit 0
  several:   one `candidate: <Name>` line each, exit 3
  none:      `project: none` and `reason:`, exit 1; a page that matches but has no `x-repo`
             says so in the reason
HELP
}
case ${1:-} in -h|--help) print_help; exit 0 ;; esac
set -u

repo_of() {
  awk 'NR == 1 && $0 != "---" { exit } NR > 1 && $0 == "---" { exit }
    NR > 1 && /^x-repo:/ { sub(/^x-repo:[ \t]*/, ""); gsub(/["\047 \t\r]/, ""); print; exit }' "$1"
}
norm() { tr '[:upper:]' '[:lower:]' <<<"$1" | tr '_ ' '--'; }

cmd=${1:-}; vault=${2:-}
[ -n "$cmd" ] && [ -n "$vault" ] || { print_help >&2; exit 2; }
dir="$vault/wiki/projects"
[ -d "$dir" ] || { echo "project: none"; echo "reason: $dir not found"; exit 1; }
dir=$(cd "$dir" && pwd -P)

names=() repos=() pages=() bare=()
for f in "$dir"/*.md; do
  [ -f "$f" ] || continue
  name=$(basename "$f" .md); r=$(repo_of "$f")
  if [ -n "$r" ]; then names+=("$name"); repos+=("$r"); pages+=("$f"); else bare+=("$name"); fi
done

case $cmd in
  list)
    for i in "${!names[@]}"; do echo "project: ${names[$i]} | repo: ${repos[$i]}"; done ;;
  find)
    want=$(norm "${3:-}")
    [ -n "$want" ] || { print_help >&2; exit 2; }
    for rule in exact start any; do
      hits=()
      for i in "${!names[@]}"; do
        for key in "$(norm "${names[$i]}")" "$(norm "${repos[$i]#*/}")"; do
          case $rule in
            exact) [ "$key" = "$want" ] ;;
            start) [ "${key#"$want"}" != "$key" ] ;;
            any) [ "${key#*"$want"}" != "$key" ] ;;
          esac && { hits+=("$i"); break; }
        done
      done
      [ ${#hits[@]} -gt 0 ] && break
    done
    if [ ${#hits[@]} -eq 1 ]; then
      i=${hits[0]}; echo "project: ${names[$i]}"; echo "page: ${pages[$i]}"; echo "repo: ${repos[$i]}"; exit 0
    fi
    if [ ${#hits[@]} -gt 1 ]; then
      for i in "${hits[@]}"; do echo "candidate: ${names[$i]}"; done; exit 3
    fi
    echo "project: none"
    for b in "${bare[@]+"${bare[@]}"}"; do
      [ "$(norm "$b")" = "$want" ] && { echo "reason: the page $b has no x-repo"; exit 1; }
    done
    echo "reason: no project page with an x-repo matches ${3:-}"; exit 1 ;;
  *) print_help >&2; exit 2 ;;
esac

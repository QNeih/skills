#!/usr/bin/env bash
print_help() {
  cat <<'HELP'
File parts of the board step (BOARD.md): a project's GitHub board and its settings file,
<main checkout>/.claude/project.md, read and written through settings.sh next to this script.
PROJECT_DIR is the checkout, or any folder inside it.
  board.sh create PROJECT_DIR [--owner OWNER] [--key KEY] [--issues]
      make what is missing: the Project title_has_key `<name> (<KEY>)` (`<name>` without a key), its
      link to the code repo, the labels urgent, bug and hotfix in the code repo, and the settings
      file with board, project, key, and owner when it is not the repo's owner.
      <name> is the checkout folder's name. The code repo is the `repo` setting, else the
      `repo:` line of origin.sh, next to this script; it has to exist on GitHub. OWNER, the
      Project's owner, defaults to the `owner` setting, else the repo's owner; KEY defaults to
      the `key` setting.
      The Project is found again by the `project` setting, else by its title, with or without
      the ` (<KEY>)` part: a title's key is taken over when no key is known, and a title
      without the key gets it added. A KEY given later, for a board that has none, is added to
      the title and the settings too.
      Safe to rerun: what exists is kept. Commits nothing (`settings.sh publish` does).
      Prints `settings:`, `repo:`, `number:`, `owner:` and `key:` lines.
      --issues: the board is the code repo's issues alone. No Project is made or looked up; the
      labels are made, and the settings file gets `board: issues` and the key. Prints
      `settings:`, `repo:` and `key:` lines.
  board.sh suggest-key PROJECT_DIR
      prints `suggestion: <KEY>`: 2-4 capitals from the checkout folder's name (accents and
      non-letters dropped), the first letter, then following consonants (skills -> SKL), then
      other letters. Skips every key the settings files of other projects under PROJECTS_ROOT
      (flat and nested) use, in any case. Prints nothing when no key fits (a one-letter name).
      Env: PROJECTS_ROOT.
HELP
}
case ${1:-} in -h|--help) print_help; exit 0 ;; esac
set -eu
here=$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)
die() { echo "board.sh: $*" >&2; exit 1; }

main_dir() {
  local common
  if common=$(git -C "$1" rev-parse --path-format=absolute --git-common-dir 2>/dev/null); then
    (cd "$(dirname "$common")" && pwd -P)
  else
    (cd "$1" && pwd -P)
  fi
}

origin_repo() { bash "$here/origin.sh" "$1" | sed -n 's/^repo: //p'; }

prop() { bash "$here/settings.sh" get "$1" "$2"; }
set_line() { bash "$here/settings.sh" set "$dir" "$1" "$2" >/dev/null; }

usage="usage: board.sh create PROJECT_DIR [--owner OWNER] [--key KEY] [--issues] | suggest-key PROJECT_DIR"

make_labels() { for l in urgent bug hotfix; do gh label create "$l" --repo "$1" --force >/dev/null; done; }
cmd=${1:-}
case $cmd in
create)
  dir=${2:?$usage}; shift 2
  owner=; key=; issues=
  while [ $# -gt 0 ]; do
    case $1 in
      --owner) owner=${2:?--owner needs a value}; shift 2 ;;
      --key) key=${2:?--key needs a value}; shift 2 ;;
      --issues) issues=1; shift ;;
      *) die "create: unknown argument $1" ;;
    esac
  done
  dir=$(main_dir "$dir"); settings="$dir/.claude/project.md"
  name=$(perl -CSA -MUnicode::Normalize -le 'print NFC shift' "$(basename "$dir")")
  repo=$(prop "$dir" repo); [ -n "$repo" ] || repo=$(origin_repo "$dir")
  [ -n "$repo" ] || die "$dir has no origin: the board needs the code repo on GitHub"
  [ -n "$owner" ] || owner=$(prop "$dir" owner)
  [ -n "$owner" ] || owner=${repo%%/*}
  [ -n "$key" ] || key=$(prop "$dir" key)
  if [ -n "$issues" ]; then
    make_labels "$repo"
    set_line board issues
    [ -z "$key" ] || set_line key "$key"
    echo "settings: $settings"; echo "repo: $repo"
    [ -z "$key" ] || echo "key: $key"
    exit 0
  fi

  number=$(prop "$dir" project); title_has_key=unknown
  if [ -z "$number" ]; then
    found=$(gh project list --owner "$owner" -L 200 --format json | jq -r --arg n "$name" '
      .projects[]
      | (.title | if . == $n then "" elif startswith($n + " (") and endswith(")") then .[($n | length) + 2:-1] else null end) as $k
      | select($k != null) | "\(.number)\t\($k)"')
    if [ -n "$key" ]; then
      pick=$(awk -F'\t' -v k="$key" '$2 == k { print; exit }' <<<"$found")
      [ -n "$pick" ] || pick=$(awk -F'\t' '$2 == "" { print; exit }' <<<"$found")
    else
      pick=$(head -1 <<<"$found")
    fi
    if [ -z "$pick" ]; then
      number=$(gh project create --owner "$owner" --title "$name${key:+ ($key)}" --format json --jq .number)
      title_has_key=yes
    else
      number=${pick%%$'\t'*}; titlekey=${pick#*$'\t'}
      [ -n "$key" ] || key=$titlekey
      [ "$titlekey" = "$key" ] && title_has_key=yes || title_has_key=no
    fi
  fi
  [ -n "$number" ] || die "no Project number from gh"
  if [ -n "$key" ] && { [ $title_has_key = no ] || { [ $title_has_key = unknown ] && [ "$key" != "$(prop "$dir" key)" ]; }; }; then
    gh project edit "$number" --owner "$owner" --title "$name ($key)" >/dev/null
  fi

  linked=$(gh api graphql -F owner="${repo%%/*}" -F name="${repo#*/}" -f query='
query($owner:String!,$name:String!){repository(owner:$owner,name:$name){projectsV2(first:100){nodes{number owner{... on User{login} ... on Organization{login}}}}}}' |
    jq -r --arg o "$owner" --arg n "$number" '
      [.data.repository.projectsV2.nodes[] | select((.number | tostring) == $n and (.owner.login | ascii_downcase) == ($o | ascii_downcase))] | length')
  [ "${linked:-0}" != 0 ] || gh project link "$number" --owner "$owner" --repo "$repo" >/dev/null

  make_labels "$repo"

  set_line board github
  set_line project "$number"
  [ -z "$key" ] || set_line key "$key"
  [ "$owner" = "${repo%%/*}" ] || set_line owner "$owner"
  echo "settings: $settings"; echo "repo: $repo"; echo "number: $number"; echo "owner: $owner"
  [ -z "$key" ] || echo "key: $key"
  ;;
suggest-key)
  dir=${2:?$usage}; dir=$(main_dir "$dir"); own="$dir/.claude/project.md"
  [ -n "${PROJECTS_ROOT:-}" ] || die "suggest-key: PROJECTS_ROOT must be set"
  used=()
  for other in "$PROJECTS_ROOT"/*/.claude/project.md "$PROJECTS_ROOT"/*/*/.claude/project.md; do
    [ -f "$other" ] && ! [ "$other" -ef "$own" ] || continue
    k=$(prop "${other%/.claude/project.md}" key); [ -z "$k" ] || used+=("$k")
  done
  perl -CSA -MUnicode::Normalize -e '
    my ($name, @used) = @ARGV; my %used = map { uc($_) => 1 } @used;
    (my $s = NFD($name)) =~ s/\pM//g; $s = uc $s; $s =~ s/[^A-Z]//g;
    my ($first, @rest) = split //, $s;
    exit unless @rest;
    my @cons = grep { !/[AEIOU]/ } @rest;
    my @cand;
    for my $pool (\@cons, \@rest) {
      for my $i (0 .. $#$pool) { for my $j ($i + 1 .. $#$pool) {
        push @cand, "$first$pool->[$i]$pool->[$j]" if $pool->[$i] ne $pool->[$j] } }
    }
    for my $i (0 .. $#rest) { for my $j ($i + 1 .. $#rest) { for my $k ($j + 1 .. $#rest) {
      push @cand, "$first$rest[$i]$rest[$j]$rest[$k]" } } }
    push @cand, map { "$first$_" } @rest;
    for (@cand) { next if $used{$_}; print "suggestion: $_\n"; exit }
  ' "$(basename "$dir")" ${used[@]+"${used[@]}"}
  ;;
*) echo "$usage" >&2; exit 2 ;;
esac

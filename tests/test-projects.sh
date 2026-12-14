#!/usr/bin/env bash
. "$(dirname "$0")/lib.sh"
P="$REPO_DIR/skills/build-from-phone/projects.sh"
fixture_new
is() { [ "$2" = "$3" ] && pass "$1" || { fail "$1"; printf '     want:\n%s\n     got:\n%s\n' "$3" "$2"; }; }
fixture_note Katzensprung 'x-repo: QNeih/katzensprung'
fixture_note "Guardian mail" 'x-repo: "QNeih/guardian"'
fixture_note "Guardian notes" 'x-repo: QNeih/guardian-notes'
fixture_note Media
pages=$(cd "$VAULT/wiki/projects" && pwd -P)

is "list: only pages with an x-repo, quotes dropped" "$(bash "$P" list "$VAULT")" "project: Guardian mail | repo: QNeih/guardian
project: Guardian notes | repo: QNeih/guardian-notes
project: Katzensprung | repo: QNeih/katzensprung"

is "find by page name, case ignored" "$(bash "$P" find "$VAULT" katzensprung)" "project: Katzensprung
page: $pages/Katzensprung.md
repo: QNeih/katzensprung"

is "find by repo name: the exact match beats a longer one" "$(bash "$P" find "$VAULT" guardian)" "project: Guardian mail
page: $pages/Guardian mail.md
repo: QNeih/guardian"

is "spaces and dashes count as the same" "$(bash "$P" find "$VAULT" guardian-notes)" "project: Guardian notes
page: $pages/Guardian notes.md
repo: QNeih/guardian-notes"

out=$(bash "$P" find "$VAULT" guard); rc=$?
is "several starts: candidates, exit 3" "$out $rc" "candidate: Guardian mail
candidate: Guardian notes 3"

out=$(bash "$P" find "$VAULT" sprung); rc=$?
is "a match anywhere when nothing starts with it" "$(head -1 <<<"$out") $rc" "project: Katzensprung 0"

out=$(bash "$P" find "$VAULT" media); rc=$?
is "a page without x-repo: none, reason, exit 1" "$out $rc" "project: none
reason: the page Media has no x-repo 1"

out=$(bash "$P" find "$VAULT" stoa); rc=$?
is "no match: none, reason, exit 1" "$out $rc" "project: none
reason: no project page with an x-repo matches stoa 1"

out=$(bash "$P" list "$FIX/nowhere"); rc=$?
is "no projects folder: none, exit 1" "$(head -1 <<<"$out") $rc" "project: none 1"

done_testing

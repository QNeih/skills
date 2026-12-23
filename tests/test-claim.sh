#!/usr/bin/env bash
. "$(dirname "$0")/lib.sh"
SK="$REPO_DIR/skills/work/claim.sh"
fixture_new; fixture_gh
R=QuinnNei/acme
c() { bash "$SK" "$@"; }
same() { [ "$2" = "$3" ] && pass "$1" || { fail "$1"; printf '     want: %s\n     got:  %s\n' "$3" "$2"; }; }
labeled() { printf '[{"event":"labeled","label":{"name":"bug"},"created_at":"2020-01-01T00:00:00Z"},{"event":"labeled","label":{"name":"in-progress"},"created_at":"%s"}]' "$1"; }

gh_can "api repos/$R/issues/1" '{"number":1,"state":"open","labels":[{"name":"bug"}]}'
gh_can "api repos/$R/issues/2" '{"number":2,"state":"open","labels":[{"name":"in-progress"}]}'
gh_can "api repos/$R/issues/3" '{"number":3,"state":"closed","labels":[]}'
gh_can "api --paginate repos/$R/issues/2/events?per_page=100" "$(labeled 2026-01-05T10:00:00Z)"

same "take: claims a free issue" "$(c take $R 1)" "claim: 1"
expect "take: sets the label" "$(gh_calls)" "api -X POST repos/$R/issues/1/labels -f labels[]=in-progress"
grep -q "POST repos/$R/labels " "$GH_LOG" && fail "take: an existing label is not created" || pass "take: an existing label is not created"

: > "$GH_LOG"
out=$(c take $R 2); rc=$?
same "take: a claimed issue stops with its time" "$out" "stop: 2 is claimed since 2026-01-05T10:00:00Z"
same "take: a claimed issue exits 3" "$rc" 3
grep -q POST "$GH_LOG" && fail "take: a claimed issue stays unchanged" || pass "take: a claimed issue stays unchanged"
out=$(c take $R 3); rc=$?
same "take: a closed issue fails" "$rc $out" "1 error: issue 3 of $R is not open"
same "take: a missing number fails" "$(c take $R)" "error: take needs an issue number"

mkdir -p "$FIX/nolabel" "$FIX/nogh"
printf '#!/usr/bin/env bash\ncase "$*" in "api repos/%s/labels/in-progress") exit 1 ;; esac\nexec "%s" "$@"\n' "$R" "$FIX/bin/gh" > "$FIX/nolabel/gh"
printf '#!/usr/bin/env bash\necho "gh: no access" >&2; exit 1\n' > "$FIX/nogh/gh"
chmod +x "$FIX/nolabel/gh" "$FIX/nogh/gh"
: > "$GH_LOG"
PATH="$FIX/nolabel:$PATH" c take $R 1 >/dev/null
grep -q "^api -X POST repos/$R/labels -f name=in-progress -f color=FBCA04" "$GH_LOG" && pass "take: creates a missing label" || fail "take: creates a missing label"
out=$(PATH="$FIX/nogh:$PATH" c take $R 1 2>/dev/null); rc=$?
same "take: a gh failure is an error, never a claim" "$rc $out" "1 error: issue 1 of $R could not be read"
out=$(PATH="$FIX/nogh:$PATH" c stale $R 2>/dev/null); rc=$?
same "stale: a gh failure is an error" "$rc $out" "1 error: the issues of $R could not be read"

: > "$GH_LOG"
same "release: removes the claim" "$(c release $R 2)" "released: 2"
expect "release: deletes the label" "$(gh_calls)" "api -X DELETE repos/$R/issues/2/labels/in-progress"
same "release: a free issue has none" "$(c release $R 1)" "claim: none"

now=$(date -u +%Y-%m-%dT%H:%M:%SZ)
gh_can "api --paginate repos/$R/issues?state=open&labels=in-progress&per_page=100" '[
 {"number":2,"title":"Forgotten"},{"number":12,"title":"Has a PR"},{"number":13,"title":"Fresh"},{"number":14,"title":"A PR","pull_request":{}}]'
gh_can "api --paginate repos/$R/pulls?state=open&per_page=100" '[{"body":"Closes QuinnNei/acme#12"},{"body":null},{"body":"Closes #22"}]'
gh_can "api --paginate repos/$R/issues/12/events?per_page=100" "$(labeled 2026-01-05T10:00:00Z)"
gh_can "api --paginate repos/$R/issues/13/events?per_page=100" "$(labeled "$now")"
same "stale: only old claims without a pull request" "$(c stale $R)" $'2\t2026-01-05T10:00:00Z\tForgotten'
done_testing

#!/usr/bin/env bash
. "$(dirname "$0")/lib.sh"
SYNC="$REPO_DIR/skills/wiki/brain-sync.sh"
export GIT_AUTHOR_NAME=t GIT_AUTHOR_EMAIL=t@acme.test GIT_COMMITTER_NAME=t GIT_COMMITTER_EMAIL=t@acme.test

new_brain() {
  fixture_new
  REMOTE="$FIX/remote.git"; BRAIN="$FIX/brain"
  git init -q --bare -b main "$REMOTE"
  fixture_repo "$BRAIN" "$REMOTE"
  git -C "$BRAIN" push -q -u origin main
}
remote_count() { git -C "$REMOTE" rev-list --count main; }
remote_files() { git -C "$REMOTE" ls-tree -r --name-only main; }

new_brain
echo "hello" > "$BRAIN/Inbox.md"
out=$(bash "$SYNC" "$BRAIN" 2>&1); rc=$?
[ "$rc" -eq 0 ] && pass "changed brain: exits 0" || fail "changed brain: exits 0 ($out)"
expect "changed brain: file is on the remote" "$(remote_files)" "Inbox.md"
expect "changed brain: commit message is the date" "$(git -C "$REMOTE" log -1 --format=%s main)" "$(date +%F)"

before=$(remote_count)
bash "$SYNC" "$BRAIN" >/dev/null 2>&1; rc=$?
[ "$rc" -eq 0 ] && pass "no change: exits 0" || fail "no change: exits 0"
[ "$(remote_count)" = "$before" ] && pass "no change: no new commit" || fail "no change: no new commit"

mkdir -p "$BRAIN/wiki/projects/Acme"
echo page > "$BRAIN/wiki/projects/Acme/page.md"
echo note > "$BRAIN/wiki/projects/Acme.md"
printf 'x' > "$BRAIN/.gitignore"
bash "$SYNC" "$BRAIN" >/dev/null 2>&1
files=$(remote_files)
expect "wiki folder: project note is committed" "$files" "wiki/projects/Acme.md"
grep -q 'wiki/projects/Acme/\|wiki/projects/Acme$' <<<"$files" && fail "wiki folder: left out of the commit" || pass "wiki folder: left out of the commit"
expect "wiki folder: ignore file not edited" "$(cat "$BRAIN/.gitignore")" "x"

git init -q -b main "$BRAIN/wiki/projects/Acme"
git -C "$BRAIN/wiki/projects/Acme" commit -q --allow-empty -m w
echo again > "$BRAIN/again.md"
bash "$SYNC" "$BRAIN" >/dev/null 2>&1
files=$(remote_files)
expect "wiki repo: other file is committed" "$files" "again.md"
grep -q 'wiki/projects/Acme/\|wiki/projects/Acme$' <<<"$files" && fail "wiki repo: left out of the commit" || pass "wiki repo: left out of the commit"

git -C "$BRAIN" remote set-url origin "$FIX/missing.git"
out=$(bash "$SYNC" "$BRAIN" 2>&1); rc=$?
[ "$rc" -eq 0 ] && pass "nothing to push: exits 0 offline" || fail "nothing to push: exits 0 offline ($out)"
git -C "$BRAIN" remote set-url origin "$REMOTE"

echo more > "$BRAIN/more.md"
git -C "$BRAIN" remote set-url origin "$FIX/missing.git"
out=$(bash "$SYNC" "$BRAIN" 2>&1); rc=$?
[ "$rc" -ne 0 ] && pass "failed push: exits non-zero" || fail "failed push: exits non-zero"
grep -qi 'missing.git' <<<"$out" && pass "failed push: prints git's message" || { fail "failed push: prints git's message"; echo "$out"; }

git -C "$BRAIN" remote set-url origin "$REMOTE"
bash "$SYNC" "$BRAIN" >/dev/null 2>&1; rc=$?
[ "$rc" -eq 0 ] && pass "unpushed commit: next run exits 0" || fail "unpushed commit: next run exits 0"
expect "unpushed commit: reaches the remote" "$(remote_files)" "more.md"

git -C "$BRAIN" checkout -q -b side
echo s > "$BRAIN/side.md"
bash "$SYNC" "$BRAIN" >/dev/null 2>&1
expect "no upstream: branch is pushed" "$(git -C "$REMOTE" ls-tree -r --name-only side)" "side.md"

done_testing

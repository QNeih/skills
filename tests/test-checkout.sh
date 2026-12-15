#!/usr/bin/env bash
. "$(dirname "$0")/lib.sh"
CHECKOUT="$REPO_DIR/skills/work/checkout.sh"
fixture_new
c="$FIX/app"; fixture_repo "$c"
mkdir -p "$c/src/deep" "$FIX/plain/sub"
fixture_worktree "$c" APP-1
wt="$c/.claude/worktrees/APP-1"
git -C "$c" worktree add -q "$FIX/wt-outside" -b other
ln -s "$c" "$FIX/link"

reads() { found=$(cd "$2" && bash "$CHECKOUT" "${@:3}" 2>&1); expect "$1: git" "$found" "git: $4"; expect "$1: dir" "$found" "dir: $5"; expect "$1: top" "$found" "top: $6"; }
reads "main checkout" "$c" "" yes "$c" "$c"
reads "subfolder" "$c/src/deep" "" yes "$c" "$c"
reads "ticket worktree" "$wt" "" yes "$c" "$wt"
reads "worktree outside the checkout" "$FIX/wt-outside" "" yes "$c" "$FIX/wt-outside"
reads "folder given as an argument" / "$c/src" yes "$c" "$c"
reads "symlink to the checkout" / "$FIX/link/src" yes "$c" "$c"
reads "folder without git" "$FIX/plain/sub" "" no "$FIX/plain/sub" "$FIX/plain/sub"
reads "inside the .git folder" "$c/.git" "" no "$c/.git" "$c/.git"

out=$(bash "$CHECKOUT" "$FIX/missing" 2>&1); rc=$?
expect "missing folder: error line" "$out" "error: folder $FIX/missing not found"
[ $rc -eq 1 ] && pass "missing folder: exits 1" || fail "missing folder: exits 1 (got $rc)"
done_testing

#!/usr/bin/env bash
# find-claude.sh (worktree.sh reads sessions through it): the claude on PATH wins; without one
# the installer's ~/.local/bin/claude is printed, also when it does not exist.
. "$(dirname "$0")/lib.sh"
fixture_new
find_it() { HOME="$FIX/home" PATH="$1" bash "$REPO_DIR/skills/work/find-claude.sh"; }
bare=/usr/bin:/bin
mkdir -p "$FIX/onpath" "$FIX/home/.local/bin"
for d in "$FIX/onpath" "$FIX/home/.local/bin"; do printf '#!/bin/sh\n' > "$d/claude"; chmod +x "$d/claude"; done
expect "claude on PATH wins over ~/.local/bin" "$(find_it "$FIX/onpath:$bare")" "$FIX/onpath/claude"
expect "not on PATH: falls back to ~/.local/bin" "$(find_it "$bare")" "$FIX/home/.local/bin/claude"
rm "$FIX/home/.local/bin/claude"
expect "neither: prints the installer's path" "$(find_it "$bare")" "$FIX/home/.local/bin/claude"
cmp -s "$REPO_DIR/skills/work/find-claude.sh" "$REPO_DIR/skills/send/find-claude.sh" && pass "send's copy matches" || fail "send's copy matches"
done_testing

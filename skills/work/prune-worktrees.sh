#!/usr/bin/env bash
# The old name of `worktree.sh prune`, kept for callers outside the skills. Same arguments,
# lines and exit codes: see worktree.sh.
exec bash "$(dirname "$0")/worktree.sh" prune "$@"

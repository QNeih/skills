#!/usr/bin/env bash
set -eu
root="${PROJECTS_ROOT:-$HOME/Projects}"
script="$root/dashboard/dashboard/start.sh"
[ -x "$script" ] || script="$root/dashboard/start.sh"
[ -x "$script" ] || { echo "error: dashboard repo not found: no start.sh in $root/dashboard/dashboard or $root/dashboard" >&2; exit 1; }
exec "$script" "$@"

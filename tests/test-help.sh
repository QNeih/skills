#!/usr/bin/env bash
. "$(dirname "$0")/lib.sh"
for f in "$REPO_DIR"/skills/*/*.sh; do
  grep -q '^print_help()' "$f" || continue
  name=${f#"$REPO_DIR/skills/"}
  out=$(cd / && bash "$f" --help 2>&1); rc=$?
  [ $rc -eq 0 ] && grep -qF "$(basename "$f")" <<<"$out" && pass "$name --help: exit 0, its usage" || fail "$name --help: exit 0, its usage"
  [ "$out" = "$(cd / && bash "$f" -h 2>&1)" ] && pass "$name -h: the same text" || fail "$name -h: the same text"
done
done_testing

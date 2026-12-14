#!/usr/bin/env bash
. "$(dirname "$0")/lib.sh"
mod="$REPO_DIR/mods/ticket-row"
claude=${CLAUDE_CODE_EXECPATH:-$(command -v claude)}
[ -n "$claude" ] && "$claude" plugin test --help >/dev/null 2>&1 \
  || { echo "skip ticket-row: no claude with 'plugin test' on this machine"; exit 0; }
out=$("$claude" plugin validate "$mod" 2>&1) && grep -q 'Validation passed' <<<"$out" \
  && pass "ticket-row: plugin validate" || { fail "ticket-row: plugin validate"; echo "$out" | tail -20; }
out=$("$claude" plugin test "$mod" 2>&1) && grep -qE '^ *0 fail' <<<"$out" \
  && pass "ticket-row: plugin test, $(grep -oE '[0-9]+ pass' <<<"$out")" || { fail "ticket-row: plugin test"; echo "$out" | tail -30; }
expect "ticket-row: the steps come from the status file alone" "$(grep -cE 'claim|review' "$mod/hooks/register.tsx")" "0"
done_testing

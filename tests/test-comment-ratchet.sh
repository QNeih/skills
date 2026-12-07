#!/usr/bin/env bash
. "$(dirname "$0")/lib.sh"
fixture_new
RATCHET="$REPO_DIR/skills/delete-comment/comment-ratchet.sh"
r="$FIX/repo"; fixture_repo "$r"
ratchet() { (cd "$r" && bash "$RATCHET" "$@" 2>&1); }
track() { git -C "$r" add -A; }
same() { [ "$2" = "$3" ] && pass "$1" || { fail "$1"; printf '     want:\n%s\n     got:\n%s\n' "$3" "$2"; }; }
exits() { [ "$2" -eq "$3" ] && pass "$1" || fail "$1: want exit $3, got $2"; }

printf '#!/usr/bin/env bash\n# shellcheck disable=SC2034\n# one\n  # two\necho hi\n' > "$r/a.sh"
printf '/// doc line\n// eslint-disable-next-line\n// real\nint x; // trailing\n' > "$r/b.cs"
printf 'x = 1  # noqa\n# real\ny = 2  # trailing\n' > "$r/c.py"
printf '# Heading\n' > "$r/notes.md"
printf 'echo no comments\n' > "$r/z.sh"
track

same "directives: a shebang and a shellcheck line are not counted" "$(ratchet list a.sh)" "3:# one
4:  # two"
same "directives: a C# doc line and an eslint line are not counted" "$(ratchet list b.cs)" "3:// real
4:int x; // trailing"
same "directives: a noqa line is not counted" "$(ratchet list c.py)" "2:# real
3:y = 2  # trailing"
same "a file that is no code has no comment lines" "$(ratchet list notes.md)" ""

out=$(ratchet init); rc=$?
exits "init: succeeds when the last tracked file has no comments" $rc 0
expect "init: says what the baseline allows" "$out" "comment-ratchet: baseline allows 6 comment lines."
same "init: one baseline line per file with comments" "$(cat "$r/.comment-baseline")" "2 a.sh
2 b.cs
2 c.py"
out=$(ratchet init); rc=$?
exits "init: refuses to overwrite a baseline" $rc 1
expect "init: names update instead" "$out" "comment-ratchet: .comment-baseline exists; use update."

out=$(ratchet); rc=$?
exits "check: passes at the baseline, the last tracked file comment-free" $rc 0
expect "check: prints the total" "$out" "comment-ratchet: ok (6 comment lines)"

echo '# three' >> "$r/a.sh"
out=$(ratchet); rc=$?
exits "rise: check fails" $rc 1
expect "rise: the file, its count and its baseline are named" "$out" "comment-ratchet: a.sh has 3 comment lines, baseline allows 2. Delete comments; 'comment-ratchet.sh list a.sh' shows them."
ratchet update >/dev/null; rc=$?
exits "rise: update fails too" $rc 1
expect "rise: update leaves the baseline as it was" "$(cat "$r/.comment-baseline")" "2 a.sh"

printf '#!/usr/bin/env bash\n# one\necho hi\n' > "$r/a.sh"
printf '# new\n' > "$r/new.sh"; track
out=$(ratchet); rc=$?
exits "new file: a comment in a file the baseline lacks fails" $rc 1
expect "new file: it is allowed zero" "$out" "comment-ratchet: new.sh has 1 comment lines, baseline allows 0. Delete comments; 'comment-ratchet.sh list new.sh' shows them."
printf 'echo new\n' > "$r/new.sh"

out=$(ratchet); rc=$?
exits "drop: check passes" $rc 0
expect "drop: check names update" "$out" "comment-ratchet: 1 fewer comment lines than the baseline; run 'comment-ratchet.sh update' to lock it in."
expect "drop: check leaves the baseline as it was" "$(cat "$r/.comment-baseline")" "2 a.sh"
out=$(ratchet update); rc=$?
exits "drop: update succeeds" $rc 0
expect "drop: update says what the baseline now allows" "$out" "comment-ratchet: baseline now allows 5 comment lines."
expect "drop: update lowers the file's line" "$(cat "$r/.comment-baseline")" "1 a.sh"
echo '# back' >> "$r/a.sh"
ratchet >/dev/null; rc=$?
exits "drop: the old count fails against the lowered baseline" $rc 1
printf '#!/usr/bin/env bash\n# one\necho hi\n' > "$r/a.sh"

mkdir -p "$r/vendor/lib"; printf '# theirs\n# theirs too\n' > "$r/vendor/lib/v.sh"; track
ratchet >/dev/null; rc=$?
exits "ignore file: without it, a vendored file's comments fail" $rc 1
printf '# third-party code\nvendor/*\n' > "$r/.comment-ratchet-ignore"
out=$(ratchet); rc=$?
exits "ignore file: a path matching one of its globs is skipped" $rc 0
expect "ignore file: the skipped file is not in the total" "$out" "comment-ratchet: ok (5 comment lines)"

out=$(cd "$FIX" && bash "$RATCHET" --help); rc=$?
exits "help: prints outside a repo" $rc 0
expect "help: names every mode" "$(grep -c 'comment-ratchet.sh  *\(init\|update\|list F\|  check\)' <<<"$out")" "4"

printf '<div>\n  {/* jsx */}\n  <b />{/* after */}\n</div>\n' > "$r/d.tsx"
printf '[InlineData(1)] // first case\nint y;\n' > "$r/e.cs"
printf '<!-- markup -->\n<p>x</p> <!-- after -->\n<p>y</p>\n' > "$r/f.html"
printf '<Project>\n  <!-- why -->\n</Project>\n' > "$r/g.csproj"
same "jsx: a {/* */} line and one after an element are counted" "$(ratchet list d.tsx)" "2:  {/* jsx */}
3:  <b />{/* after */}"
same "trailing: a comment after an attribute is counted" "$(ratchet list e.cs)" "1:[InlineData(1)] // first case"
same "markup: html comments are counted" "$(ratchet list f.html)" "1:<!-- markup -->
2:<p>x</p> <!-- after -->"
same "markup: project file comments are counted" "$(ratchet list g.csproj)" "2:  <!-- why -->"

done_testing

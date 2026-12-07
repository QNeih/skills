# skills

Rules for changing this repo. Terms: `GLOSSARY.md`.

## Git

- Ticket work goes through a PR, opened by the Factory (or by `/work` → `/send`). Quinn merges it; nothing merges a PR on its own.
- Any other skill change: commit straight to `main` and push.

## Skill text

- `SKILL.md` and every other file an agent reads (this file, a file a skill points to) follow the `writing-for-agents` skill. Load it before writing or reviewing one.
- Only a change that creates a skill, or rewrites most of an existing one, goes through the `skill-creator` skill, once: draft, then its eval loop. Where its writing guide disagrees with `writing-for-agents`, `writing-for-agents` wins.
- For a skill that writes to git, a board or the vault, `skill-creator`'s test runs happen inside a fixture from `tests/lib.sh`, so the real vault, real boards (GitHub Projects) and real projects stay untouched.

## README

A change that adds or removes a skill, or changes a skill's flow (its routes, its stops for Quinn, the skills it hands off to), updates, in the same change, the full flow diagram in `docs/workflow.md` and the skills table in `README.md`; the README's core-loop diagram too when the change touches `/work`, `/build` or `/send`.

## Code

- Code carries no comments. Each thing a comment used to hold has one home: a script's usage in its `--help` output, a why in an ADR under `docs/adr/`, a hack as a ticket on the board. Unclear code gets a better name or a well-named function.
- `bash tests/run.sh` runs the comment ratchet (`skills/delete-comment/comment-ratchet.sh`): it fails when a file holds more comment lines than its line in `.comment-baseline` allows. After deleting comments, run `bash skills/delete-comment/comment-ratchet.sh update`, which lowers the baseline.

## Tests

- A new script a skill runs gets a script test in `tests/test-*.sh`. `bash tests/lib.sh` prints the fixture builders and stand-ins a test can use. `bash tests/run.sh` passes before a commit.
- A change to the steps of a skill that has a live test (`tests/live-<skill>*.sh`) runs that file with `bash` before the commit, whatever the token cost. Run only that file, and report its result.
- A new skill is tested through `skill-creator`'s eval loop; write a live test for it only when Quinn asks.

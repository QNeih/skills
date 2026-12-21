# Architecture candidates

The weekly architecture review reads this file before it scans. Each entry is a deepening candidate from an earlier review that is not built. A verdict is Quinn's; the ones below are proposals until he settles them in the pull request that adds this file.

Verdicts:

- **build next**: the next review builds it, with no strength badge and no evidence bar.
- **wait for friction**: the review builds it only when it is `Strong` and meets the evidence bar.
- **rejected**: the review leaves it out unless its friction has grown since the date of the verdict.

Evidence: commits on `main` from 2026-11-23 to 2026-12-21 that changed two or more of the candidate's files together (copies of one script in several skills count as one file). Three sweeps are left out because they touched nearly every script for another reason: the comment deletion (4b90767), the origin module (b62daf6) and the main checkout module (905d9aa).

| # | Candidate | Proposed verdict | Commits, last 28 days |
| --- | --- | --- | --- |
| 1 | One owner for the run file | wait for friction | 0 |
| 2 | One owner for the board kind | wait for friction | 2 |
| 3 | One fixture module for the tests | wait for friction | 9 |
| 4 | The board step reads the project lookup | rejected | 1 |
| 5 | One question for "commits are safe" | rejected | 2 |
| 6 | The decision note asks the vault lookup | rejected | 0 |

## 1. One owner for the run file

Files: `skills/start-project/start.py`, `skills/start-project/runnable.sh`, `skills/send/stop-servers.sh`, `skills/send/preflight.sh`. Each reads `.claude/launch.json` with its own idea of an entry, a compose entry and a moved port; `start.py` writes a moved port and `preflight.sh` guesses it back from digits ([ADR 0006](adr/0006-a-dev-server-belongs-to-the-folder-it-runs-from.md)). First in the review of 2026-12-08, open again on 2026-12-15 ("Worth exploring", not `Strong`: the tests need `lsof` on macOS and the module would sit in two skills).

Evidence: none of the four files changed with another of them since the sweeps. Verdict: wait for friction.

## 2. One owner for the board kind

Files: `skills/*/settings.sh` (the `usual` table), `skills/*/project.sh` (an empty board means `github`), `skills/{work,send}/tickets.sh` (`case $BOARD`). Three scripts map the `board` line to a kind; a new kind touched all of them. Reviewed 2026-12-15 ("Worth exploring"). [ADR 0010](adr/0010-a-github-repos-tickets-are-plain-issues.md) makes `issues` the usual kind and leaves `github` read-only, so a further kind is unlikely.

Evidence: d5b538c (board states in the settings file) and b2635c2 (the settings script) changed two of the three. Verdict: wait for friction.

## 3. One fixture module for the tests

Files: `tests/lib.sh` and the test files that each carry their own `g`, `new_checkout`, `wt`, `commit` (`test-worktree.sh`, `test-prune-worktrees.sh`, `test-preflight.sh`, `test-decision-note.sh`, `test-settings.sh`, `test-tickets.sh`, `live-send.sh`). The copies have drifted (a numbered commit, a push with or without upstream). Reviewed 2026-12-08 ("Worth exploring", not `Strong`: the builders need options, and the gain is in tests only).

Evidence: nine commits changed two or more of these files, but most are a feature that changed its own test and a neighbour, not a change to a fixture rule. The bar is met on paper only. Verdict: wait for friction.

## 4. The board step reads the project lookup

Files: `skills/*/board.sh` (`create`), `skills/*/project.sh`. `board.sh create` works out the main checkout, repo, owner, key and number with its own copy of the rules `project.sh` prints. Reviewed 2026-12-08 ("Speculative"). The main checkout and the origin now each have an owner, so the copy that is left is small, and with plain issues only `create --issues` is on the daily path.

Evidence: one commit (b2635c2). Verdict: rejected.

## 5. One question for "commits are safe"

Files: `skills/{work,send}/worktree.sh` (`cmd_ensure`, `cmd_finish`, `delete_session_branches_without_worktree`, `verdict`). The rule of [ADR 0001](adr/0001-a-branch-or-worktree-goes-only-when-its-commits-are-safe.md) is composed from `unpushed` and `merged_pr` at four sites. Reviewed 2026-12-08 ("Speculative": the sites differ by design, so one function would get a flag per caller).

Evidence: the seam sits inside one script, so no two of its files change together; the two commits found (4cbfd90, 06d05b2) changed `worktree.sh` and its tests. Verdict: rejected.

## 6. The decision note asks the vault lookup

Files: `skills/send/decision-note.sh`, `skills/wiki/vault-lookup.sh`. Both hold the same twelve-line loop and name rule over the vault's project pages. Reviewed 2026-12-08 ("Speculative"); [ADR 0007](adr/0007-scripts-run-on-macos-and-on-git-for-windows.md) keeps that name rule in three scripts on purpose.

Evidence: none since the sweeps. Verdict: rejected.

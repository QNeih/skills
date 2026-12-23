---
name: send
description: Ship the current branch on any board — commit by concern, fix its leftovers, rebase, lint, test, push, open or reuse the PR, move the ticket (on GitHub, the PR's `Closes` line closes it on merge), then clean up the branch, the ticket worktree and the ticket's files. A ticket branch with nothing on it is closed instead; the ticket closes with the reason, same cleanup. Closes the flow /work starts.
argument-hint: "[draft] [notes for the commit and PR wording, or the close reason]"
---

# Send

`/send` ships the current branch: commit, fix its leftovers, rebase onto the base branch, lint, test, push, open or reuse the PR, move the ticket on its board (GitHub: the PR body's `Closes` line closes it on a merge into the default branch; after a merge on send into another base, `/send` closes it), then write the ticket's decision note into the brain, stop the ticket's dev servers and delete the branch, the ticket worktree and the ticket's `.scratch/` and `.handoffs/` files. A ticket whose branch has nothing on it is **closed** instead: no commit, push or PR, the ticket closes with the reason, and the same cleanup runs. Typing `/send` is Quinn's go-ahead to commit, push and delete; there is no review step. Step 2 decides the send's **mode**, and the mode names the steps that run; each of them runs unless it says stop.

`$ARGUMENTS`: the word `draft` → open the PR as draft. Other text → context for the commit and PR wording, or the reason on a close; without git, it may name the ticket id.

## Text rules

For commit messages, the PR title and body, and anything written to a tracker:

- Describe the change, nothing else. Each message ends on its last line of content: this skill overrides the harness attribution, so no `Co-Authored-By` trailer, no "Generated with" footer, no tool, IDE or assistant names.
- PR body: `## Summary` bullets first, then the `Follow-up:` lines (step 4), the tracker's link line last (step 7). A testing checklist only if `$ARGUMENTS` asks for one.

## Session status

`ticket-status.sh` owns the **steps** of a ticket session and its **status file**, which the session title and the app's ticket row read. Where a step below says **Status**, and the send has a ticket, record that step:

```bash
bash ${CLAUDE_SKILL_DIR}/ticket-status.sh set --ticket <id> --step <step> [--as <word>] [--ticket-url <link>] [--pr-url <url>]
```

In a Claude app session, then rename this session to the text of its `title:` line (`SKL-142 · 4/5 send`): `mcp__ccd_session_mgmt__set_session_title` with `session_id: "self"`, loaded through ToolSearch when it is only listed. Every other session lacks that tool and has nothing to rename itself with: there the recorded step is all of **Status**, and the report stays silent about the title. An `error:` line of the script → report it as could not fix, and go on.

## 1. Project and ticket

The projects root is set in `~/.claude/CLAUDE.md` (a project `CLAUDE.md` may replace it). Run from the current folder:

```bash
PROJECTS_ROOT=<projects root> bash ${CLAUDE_SKILL_DIR}/project.sh
```

`<dir>` is its `dir:` line: the main checkout, or the project folder without git. **Git** means `git -C <dir> rev-parse` succeeds (a session started in a linked worktree runs plain `git rev-parse` in its own folder). Its `board:` line is the board: `github`, `issues`, `jira`, or another tracker's link or text; `repo:` is the GitHub board's repo (`owner/name`, the code repo). `board: none` or `project: none` → no board from the lookup; go on.

**Session started in a linked worktree** (`git rev-parse --git-dir` differs from `git rev-parse --git-common-dir`): one plain command per call for any line that contains `git`, even in a path or an argument (no `&&`, `;` or pipe), and no `git -C <dir>` to the main checkout.

Find the ticket's **ticket files** with the script that owns their layout and **ticket header**:

```bash
bash ${CLAUDE_SKILL_DIR}/ticket-files.sh find [<id>]
```

- **Git**: a session started in the main checkout that works on its ticket in the ticket worktree `/work` made (`<dir>/.claude/worktrees/<id>`) → `cd` there first; steps 1–10 run in it. Run `find` there, with no id.
- **No git**: run `find` in `<dir>`, with the id when `$ARGUMENTS` names one.

Its lines: `id:`, `ref:`, `branch:`, `base:`, `board:` and `title:` (the ticket header), `root:` (where the files were found: step 10 deletes them there), `folder:`, `ticket:` (the `ticket.md`) and `handoff:`.

- `id:` with no `ticket:` line (hand-cut branch, no files) → the id is the ticket's and also its ref; the board is the lookup's.
- An `error:` line (exit 1) → stop and show its message.
- `id: none` → no ticket. With git: the PR goes out without one, no board move, no ticket files deleted. Say so. Without git: stop and print this line as is: `Nothing to send: no ticket in <dir>/.scratch.`
- `candidate:` lines (exit 3, no git only) → keep the ones whose ticket is in the project's `progress` state on the board (below; GitHub: `bash ${CLAUDE_SKILL_DIR}/tickets.sh show <n>` prints `status`; with `board: issues`, keep the open ones); exactly one → run `find` again with its id, otherwise list them and ask.

The board is the lookup's `board:`; `ticket.md`'s `board:` link names the Jira site and project. The steps are the same on every board. What a board does lives in its **board file**: its **Move** (the ticket to a state, with a comment), **File** (a new ticket) and **Link** (the PR's title and the ticket's line in its body).

| Board | Board file |
| --- | --- |
| GitHub Project (`board: github`), or the code repo's issues without one (`board: issues`) | `${CLAUDE_SKILL_DIR}/GITHUB.md` |
| Jira (`board: jira`, or a link on an Atlassian site) | `${CLAUDE_SKILL_DIR}/JIRA.md` |
| Any other link or text, e.g. Azure DevOps | `${CLAUDE_SKILL_DIR}/OTHER.md` |

What differs per project is a value in the **settings file**. A **board state** (`progress`, `review`, `close`, `done`) names the column a step moves the ticket to, and `followups` says whether follow-ups are filed (`file`) or Quinn is asked (`ask`):

```bash
bash ${CLAUDE_SKILL_DIR}/settings.sh get <dir> <name>
```

It prints the project's value, else the usual one for the kind of board. Nothing printed for a board state → ask Quinn once: "Which state does <what the step does: a PR opening, closing a ticket without code, finishing it without git> move a ticket to in <project>? Name the state, or `leave`." Save the answer with `bash ${CLAUDE_SKILL_DIR}/settings.sh publish <dir> <name> "<answer>"` (in a customer repo it is only saved, not committed); a `could not fix:` line → report it as could not fix, with its cause. No settings file (`board: none` or `project: none`) → ask, don't save, and treat `followups` as `ask`.

**Decisions**, with a `ticket.md`: step 9 copies its `## Decisions` section into the brain and step 10 deletes the file, so the section is settled now, before anything is committed.

```bash
bash ${CLAUDE_SKILL_DIR}/decision-note.sh --check --ticket <ticket.md>
```

- `decisions: ok` or `decisions: none` → go on.
- `decisions: empty`, or `error: decision line …` → follow `${CLAUDE_SKILL_DIR}/DECISIONS.md` (it fills an empty section and repairs a refused line, and stops for Quinn when a reason is unknown), then run the check again.

**Done when:** `<dir>`, git or not, and the ticket (id, ref, board) or "no ticket" are known, and with a `ticket.md` the check printed `decisions: ok` or `decisions: none`.

## 2. Preflight

Run in the folder step 1 settled on, with git or without:

```bash
bash ${CLAUDE_SKILL_DIR}/preflight.sh
```

It fetches `origin` and prints the facts the later steps read:

- `host:`, `branch:` and `base:` → `<host>`, `<branch>` and `<base>`.
- `run-file: restored` → a dev server's port was moved for this session in `.claude/launch.json`, and the script put the file back; go on. `run-file: edited` → the run file changes more than a port: stop and ask which of its lines to commit, and restore the others. That leaves the file without a diff → run the script again.
- `staged:` lines → stop and ask: unstage (`git restore --staged .`) or say how to treat the staged hunks.
- `change:` lines → the **change set**. `commit:` lines → the **branch commits**, pushed or not.
- An `error:` line (exit 1) → stop and show it. It names `cannot open '.git/FETCH_HEAD'` → rerun the call unsandboxed.

Its last line, `mode:`, is the send's mode. It holds whatever a later command prints; only a new run of this script replaces it, and two places call for one: a run file restored in full (above), and a rebase that leaves nothing on the branch (step 5). Each mode's steps, in order:

- `pr` → steps 3–11.
- `push-only` → steps 3–6, then 11. The host takes no PR, so no `gh` call is made, and the branch, the ticket and its files stay as they are.
- `close` → the ticket's branch has nothing on it. Reason: `$ARGUMENTS` without the word `draft`; empty → ask Quinn for one line and wait, changing nothing before the answer. Then step 4's collecting alone (its observations are the close's follow-ups), then steps 8–11.
- `no-git` → steps 8–11.
- `nothing` → no ticket, and nothing on the branch: stop and print this line as is: `Nothing to send: <branch> has no changes against <base>.`

Steps 9 and 10 run only once the send has **landed**: the ticket's outcome is on record. Not landed → skip both and say why.

- `pr`: step 7 ended with an `OPEN` PR or one it merged, whatever step 8 did.
- `close`: step 8 moved the ticket to its `close` state, or that state is `leave`.
- `no-git`: step 8 moved the ticket to its `done` state, or that state is `leave`.

**Status**, unless the mode is `nothing`: `send`, with `--ticket-url` when step 1's `board:` line is a link.

**Done when:** the script printed its `mode:` line, no hunks are staged, the run file holds no edit Quinn has not decided on, and a close has its reason.

## 3. Commit

Change set empty → skip and say "no uncommitted changes; sending the branch commits".

1. Read `git diff`, the untracked files, and `git log -10 --format=%s` for the repo's subject style.
2. Plan one commit per concern: refactor apart from behaviour, unrelated areas apart; prep (renames, moves) before what depends on it. Show the plan: ordered subjects, paths or hunks each.
3. Per commit: `git add <paths>`. A file split across commits → write that commit's hunks to a patch in a temp dir and `git apply --cached <patch>`. Then `git commit -m "<subject>" -m "<body>"`: subject imperative, about 50 chars, no period; body 1–4 lines the staged diff supports.

**Done when:** `git status --porcelain` shows only `.scratch/` and `.handoffs/` paths, and every planned subject is in `git log`.

## 4. Leftovers

A **leftover** is something still wrong or unfinished on the branch. Collect them from the handoff and from this session's reports, its sub-agents' reports included. Sort each one:

- **Own**: the ticket's change broke it or left it unfinished.
- **Breaking**: a build, a lint run, a test or data fails or is lost now, inside or outside the ticket.
- **Observation**: it breaks nothing and lies outside what the ticket's change touched. In doubt → own.

Fix every own and breaking leftover now, each in its own commit on `<branch>`, so Quinn can revert one alone. A sizable fix (several files, or the cause is still unknown) → hand it to a subagent with the Agent tool: the leftover, the worktree path, "commit the fix as one commit on `<branch>`", and that its commit message describes the change only: no `Co-Authored-By` trailer, no "Generated with" footer, no tool, IDE or assistant names.

A fix that fails → discard its uncommitted changes and note the leftover as **could not fix**, with its cause, for the report.

A **follow-up** is a leftover that stays unfixed: an observation, or a could not fix. Each one is **handled** once: by step 7 when the PR exists, on a close by step 8 when the ticket is closed or moved. Handling gives it a **line**, by the settings file's `followups` (step 1):

- `followups` is `file` → file its ticket through the board file's **File**. Title: what is to be done, in the language and style of the sent ticket's title. Body: what is wrong and where; for a could not fix, its cause; last line `Found while sending <PR url>.`, on a close `Found while closing <ref>.` Its line: `Follow-up: <ref of the new ticket> <what, where>`. The filing fails → its line carries no ref, and the output goes into the report verbatim as could not fix.
- `followups` is `ask` → its line: `Follow-up: <what, where>`. Step 11 asks Quinn about it.

`<what, where>` names the place (file, command or component) and the fault. The ref follows `Follow-up:` directly (a line the board file's **File** prints is used as printed), and the line is worded without `close`, `fix` or `resolve` in any form, so a merge leaves the filed ticket open.

A follow-up that is not handled (a stop before step 7, `push-only` mode, or a close whose ticket neither closed nor moved) → with a ticket, append it to `.handoffs/HANDOFF-<id>.md` as one line, `Unfixed: <what, where>` and for a could not fix its cause, unless the handoff already holds it. The next `/send` collects it from there.

None collected → say "no leftovers" and go on.

**Done when:** every collected leftover is fixed in its own commit or is a follow-up (a could not fix has its cause), and the tree is clean as after step 3.

## 5. Rebase, lint and test

In this order. A lint or test run that exits non-zero is a breaking leftover: fix it as step 4 says, then run Lint and Test again, until both exit 0. Could not fix → stop, and show the output and the cause. A stop in any of the three means nothing is pushed.

**Rebase**: `git rebase origin/<base>`, so the PR can't conflict with what merged since the branch was cut.

- Conflict → resolve it with the Skill tool `resolving-merge-conflicts`. A hunk that `ticket.md` and both sides leave undecided → `git rebase --abort`, stop and name the conflicting files.
- It fails for another reason → stop and show the output.
- `git rev-list origin/<base>..HEAD` prints nothing afterwards (`<base>` already holds every change) → the branch has nothing on it: run step 2's script again. Its mode (`close` or `nothing`) replaces the earlier one, as step 2 says.

**Lint**

Paths: `git diff --name-only origin/<base>...HEAD` that still exist. This covers commits made before `/send` too.

1. For each path, walk up to the nearest directory (not above `git rev-parse --show-toplevel`) whose `package.json` has a `lint-fix` script. Run `npm run lint-fix` once in each distinct directory.
2. Non-zero exit → a breaking leftover (above).
3. No such directory → say so and go on.
4. `git status --porcelain` shows changes outside `.scratch/` and `.handoffs/` → commit them all as one commit, `Apply lint fixes`.

**Test**: at `git rev-parse --show-toplevel`, the first of `test.sh` and `tests/run.sh` that exists → `bash <script>` from there. Non-zero exit → a breaking leftover (above). Neither exists → say "no test.sh or tests/run.sh: tests not run" and go on.

**Done when:** `git merge-base --is-ancestor origin/<base> HEAD` succeeds, every lint-fix run and the test script exited 0 (or the project has no test script), and the tree is clean again.

## 6. Push

```bash
bash ${CLAUDE_SKILL_DIR}/push.sh [--ticket <id>]
```

With the ticket's id when the send has a ticket. It pushes the branch with `--force-with-lease`, because the rebase may have rewritten commits that `/work` already pushed. An `error:` line (exit 1) → stop and show the output; it names `Operation not permitted` → rerun the call unsandboxed.

**Status**: nothing to record by hand. Where the host takes no PR, the push is the send's last step and the script records it as `pushed`; it then prints a `title:` line, and an app session renames itself to it as above.

**Done when:** `origin/<branch>` equals `HEAD`.

## 7. PR

`gh pr view --json url,state,body`: `state` is `OPEN` → reuse it; a body that lacks the board file's link line gets it as the last line, through `gh pr edit --body`. Otherwise (no PR, or only merged or closed ones):

```bash
gh pr create --base <base> --assignee @me [--label <label>] --title "<title>" --body "<body>" [--draft]
```

- `--draft`: only when `$ARGUMENTS` has the word `draft`.
- Label from `<branch>`'s prefix, case-insensitive: `hotfix/` → `hotfix`; `bugfix/` → `bugfix`; `feature/` → `feature`, else `enhancement`. Take the first of these that `gh label list` shows. None exists, or another prefix → open without a label and say so.
- Title: as the board file's **Link** says; no ticket → the gist of the change alone.
- Body: `## Summary` bullets from `ticket.md` and the commit subjects, then the board file's **Link** line, last. No ticket → no link line.

**Follow-ups**, once the PR exists. Compare each of step 4's follow-ups with the `Follow-up:` lines of the PR body. A line is that follow-up's line when it names the same place and the same fault; a line about another place or another fault is not.

- Its line carries a ref → an earlier `/send` filed it: change nothing; `<m>` of the ref is its ticket, for the report.
- Its line carries no ref, and `followups` is `file` → the earlier filing failed: handle it now (step 4) and put the ref into that line.
- Its line carries no ref, and `followups` is `ask` → keep the line; step 11 lists it again.
- No line → handle it (step 4) and add its line.

Then `gh pr edit <url> --body` writes the body with the new and changed lines: one per follow-up, before the link line, or as the body's last lines when it has no link line.

**Merge on send**: a `CLAUDE.md` rule says to merge this repo's PRs on send, and the PR isn't a draft → `gh pr merge <url> --squash --delete-branch`. It fails → stop and show the output; the board move and cleanup don't run.

**Conflicting PRs**: `gh pr list --state open --limit 100 --json number,title,headRefName,mergeable`. Every PR whose `headRefName` is not `<branch>` and whose `mergeable` is `CONFLICTING` goes into the report with its number, title and branch. `UNKNOWN` (GitHub works it out only once asked, so this is usual right after a merge) → run the list again right before the report (step 11); still `UNKNOWN` → report that PR as not yet checked. Their branches stay as they are: each one is rebased by `/send` in its own ticket's session.

**Status**, once you hold the PR's URL: `pr`, with `--pr-url <url>`.

**Done when:** you hold the URL of an `OPEN` PR for `<branch>` (or, merged on send, a `MERGED` one), or the reason there is none; every follow-up has exactly one `Follow-up:` line in the PR body, with its ref when `followups` is `file`, unless its filing failed; and every other open PR is noted as conflicting or `UNKNOWN`, or left out as mergeable.

## 8. Board

No ticket → skip and say so. In `pr` mode it runs even when step 7 ended without a PR: the branch is pushed.

One move through the board file's **Move**, to the board state (step 1) the mode names:

- `pr`, the PR open or none → `review`, with the comment `PR: <url>` when there is a PR. `review` and `progress` name the same state → no move: `/work`'s claim already put the ticket there.
- `pr`, merged on send → the board file's **Link** says what the merge needs.
- `close` → `close`, as a close without code, with the comment `Closed without code: <reason>`.
- `no-git` → `done`, with the comment `Done: <$ARGUMENTS, else finished>`.

The state is `leave` → don't move the ticket; report "move <ref> on the board yourself" with its link.

**Follow-ups on a close**: the ticket is moved to its `close` state (or that state is `leave`) → handle each one (step 4); with no PR, the lines go into the report only. The close or move failed → they are not handled: step 4 says where they go. That order keeps a second `/send` from filing one twice.

**Release**, once the send has landed (step 2): the board file's **Release**, where it has one. The ticket branch on `origin`, or the closed ticket, shows from here on that the ticket is taken.

**Status**, once the ticket is closed or moved: on a close `pr`, with `--as closed`; in `no-git` mode `pr`, with `--as done`.

**Done when:** the ticket is in the state the mode names (after a merge on send, the state the board file's **Link** names), or the reason it isn't is reported; a landed send has run **Release** where the board file has one; on a close, every follow-up is handled or, after a failed close, in the handoff.

## 9. Decision note

A **decision note** is a source in the brain's `raw/<Name>/` folder: the ticket's decision lines, and the ADRs and glossary entries the branch added or changed. For a landed send (step 2) with a ticket; no ticket → skip and say so. With git, run it where steps 2–8 ran, on `<branch>`, before step 10's `git fetch`: the ADR and glossary diff needs `origin/<base>` as it was before a merge on send.

```bash
VAULT=<vault> bash ${CLAUDE_SKILL_DIR}/decision-note.sh --ticket <ticket.md> --project <project> [--base <base>] [--close "<reason>"]
```

- `<vault>`: the `Vault:` path in `~/.claude/CLAUDE.md`. `<project>`: the lookup's `project:` line; `none` → the name of `<dir>`.
- `--base <base>`: with git, so the note copies every ADR and glossary entry the branch added or changed. `--close`: on a close, with its reason, which the script adds as one more decision line.
- `note: <path>` → written. The vault stays uncommitted: the Stop hook running `brain-sync.sh` commits it.
- `note: none` → nothing to write; keep its `reason:` line for the report.
- `error: decision line without <label> in <ticket.md>: <line>` → the script wrote no note (a line changed since step 1's check). Repair it as `${CLAUDE_SKILL_DIR}/DECISIONS.md` says and rerun the script.
- Another `error: <cause>` → could not fix, with that cause.

**Done when:** the script printed a `note:` line or an `error:` no rewrite can clear, or the skip is noted.

## 10. Clean up

For a landed send (step 2).

- **Git** (`pr` and `close`):
  1. Dev servers, with a ticket: the ticket worktree `<dir>/.claude/worktrees/<id>` exists → `bash ${CLAUDE_SKILL_DIR}/stop-servers.sh <dir>/.claude/worktrees/<id>`. It stops every process that listens on a TCP port from inside that folder and the compose projects its run file starts, and prints one `stopped:` line each. A `skipped:` line → put it in the report. An `error:` line → show it and stop. No ticket worktree (the ticket was worked in the main checkout) → stop nothing and say so: a server listening there may be one Quinn runs.
  2. Finish the branch, from the folder steps 2–9 ran in, as one plain command:

     ```bash
     bash ${CLAUDE_SKILL_DIR}/worktree.sh finish --branch <branch> --base <base> [--id <id>] [--root <root>] [--close]
     ```

     `--branch` is step 2's `<branch>`, always passed: a merge on send in the main checkout has already switched to `<base>` and deleted `<branch>`, and the script then skips that part and does the rest. `--id` with a ticket; `--root` the `root:` line of step 1's `find`, when it printed one; `--close` on a close. It fetches `origin` and checks that `origin`, or a merged PR, holds every commit of `<branch>`. Then it leaves and deletes `<branch>` (on a close, on `origin` too), deletes the stale session branches, fast-forwards the base branches, deletes the ticket's files and removes the ticket worktree. Its lines go into the report (step 11):
     - `head:`, `removed:` and `updated:` lines → what it did. `removed: <dir>/.claude/worktrees/<id>` → that folder is gone: every later command runs from `<dir>`.
     - `kept: <what> — <reason>` → it stays, for that reason. `could not …` as the reason → report it as could not fix.
     - `kept: <path> — sessions unknown` and a `sessions error: <msg>` line → the script could not read `claude agents` in 3 tries, so the worktree stays. `<msg>` names `Operation not permitted`, `EPERM`, `EACCES`, `permission` or `sandbox` → rerun the same `finish` command unsandboxed. Any other `<msg>` → rerun it once as it was. Still unknown → report both lines as they are. Never run `claude agents` yourself or tell Quinn to.
     - `claude rm <session id> — <path>` → a background session works in the ticket worktree (this one, when it was started with `claude --bg -w <id>`), so the worktree goes with the session: report the command `claude rm <session id>` for Quinn to run. `uncommitted:` lines beside it → name those files too: `claude rm` refuses while they exist.
     - A last line `stop: <reason>` (exit 3) → stop and show the output. Either `origin` lacks commits of `<branch>` and nothing is deleted yet, or files are left in the ticket worktree: its `uncommitted:` lines name them. Once Quinn has cleared the cause, the same command finishes what is left.
     - An `error: <cause>` line → stop and show it. It names `cannot open '.git/FETCH_HEAD'` → rerun the call unsandboxed.
- **No git** (`no-git`): `bash ${CLAUDE_SKILL_DIR}/ticket-files.sh remove <id> --root <root>`, `<root>` the `root:` line of step 1's `find` (no `root:` line → leave out `--root`). It prints one `removed:` line per path; other tickets' files stay.

**Done when:** with git, `worktree.sh finish` printed no `stop:` or `error:` line and each of its `kept:` and `claude rm` lines is noted for the report, or its stop or error is shown; without git, `ticket-files.sh remove` printed its lines; or the skip is noted.

## 11. Report

- commits, one subject each (leftover fixes and lint commit included)
- rebase: "up to date", or the `origin/<base>` commit it moved onto and the files whose conflicts were resolved
- tests: the script that ran, or that the project has none
- the mode, then: PR URL, new or reused, and whether it was merged on send; `push-only` → the line `PR on <host> not supported`, with step 1's `<host>` in place of the placeholder; on a close, "closed without code" and the reason
- decisions: "from the ticket", or the decision lines step 1 wrote, one each, or that it wrote `none` because the work held no choice; and each line it rewrote
- decision note: its path, or "no decision note" and the `reason:` or `error:` line
- other open PRs that conflict (number, title, branch) or are not yet checked; none → "no other PR conflicts"
- board state of the ticket: its new state, or the state it kept and why; with an open PR, also the report line the board file's **Link** gives, where it has one
- stopped dev servers, one `stopped:` line each, or why none were stopped
- from `worktree.sh finish`: deleted branches (local and, on a close, on origin), current branch or detached `HEAD`, removed paths
- the ticket worktree: removed, or the `claude rm <session id>` command that removes it with its session, and any files that block that
- what it could not fix, each with its cause, or "nothing left unfixed"
- follow-ups, one line each, or "no follow-ups"; for each, the first case that fits:
  - not handled → "not filed", why (the stop, `push-only` mode, or the failed close), and that the handoff holds it
  - a filed ticket → `<id>: <what>`, `<id>` the new ticket's id as the board file's **File** names it (its `report:` line as printed, where File prints one), and whether this run or an earlier one filed it
  - its filing failed → "not filed", with the cause as could not fix
  - `followups` is `ask` → listed, with "from an earlier send" when its line was already in the PR body; the report's last line then asks Quinn: `File a ticket for which of these follow-ups?`
- session and base branches kept and why (`kept: branch` lines); fast-forwarded branches (`updated: branch` lines)
- every skipped step and why

**Done when:** the report has a line for each item above.

---
name: work
description: Start a ticket from the project's board — claim it, cut its branch, import it to .scratch, then start the route that works on it.
argument-hint: "[KEY-12 | 12], or nothing to pick from the open tickets"
---

# Work

`/work [KEY-12|12]` starts one ticket: claim it on the project's board, cut its branch, import it to `ticket.md`, write the handoff, then print the route and start it. Without an argument it offers the open tickets to choose from. `/send` ships the work later.

The steps are the same on every board. What a board does at a step lives in its **board file**, read once in step 1:

| Board | Board file |
| --- | --- |
| GitHub Project (`board: github`), or the code repo's issues without one (`board: issues`) | `${CLAUDE_SKILL_DIR}/GITHUB.md` |
| Jira (`board: jira`, or a link on an Atlassian site) | `${CLAUDE_SKILL_DIR}/JIRA.md` |
| Any other link or text, e.g. Azure DevOps | `${CLAUDE_SKILL_DIR}/OTHER.md` |

What differs per project is a value in the **settings file**. A **board state** names the column a step moves the ticket to. `/work` moves the ticket to `progress`; a board file's **States** may also read `review`:

```bash
bash ${CLAUDE_SKILL_DIR}/settings.sh get <dir> <state>
```

It prints the project's value, else the usual one for the kind of board. Nothing printed → ask Quinn once: "Which state does <starting work on a ticket, or a PR opening> move a ticket to in <project>? Name the state, or `leave`." Save the answer with `bash ${CLAUDE_SKILL_DIR}/settings.sh publish <dir> <state> "<answer>"` (in a customer repo it is only saved, not committed); a `could not fix:` line → report it as could not fix, with its cause. No settings file (`board: none` or `project: none`) → ask, don't save.

## Session status

`ticket-status.sh` owns the **steps** of a ticket session and its **status file**, which the session title and the app's ticket row read. Where a step below says **Status**, record that step:

```bash
bash ${CLAUDE_SKILL_DIR}/ticket-status.sh set --ticket <id> --step <step> [--ticket-url <link>]
```

In a Claude app session, then rename this session to the text of its `title:` line (`SKL-142 · 1/5 claim`): `mcp__ccd_session_mgmt__set_session_title` with `session_id: "self"`, loaded through ToolSearch when it is only listed. Every other session lacks that tool and has nothing to rename itself with: there the recorded step is all of **Status**, and the report stays silent about the title. An `error:` line of the script → report it as could not fix, and go on.

## 1. Project and board

Run from the project folder (a worktree works too):

```bash
bash ${CLAUDE_SKILL_DIR}/project.sh
```

- Follow `${CLAUDE_SKILL_DIR}/BOARD.md` to get the board (no board yet → it asks the board question), then read the board's file.
- `<dir>` is the `dir:` line: the main checkout, or the project folder without git. **Git** means `git rev-parse` succeeds in the project folder; without git, skip every git step and write no branch anywhere.
- With git, prune the project's **finished worktrees**:
  - Run `bash ${CLAUDE_SKILL_DIR}/worktree.sh prune` from the same folder.
  - Print its output to Quinn: one line per worktree, removed or kept with the reason, and its last `sessions error:` line when there is one.
  - Pass every `claude rm <id> — <path>` line on to Quinn as a command to run: that worktree is finished, and the command removes it with its session.
  - A non-zero exit → report it as could not fix, with the output, and go on.

**Done when:** project, `<dir>`, board and git-or-not are known, the board file is read, and with git the prune has run or is reported as could not fix.

## 2. Pick the ticket

- `$ARGUMENTS` matches `[A-Z][A-Z0-9]+-[0-9]+` → that id.
- Digits, with or without `#` → on a number-only tracker (`OTHER.md` › Ids) the digits are the id; else `<key>-<digits>`, `<key>` from the lookup's `key:`. No key → on GitHub the digits are the id; elsewhere stop and ask for the full id.
- A number-only tracker's ref (`AB#1234`) → its number is the id. A GitHub ref (`owner/repo#12`) → its number, read as digits above.
- Empty → the board file's **Pick** gives the ranked list of unblocked tickets; then **Choose**.
- Anything else → stop and ask for a ticket.

**Choose**, only without an argument:

1. Print the ranked list to Quinn as text, before any other call: one line per ticket, top first, in the form the board file's **Pick** gives (`SKL-12 · <title>`).
2. Which ticket. One ticket listed → that one. Several → ask Quinn one question with AskUserQuestion, "Which ticket do you want to start?": its options are the top four of the list in their order, each with the id as label and the title as description, and Quinn may name another id instead. The question cannot be asked (no such tool, or the call is refused, as in a run nobody watches) → the top ticket.
3. Where it runs. The tool `mcp__ccd_session__start_session` exists, loaded or listed for ToolSearch (a Claude app session) → the ticket gets a session of its own:
   - Call it with `initiation: "user_asked"`, `title: "<id> · <ticket title>"` cut to 59 characters, `name` the id in lower case, `prompt: "Run /work <id>: invoke the work skill with the argument <id>."` and `background: "Quinn chose ticket <id> (<ticket title>) from the open tickets of <project>'s board, through /work without an argument. This session works on that one ticket."`
   - `use_worktree`: `false` when this session runs in the main checkout (`git rev-parse --git-dir` and `git rev-parse --git-common-dir` name the same folder), so that session's `/work` cuts the ticket worktree itself; `true`, with `branch_name: "<id>"`, when this session runs in a linked worktree. Without git, leave both out.
   - It started → print `Started <id> in its own session: <the session's name>` and end here: the steps below run in that session.
   - It is refused → print the refusal and go on in this session.

   No such tool → go on in this session.

A ticket that goes on in this session: the board file's **Find**, then **Status**: `claim`, with `--ticket-url` when the ticket has a link: the one the board file's **Import** gives as `--board`.

**Done when:** without an argument, the ranked list is printed; and either one ticket id and its ref are found on the board and the step `claim` is recorded, or the chosen ticket runs in a session of its own.

## 3. Claim

Read the ticket's place from Find's data, as the board file's **States** says:

- Done → stop and ask whether to reopen it.
- Started → leave its state.
- Else → the board file's **Move** to the `progress` state, without a comment. The state is `leave` → don't move it; report "move <ref> on the board yourself".

Unless it stopped, then the board file's **Claim**, where it has one. No assignee change on any board.

**Done when:** the ticket is in its `progress` state or was already started, or a stop says why not, or it is reported as could not fix, with its cause.

## 4. Branch (git only)

Each ticket works in its own **ticket worktree** `<wt>` = `<dir>/.claude/worktrees/<id>`, the folder `claude --bg -w <id>` also uses, so tickets can run in parallel. The main checkout's branch is never changed.

1. Branch name from the board file's **Branch**. `<base>` follows one rule on every board: a `hotfix/` branch → `main` or `master`, whichever exists; any other branch → `develop` when it exists, else `main` or `master`. "Exists" means locally or on `origin`.
2. From the folder this session works in, as one plain command:

   ```bash
   bash ${CLAUDE_SKILL_DIR}/worktree.sh ensure --id <id> --branch <branch> --base <base>
   ```

   It fetches `origin`, adds `<wt>` when this session is in the main checkout, cuts `<branch>` from `origin/<base>` (else the local `<base>`) or checks out the existing one, deletes the `worktree-<id>` branch a worktree made by `claude --bg -w <id>` started on, and pushes the branch. Its lines:
   - `worktree: <path>`, the last line → the folder the ticket's work happens in.
     - The folder this session started in (`<wt>`, or a linked worktree of its own) → stay. This session runs every git command and all route work right there, as one plain command per call for any line that contains `git`, even in a path or an argument: no `git -C <dir>` to the main checkout, no `&&`, `;` or pipe.
     - Else this session started in the main checkout, so it may chain → `cd <path>`. From here on the ticket's code work happens in `<wt>`: commands as `cd <wt> && …` or `git -C <wt> …`, file edits by absolute path under `<wt>`. `<dir>` stays the main checkout; the **ticket files** go in `<wt>` too (step 5). No EnterWorktree: it would make the main checkout read-only for this session.
   - `reused: branch <branch>` → the branch existed already; say so.
   - `kept: branch worktree-<id> — <reason>` → report it as could not fix, with that reason.
   - A last line `stop: <reason>` (exit 3) → nothing is cut; stop and ask Quinn:
     - no start point → which base to cut from
     - another ticket's worktree → to start this ticket in its own session
     - uncommitted changes (one `uncommitted:` line per file) → stash, commit, or discard
   - An `error: <cause>` line → stop and show it. It names `cannot open '.git/FETCH_HEAD'` → rerun the call unsandboxed.
3. Note the branch on the board, as the board file's **Branch** says.

**Done when:** the script printed its `worktree:` line and this session works in that folder, a kept `worktree-<id>` branch is reported as could not fix, and the board shows the branch if the board file notes branches.

## 5. Import

`<ticket files dir>` holds the **ticket files**: with git, the worktree step 4 ends in (`<wt>`, or the linked worktree this session started in); without git, `<dir>`.

1. Write the **ticket header**: `<slug>` is a 2–4 word kebab-case English gist of the title; `--branch` and `--base` are the step 4 branch and base, and are left out without git. Quote each text value in single quotes, a `'` inside it written `'\''`.

   ```bash
   bash ${CLAUDE_SKILL_DIR}/ticket-files.sh write --root <ticket files dir> --id <id> --slug <slug> --title '<title>' --ref <ref> --board <board> [--branch <branch>] [--base <base>]
   ```

   It prints `folder:` and `ticket:`, and creates the folder `<ticket files dir>/.scratch/<id>-<slug>/` (an existing `<id>-*` folder is reused). An `error:` line → stop and show it.
2. Add the rest of `ticket.md` below its header with Edit, from `${CLAUDE_SKILL_DIR}/TICKET-TEMPLATE.md`, filled as the board file's **Import** says. The header lines stay as the script wrote them. `<dir>/CONTEXT-MAP.md` exists → name the contexts the ticket touches and write the agent sections in their glossary terms. Leave `Status:` and `Next:` for step 6.

**Done when:** `ticket-files.sh write` printed its `ticket:` line, and `ticket.md` below the header has the ticket's full text, with every comment and attachment the board file's **Import** asks for.

## 6. Route

Take the first row that fits and write its status and route into `ticket.md`'s `Status:` and `Next:`.

| Ticket shape | Status | Route |
| --- | --- | --- |
| Only the reporter can answer (missing acceptance criteria, comments disagree) | `needs-info` | none: list the questions for the reporter |
| Bug, cause not obvious | `ready-for-agent` | `/diagnosing-bugs` |
| Concrete acceptance criteria, one area, one session | `ready-for-agent` | `/implement` |
| One session, open design questions | `needs-triage` | `/grill-with-docs` |
| Multi-session build | `needs-triage` | `/build` |
| Too big or foggy to see the way | `needs-triage` | `/wayfinder` |

No row fits → `needs-triage`, `/grill-with-docs`.

**Done when:** `ticket.md` has both lines filled.

## 7. Handoff

Write `<ticket files dir>/.handoffs/HANDOFF-<id>.md`. Pointers only, every path absolute:

- id, title, board (file path or link)
- branch, base and ticket worktree path, or "no git"
- the `ticket.md` path
- route and why
- what each step could not fix, and why

**Done when:** the handoff exists and every line is a pointer, or names what a step could not fix, and why.

## 8. Start the route

Print what the steps could not fix, and why, then this line:

```
Route: /<skill> — <one-line reason>
```

Then start the route in this session, with the `ticket.md` path as its input. **Status**: `build` as the route starts, `review` right before `code-review` runs. With git, all of the route's code work happens in the worktree from step 4, by path as step 4 says:

- `/implement` → right away, hand the coding to one sub-agent: Agent tool, with model and effort from the `## Model routing` section of the shared rules, task type "routine edits". The call fails → that section's rules say which model to rerun it on.
  - Its brief, every path absolute: read `~/.agents/skills/implement/SKILL.md` and do its implementing, testing and commit, since the review runs in this session afterwards; input the `ticket.md` path; work in the worktree from step 4, running git in it (from a session started inside it, plain `git`; otherwise `git -C <wt>`), one plain command per call for any line that contains `git`, even in a path or an argument (no `&&`, `;` or pipe), and no `git -C <dir>` to the main checkout; commit messages describe the change only: no `Co-Authored-By` trailer, no "Generated with" footer, no tool, IDE or assistant names; report what changed, the test results and what it could not fix, and why; and this sentence as written: "Do not claim a visual check; the parent does it."
  - When it reports, the **proof** below runs, then the review; send the findings of both that are worth fixing to that sub-agent with SendMessage.
- `/diagnosing-bugs`, `/grill-with-docs`, `/wayfinder` → read `~/.agents/skills/<name>/SKILL.md` and follow it, opening with a question to Quinn.
- `/wayfinder` adds, while this session orchestrates its map:
  - When the current ticket's file shows `status: closed`, start the next frontier ticket in a new session without asking (with git: `claude --bg -w <its id>` from `<dir>`, so it works in that ticket's own worktree), and post one line naming it and why so Quinn can stop it. A report that only says "waiting on user" is not a close.
  - One ticket session at a time; research tickets go to background subagents alongside.
  - Archive the closed ticket's session right away: an idle unarchived session shows as waiting on Quinn.
  - Still ask before writing tickets for "Not yet specified" items and before starting `/to-spec`.
  - Each brief tells the child to read `~/.claude/skills/wayfinder/SKILL.md` by path; it may not be in the child's skill list.
- `/implement` and `/diagnosing-bugs` end, once the code is committed, with two steps in this session:
  1. The **proof**: follow `${CLAUDE_SKILL_DIR}/PROOF.md`. Quinn gets each changed screen as a screenshot with one sentence, or for a change without UI two lines: the change, and the proof that it works.
  2. The Skill tool `code-review`: fixed point `origin/<base>`, spec the `ticket.md` path. No code reaches `/send` unreviewed. When the proof saved screenshots, the Spec sub-agent's prompt also carries the absolute path of each PNG and this brief: "Read every screenshot and compare it with the spec and its attached prototype. Report what a screen shows that the spec did not ask for, lacks, or gets wrong, naming the file." A screenshot finding is fixed like a proof finding: `PROOF.md` › Visual check, step 4.

  The session's last message follows `PROOF.md` › Report.
- `/grill-with-docs` ends, once Quinn confirms the shared understanding and the ticket needs code, by writing the decisions into `ticket.md`'s `## Decisions` section (one line each, in the format the section's placeholder in `${CLAUDE_SKILL_DIR}/TICKET-TEMPLATE.md` names; `/send` copies them into the brain and refuses a line without both labels), setting `Status: ready-for-agent` and `Next: /implement`, then starting `/implement` as above: the sub-agent knows only `ticket.md`, so every decision is in it first.
- `/build` → the Skill tool `build`.
- `needs-info` → print the questions for the reporter and stop.

**Done when:** the route line is printed and the route has started, or `needs-info` stopped with its questions.

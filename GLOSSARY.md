# Skills

Quinn's personal Claude Code skills: the ticket flow (`/ticket`, `/work`, `/send`) and the helpers around them.

## Language

**Board**:
A project's ticket list: the issues of the project's code repo (`board: issues`), with no GitHub Project and no board states; a ticket is taken when a session claimed it (the label `in-progress`) or its ticket branch exists. Construct uses Jira instead, and a project whose code lives on another host (e.g. Azure DevOps) uses that host's tracker. A `board: github` setting, a GitHub Project linked to the repo, is still read for a Project that exists. A project without a settings file has no board yet.
_Avoid_: vault board, Kanban file, wiki board

**Board file**:
The one place that says how a skill reaches one kind of board: how to move a ticket to a state, file a new ticket, and write the ticket's link into a PR. There is one per kind of board (GitHub, Jira, any other tracker); everything else a skill does is the same on every board.
_Avoid_: board adapter, board doc, GITHUB-SEND

**Board state**:
A named point in a ticket's life that a skill moves it to: **progress** when work starts, **review** when its PR opens, **close** when it is closed, **done** when it is finished without git. Each project can name its own column for each one; every kind of board has a usual name, except where projects differ too much to guess.
_Avoid_: status, column, transition

**Key**:
The short capital-letter name of a board, in the `key` setting and in front of every ticket id (`SKL-12` is issue 12). A board without one uses the bare issue number.
_Avoid_: prefix, project code

**Settings file**:
`.claude/project.md` in a project's main checkout. Its front matter names the board (`github`, `issues`, `jira`, or another tracker's link or text), the Project's number and owner, the key, and per-project choices such as the board states, whether follow-ups are filed as tickets, and the Sentry projects. Committed in my own repos; in a customer repo (origin's owner is someone else) it stays on this machine and is never committed.
_Avoid_: project note, wiki settings, config

**Origin**:
The git remote named `origin` of a project's checkout, where its branches are pushed. Its URL names a host and, on that host, an owner and a repo. The project is on GitHub when the host is `github.com`: only then does it take a PR, and only then is a merged PR looked up. `origin.sh` is the one script that reads the URL.
_Avoid_: remote, upstream

**Main checkout**:
A project's own clone of its code repo: the folder that holds the repository's common git directory. A ticket worktree and every other linked worktree belong to it, and its settings file is the project's one. A project folder without git is its own main checkout. `checkout.sh` is the one script that finds it from any folder in the project.
_Avoid_: root checkout, base checkout, repo root

**Run file**:
`.claude/launch.json` in a project: the one list of what to start so the project shows its current state, each entry a command and, for a server, its port.
_Avoid_: launch config, start script

**Dev server**:
A process started from a run file entry, running from the project's folder. It belongs to the session whose folder that is.
_Avoid_: preview server, app server

**Leftover**:
Something still wrong or unfinished on a ticket's branch before its PR opens. The session fixes it when the ticket's change caused it, or when a build, a test or data breaks.
_Avoid_: loose end, open point

**Follow-up**:
A leftover that `/send` leaves unfixed: one that breaks nothing and lies outside the ticket's change, or one whose fix failed. It becomes its own ticket when the settings file's `followups` says `file`, the usual on an issues board; else Quinn is asked.
_Avoid_: observation ticket, open point

**Ticket worktree**:
A ticket's own git worktree, `.claude/worktrees/<id>` in the project's main checkout, where all of the ticket's work happens so tickets can run in parallel.
_Avoid_: ticket checkout, session worktree

**Finished worktree**:
A linked worktree that pruning removes, with its local branch. It is unlocked, has no session, and has no modified or untracked file (ignored **ticket files** don't count and go with it). Its commits are safe: a worktree on a ticket branch (`feature|bugfix|hotfix/<id>`) only when (b) its branch tip is the head commit of a merged PR; every other worktree when (a) every commit is on an `origin` ref, or by (b). A detached worktree has no branch, so it counts by (a) only. The merged PR is looked up only when `origin` is on GitHub. This entry is the one statement of the rule; `worktree.sh prune` (in `skills/work/`) applies it.
_Avoid_: stale worktree, dead worktree

**Ticket files**:
A ticket's local working state: its `.scratch/<id>-<slug>/` folder with `ticket.md`, and its handoff. They live in its ticket worktree, or in the project folder when there is no git, and go away when the ticket ships or closes.
_Avoid_: scratch state, ticket notes

**Ticket header**:
The top of a ticket's `ticket.md` that scripts and skills read: the title line with the ticket's id, then its ref, branch, base and board link. Everything below it is text for the agent.
_Avoid_: front matter, metadata, ticket head

**Step**:
A named point in a ticket session's work, in the order `ticket-status.sh steps` prints: `claim`, `build`, `review`, `send`, `pr`. The session title shows it as `<ticket id> · <index>/<total> <step>`.
_Avoid_: phase, stage, state

**Status file**:
One session's record of the ticket it works on: the ticket's id, its step, and the links to the ticket, the PR and the proof. It lives under the Claude config folder, named after the session, so it outlasts the ticket files. `ticket-status.sh` is the one script that writes it.
_Avoid_: state file, session file, progress file

**Proof**:
The evidence of a human-style test of a ticket's work, such as screenshots or readable command output: a file or a URL, recorded in the status file. Empty until a verification skill writes it.
_Avoid_: evidence, test report

**Ticket row**:
The row the `ticket-row` mod draws above the prompt of a ticket session: the steps with the current one marked, and the keys that open the ticket, the PR and the proof. It shows what the status file says and holds no state of its own.
_Avoid_: status bar, stepper, band

**Could not fix**:
Something a session could not fix or do, always reported with its cause as a line of the session's report.
_Avoid_: still open, known issue

**Close**:
Ending a ticket without code, for example because it turned out already fixed or obsolete. The reason is recorded on the ticket.
_Avoid_: cancel, abandon, drop

**Send mode**:
What one `/send` run does, as the last run of its preflight script reads it from the state of the folder: `pr` (push and open or reuse a PR), `push-only` (the host takes no PR), `close`, `no-git` (a project folder without git), or `nothing` (no ticket and nothing on the branch).
_Avoid_: route, path, send type

**Landed**:
A send whose outcome for the ticket is on record: its PR is open or merged, or the ticket is closed or moved. Only a landed send writes the decision note and cleans up.
_Avoid_: done, shipped, finished

**Script test**:
A check of one of a skill's scripts against fixed inputs, with no model involved.
_Avoid_: unit test, bash test

**Live test**:
A run of a whole skill through the model in a fixture vault and project, judged by the files, board and branches it leaves behind.
_Avoid_: end-to-end test, `claude -p` test

**Brain**:
One person's private Obsidian vault across all projects, kept as a git repo and pushed to GitHub once a day.
_Avoid_: second brain, knowledge base

**Wiki**:
One project's shared knowledge: Markdown pages in a private repo of their own, cloned inside each team member's brain. Optional, and pages only: the board lives with the code repo, and the settings in its checkout.
_Avoid_: docs, knowledge base, GitHub wiki

**Source log**:
The file in a wiki that lists every source worked into its pages, one line each. A source is a note or file a person dropped into the project's folder in their brain.
_Avoid_: ingest log, history

**Decision line**:
One decision of a ticket, on one line of its ticket file: what was decided, why, and the option that was rejected with its reason, or that there was none.
_Avoid_: decision entry, decision record

**Decision note**:
A source in the brain that holds one ticket's decision lines, plus the ADRs and glossary entries the ticket added or changed. Written when the ticket ships or closes, so the brain and the project's wiki learn why, not what.
_Avoid_: decision log, raw note

**Wiki template**:
The files every wiki starts with: its rules, its setup and ingest steps, an empty source log and an index.
_Avoid_: scaffold, boilerplate

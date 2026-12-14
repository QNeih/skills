# skills

Claude Code skills that take a ticket from the board to a reviewed pull request. I type `/work KEY`, or `/work` and choose from the open tickets: the agent claims the ticket, cuts a branch, picks a route (diagnose a bug, settle open questions, build test-first in subagents, or break a big ticket down) and works it. `/send` then commits, tests, rebases and opens the pull request. The flow stops only where a person has to decide, and it never merges.

- **Boards:** GitHub Projects, Jira and Azure DevOps, through their CLIs and MCP servers; a private project can use its repo's issues alone, without a board.
- **Built from:** Markdown skills for Claude Code, Bash scripts without comments and with their own tests (`bash tests/run.sh`), one mod for the Claude app (`mods/`), decision records (`docs/adr/`), and a glossary (`GLOSSARY.md`) that keeps the agent's terms consistent.
- **On a GitHub board** the same flow starts from my local dashboard app (a private repo), without typing the commands.

## Workflow

Blue: a command I type. Yellow: the flow stops for my decision. Everything else runs on its own.
The full flow, with every route and the setup skills, is in [docs/workflow.md](docs/workflow.md).

```mermaid
flowchart TD
    bare(["/work"]):::cmd --> which{"Which of the<br/>open tickets?"}:::gate --> work
    work(["/work KEY"]):::cmd --> claim["Claim the ticket,<br/>cut a branch"] --> route{"Route by<br/>ticket shape"}
    route -- "bug" --> diagnose["Diagnose"]
    route -- "open questions" --> grill{"Grill me"}:::gate
    route -- "clear" --> build["Build test-first<br/>in subagents"]
    route -- "big" --> spec{"Spec and tickets OK?"}:::gate
    grill --> build
    spec --> build
    diagnose --> build
    build --> review["Code review:<br/>standards + spec"] --> send(["/send"]):::cmd
    send --> ship["Commit, rebase, lint,<br/>test, push"] --> pr["Pull request,<br/>board card moved"] --> merge{"I merge"}:::gate

    classDef cmd fill:#2563eb,stroke:#1e40af,color:#fff
    classDef gate fill:#facc15,stroke:#a16207,color:#000
```

## Skills

| | Skill | What it does |
| --- | --- | --- |
| **Ticket flow** | `ticket` | Adds a ticket to the board in the style of the tickets already there, after asking what the text leaves open. |
| | `work` | Claims a ticket, cuts its branch in its own worktree, and starts the route that works on it. Without a ticket it asks which of the open ones to start; in the Claude app the chosen ticket gets a session of its own. |
| | `build` | Runs a multi-session feature in one session: spec, tickets, test-first build in subagents, code review. |
| | `build-from-phone` | Builds a feature from the phone in a cloud session: voice interview to a spec, the missing tickets as GitHub issues, a build in subagents, a fresh review, then one PR and a short card I answer with go or no. |
| | `send` | Ships the branch: commit by concern, fix leftovers, rebase, lint, test, push, open the PR, move the board card, write the ticket's decisions into my notes, clean up. |
| **Daily** | `dashboard` | Opens my full-screen local dashboard: each project's tickets, workflow and background sessions. |
| | `start-project` | Starts the project's dev servers and containers and opens the app in the browser. |
| **Maintenance** | `sentry-fix` | Fixes Sentry errors, one worktree each, and opens draft PRs. |
| | `dependabot-review` | Checks every open Dependabot PR in parallel: does it break the build or change behaviour. |
| | `delete-comment` | Deletes a repo's code comments: usage goes into `--help`, reasons into ADRs, hacks onto the board, and a ratchet lets the count only drop. |
| **Setup** | `new-project` | Sets up a project: folder, code repo and board; creates only what's missing. |
| | `wiki` | Gives a project a wiki in my second brain, fed once a day from the project's notes. |

## In the Claude app

Two things show a ticket session's place without leaving the app:

- **Session title.** `/work` and `/send` rename the session at each step: `SKL-142 · 3/5 review`. The steps are `claim`, `build`, `review`, `send` and `pr`.
- **Ticket row.** The mod in [`mods/ticket-row`](mods/ticket-row) draws a row above the prompt with the steps and three keys: `t` opens the ticket, `p` the PR, `e` the proof. Its README says how to load it.

Both read the session's status file, which `ticket-status.sh` writes ([ADR 0009](docs/adr/0009-a-ticket-sessions-status-lives-in-a-file-the-skills-write.md)).

## Install

    npx skills add mattpocock/skills   # required: the skills above hand off to these
    npx skills add QNeih/skills

The flow is built on Matt Pocock's skills: `/work`, `/build` and `/send` hand off to his `to-spec`, `to-tickets`, `implement-spec`, `implement`, `wayfinder`, `grill-with-docs`, `diagnosing-bugs`, `code-review` and `resolving-merge-conflicts`. `to-spec`, `to-tickets`, `implement-spec`, `implement` and `grill-with-docs` are not linked under `~/.claude/skills`, so they are not commands of their own: `/work` and `/build` read them from `~/.agents/skills/`.

These skills are written for my setup and meant to be read and adapted. They expect:
a GitHub Project per project, linked to its code repo, with the settings in the repo's `.claude/project.md` (Jira for projects that use it), an Obsidian vault (the brain, for `/wiki`),
`gh`, the Jira MCP server and `acli` where a project uses Jira,
and the `sentry` CLI where it uses Sentry.
Put your projects root and vault path in `~/.claude/CLAUDE.md`.

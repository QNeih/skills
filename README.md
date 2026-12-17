# skills

Claude Code skills around a ticket's way from the board to a reviewed pull request: file it, work on it, ship it, and keep the project running.

Two things take a ticket to its pull request:

- **The Factory**, part of my local dashboard app (a private repo), for a project on GitHub, whether its board is a GitHub Project or the repo's issues alone. I start a ticket on the Factory's board. Code does the git work, the checks and the pull request; model runs with prompts of their own triage, implement and review. The Factory calls no skill of this repo, but it keeps their conventions: the settings file, the ticket worktree and the ticket files.
- **The skills' flow**, for a project on Jira or Azure DevOps, and for any session without the dashboard. I type `/work KEY`, or `/work` and choose from the open tickets: the agent claims the ticket, cuts a branch, picks a route (diagnose a bug, settle open questions, implement, build a multi-session ticket from a spec, or map a foggy one) and works it. `/send` then commits, tests, rebases and opens the pull request.

Both stop only where a person has to decide, and I merge the pull request. Two cases merge for me: `/send` in a repo whose `CLAUDE.md` says so, and `/build-from-phone` once I answer its card with "go".

- **Boards:** GitHub Projects, a repo's issues alone, Jira and Azure DevOps, through their CLIs and MCP servers.
- **Built from:** Markdown skills for Claude Code, scripts without comments (Bash, two in Python) and with their own tests (`bash tests/run.sh`), one mod for the Claude app (`mods/`), decision records (`docs/adr/`), and a glossary (`GLOSSARY.md`) that keeps the agent's terms consistent.

## Workflow

Blue: a command I type. Yellow: the flow stops for my decision. Green: the Factory, in the dashboard. Everything else runs on its own.
The full flow of the skills, with every step and the setup skills, is in [docs/workflow.md](docs/workflow.md).

```mermaid
flowchart TD
    ticket["Ticket on the board"] --> where{"Which board?"}
    where -- "GitHub Project,<br/>repo's issues" --> factory["Factory: start, triage,<br/>implement, check,<br/>review, ship"]:::factory
    where -- "Jira, Azure DevOps,<br/>or without the dashboard" --> work
    bare(["/work"]):::cmd --> which{"Which of the<br/>open tickets?"}:::gate --> work
    work(["/work KEY"]):::cmd --> claim["Claim the ticket,<br/>cut a branch"] --> route{"Route by<br/>ticket shape"}
    route -- "only the reporter<br/>can answer" --> info{"Questions for<br/>the reporter"}:::gate
    route -- "bug" --> diagnose["Diagnose and fix"]
    route -- "clear" --> implement["Implement test-first<br/>in a subagent"]
    route -- "open questions" --> grill{"Grill me"}:::gate --> implement
    route -- "multi-session" --> spec{"Spec and tickets OK?"}:::gate --> build["Build test-first,<br/>one subagent per ticket"]
    route -- "too big or foggy" --> map{"Map it with me"}:::gate --> spec
    diagnose --> review
    implement --> review
    build --> review["Code review:<br/>standards + spec"] --> send(["/send"]):::cmd
    send --> ship["Commit, rebase, lint,<br/>test, push"] --> pr["Pull request"]
    factory --> pr
    pr --> merge{"I merge"}:::gate

    classDef cmd fill:#2563eb,stroke:#1e40af,color:#fff
    classDef gate fill:#facc15,stroke:#a16207,color:#000
    classDef factory fill:#0f766e,stroke:#115e59,color:#fff
```

## Skills

| | Skill | What it does |
| --- | --- | --- |
| **Ticket flow** | `ticket` | Adds a ticket to the board in the style of the tickets already there, after asking what the text leaves open. |
| | `work` | Claims a ticket, cuts its branch in its own worktree, and starts the route that works on it. Without a ticket it asks which of the open ones to start; in the Claude app the chosen ticket gets a session of its own. |
| | `build` | Runs a multi-session feature in one session: spec, tickets, test-first build in subagents, code review. |
| | `build-from-phone` | Builds a feature from the phone in a cloud session: voice interview to a spec, the missing tickets as GitHub issues, a build in subagents, a fresh review, then one PR and a short card I answer with go or no. |
| | `send` | Ships the branch: commit by concern, fix leftovers, rebase, lint, test, push, open the PR, move the ticket on a board that has states, write the ticket's decisions into my notes, clean up. |
| **Daily** | `dashboard` | Opens my full-screen local dashboard: the Factory's board with each project's tickets and runs, and my sessions. |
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

    npx skills add mattpocock/skills -g -a codex -a claude-code   # required by the skills' flow
    npx skills add QNeih/skills
    npx skills update -g -y                                       # later: his newest versions

The skills' flow is built on Matt Pocock's skills; the Factory needs none of them.

- **Handed off to:** `/work`, `/build` and `/build-from-phone` hand off to his `to-spec`, `to-tickets`, `implement-spec`, `implement`, `wayfinder`, `grill-with-docs`, `diagnosing-bugs`, `grilling` and `code-review`. Those call his `tdd`, `research` and `prototype` in turn, and `/build-from-phone` reads the GitHub issue steps in his `setup-matt-pocock-skills`.
- **Read from `~/.agents/skills/`:** he marks `to-spec`, `to-tickets`, `implement-spec`, `implement`, `grill-with-docs` and `wayfinder` as not startable by a model, so my skills read each from `~/.agents/skills/<name>/SKILL.md`. The CLI fills that folder only when an agent that reads it, such as Codex, is named beside Claude Code: that is what `-a codex` is for.
- **After an update:** `/build` and `/build-from-phone` name steps of `implement-spec` by number, so read what an update changed there.
- **`resolving-merge-conflicts`:** `/send` resolves a rebase conflict with this skill, which he removed on 2026-09-24. Install it from the last commit that had it:

      npx skills add 'mattpocock/skills#153fc1b93de6584562765cdce299324e1ff9e661' -g -a claude-code -s resolving-merge-conflicts

These skills are written for my setup and meant to be read and adapted. They expect:
a board per project, named in the repo's `.claude/project.md`: a GitHub Project linked to its code repo, the repo's issues alone, or Jira,
an Obsidian vault (the brain, for `/wiki`),
`gh`, the Jira MCP server and `acli` where a project uses Jira,
and the `sentry` CLI where it uses Sentry.
Put your projects root and vault path in `~/.claude/CLAUDE.md`.

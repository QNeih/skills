# skills

Claude Code skills that take a ticket from the board to a reviewed pull request. I type `/work KEY`: the agent claims the ticket, cuts a branch, picks a route (diagnose a bug, settle open questions, build test-first in subagents, or break a big ticket down) and works it. `/send` then commits, tests, rebases and opens the pull request. The flow stops only where a person has to decide, and it never merges.

- **Boards:** GitHub Projects, Jira and Azure DevOps, through their CLIs and MCP servers.
- **Built from:** Markdown skills for Claude Code, Bash scripts with their own tests (`bash tests/run.sh`), and a glossary (`GLOSSARY.md`) that keeps the agent's terms consistent.
- **Flow at a glance:** the diagram under [Workflow](#workflow).

Projects on a GitHub board run the same flow from my local dashboard app (a private repo), which starts a ticket without typing the commands.

Projects on a Jira board or on Azure DevOps keep the flow of these skills: per ticket I
type two commands, `/work` and `/send`; everything in between runs on its own and stops
only where I have to decide. `/send` opens the pull request and merges nothing.

    /dashboard          full-screen, keyboard-driven: next tickets, ticket workflow, session tree
    /start-project      start the project's servers and containers, open it in the browser
    /new-project [NAME] set up a project: folder, code repo, board (GitHub or the code host's), sidebar group, optional wiki
    /wiki PROJECT       give a project a wiki in the brain, fed once a day
    /ticket TEXT        add a ticket to the project's board (GitHub or Jira)
    /work KEY           claim the ticket, pick a route (fix, grill, build, wayfinder), start it
    /build              spec → tickets → test-first build in subagents → review
    /send               commit, fix leftovers, rebase, lint, test, push, open the PR, file follow-up tickets, move the board card
    /apply [COMPANY]    prepare one job application from the job-pipeline sheet: tailored CV, letter, review; mark it Applied once I sent it

Built on Matt Pocock's skills (separate install): `/work`, `/build` and `/send`
hand off to his `to-spec`, `to-tickets`, `implement-spec`, `implement`, `wayfinder`,
`grill-with-docs`, `diagnosing-bugs`, `code-review` and `resolving-merge-conflicts`;
`/new-project` offers his `to-spec` and `wayfinder` for an empty project.
`to-spec`, `to-tickets`, `implement-spec`, `implement` and `grill-with-docs` are no
longer linked under `~/.claude/skills`, so they are not commands of their own: `/work`
and `/build` read them from `~/.agents/skills/`.

## Workflow

The flow of the skills, as Jira and Azure DevOps projects use it.

Blue: a command I type. Yellow: a point where the flow stops for my decision.
Grey: Matt Pocock's skills. Everything else runs on its own.

```mermaid
flowchart TD
    dashboard(["/dashboard"]):::cmd --> dash["Per project: tickets in progress, next ticket,<br/>conflicting PRs, Sentry issues, Dependabot PRs, sessions"]
    dash --> key{"Dashboard key?"}:::gate
    key -- "s" --> sentryfix["sentry-fix<br/>lists the top errors"] --> pickerrors{"Which errors?"}:::gate
    pickerrors --> sentryfixes["One worktree and subagent per error"] --> draftpr["Draft PRs"]
    key -- "d" --> depreview["dependabot-review<br/>checks every open PR in parallel"] --> verdict["Verdict per PR:<br/>build, behaviour"]
    key -- "e" --> startproject
    key -- "→ on a ticket:<br/>background session" --> ticket
    key -- "→ on an imported ticket:<br/>background session" --> send

    startproject(["/start-project"]):::cmd --> runfile{"Run file?"}
    runfile -- "none: drafted from the<br/>compose file or package scripts" --> confirmrun{"Run file OK?"}:::gate --> startall
    runfile -- "yes" --> startall["Start every entry detached;<br/>open the first entry with a port"]

    newproject(["/new-project"]):::cmd --> repo["Folder and git, code repo"] --> host{"Board?"}
    host -- "board exists: kept" --> setup["Sidebar group"]
    host -- "code on GitHub" --> ghboard["GitHub board"] --> boardkey{"Key: suggested,<br/>another or none?"}:::gate --> setup
    host -- "code on another host" --> trackerlink{"Tracker link?"}:::gate --> setup
    setup --> plan{"Empty project:<br/>plan it?"}:::gate
    plan -. "offer: small → I type /to-spec" .-> tospec["to-spec"]:::pocock
    plan -. "offer: big → I type /wayfinder" .-> wayfinder
    setup --> addwiki{"Brain wiki?"}:::gate
    addwiki -- "yes: runs /wiki" --> wiki

    wiki(["/wiki PROJECT"]):::cmd --> wikirepo["Wiki repo in the brain:<br/>wiki/projects/Name"] --> pushwiki{"Create the private<br/>GitHub repo and push?"}:::gate
    pushwiki --> wikitasks["Schedule the daily wiki task<br/>and check the brain sync hook"]

    newticket(["/ticket TEXT"]):::cmd --> asks{"Open questions?"}:::gate --> card["Ticket in Todo on the board:<br/>GitHub issue or Jira issue"] --> ticket

    ticket(["/work KEY"]):::cmd --> prune["Remove finished worktrees<br/>and their branches"] --> claim["Claim on the board: move to its progress state<br/>(settings file; asks once when unknown)<br/>GitHub Project, Jira or other tracker"]
    claim --> branch["Cut branch from base<br/>in the ticket worktree"]
    branch --> import[".scratch/KEY-slug/ticket.md<br/>.handoffs/HANDOFF-KEY.md"]
    import --> route{"Route by<br/>ticket shape"}

    route -- "only the reporter can answer" --> needsinfo["needs-info:<br/>questions for the reporter"]:::gate
    route -- "bug, cause unclear" --> diagnose["diagnosing-bugs"]:::pocock
    route -- "clear, one session" --> implement["implement<br/>in a subagent"]:::pocock
    route -- "open design questions" --> grill["grill-with-docs"]:::pocock
    route -- "multi-session" --> build
    route -- "too big or foggy" --> wayfinder["wayfinder<br/>one session per map ticket"]:::pocock

    grill -- "decisions into ticket.md" --> implement
    wayfinder --> build

    subgraph build ["/build"]
        direction TB
        spec["to-spec"]:::pocock --> seams{"Seams OK?"}:::gate
        seams --> tickets["to-tickets"]:::pocock --> breakdown{"Breakdown OK?"}:::gate
        breakdown --> implspec["implement-spec<br/>test-first, one subagent<br/>per frontier ticket"]:::pocock
        implspec --> review["code-review<br/>standards + spec"]:::pocock
    end

    diagnose --> fixreview["code-review<br/>standards + spec"]:::pocock
    implement --> fixreview
    fixreview --> send
    review --> send

    send(["/send"]):::cmd --> decisions["Check Decisions in ticket.md:<br/>fill when empty, repair lines"] --> commit["Commit by concern"] --> leftovers["Fix leftovers"] --> rebase["Rebase onto the base"] --> lint["npm run lint-fix"] --> test["test.sh or tests/run.sh"] --> push["Push"]
    rebase -- "conflict" --> conflicts["resolving-merge-conflicts"]:::pocock --> lint
    push --> pr["Open or reuse PR;<br/>unfixed leftovers → follow-up tickets<br/>(settings: file, the usual on GitHub),<br/>else ask me;<br/>merge it where CLAUDE.md says so"] --> board["Move card to its review state<br/>(settings file; asks once when unknown;<br/>GitHub → Done on merge)"]
    decisions -- "a choice whose reason<br/>the session doesn't give" --> askwhy{"Why? Rejected?"}:::gate --> commit
    decisions -- "nothing on the branch:<br/>close with a reason" --> board
    board --> decision["Decision note into the brain:<br/>raw/Name"]
    decision -. "read by the daily wiki task" .-> wikitasks
    decision --> cleanup["Stop the ticket's dev servers;<br/>delete branch, worktree,<br/>.scratch and .handoffs"]

    apply(["/apply"]):::cmd --> posting["Pick the sheet row,<br/>read the posting"] --> fit{"Core needs<br/>in my facts?"}
    fit -- "no" --> skip{"Mark Skipped?"}:::gate
    fit -- "yes" --> tailor["Tailor the CV, write the letter,<br/>build the PDFs"] --> reviewer["Reviewer checks both against<br/>facts, tailoring rules, posting"]
    reviewer --> fixes{"Apply the fixes?"}:::gate --> handoff["PDFs to me, apply channel,<br/>salary expectation, NOTES.md"]
    handoff --> applied{"Applied?"}:::gate --> markapplied["Row found anew, set Applied,<br/>read back"]

    classDef cmd fill:#2563eb,stroke:#1e40af,color:#fff
    classDef gate fill:#facc15,stroke:#a16207,color:#000
    classDef pocock fill:#6b7280,stroke:#374151,color:#fff
```

## Skills

| | Skill | What it does | Uses |
| --- | --- | --- | --- |
| **Daily** | `dashboard` | Starts my full-screen local dashboard (each project's state, ticket workflow, background sessions) and brings its window to the front. The app lives in its own repo, `dashboard`, under the projects root. | dashboard repo |
| | `start-project` | Starts every entry of the project's run file (`.claude/launch.json`: dev servers, containers) detached and opens the first entry's port in the browser. Without a run file it suggests one from the compose file or package scripts. A port another folder holds moves to a free one. The dashboard's "e" key runs it. | repo |
| **Ticket flow** | `ticket` | Adds one ticket to the project's board, in the language and pattern of the tickets already there: on GitHub an issue in the code repo, added to its Project (the id is the board's key and the issue number, `SKL-12`); on Jira a Jira issue. First asks what the text leaves open that would change the work. Given only an id, points to `/work`. | board (GitHub, Jira) |
| | `work` | Claims a ticket on the project's board (GitHub Project, Jira, or any tracker with a connector), cuts its branch, imports it, and starts the route that works on it. First removes the project's finished worktrees (the term is defined in `GLOSSARY.md`) with their local branches. | board (GitHub, Jira, other), repo |
| | `build` | Runs a multi-session feature in one session: spec, tickets, test-first build in subagents, code review. | repo |
| | `send` | Ships the branch: commit, fix its own leftovers, rebase onto the base branch, lint, test, push, PR with the tracker link, one follow-up ticket per leftover it leaves unfixed (where the settings file's `followups` says `file`, the usual on a GitHub Project board; else it lists them and asks), board card moved to the state the settings file names, the ticket's decisions written into the brain as a decision note (each line with `Why:` and `Rejected:`; an empty `## Decisions` section is drafted from the session first, and it asks me when the session doesn't give the reasons), the ticket's dev servers stopped, branch and worktree cleaned up. Names the other open PRs that now conflict. A ticket branch with nothing on it is closed instead: the ticket closes with the reason, same cleanup. | GitHub, board, repo, vault |
| **Maintenance** | `sentry-fix` | Fixes Sentry errors in their own worktrees and opens draft PRs; finds the Sentry projects from the DSNs in the code. Without short ids it lists the top three errors and waits for my pick. | Sentry, GitHub |
| | `dependabot-review` | Checks every open Dependabot PR in parallel: does it break the build, could it change behaviour. | GitHub |
| **Setup and misc** | `new-project` | Sets up a project: folder and git, code repo, board, sidebar group. Creates only what's missing. The board follows the code host: a GitHub Project when the code is on GitHub, with a suggested key to confirm; for another host it asks for that tracker's link. An existing board stays. Offers `to-spec` or `wayfinder` for an empty project, and `/wiki` when the brain is a git repo. | GitHub, repo, vault |
| | `wiki` | Gives a project a wiki: a private repo of shared pages inside the brain, fed once a day from the project's notes. Schedules the wiki task and checks the brain sync hook. Creates only what's missing. | vault, GitHub |
| **Job search** | `apply` | Prepares one job from my job-pipeline sheet (the best "To apply" row, or the company I name) so I only review and send: reads the posting, tailors the CV from the CV repo's facts, writes the message and cover letter, has a reviewer check both against the facts and the posting, and sends me the PDFs with the apply channel and a salary expectation. A posting whose core needs are not in my facts stops with a skip recommendation. After I say I applied, it marks the row Applied, finding the row anew before every write. | Google Sheets, browser, CV repo |
| | `cv-update` | Weekly: checks my GitHub PRs and `/teach` lessons against my CV and asks before editing it. | GitHub |

## Install

    npx skills add mattpocock/skills   # required: the skills above hand off to these
    npx skills add QNeih/skills

These are written for my setup and meant to be read and adapted. They expect:
a GitHub Project per project, linked to its code repo, with the settings in the repo's `.claude/project.md` (Jira for projects that use it), an Obsidian vault (the brain, for `/wiki`),
`gh`, the Jira MCP server and `acli` where a project uses Jira,
and the `sentry` CLI where it uses Sentry.
Put your projects root and vault path in `~/.claude/CLAUDE.md`.

# Workflow

The full flow of the skills, as Jira and Azure DevOps projects use it. The README shows the core loop.

Blue: a command I type. Yellow: a point where the flow stops for my decision.
Grey: Matt Pocock's skills. Everything else runs on its own.

```mermaid
flowchart TD
    sentryfix(["/sentry-fix"]):::cmd --> toperrors["Lists the top errors"] --> pickerrors{"Which errors?"}:::gate
    pickerrors --> sentryfixes["One worktree and subagent per error"] --> draftpr["Draft PRs"]
    depreview(["/dependabot-review"]):::cmd --> checkprs["Checks every open PR in parallel"] --> verdict["Verdict per PR:<br/>build, behaviour"]

    startproject(["/start-project"]):::cmd --> runfile{"Run file?"}
    runfile -- "none: drafted from the<br/>compose file or package scripts" --> confirmrun{"Run file OK?"}:::gate --> startall
    runfile -- "yes" --> startall["Start every entry detached;<br/>open the first entry with a port"]

    newproject(["/new-project"]):::cmd --> repo["Folder and git, code repo"] --> host{"Board?"}
    host -- "board exists: kept" --> setup["Board ready"]
    host -- "code on GitHub" --> ghkind{"GitHub Project<br/>or the repo's issues?"}:::gate
    ghkind -- "Project" --> ghboard["GitHub board"] --> boardkey{"Key: suggested,<br/>another or none?"}:::gate --> setup
    ghkind -- "issues" --> issuesboard["Labels, board: issues;<br/>no Project"] --> setup
    host -- "code on another host" --> trackerlink{"Tracker link?"}:::gate --> setup
    setup --> plan{"Empty project:<br/>plan it?"}:::gate
    plan -. "offer: small → I type /to-spec" .-> tospec["to-spec"]:::pocock
    plan -. "offer: big → I type /wayfinder" .-> wayfinder
    setup --> addwiki{"Brain wiki?"}:::gate
    addwiki -- "yes: runs /wiki" --> wiki

    wiki(["/wiki PROJECT"]):::cmd --> wikirepo["Wiki repo in the brain:<br/>wiki/projects/Name"] --> pushwiki{"Create the private<br/>GitHub repo and push?"}:::gate
    pushwiki --> wikitasks["Schedule the daily wiki task<br/>and check the brain sync hook"]

    newticket(["/ticket TEXT"]):::cmd --> asks{"Open questions?"}:::gate --> card["Ticket in Todo on the board:<br/>GitHub issue or Jira issue"] --> ticket

    workbare(["/work"]):::cmd --> which{"Which of the<br/>open tickets?"}:::gate
    which -- "Claude app: a session of its own" --> ticket
    which -- "elsewhere: this session" --> ticket
    ticket(["/work KEY"]):::cmd --> prune["Remove finished worktrees<br/>and their branches"] --> claim["Claim on the board: move to its progress state<br/>(settings file; asks once when unknown)<br/>GitHub Project, Jira or other tracker;<br/>the repo's issues alone: no move,<br/>the ticket counts as taken once its branch exists"]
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
        implspec --> buildproof["Proof: a screenshot per screen and width<br/>with one sentence each,<br/>or two lines: change, proof"]
        buildproof --> review["code-review<br/>standards + spec;<br/>spec also reads the screenshots"]:::pocock
    end

    diagnose --> proof["Proof: a screenshot per screen and width<br/>with one sentence each,<br/>or two lines: change, proof"]
    implement --> proof
    proof -- "looks wrong" --> implement
    proof --> fixreview["code-review<br/>standards + spec;<br/>spec also reads the screenshots"]:::pocock
    fixreview --> send
    review --> send

    send(["/send"]):::cmd --> decisions["Check Decisions in ticket.md:<br/>fill when empty, repair lines"] --> commit["Commit by concern"] --> leftovers["Fix leftovers"] --> rebase["Rebase onto the base"] --> lint["npm run lint-fix"] --> test["test.sh or tests/run.sh"] --> push["Push"]
    rebase -- "conflict" --> conflicts["resolving-merge-conflicts"]:::pocock --> lint
    push --> pr["Open or reuse PR;<br/>unfixed leftovers → follow-up tickets<br/>(settings: file, the usual on GitHub issues),<br/>else ask me;<br/>merge it where CLAUDE.md says so"] --> board["Move card to its review state<br/>(settings file; asks once when unknown;<br/>GitHub → Done on merge)"]
    decisions -- "a choice whose reason<br/>the session doesn't give" --> askwhy{"Why? Rejected?"}:::gate --> commit
    decisions -- "nothing on the branch:<br/>close with a reason" --> board
    board --> decision["Decision note into the brain:<br/>raw/Name"]
    decision -. "read by the daily wiki task" .-> wikitasks
    decision --> cleanup["Stop the ticket's dev servers;<br/>delete branch, worktree,<br/>.scratch and .handoffs"]

    phone(["/build-from-phone<br/>cloud session, by voice"]):::cmd --> phonepick["Project from the brain;<br/>its pages and open issues"] --> phonegrill{"Interview,<br/>one question at a time"}:::gate
    phonegrill --> phonespec["to-spec: spec issue"]:::pocock --> phonetickets["to-tickets: missing tickets<br/>as sub-issues"]:::pocock --> phonebreak{"Breakdown OK?"}:::gate
    phonebreak --> phonebuild["implement-spec: subagents,<br/>one draft PR"]:::pocock --> phoneshots["A screenshot per<br/>changed screen"] --> phonereview["code-review<br/>in a fresh agent;<br/>spec also reads the screenshots"]:::pocock --> phoneproof["Tests, CI, the screenshots with<br/>one sentence per screen,<br/>a proof line per other ticket"] --> phonecard{"Card: go or no?"}:::gate
    phonecard -- "go" --> phonemerge["Squash-merge, close issues,<br/>brain note: raw/Name"]
    phonecard -- "no + reason" --> phonebuild

    delcomment(["/delete-comment"]):::cmd --> ratchet{"Comment ratchet<br/>installed?"}
    ratchet -- "no: copy the script, write the baseline,<br/>wire it into the repo's checks" --> sortcomments
    ratchet -- "yes" --> sortcomments["Sort every comment<br/>into one kind"]
    sortcomments -- "usage" --> tohelp["Into the script's --help"]
    sortcomments -- "decision record" --> toadr["Into the decision log,<br/>else docs/adr"]
    sortcomments -- "excuse" --> excuseboard{"Board?"}
    excuseboard -- "GitHub or Jira" --> excuseticket["One ticket per fix"]
    excuseboard -- "other or none" --> excuselist["Tickets listed<br/>in the report"]
    sortcomments -- "stale, tautology" --> deleted["Deleted"]
    tohelp --> lockin["Checks pass, baseline lowered,<br/>commit by concern"]
    toadr --> lockin
    excuseticket --> lockin
    excuselist --> lockin
    deleted --> lockin


    classDef cmd fill:#2563eb,stroke:#1e40af,color:#fff
    classDef gate fill:#facc15,stroke:#a16207,color:#000
    classDef pocock fill:#6b7280,stroke:#374151,color:#fff
```

---
name: build-from-phone
description: Build a feature from the phone in a cloud session. A voice interview leads to a spec, the missing tickets become GitHub issues, subagents build them, a fresh agent reviews, and Quinn gets one PR and a short card to merge or not. Use when Quinn says "build from phone", or to resume a build from phone.
argument-hint: "[project] [context]"
---

# Build from phone

Quinn is on the phone: he listens to your messages and dictates his answers. `/build-from-phone` runs Matt Pocock's `to-spec` → `to-tickets` → `implement-spec` (the chain `/build` runs), with GitHub issues as the tracker and one draft PR per feature. It ends on a card Quinn answers with go or no.

Quinn has two stops: the interview (including the ticket breakdown) and the card. Everything between them runs without him.

## Spoken messages

Every message to Quinn is read aloud. Write it to be heard:

- At most about 80 words, short sentences, plain words.
- Prose only: no tables, code blocks, file paths or commit ids. A link only on the card.
- One question per message, in plain words: `Question 3/7. <question> I recommend <answer>.` Word it so "yes" accepts the recommendation. The first total is your estimate of the open decisions; it grows as questions come up.
- While work runs: silence, or one line when a stage finishes.
- A message that asks for Quinn's answer after unattended work (the breakdown question, the card, a blocker) also goes out as a push: `PushNotification` with `<Project> build: <what you need>`, under 100 characters. Quinn has walked away by then, and the push brings him back into this session.

## Terms

- **Vault**: the `second_brain` checkout. Its `CLAUDE.md` holds its sync rules.
- **Load** a Pocock skill = read `~/.agents/skills/<name>/SKILL.md` and follow it.
- **Project**: a page in the vault's `wiki/projects/` with an `x-repo:` line. `bash ${CLAUDE_SKILL_DIR}/projects.sh --help` reads them.
- **Checkout**: the project repo cloned at `/home/user/<repo name>`.
- **Tracker**: the repo's GitHub issues, with the operations in `~/.agents/skills/setup-matt-pocock-skills/issue-tracker-github.md`. Cloud sessions refuse `gh issue`, `gh pr` and GraphQL: run each operation as its `gh api repos/<owner>/<repo>/...` REST call. Hand this line to every subagent that touches the tracker.
- **Spec issue**: the issue `to-spec` publishes, labelled `build-from-phone`. Its tickets are its sub-issues.
- **Integration branch**: `feature/<slug>`, cut from the repo's default branch; `<slug>` is short kebab-case from the spec title.
- **The PR**: the one draft PR from the integration branch. Its body holds `Closes #<n>` for the spec issue and for every ticket, plus a task list with one `- [ ] #<n> <title>` line per ticket. A ticked line means the ticket is merged into the integration branch. That task list is the build's progress record; a resumed run reads it.
- **Card**: the final message, format in step 7.

## Subagents

Every subagent starts fresh (no fork). A Pocock skill a subagent needs, such as `tdd` or `code-review`, is loaded the same way: by reading its file. Each brief points to the spec issue, its ticket and the tracker line above, and asks for a report of at most three lines. Implementer and merger briefs add: commit messages, merge commits included, describe the change only, with no `Co-Authored-By` trailer, no "Generated with" footer and no tool or assistant names.

| Role | Model, effort |
| --- | --- |
| Explorer (reads code, issues, pages) | `haiku`, low |
| Implementer, merger, fixer | `sonnet`, medium; one tier up after a failed run |
| Reviewer | `fable`, high; `opus` after a Fable usage-limit error |

## 1. Preflight

1. **Pocock's skills**: `~/.agents/skills/implement-spec/SKILL.md` missing → run:

   ```bash
   git clone -q --depth 1 https://github.com/mattpocock/skills /tmp/pocock && mkdir -p ~/.agents/skills && cp -r /tmp/pocock/skills/*/*/ ~/.agents/skills/
   ```

2. **Project**: the first word of the argument or of Quinn's first message that `projects.sh find <vault> <word>` resolves.
   - Exit 3 → ask which candidate.
   - No project named → run `projects.sh list`, have an explorer rank the projects by how ready they are to build (a spec or ideas on the page, open issues in the repo), and offer the top three.
   - Everything else Quinn said or dictated is **context**: input to the interview.
3. **Repo**: attach it with `add_repo` (access `push`), clone it as the tool's answer says, then `register_repo_root`.
4. **Resume?** An open issue labelled `build-from-phone` in the repo → resume it (a refused or failed lookup stops the run: tell Quinn what failed):
   - no sub-issues → step 4, tickets;
   - an open draft PR from its integration branch with unticked tickets → step 5;
   - all tickets ticked → step 6.

**Done when:** after the resume check, one spoken line names the project and either "new build" or the step it resumes at.

## 2. Read

Read the project page and every **vision page** yourself, in full: each vault page the project page links whose title holds "vision", "ideas", "plan" or "spec". Quinn writes his ideas there first, so they are often ahead of the issues.

Have an explorer read and summarise, in at most 30 lines:

- every other vault page the project page links, whatever its section;
- the repo's open issues (`gh api 'repos/<owner>/<repo>/issues?state=open&per_page=100'`, pull requests dropped);
- the checkout's `README.md`, `CLAUDE.md`, `GLOSSARY.md` and `docs/adr/`.

Then list the **drift** between brain and tracker:

- **Conflicts**: a vision line and an issue that disagree, or an earlier vision line a later one supersedes.
- **Vault bugs**: bugs written on a vault page with no issue.

**Done when:** you can name each feature candidate with its source (a page section or an issue number) and the open issues each one already covers, and every conflict and vault bug is listed.

## 3. Interview

Load `grilling`, with these changes:

- One question per message in the format under Spoken messages, not a round and without its markup.
- Never ask something the context, the pages, the issues or the code already answer. Explorers look up facts.
- Conflicts the feature touches come first, one question each: which side is current. The losing issue is edited or closed now; the losing vision line is noted for step 8.
- Then: when Quinn named a feature, restate it in one sentence, mapped onto what the code and pages show, for a yes. When he named none, pick one from step 2's candidates.
- Before closing, settle `to-spec`'s seams: where the feature is tested, highest seam first.

**Done when:** Quinn confirms a spoken summary of the feature in at most six sentences: problem, behaviour, out of scope, seams.

## 4. Spec and tickets

1. Load `to-spec`. The interview already happened and the seams are agreed: go straight to writing. Publish to the tracker with labels `ready-for-agent` and `build-from-phone` (create a missing label). Then **claim** the spec issue, so no other session and no nightly build starts it: `bash ${CLAUDE_SKILL_DIR}/claim.sh take <owner>/<repo> <n>`. A `stop:` line → another session has it: ask Quinn whether to go on. The claim stays until the issue closes.
2. Load `to-tickets` with the spec issue. When an open issue from step 2 already covers a slice, reuse it as that ticket: make it a sub-issue and add the blocking edges, instead of filing a second issue. Present the breakdown spoken: one line per ticket with its blockers, then one question asking whether it is right.

3. File every vault bug from step 2 that no ticket covers as an issue labelled `bug` (create a missing label). Note each number for step 8.

**Done when:** Quinn approved the breakdown, the spec issue is claimed, every ticket is a sub-issue of it, every blocking edge is set, and every vault bug has an issue.

## 5. Build

Load `implement-spec` with the spec issue and its tickets, with these changes:

- **Step 3**: create the integration branch from the default branch and push it. Open the PR after the first merge.
- **Step 4**: start only frontier tickets whose line in the PR is unticked. Implementers run in the background, each in its own worktree (`isolation: "worktree"`).
- **Step 5**: after each merge, push the integration branch and tick the ticket's line in the PR body.
- **Step 7**, first the screenshots: start the app from the checkout's `.claude/launch.json`, else its dev script. Take one Playwright screenshot per screen the PR changes, at a phone viewport and `deviceScaleFactor: 2`, and save each as `<screen>.png` in one folder outside the checkout. The app does not start → the review runs without them, and step 6 names the cause.
- **Step 7**, then the review: it runs in a reviewer subagent that loads `code-review` with fixed point `origin/<default branch>` and the spec issue, and reports its findings. Its brief names each screenshot by absolute path and adds: "Give the Spec sub-agent these paths and this brief: 'Read every screenshot and compare it with the spec and its attached prototype. Report what a screen shows that the spec did not ask for, lacks, or gets wrong, naming the file.'" One fresh fixer fixes all findings on the integration branch.
- **Step 8**: rewrite the PR body (keep every `Closes` line and the ticked list), post the review's report as a PR comment, and leave the PR a draft until step 8 of this skill.

**Done when:** every ticket line is ticked, the review findings are fixed and pushed, and no subagent worktree remains.

## 6. Proof

1. **Tests**: run the repo's test command (from `CLAUDE.md`, the `package.json` scripts or the CI workflow) on the integration branch.
2. **CI**: when `.github/workflows/` exists, mark the PR ready (`gh api -X POST repos/<owner>/<repo>/pulls/<n>/ccr/ready_for_review`), subscribe to it with `subscribe_pr_activity`, and end the turn until the check results arrive. A red check goes to a fresh fixer, then back to this step.
3. **Screenshots**: retake, the way step 5 took it, each screen a fixer changed since and each screen step 5 could not take. Then send every screenshot in order, one `SendUserFile` call per screenshot. Its `caption` is one sentence on what the screenshot shows of the change: "The new account view shows the balance above the list."
4. **Proof lines**: for each ticket that changed no screen, the one check you ran yourself that shows its behaviour, with its result: the command and its output line, or the request and its answer.

**Done when:** you have a test line ("42 passed"), a CI line ("CI green" or "no CI"), a screenshot with its sentence for each changed screen, and a proof line for each ticket that changed no screen.

## 7. Card

Send exactly this as plain text, filled in, and nothing else:

```
PR #<n>: <title>
<PR link>

What's in it:
- #<ticket>: <what it does, one line>
  Proof: <"screenshot <k> above", or the ticket's proof line>

Tests: <test line>, <CI line>.
Could not fix: <one line each with its cause, or "nothing">

Merge? Say go, or no and why.
```

**Done when:** the card is sent.

## 8. Go or no

- **Go**:
  1. Squash-merge: `gh api -X PUT repos/<owner>/<repo>/pulls/<n>/merge -f merge_method=squash`.
  2. Close any ticket or spec issue still open, with the comment "Shipped in #<n>".
  3. Delete the integration branch: `gh api -X DELETE repos/<owner>/<repo>/git/refs/heads/feature/<slug>`.
  4. Write the brain note to the vault's `raw/<YYYY-MM-DD>-<repo name>-build.md`. First line: `Build from phone in <Project> on <YYYY-MM-DD>: <PR link>.` Then `## Shipped`, one line per ticket. Then `## Decisions`, one line per interview decision: what, `Why:`, `Rejected:` the option not taken and its reason (`Rejected: none` when there was none). Then bring the vision pages to the current state: rewrite each line the build shipped, changed or a conflict settled (the old wording goes, git keeps it), and link each vault bug to its issue. Commit and push both under the vault's sync rules, with the message `raw: <Project> build`.
  5. Tell Quinn in one line that it is merged.
- **No**: post Quinn's reason as a PR comment. A fresh fixer works the reason on the integration branch. When the reason adds new behaviour, file a new ticket for it first. A fresh reviewer reviews the round's diff, then go back to step 6 and send a new card.

**Done when:** the PR is merged, its issues are closed and the brain note is pushed; or a new card is sent.

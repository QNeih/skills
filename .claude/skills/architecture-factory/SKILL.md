---
name: architecture-factory
description: Unattended architecture run. Scans the repo for deepening candidates, builds the one strong candidate, proves it with the tests, and opens one draft pull request. Run by a schedule, not by hand.
---

# Architecture factory

One unattended run: scan, pick, build, prove, open a draft PR. Nobody answers questions during the run, so every decision below is yours. The PR is where Quinn judges the result; Quinn merges it, nothing else does.

## Setup, outside the repo

Nothing of this is ever committed. Run:

```bash
git clone -q https://github.com/mattpocock/skills /tmp/pocock-skills
git -C /tmp/pocock-skills checkout -q e4d08bbd9e963d9c2ffabefe892a6b2e7f3d1ed1
```

You need `/tmp/pocock-skills/skills/engineering/improve-codebase-architecture/SKILL.md` (with its `HTML-REPORT.md`) and `/tmp/pocock-skills/skills/engineering/codebase-design/SKILL.md` (with its other files). Where they say "call the Skill tool with codebase-design", read that file instead. Never copy these files into the repo.

## 1. Gate

Go ahead only when there is something new to review. Look at the pull requests labelled `architecture`, open and closed:

- **One is open**: stop. The last result is still waiting for review.
- **The newest one built nothing** (its title says `no strong candidate`): go ahead only if `main` has commits after that PR was opened. Without new commits the scan finds the same candidates.
- **The newest one built a change**: go ahead only if `main` has commits after that PR was closed, its own merge excluded. A merged refactor alone is no reason for a new run the next morning.
- **None exists yet**: go ahead.

Each stop ends the run with no branch, no PR and a one-line reason in the final message.

## 2. Scan and report

Read `improve-codebase-architecture/SKILL.md` and run its steps **1 (Explore) and 2 (Present candidates as an HTML report)** with these changes:

- Write the report to the temp folder and skip opening it. Never commit it: the PR description is the record of the run.
- Read the memory first: the descriptions of the earlier `architecture` PRs (`gh pr list --label architecture --state all`, then `gh pr view <n>`) and the ADRs in `docs/adr/` if that folder exists. A PR closed without merging is a rejection: its candidate stays out unless its friction has grown since. A merged PR's candidate is done. Candidates an earlier PR listed as weak stay weak unless the code around them changed. An ADR that rejected a candidate counts the same way.
- Step 2 is done when the report holds every candidate with its strength badge and ends in a **Top recommendation**.

## 3. Pick

Take the Top recommendation if its strength is `Strong`. Otherwise there is no build this run: go to step 5 without a build.

In place of the skill's grilling loop, settle its questions yourself and write the answers into the PR description: the shape of the deepened module, what sits behind the seam, which tests survive, which tests move to the new interface. Use `GLOSSARY.md` terms; add a new term to it when the deepened module names a concept it lacks.

## 4. Build and prove

Implement the one picked candidate, nothing beside it.

**Proof** is a green `bash tests/run.sh` from the repo root. The live tests (`--live`, `tests/live-*.sh`) cost tokens and stay out of the proof. A change to the steps of a skill that has a live test is not in scope for this run: pick a candidate in scripts, tests or shared files instead.

If the proof stays red after a fair attempt, revert the code change and build nothing; the PR description says what failed.

## 5. Pull request

Branch `architecture/<YYYY-MM-DD>`, commits by concern (code change, glossary). Open a **draft** PR with the label `architecture` (create the label if it is missing):

- Title: the candidate in domain terms, or `Architecture review <YYYY-MM-DD>: no strong candidate` when nothing was built.
- Description: the top candidate's card in Markdown (files, problem, solution, benefits), its before/after as two Mermaid diagrams, the decisions from step 3, the proof's result, and a list of every other candidate with its strength badge and a one-line reason, so the next run knows what was already seen. Mark the list as the run's memory.
- Write about behaviour. No mention of Claude, AI or the routine, and no attribution trailers.
- Commit nothing under `.claude/`.

A run that builds nothing has no file change, so its one commit is empty (`git commit --allow-empty`); the PR description is its whole content. The run is done when the draft PR exists with its label.

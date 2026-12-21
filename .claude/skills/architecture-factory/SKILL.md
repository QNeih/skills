---
name: architecture-factory
description: Unattended architecture run. Scans the repo for deepening candidates, builds the one that is strong and backed by evidence, proves it with the tests, and opens one draft pull request; with no such candidate it ends with no branch and no pull request. Run by a schedule, not by hand.
---

# Architecture factory

One unattended run: prove, scan, pick, build, prove, open a draft PR. Nobody answers questions during the run, so every decision below is yours. A PR exists only for a built, green change. Quinn judges it there and merges it; nothing else does.

## Setup, outside the repo

Nothing of this is ever committed. Run:

```bash
git clone -q https://github.com/mattpocock/skills /tmp/pocock-skills
git -C /tmp/pocock-skills checkout -q e4d08bbd9e963d9c2ffabefe892a6b2e7f3d1ed1
mkdir -p /tmp/architecture-review
```

You need `/tmp/pocock-skills/skills/engineering/improve-codebase-architecture/SKILL.md` (with its `HTML-REPORT.md`) and `/tmp/pocock-skills/skills/engineering/codebase-design/SKILL.md` (with its other files). Where they say "call the Skill tool with codebase-design", read that file instead. Never copy these files into the repo.

**Proof** is a green `bash tests/run.sh` from the repo root. The live tests (`--live`, `tests/live-*.sh`) cost tokens and stay out of the proof.

## 1. Gate

Go ahead only when there is something new to review. Look at the pull requests labelled `architecture`, open and closed:

- **One is open**: stop. The last result is still waiting for review.
- **The newest one is closed or merged**: go ahead only if `main` has commits after it was closed, its own merge excluded. A merged refactor alone is no reason for a new run the next morning.
- **None exists yet**: go ahead.

Each stop ends the run with no branch, no PR and a one-line reason in the final message.

## 2. Prove untouched `main`

Run the proof once on `main` before anything else. When it is red, end the run with the final message `Setup broken: <the first failing test>`, no branch and no PR.

## 3. Scan

Read `docs/architecture-candidates.md` first: every unbuilt candidate with its verdict (`build next`, `wait for friction`, `rejected`) and its evidence. Where the list disagrees with an earlier report or PR, the list wins. Then read the ADRs in `docs/adr/`. A candidate an ADR or the list rejected stays out unless its friction has grown since.

Read `improve-codebase-architecture/SKILL.md` and run its steps **1 (Explore) and 2 (Present candidates as an HTML report)** with these changes:

- Write the report to `/tmp/architecture-review/<YYYY-MM-DD>.html`, never into the repo. Skip opening it.
- Take a candidate on the list as one of the candidates, with the verdict it carries.
- Step 2 is done when the report holds every candidate with its strength badge and ends in a **Top recommendation**.

## 4. Pick

Take, in this order:

1. A candidate with the verdict `build next`. No strength badge and no evidence bar apply.
2. The Top recommendation, when its strength is `Strong` and it meets the evidence bar: in the last 28 days of `main`, at least 3 commits each changed two or more of its files together, or a fix or feature had to change both sides of the proposed seam. Count the commits with `git log main --since="28 days ago" --name-only`, and name them in the PR description.

When neither exists, there is no build: end the run with no branch and no PR. The final message holds one line per candidate: its name, its strength, and why it was not built (for a `wait for friction` or `rejected` candidate, its verdict and the commit count). Add a candidate the scan found that the list lacks as its own line.

A change to the steps of a skill that has a live test (`tests/live-<skill>*.sh`) is not in scope for this run: pick a candidate in scripts, tests or shared files instead.

In place of the skill's grilling loop, settle its questions yourself and write the answers into the PR description: the shape of the deepened module, what sits behind the seam, which tests survive, which tests move to the new interface. Use `GLOSSARY.md` terms; add a new term to it when the deepened module names a concept it lacks.

## 5. Build and prove

Implement the one picked candidate, nothing beside it, and remove its entry from `docs/architecture-candidates.md` in the same change.

Run the proof. When it stays red after a fair attempt, revert the change and end the run with no branch and no PR; the final message says what failed.

## 6. Pull request

Branch `architecture/<YYYY-MM-DD>`, commits by concern (code change, glossary, candidate list). Open a **draft** PR with the label `architecture` (create the label if it is missing):

- Title: the candidate in domain terms.
- Description: the candidate's card in Markdown (files, problem, solution, benefits), its before/after as two Mermaid diagrams, the commits that met the evidence bar (or the `build next` verdict), the decisions from step 4, the proof's result, and the other candidates of the run, one line each.
- Write about behaviour. No mention of Claude, AI or the routine, and no attribution trailers.
- Commit no report. Commit nothing under `.claude/` other than this file.

The run is done when the draft PR exists with its label, or when it ended with no branch and no PR and its final message.

---
name: new-project
description: Set up a new or existing project — folder, code repo, board (a GitHub Project, the repo's issues alone, or the code host's tracker), optional brain wiki — creating only what's missing.
argument-hint: "[name | clone URL], or nothing for the current folder"
disable-model-invocation: true
---

# New project

`/new-project [name|clone URL]` makes a project ready in one go. Every step checks first and creates only what's missing, so a re-run on an existing project is safe.

A project `x` is one private code repo. Its checkout is `<projects root>/x` (flat) or `<projects root>/x/x` (nested: a project folder of the same name around it); a new project is flat. Its board is a GitHub Project linked to that repo, or the repo's issues alone (`board: issues`), or the tracker of the code's host when that is not GitHub; and its settings file is `.claude/project.md` in the checkout. The projects root is set in `~/.claude/CLAUDE.md` (a project `CLAUDE.md` may replace it). The lookup prints the project's lines:

```bash
cd <folder> && PROJECTS_ROOT=<projects root> bash ${CLAUDE_SKILL_DIR}/project.sh [--name <name>]
```

Keep a list of what you created and what was already there; step 5 prints it.

## 1. Folder and repo

`<repo>` is the checkout and `<name>` its folder's name.

- **Empty** → the current folder: `<repo>` is the lookup's `dir:` line run from here (the main checkout, also from a worktree).
- **Clone URL** (`https://…`, `git@…`, `ssh://…`) → `<name>` is the last path part without `.git`. The lookup with `--name <name>` prints a `dir:` line → `<repo>` is that folder, untouched. Else `<repo>` is `<projects root>/<name>`: `git clone <url> "<repo>"`.
- **Name** → the lookup with `--name <name>` prints a `dir:` line → `<repo>` is that folder, untouched. Else `<repo>` is `<projects root>/<name>`: `mkdir -p "<repo>"`.

Then make what `<repo>` lacks:

- No git (`git -C "<repo>" rev-parse` fails) → `git -C "<repo>" init`.
- No origin (`git -C "<repo>" remote get-url origin` fails) → ask once "Owner for the new repo? (a GitHub user or org)", then `gh repo create <owner>/<name> --private --source "<repo>" --remote origin`.

`<repo>` is its absolute path with symlinks resolved (`cd <repo> && pwd -P`) from here on. In the desktop app, `change_directory` to `<repo>` (load it with ToolSearch) unless the session already runs there; it takes effect when the turn ends, so keep using absolute paths.

**Done when:** `git -C "<repo>" remote get-url origin` prints a URL: the one `<repo>` already had, or the new GitHub repo.

## 2. Board

Run the lookup from `<repo>` and follow `${CLAUDE_SKILL_DIR}/BOARD.md`, with one change: in place of its board question, the code host narrows the answer. A board the lookup already names (GitHub with a `number:`, `issues`, Jira, a link or text) stays as it is.

- The origin's host contains `github` (`github.com`, an SSH alias like `github.com-work`, GitHub Enterprise) → ask once: "Board for <project>? Reply `github` and I'll create a GitHub Project, or `issues` for the repo's issues without a board." The reply is the answer to BOARD.md's board question: `github` → `board.sh create` makes the Project, then the key question; `issues` → `board.sh create --issues`, and no Project is made.
- Origin on another host (e.g. Azure DevOps) → ask once: "Where are the tasks for <project> managed? Paste the link of its tracker." The link is the answer.

**Done when:** the lookup prints `project: <name>` with a `board:` other than `none`; for `github` also `number:` and `repo:`, for `issues` also `repo:`.

## 3. Specs

The project is empty when `<repo>` holds nothing but `.git` and `.claude/`. Then offer: "Plan it now? Type `/to-spec` for a small project or `/wayfinder` for a big one, here in this session." Not empty → no offer.

**Done when:** the offer is made for an empty project, or it is not empty.

## 4. Brain wiki

`git -C "<vault>" remote get-url origin` fails → the vault is no brain: skip and say "Wiki skipped: `<vault>` is not a git repo with an origin."

Else ask once: "Add a brain wiki? (yes/no)". Yes → run `/wiki <name>`, which takes it from here and prints its own lines. No → "Wiki skipped: Quinn said no."

**Done when:** `/wiki` has run, or the step is skipped with the reason said.

## 5. Report

Print what was created, what was already there, and what was skipped or stopped and why, one line each: folder, code repo, board, settings file, brain wiki.

**Done when:** the report is printed.

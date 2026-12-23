# GitHub board

The board is a GitHub Project linked to the project's code repo; a ticket is an issue in that repo, and `<n>` is its issue number. With `board: issues` there is no Project: the board is the repo's issues alone, and `tickets.sh` handles the difference. `/send` reads Move, File, Link and Release; `/work` reads every section. Every call goes through `${CLAUDE_SKILL_DIR}/tickets.sh`, run from inside the project: `T="bash ${CLAUDE_SKILL_DIR}/tickets.sh"`.

- **Id** `<id>`: `<KEY>-<n>` when the lookup prints `key:` (`SKL-12`), else `<n>`. `$T` takes either form and prints `<n>`.
- **Ref**: `<repo>#<n>` (`<repo>` is the lookup's `repo:`), the form a PR's `Closes` line uses.

## States

How to read a ticket's place from `$T show`:

- **Done**: `state` is `CLOSED`, or `status` is `Done`.
- **Started**: `status` is the project's `progress` or `review` state (any case).

## Move

Moves ticket `<n>` to the state `<state>`, with the step's comment:

- A step that ends the ticket (a close without code, done without git, a merge) → close the issue with the comment, so the reason is on the ticket: `$T close <n> --comment "<comment>"`, with `--not-planned` added for a close without code. It prints `closed: <n>`. Closing moves the issue to Done on the Project; `<state>` is another column (any case) → then `$T status <n> "<state>"`.
- Any other step (`progress`, `review`) → `$T status <n> "<state>"`, the Project's Status option of that name. It prints `<n>: <Status>`; with `board: issues` it moves nothing and prints `<n>: unchanged, board: issues has no status`: report that line. The comment is left out: the issue's timeline already shows the PR.

A failure → report its output as could not fix.

## File

One new ticket per call, so a follow-up is on the board without Quinn asking:

```bash
bash ${CLAUDE_SKILL_DIR}/tickets.sh create --title "<title>" --body "<body>"
```

It prints the new issue number `<m>`. The new ticket's ref is `<repo>#<m>`; its id is `<KEY>-<m>`, else `#<m>`.

The ticket's two lines come from the script, so its ref and its id are never written by hand:

```bash
bash ${CLAUDE_SKILL_DIR}/tickets.sh follow-up <m> "<what, where>"
```

- `line:` → the follow-up's line in the PR body, as printed.
- `report:` → the follow-up's line in the report, as printed.

A follow-up an earlier send filed has its ref in the PR body already: the same call with that ref's `<m>` gives its `report:` line.

A failure, by its output:

- It names a created issue (`create: issue <m> exists (<url>) but …`) → the ticket is filed: use `<m>`, and report the output verbatim as could not fix. Creating again would file it twice.
- Anything else → not filed: report the output verbatim.

## Link

- PR title: `<id>: <gist of the change>` (`SKL-12: …`).
- The PR body's link line: `Closes <repo>#<n>`. When the PR merges into the repo's default branch, it closes the issue, and the Project moves a closed issue to Done.
- Report, while the PR is open: "closes on merge".

After a merge on send, the PR's base decides:

- The repo's default branch (`gh repo view --json defaultBranchRef --jq .defaultBranchRef.name`) → the merge closed the ticket: no move.
- Another base (for example `develop`): `Closes` does not fire. Move the ticket to its `done` state with the comment `Merged in <PR url>`.

## Claim

Only with `board: issues`; a Project's status already shows the ticket is taken. The label `in-progress` keeps every other session and the nightly build off the issue:

```bash
bash ${CLAUDE_SKILL_DIR}/claim.sh take <repo> <n>
```

- `claim: <n>` → the ticket is this session's.
- `stop: <n> is claimed since <time>` → tell Quinn since when, and ask whether to take it over: the other session may still be building, or may have died. Yes → go on, the label is already there. No, or nobody there to answer → stop.
- `error:` → report it as could not fix, and go on.

## Release

Only with `board: issues`: `bash ${CLAUDE_SKILL_DIR}/claim.sh release <repo> <n>`. It prints `released: <n>`, or `claim: none` when there was no claim. `error:` → report it as could not fix.

## Pick

`$T list` prints the unblocked `Todo` tickets (with `board: issues`, the open issues without a ticket branch or a claim), urgent first, then lowest number: one line each, `<n>`, labels and title tab-separated. The ranked list shows them as `<id> · <title>`; without a key, `#<n> · <title>`.

With `board: issues` it also prints one `taken: <n> <branch>` line on stderr for each open issue it left out because that branch exists, or `taken: <n> in-progress` for a claimed one without a branch. Name those under the ranked list as taken, with their branch or as claimed; they are not offered.

Nothing listed → say so and ask which ticket; wait for the answer.

## Find

`$T show <id>` prints one JSON object: `number`, `title`, `body`, `state`, `status` (empty with `board: issues`), `labels`, `comments` (`author`, `body`), `blockers` (`ref`, `state`). It fails → stop with its message.

A blocker with `state` `OPEN` → tell Quinn and ask whether to work on it anyway.

## Branch

- Name: a `hotfix` label → `hotfix/<id>`; a `bug` label → `bugfix/<id>`; else `feature/<id>` (`feature/SKL-12`; without a key, `feature/12`).
- Nothing to note on the board: `/send` links the ticket through the PR's `Closes <ref>` line.

## Import

- Ticket header values: `--title` the issue title, `--ref` the ref, `--board` `https://github.com/<repo>/issues/<n>`.
- `Type:` bug, hotfix or feature, as for the branch name; `Tracker status:` the Project's `status`, else `none`; no priority.
- `## Description`: `body`, verbatim.
- `## Attachments`: inline images stay links; no downloads.
- `## Comments`: every entry of `comments`, in order, as `### <number> · <author>` (no date).

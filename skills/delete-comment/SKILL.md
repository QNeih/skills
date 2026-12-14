---
name: delete-comment
description: Delete a repo's code comments and ratchet their count so it only drops. Each comment is sorted as tautology, stale, excuse, decision record or usage, then deleted, filed as an issue, or moved into the decision log or a --help text. Use when Quinn types /delete-comment or asks to clean up, ban or ratchet code comments.
argument-hint: "[folder or glob that limits the run]"
---

# Delete comment

A **comment** is a line the ratchet counts: `comment-ratchet.sh list <file>` prints a file's comments with their line numbers. The **ratchet** is that script plus the baseline `.comment-baseline` in the repo root: a check fails when a file holds more comments than its baseline line allows, and `update` lowers the baseline. `comment-ratchet.sh --help` prints its modes.

Code says what it does. A reason worth keeping moves to where the repo keeps reasons, a hack becomes a ticket, and everything else goes. Files the ratchet does not count (Markdown, config) are left as they are.

## 1. Ratchet

Find or install the ratchet, in the repo root:

- `.comment-baseline` exists → `R` is the script the repo's check entry point runs (usually `scripts/comment-ratchet.sh`).
- Else install it:
  1. Copy `${CLAUDE_SKILL_DIR}/comment-ratchet.sh` to `scripts/comment-ratchet.sh`. That is `R`.
  2. `.comment-ratchet-ignore` gets one glob line per tracked path whose counted lines no deletion can reach: third-party or generated code (`vendor/`, a build output), and a fixture-heavy file (see Limits).
  3. `bash R init` writes the baseline.
  4. Wire `bash scripts/comment-ratchet.sh` into the entry point the repo already runs before a merge: its lint script, its test script, its pre-commit hook or its CI workflow, the first that exists. None exists → report it as could not fix; the baseline still works by hand.

The ratchet reads tracked files only: `git add` a new file before a check, or its comments go uncounted.

Limits: the script counts by the shape of a line, in tracked files.

- Counted though no comment: a line that starts with the comment marker inside a heredoc or a Python multi-line string, and a CSS selector line that starts with `* {`. A few such lines stay in the file's baseline line; a file full of them gets a line in `.comment-ratchet-ignore`.
- A comment the script misses: a trailing comment in a shell script, a shell comment inside a Jenkinsfile `sh` block, and the continuation lines of a `/* … */` block that do not start with `*`. Step 2 finds those by reading the file.

`bash R` prints `ok (<n> comment lines)`. That `<n>` is **before**.

**Done when:** `bash R` passes, the entry point runs it, and you hold **before**.

## 2. Sort and act

Scope: every file in `.comment-baseline`; with `$ARGUMENTS`, only the files under that folder or matching that glob. For each file run `bash R list <file>` and read the code around every line it prints. Give each comment one **kind**, the first that fits, and act:

| Kind | The comment… | Act |
| --- | --- | --- |
| Usage | is a script's or module's header: how to call it, what it prints, its exit codes | Move what is true today into its `-h`/`--help` output (add the option when it is missing), or into the doc that tells callers to run it. Delete the comment. |
| Stale | names code or behaviour that no longer exists | Delete. |
| Excuse | justifies a hack, a shortcut or a known limit that a change could remove (`TODO`, `FIXME`, "for now", "workaround", "until …") | Note it for step 4. Delete the comment. |
| Decision record | holds a why the code cannot show: a trade-off, a rejected alternative, a constraint, a quirk of an outside system | Note it for step 3. Delete the comment. |
| Tautology | repeats what the code beside it shows | Delete. |

- Code that reads unclear without its comment gets a better name or a well-named function extracted, and then loses the comment. Behaviour stays the same.
- A tool directive stays; the ratchet does not count it. A test's scenario label is a tautology when the check's own name says the same.
- A comment you cannot resolve safely in this run stays, with its reason in the report. The baseline covers it.
- In a repo with more than a few hundred comments, give each top-level area to a subagent that sorts, deletes and returns its decision records and excuses as lists. Steps 3 and 4 stay in this session, so related notes from different areas group into one ADR or one issue.

Run the repo's checks (its tests, else its lint) after each area. A failing test means a deletion took more than a comment: restore that line.

**Done when:** every comment `R list` printed in scope has a kind and is deleted, moved, noted for step 3 or 4, or named as kept with its reason; the checks pass.

## 3. Decision records

Decisions go where the repo keeps them: an existing decision log first (`docs/adr/`, `docs/decisions/`, a decisions file its `CLAUDE.md` or README names), in that log's own format. Without one, create `docs/adr/` and write ADRs: `NNNN-<slug>.md`, a title that states the decision, then one to three sentences on the context, the decision and its why. Add a `Consequences` list only for effects a reader would not expect. The `domain-modeling` skill's ADR format applies when it is installed.

- Group by topic: one ADR per decision, with the facts of its related comments as consequences. Twenty comments about one script's safety rule are one ADR.
- Write only what the comments and the code state. A why you would have to guess stays out.
- Ticket ids stay on the board.

**Done when:** every noted decision record is in the log, and each ADR reads as one decision.

## 4. Excuses

One issue per fix: the same limit in two scripts is one issue, two fixes in one file are two. Each issue is written about behaviour: what works once it is fixed, what the code does today and where, and the fix idea when the comment gave one.

Read the board:

```bash
bash ${CLAUDE_SKILL_DIR}/project.sh
```

- `board: github` or `board: issues` → read the board's style from `bash ${CLAUDE_SKILL_DIR}/tickets.sh recent` and `tickets.sh show <n>` on those numbers (language, title style, body pattern), then file each issue in that style:

  ```bash
  bash ${CLAUDE_SKILL_DIR}/tickets.sh create --title "<title>" --body "<body>"
  ```

  It prints the issue number; the ticket id is `<key>-<n>` with the lookup's `key:`, else `#<n>`.
- `board: jira` → read five recent issues with `searchJiraIssuesUsingJql` (`project = <key> ORDER BY created DESC`), then `createJiraIssue` in project `<key>`, type `Task`, in their style.
- Any other board, or none → file nothing. The report lists each issue's title and body for Quinn.

**Done when:** every noted excuse is covered by a filed issue or by a listed one.

## 5. Lock in

1. A line in the repo's `CLAUDE.md`, README or contribution guide that asks for comments is rewritten: code carries no comments, the ratchet fails a rise, usage lives in `--help`, and a why goes into the decision log.
2. Run the repo's checks.
3. `bash R update` rewrites the baseline to today's counts. Its last line names **after**.
4. Commit by concern: the deletions per area, the decision records, the ratchet with its wiring and baseline. Shipping follows the repo's own rules.

**Done when:** `bash R` prints `ok (<after> comment lines)` with nothing left to lock in, and the work is committed.

## 6. Report

Start with the outcome: comment lines **before** → **after** and the lines shed (the whole repo's totals, also on a scoped run). Then:

- the count per kind;
- issues filed (id and title), or listed in full for Quinn;
- ADRs written (file and title);
- comments kept, grouped by reason;
- could not fix, each with its cause.

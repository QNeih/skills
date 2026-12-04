# Jira board

Jira goes through the claude.ai Atlassian MCP server. Its tools are missing or answer unauthenticated → stop and ask Quinn to run `/mcp` → "claude.ai Atlassian". `/send` reads Setup, Move, File and Link; `/work` reads every section.

## Setup

- `<site>`, `<cloudId>`: from `getAccessibleAtlassianResources`. The board is a link (the lookup's `board:`, or `ticket.md`'s `board:` link) → the site in the link. Else more than one site → ask which.
- `<key>`: the board link's project key (`/projects/<KEY>/` or `/browse/<KEY>-<n>` in the URL), else the lookup's `key:`.
The ticket id and ref are both `<KEY>-<n>`.

## Terms

- **Hotfix**: summary, description, a label, or the type name contains `hotfix` (any case).
- **Type buckets**:

| Bucket | Jira type names |
| --- | --- |
| bug | Bug, Defect, Bugfix, Sub-bug |
| story | Story, User Story |
| epic | Epic |
| task | Task |
| spike | Spike, Research, Investigation |

## States

How to read a ticket's place from `getJiraIssue`'s `status.statusCategory.key`:

- **Done**: `done`.
- **Started**: `indeterminate`.

## Move

Moves the ticket to the state `<state>`, with the step's comment:

1. `getJiraIssue`: its status is already `<state>` (any case) → done.
2. `getTransitionsForJiraIssue` → the transition whose target status is `<state>` (any case) → `transitionJiraIssue`.
3. No such transition → report the available target statuses as could not fix, and change nothing.
4. A comment → `addCommentToJiraIssue` with it.

## File

One new ticket per call: `createJiraIssue` with `projectKey` `<key>`, `issueTypeName` `Task`, `summary` the title, `description` the body (`contentFormat: "markdown"`). The new ticket's id and ref are the key it returns, `<KEY>-<m>`. A failure → not filed: report its output verbatim.

## Link

- PR title: `<ref>: <gist of the change>`.
- The PR body's link line: `Jira: <link>`, the `board:` link of `ticket.md`; without `ticket.md`, `https://<site>/browse/<ref>`. Jira links the branch and the PR by the key in the branch name.

After a merge on send: as for an open PR.

## Claim

Set the fix version, only if missing. `getJiraIssueTypeMetaWithFields` with `projectIdOrKey: <key>`, the ticket's `issuetype.id`, `requiredFieldsOnly: false`. The result is large; extract with `jq '.fields[] | select(.fieldId=="fixVersions") | .allowedValues'`. Keep versions with `released` and `archived` both false, compared numerically:

- Hotfix → the highest `X.Y.Z` (e.g. `6.10.4`).
- Else → the lowest `X.Y` (e.g. `6.11`).

The ticket already has it → skip. Else `editJiraIssue` with `fixVersions` = the ticket's current entries plus `{ "id": "<id>" }`. No candidate → report it as could not fix: "no fix version candidate".

## Pick

Follow `${CLAUDE_SKILL_DIR}/PICKING.md`.

## Find

`getJiraIssue` with `fields: ["summary","description","issuetype","labels","status","fixVersions"]`. Not found → stop: "<id> not found in Jira on <site>".

## Branch

- Name: Hotfix → `hotfix/<id>`; bug bucket → `bugfix/<id>`; else `feature/<id>`.
- Nothing to note on the board: Jira links the branch by the key in its name.

## Import

1. Fetch: `getJiraIssue` with `fields: ["*all"]`, `expand: "renderedFields"`, `responseContentFormat: "markdown"`. `fields.comment.comments` shorter than `fields.comment.total` → fetch again with `fields: ["comment"]` until you hold all of them.
2. Download into `<folder>/attachments`, unsandboxed:
   ```bash
   python3 ${CLAUDE_SKILL_DIR}/fetch_attachments.py --site <site> --cloud-id <cloudId> <id> <folder>/attachments
   ```
   It prints one `saved` or `skipped` line per attachment. `skipped` (over 20 MB) → ask Quinn; rerun with `--max-mb <n>` if Quinn agrees. `error:` → relay its setup hint and ask Quinn to paste each image into the chat instead.
3. **Look** at every saved file: images and PDFs with Read, `.xlsx` / `.docx` / `.pptx` with their skill. Write down what it shows: every number, label and marked spot the ticket's argument rests on. A ticket whose screenshot you have not looked at is not imported.
4. Fill the template:
   - Ticket header values: `--title` the summary, `--ref` the id, `--board` `<site>/browse/<id>`.
   - `Type:`, `Priority:`, `Tracker status:` from Jira.
   - `## Description`: verbatim; each inline image links to its local file, matched by filename via `renderedFields.description` `<img alt>`.
   - `## Attachments`: one line per `fields.attachment` entry, looked at and described, or skipped with a reason.
   - `## Comments`: all `fields.comment.total` comments; `<custom data-type="mention">@Name</custom>` → `@Name`.

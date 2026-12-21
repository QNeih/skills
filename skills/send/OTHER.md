# Other tracker

The board is a `board:` link or text that names neither GitHub nor Jira, e.g. an Azure DevOps boards URL. A link names the tool and the project; text names at least the tool. `/send` reads Connector, Ids, Move, File and Link; `/work` reads every section.

## Connector

Find the MCP tools for that tool (e.g. Microsoft's Azure DevOps MCP server for Azure Boards). None, or they answer unauthenticated → stop: "No connector for <tool> reachable. Add its MCP server (e.g. <the server you know for it>) or run `/mcp`, then rerun the skill."

For Azure Boards the `az` CLI with its `azure-devops` extension, signed in, is a connector too.

Every section below goes through that connector. A step the connector can't do → report it as could not fix, naming the step, and go on.

## Ids

- **Number-only tracker** (items are plain numbers, e.g. Azure Boards work items): the id is the number (`1234`); the ref is the number as the tool writes it in text (`AB#1234` on Azure Boards).
- **Key tracker** (items are `KEY-123`): id and ref are both the key.

Digits only on a key tracker → `<KEY>-<digits>`, `<KEY>` from the board link or the tool's project; unknown → ask for the full id.

## States

- **Done**: the item is in one of the tool's done or closed states.
- **Started**: the item is in one of the tool's in-progress states (e.g. `Active`, `Doing`, `In Review`).

## Move

Moves the item to `<state>`, with the step's comment. `<state>` names a state of the tool or a column of the board, any case. The first that fits:

- The item is already in that state or column → done.
- The tool has a state of that name → move the item to it, then add the comment.
- The board has a column of that name → move the item to the state the column maps to, set its column, then add the comment. On Azure Boards the board is the one the `board:` link names, and the column is the item's `WEF_<id>_Kanban.Column` field.
- Neither → report the tool's states and the board's columns as could not fix, and change nothing.

## File

One new item per call, in the board's project: the title, and the body as its description. The new item's id and ref as Ids says. A failure → not filed: report its output verbatim.

## Link

- PR title: `<ref>: <gist of the change>`.
- The PR body's link line: on Azure Boards the ref alone (`AB#1234`), which links the item; on another tracker, the item's link.

After a merge on send: as for an open PR.

## Pick

The open items in the board's project assigned to Quinn, in the current iteration or sprint when the tool has one, in the tool's own rank order, without items blocked by an open item (a `Blocked by` or `Predecessor` link, or the tool's own blocked flag). The ranked list has one `<ref> · <title>` line per item. None → print the open items of the project and ask which one; wait for the answer.

## Find

Fetch the item by its id. Not found → stop: "<ref> not found on <board>".

## Branch

- Name: hotfix in the title, tags or type (any case) → `hotfix/<id>`; type Bug or Defect, or a bug tag → `bugfix/<id>`; else `feature/<id>`. On number-only trackers that gives `feature/1234`, never `feature/AB-1234`.
- Nothing to note on the board: `/send` links the item through the PR's `<ref>`.

## Import

- Ticket header values: `--title` the item title, `--ref` the ref, `--board` the item's link.
- `Type:`, `Priority:`, `Tracker status:` from the item, each only if the tool has it.
- `## Description`: verbatim, as markdown.
- `## Attachments`: only when the connector can download them, into `<folder>/attachments`; look at each as for Jira (`${CLAUDE_SKILL_DIR}/JIRA.md` › Import, step 3). Else one line per attachment: "skipped: `<name>`, tracker only".
- `## Comments`: every comment, oldest first.

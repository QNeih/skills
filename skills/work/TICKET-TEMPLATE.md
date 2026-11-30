# `ticket.md` template

The imported ticket is a local-tracker **issue**: the **ticket header** at the top, conversation under `## Comments`. `ticket-files.sh write` writes the ticket header (see its comment for the lines); the agent adds everything below it from this template. Agent-written sections come first; tracker content below them is verbatim. The board's file says which lines and sections apply.

```markdown
<ticket header: written by `ticket-files.sh write`>
Type: <type> · Priority: <priority> · Tracker status: <status>
Context: [<name>](../../docs/contexts/<name>.context.md)   ← only if CONTEXT-MAP.md exists
Status: <triage role>
Next: `/<skill>` — <one-line reason>

## Summary

<3–6 lines in glossary terms: what is asked, and what the comments changed>

## Decisions

<one decision per line, never wrapped: `- <what>. Why: <reason>. Rejected: <option and its reason, or none>.`; left empty at import: `/grill-with-docs` writes them, else `/send`, which writes "none" when the work held no choice>

## Acceptance criteria

<from the description, amended by comments; tag each amendment "(comment N)">

## Open questions

<unresolved questions in the thread + gaps you found; "none" if empty>

## Description

<verbatim, as markdown; each inline image → link to its local file>

## Attachments

- `attachments/01-<name>` — <what it shows: the numbers, labels, and marked spots you saw>
- skipped: `<name>` (<size>) — <reason>, tracker only

## Comments

### 1 · <author> · <YYYY-MM-DD>

<verbatim; mentions → `@Name`>
```

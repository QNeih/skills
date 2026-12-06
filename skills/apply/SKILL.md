---
name: apply
description: Prepare one job application from the job-pipeline sheet (tailored CV, cover letter, review) for Quinn to send, then mark the row Applied.
argument-hint: "[company or sheet row; none = the best 'To apply' row]"
disable-model-invocation: true
---

# Apply

`/apply` takes one job from Quinn's job-pipeline sheet and prepares the whole application, so Quinn only reviews and sends it. Quinn does the sending: the skill hands him files and text, and he submits them through the portal, email or JOIN himself.

**CV repo**: `cv/` under the projects root named in `~/.claude/CLAUDE.md`. Run every command from there, and call Python as `python` (Windows has no `python3`). `facts/` is the source of truth for every claim. An application's files go into `applications/<slug>/`, which is git-ignored and never committed. `<slug>` is the company name in lowercase with dashes (`projekt-3t`).

**Sheet**: spreadsheet `1_k-NTc2z9Zy2V7_p2IMGQGLn9vxV_rkJwHnl8mWsm0w`, tab `Jobs`, read and written with the Google Sheets connector (`get_values`, `update_values`; `append_values` for the Stoa row in step 7). Columns: A Found, B Score, C Company, D Role, E Salary posted, F Salary estimate, G Remote, H Stack, I Fintech, J Source, K link, L Why it fits, M Status, N Notes. Status is one of New, Maybe, Interested, To apply, Applied, Interview, Offer, Rejected, Skipped.

## Sheet writes

The sheet has a filter that re-sorts rows by Status, and rows shift when Quinn deletes one. A row number read earlier soon points at another job. Every write therefore runs these four steps, each time:

1. Read `Jobs!A:N` immediately before the write. Keep it as the snapshot.
2. Locate the row whose company (C) and link (K) both match the job. No row, or more than one → stop and ask Quinn.
3. Write only that row's cells: `M<n>:N<n>`, plus `B<n>` for a rescore.
4. Read `A<n>:N<n>` back. C and K must still be the job's, and the written cells must hold the new values. A mismatch means the write hit another job: restore that row's cells from the snapshot, tell Quinn, and start again at step 1.

The skill only changes cell values. Rows, columns, the filter and the sheet's structure stay as they are, and nothing is deleted.

## 1. Pick the job

Read `Jobs!A:N`.

- A company in the argument → the row whose C contains it, case-insensitive. Several match → ask which.
- A row number in the argument → that row as it reads now. Show its company and role before going on.
- No argument → the "To apply" row with the highest score (B); a tie goes to the oldest Found (A). No "To apply" row → say so and stop.

Keep company, role, link, salary posted and estimate, why it fits, and notes. An `applications/<slug>/` that already exists → read its `NOTES.md` first and keep Quinn's edits in its files.

**Done when:** you have one job with its company, link and slug.

## 2. Read the posting

Open the link from column K. Indeed, and any page a plain fetch cannot read, goes through the built-in browser (`mcp__Claude_Browser__*`, `get_page_text`); Claude in Chrome only when the built-in browser fails. Close every tab you opened as soon as the text is read.

Write down: role title, seniority, must-haves, nice-to-haves, domain, posting language, location and remote terms, salary, contact person, the apply channel (portal button, email address or JOIN) and any deadline.

Then confirm the offer is **live** at the apply channel itself: open the page the apply button leads to (the employer's portal, Recruitee, Personio, JOIN), or the employer's careers page for an email channel. Job boards keep listing offers the employer has closed, so the board page alone proves nothing. A link from an existing `NOTES.md` counts only after this check, made today.

- The offer is gone (the apply page is missing, redirects to a job list, or says it is closed) → tell Quinn, recommend Skipped, and stop.
- The posting rules out full remote from Germany (on-site, hybrid with set office days, or remote only in another country) → write B unchanged, Status Skipped and the Notes line `Skipped on <YYYY-MM-DD>: <remote terms as posted>` through Sheet writes, tell Quinn in one line, and go back to step 1 for the next job. Quinn applies to remote jobs only.
- The remote terms are unclear (a "hybrid/remote" scheme, office cities listed, no word on office days) → go on, and make it the first risk in `NOTES.md` and the hand-off, with the question for the recruiter.
- A core must-have is absent from `facts/` (a Python-first, ML or MLOps role, say) → stop. Recommend Skipped with a new score and a one-line reason, and ask Quinn. On his yes, write B, Status Skipped and the Notes line `Skipped on <YYYY-MM-DD>: <reason>` through Sheet writes, and end there.

**Done when:** you have the posting's facts and a fit verdict, or you stopped.

## 3. Tailor the CV

Follow `TAILORING.md` in the CV repo: role bullets verbatim, headline, profile and skills only selected, ordered or rephrased, and nothing added that `facts/` lacks. Two points differ from it here:

- The posting's language picks the base. English starts from `quinn_neihaus_cv.md` and writes `cv.md`. German starts from the newest reviewed German CV (`applications/projekt-3t/cv.de.md`, or a newer one Quinn has approved) and writes `cv.de.md`. The German text is a translation that `check_facts.py` does not cover, so every newly translated line goes into `NOTES.md` for Quinn to read.
- The PDF is built now, before Quinn's review; his review comes with the reviewer's findings in step 5.

Build and count pages:

```bash
python build.py [--photo] applications/<slug>/cv.md applications/<slug>/cv.pdf
python -c "import letter; print(letter.pages('applications/<slug>/cv.pdf'))"
```

A German CV gets `--photo` and is named `cv.de.md` / `cv.de.pdf`. The CV is two pages. More → drop the weakest-matching bullets (Interests first) and rebuild.

**Done when:** the CV PDF is two pages and passes the self-check at the end of `TAILORING.md`.

## 4. Write the letter

Read [`LETTER.md`](LETTER.md) and write the letter by it. A German posting gets `email.de.md` and `anschreiben.de.pdf`; an English one gets `letter.en.md` and `cover-letter.en.pdf`.

**Done when:** the letter text exists and its PDF is one page.

## 5. Review

Start a reviewer with the Agent tool, model `opus`, told it is read-only and edits no file. Give it the paths of the CV Markdown, the letter Markdown, `facts/` and `TAILORING.md`, and paste the posting text (it cannot open the posting itself). Ask it to list, each with the exact line and a proposed fix:

- every claim in the CV or letter that `facts/` does not back
- every break of `TAILORING.md` (a reworded role bullet, an added skill)
- every must-have of the posting that the CV or letter misstates or misses
- every gap that the letter hides or overstates

Show Quinn the findings with your recommendation on each, and apply only the fixes he agrees to. Then rebuild both PDFs and count their pages again.

**Done when:** Quinn has answered, and the fixes he agreed to are in the rebuilt PDFs.

## 6. Hand-off

Write `applications/<slug>/NOTES.md`: posting link, apply channel, what the posting asks, tailoring choices (the list in `TAILORING.md` step 9), fit, gaps, risks, the review's outcome and the files. Send each PDF to Quinn with `SendUserFile`, so they reach his phone too.

Then tell Quinn:

- the apply channel: the portal and its button, the email address with the `Betreff` line as subject, or JOIN
- which files to attach
- a salary expectation with a one-line reason: from the posted range when there is one, else from column F or your own estimate, labelled "estimate"
- the `TODO(Quinn)` lines from `facts/OPEN_QUESTIONS.md` that touch the lines used

Ask him to say when he has applied, and through which channel.

**Done when:** Quinn has the PDFs, the notes and the hand-off message.

## 7. Mark Applied

Only after Quinn says he has applied. Through Sheet writes, set Status to `Applied` and add this line to the end of the row's Notes, keeping the text already there:

`Applied by Quinn on <YYYY-MM-DD> through <channel>; <files>; salary expectation <x>`

Then count it in Stoa, so the Career `applications` key result moves at once. The daily Jobs task adds the same row each morning for any Applied job that lacks one; this step only removes the wait.

1. Read `result_checks!A:G` of the Stoa sheet, spreadsheet `1qatf9iko6XP241ceoxV9Gf2uhG7WMV8j2ez93HQq5-0`. Columns: id, result, day, checked_at, note, minutes_since_last, removed_at.
2. Build the id `job-<company-slug>-<role-slug>-applied` from columns C and D: lowercase; ä, ö, ü, ß as a, o, u, ss; every run of other characters as one dash; no dash at either end. (`Projekt 3T GmbH`, `Senior Conversational AI Engineer (gn) - Voice & Chat Agents` → `job-projekt-3t-gmbh-senior-conversational-ai-engineer-gn-voice-chat-agents-applied`.)
3. A row with that id already exists → done. Also done when a row with result `applications` has a note that starts with `<company> —` and names the same role: the Jobs task counted it under another id.
4. Otherwise append one row with `append_values`, every value plain text: the id, `applications`, the application date (`YYYY-MM-DD`), now as ISO 8601 with offset, `<company> — <role>` (role without `(m/w/d)`-style tags), `0`, empty. Never edit or delete a row there.

**Done when:** the read-back shows the row with Status Applied and the new Notes line, and `result_checks` holds exactly one `applications` row for the job.

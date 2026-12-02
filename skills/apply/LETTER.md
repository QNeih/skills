# The application letter

How `/apply` writes the message and the cover letter. Read `applications/projekt-3t/email.de.md` (German) and `applications/trimble/letter.en.md` (English) in the CV repo first: they set the tone, length and order.

## Files

- German posting → `email.de.md`, the message text, and `anschreiben.de.pdf` built from it.
- English posting → `letter.en.md` and `cover-letter.en.pdf`.

## Text

The first line is the subject, which the email also uses:

- German: `Betreff: Bewerbung als <role as posted>, remote – Quinn Neihaus`
- English: `Betreff: Application: <role as posted>, remote – Quinn Neihaus`

The salutation names the contact person from the posting (`Guten Tag Frau Tödter,` / `Dear Ms Smith,`). Without one: `Guten Tag,` / `Dear Hiring Team,`.

The body has these paragraphs, in order:

1. **Opening**: the role applied for, then the closest match between the posting and Quinn's current work, with its strongest number.
2. **Evidence**: concrete work from `facts/` that answers the posting's must-haves, most relevant first.
3. **Tooling** (only when the posting asks for coding agents or AI tooling): how Quinn builds with agents.
4. **Gaps**: the must-haves Quinn lacks, named once and plainly, then what he brings instead. Never the opening paragraph.
5. **Location and notice**: fully remote from Köln (English: Cologne, Germany); notice period three months to quarter end, with the earliest start (below).
6. **Closing**: CV attached, glad to talk. The last paragraph is the sign-off: German `Viele Grüße`, `Quinn Neihaus` and `qneihaus@gmail.com` on three lines; English `Kind regards,`.

Every claim comes from `facts/`. Interest in a domain is written as interest, never as experience. Plain first-person sentences, no superlatives, no flattery of the company.

## Earliest start

Today plus three months, then the next quarter end (31 Mar, 30 Jun, 30 Sep, 31 Dec) on or after that date. The start is the day after that quarter end. Notice has to be given three months before that quarter end, so the sentence names both: on 2026-12-02 that is "earliest start 1 April 2027 (with notice given by the end of December)".

## PDF

```bash
python letter.py applications/<slug>/<letter>.md applications/<slug>/<pdf> "<recipient lines>" "<date>" <de|en>
```

- Recipient lines: company, then the contact person, then the address when the posting gives one, separated by `|`.
- Date: today, as `2. Dezember 2026` (de) or `2 December 2026` (en).
- The PDF heading drops `, remote – Quinn Neihaus` from the subject, and the sign-off's first line is printed above the name.
- It prints the page count. More than one page → shorten the evidence paragraph and rebuild.

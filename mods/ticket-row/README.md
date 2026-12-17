# ticket-row

A mod for Claude Code and the Claude app. In a session that works on a ticket it draws one row above the prompt:

    SKL-142 ✓ claim ── ✓ build ── ▶ review ── · send ── · pr   t: ticket   p: pr   e: proof

- The steps, joined by `──` lines (bright up to the current step, dim after it), with the current one marked. A send that ends without a PR shows `closed`, `done` or `pushed` in place of `pr`.
- `t` opens the ticket, `p` the PR, `e` the proof, each in the system's default app. A key shows once its link exists. Outside a terminal the buttons read `ticket (t)`, `pr (p)` and `proof (e)`.
- A session without a ticket has no row.

The row reads the session's status file, which `/work` and `/send` write through `ticket-status.sh` (`skills/work/ticket-status.sh --help`). It reads it again after every call of that script and at the end of each turn. It holds no list of steps of its own.

## Keys

- The row takes the keyboard after a click on it, in a terminal also after `ctrl+x tab`. Then `t`, `p` and `e` open the links, and `Esc` returns to the prompt.
- From the prompt, without the mouse: `/open t`, `/open p` or `/open e`, then Enter. The names work too (`/open proof`), and `/open` alone opens the ticket.

## Load it in every session

Link the folder into the skills folder of the Claude config, once, from this repo's main checkout:

    ln -s "$PWD/mods/ticket-row" ~/.claude/skills/ticket-row

`claude plugin list` then shows `ticket-row@skills-dir` as loaded, and every session started afterwards draws the row. For one session only: `claude --plugin-dir mods/ticket-row`.

## Check it

    claude plugin validate mods/ticket-row
    claude plugin test mods/ticket-row

`bash tests/test-ticket-row.sh` runs both.

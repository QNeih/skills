# The GitHub board script fails rather than guesses

This applies to a board with a GitHub Project (`board: github`); a project of plain issues ([ADR 0010](0010-a-github-repos-tickets-are-plain-issues.md)) makes no Project call.

A skill acts on what `tickets.sh` prints: an empty list means "no tickets", a missing item means "not on the Project". Where `gh` gives an answer that could mean two things, the script fails with the cause instead of printing the harmless-looking one.

- The Project's items are read in one call of 200. A ticket missing from a full list may only be cut off, so `show` and `status` fail there instead of answering "not on the Project".
- `gh issue view` answers a pull request's number with the pull request's data. `show` refuses such a number, like a number that does not exist, as no issue of the repo. Any other `gh` failure (login, network, rate limit) passes `gh`'s own error through.
- `recent` reads `gh`'s answer before it prints, so a `gh` failure stops with `gh`'s error and never prints as an empty list.
- `create` makes the issue first. A later failure (adding it to the Project, marking a blocker) names the issue that exists, so the caller does not create it a second time. A Project may add new issues by itself: its "already exists in this project" answer counts as added.

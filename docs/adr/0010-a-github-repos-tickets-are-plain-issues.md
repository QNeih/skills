# A GitHub repo's tickets are plain issues

A project's tickets are the issues of its code repo, with no GitHub Project and no cards (`board: issues` in the settings file). Nothing on such a board says a ticket is in work, so `tickets.sh` counts a ticket as taken when its ticket branch (`feature/`, `bugfix/` or `hotfix/` plus the id) exists, in the checkout or on origin. `list` leaves a taken ticket out and prints `taken: <n> <branch>` for it. `/work` cuts the branch at the claim, so the mark is there from the first minute. Since 2026-12-23 a claim label marks it too ([ADR 0011](0011-a-claim-label-marks-an-issue-in-work.md)). `show` prints an empty status, `status` changes nothing, and a merged PR's `Closes` line closes the issue.

Rejected: keeping a GitHub Project per repo, the rule until 2026-12-15. It added a board to keep in step with the issues for no decision Quinn makes from it. Also rejected: an assignee as the mark of a taken ticket, because it needs a write to the board and the branch exists anyway. A label was rejected for the same reason until ADR 0011.

## Consequences

- `tickets.sh`, `project.sh` and `settings.sh` still accept `board: github` for a Project that exists, and `board.sh create` still makes one. Dropping that code is a change of its own; until it lands, a GitHub board in a settings file keeps working as [ADR 0005](0005-the-github-board-script-fails-rather-than-guesses.md) describes.
- Jira and the trackers of other hosts are unchanged.
- A ticket is taken only on a checkout that sees the branch. A branch another machine holds counts once it is on origin.

# A claim label marks an issue in work

A session that starts building an issue on a plain-issues board first sets the label `in-progress` on it: the claim. `claim.sh` owns it. `take` refuses an issue that is claimed already and says since when; `release` removes the claim; `stale` lists claims older than a day that no open pull request closes. `/work`, `/build-from-phone` and the nightly build take the claim, `tickets.sh list` leaves a claimed issue out, and the nightly build skips it.

The ticket branch alone was the mark until 2026-12-23 ([ADR 0010](0010-a-github-repos-tickets-are-plain-issues.md)). It fails where the branch carries no ticket id: a build of guardian #12 ran on `feature/document-search`, unpushed, so `/work` and every other machine still saw the issue as free.

The claim goes once something else shows that the ticket is taken or done. `/send` releases it when the send has landed, because the ticket branch is on `origin` or the ticket is closed. `/build-from-phone` and the nightly build keep it until the pull request closes the issue, because their branch names no ticket.

Rejected: naming every branch after its ticket. A build's integration branch covers several tickets, and a local branch stays invisible to other machines. Also rejected: freeing an old claim automatically, because a long build looks the same as a dead session. The daily check-in names old claims and Quinn decides.

## Consequences

- Two sessions that take the same issue in the same second can both get it: a label is no lock. Quinn starts most sessions by hand, so this is accepted.
- `/build` started without `/work` does not take the claim yet.
- A GitHub Project and Jira show the state In Progress, so they get no claim.

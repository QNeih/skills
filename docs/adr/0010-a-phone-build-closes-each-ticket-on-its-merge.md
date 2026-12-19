# A phone build closes each ticket on its merge

Quinn watches running phone builds from an Android home-screen widget. It reads GitHub without a login: one search for open issues labelled `build-from-phone` gives each spec issue with its sub-issue count, and the widget draws one segment per ticket, green when closed. So `/build-from-phone` closes a ticket's issue as soon as it is merged into the integration branch, not when the PR lands on the default branch.

Rejected: the session pushing its status to the widget. Only the model can publish to an artifact, parallel sessions would race on one file, and a session that dies reports nothing. Rejected: the ticked lines in the PR body. The PR opens only after the first merge, and finding it costs the widget a second search.

## Consequences

- A ticket closed by its merge is not yet on the default branch. A "no" on the card leaves it closed; the fixer's work goes into the same PR.
- The widget sees only builds in public repos.
- A spec issue with no sub-issues, or with all of them closed, shows as waiting on Quinn: the ticket breakdown or the card.

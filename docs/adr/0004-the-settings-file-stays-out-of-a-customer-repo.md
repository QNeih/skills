# The settings file stays out of a customer repo

The settings file is committed alone and pushed (`settings.sh publish`), so every worktree and every colleague reads the same settings. In a customer repo, one whose origin's owner is not in `OWN_OWNERS` (default `QNeih QuinnNei`), it is only saved and never committed: the customer's repo holds no `.claude` file.

## Consequences

- In a customer repo the settings exist on this machine only. Another machine or colleague runs the board step again.
- Publishing happens on the default branch only. From another branch it reports `could not fix` and leaves the file saved and uncommitted.
- A commit whose push fails is undone, the repo's very first commit included, so the file is again saved and uncommitted and the next run publishes it.

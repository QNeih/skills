# A branch or worktree goes only when its commits are safe

`worktree.sh` deletes ticket branches, session branches and worktrees without asking, so it needs one rule for when nothing can be lost. Commits are safe (a) when every one of them is on an `origin` ref, or (b) when the branch tip is the head commit of a merged PR. Git's own test, "merged into the base", fits neither case the flow produces: an open PR's commits are on `origin/<branch>` and not on the base, and a squash merge leaves the branch's commits on no branch at all. So the script applies its own rule first and then force-deletes (`git branch -D`).

## Consequences

- `ensure` pushes a ticket branch when it cuts it, so (a) is true of a ticket still in work. Pruning therefore finishes a worktree on a ticket branch (`feature|bugfix|hotfix/<id>`) by (b) only; every other worktree by (a) or (b).
- (b) is looked up with `gh`, and only when origin is on github.com. On another host an unpushed commit always stops.
- A merged PR of an older tip does not cover the commits after it.
- `origin` is fetched first, so "on origin" reads what origin holds now. When the fetch fails, a worktree that would be finished by (a) alone is kept; a merged PR still finishes it. Without an origin nothing counts as pushed.
- `finish` checks before it deletes anything: a stop leaves the folder as it was.
- `finish` keeps origin's branch while its PR is open; only a close deletes it there. `ensure` checks that branch out again when the ticket is reworked.
- `finish` removes the ticket files before the worktree: an untracked file would block the removal.

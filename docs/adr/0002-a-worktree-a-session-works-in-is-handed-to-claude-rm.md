# A worktree a session works in is handed to `claude rm`

A session holds a worktree when its cwd, as `claude agents --json --all` lists it, is the worktree or a folder in it. A background session cannot remove its own folder, so `worktree.sh` never removes a held worktree: it prints `claude rm <session id> — <path>`, the command that removes the session and its folder together.

## Consequences

- The session list is read up to three times, a second apart: a single read can fail, for example while Claude's daemon is not ready. When it still cannot be read, every finished worktree is kept, since any of them could hold a session, and the cause is printed as `sessions error:`.
- `ensure` and `finish` run every git command in the folder they work in, so a session started in a worktree never reaches into the main checkout. Only the removal of a worktree runs from the main checkout.
- A background session's shell has no `~/.local/bin` on its PATH. `find-claude.sh` prints the `claude` on PATH, else the installer's location `~/.local/bin/claude`, also when that file is missing, so the caller's run fails there with a cause.
- A worktree the dashboard made starts on the branch `worktree-<id>`. `ensure` cuts the ticket branch in that worktree and deletes `worktree-<id>` once its commits are on the ticket branch or on origin.

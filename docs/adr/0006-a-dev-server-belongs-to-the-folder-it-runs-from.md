# A dev server belongs to the folder it runs from

Several sessions run the same project side by side, each in its own ticket worktree, and each starts the run file's entries. Nothing registers who started what: a dev server's owner is read from the working directory of the process that listens on its port.

## Consequences

- Docker publishes a container's port from its own process, so the working directory says nothing about containers. `start.py` and `stop-servers.sh` ask compose instead.
- Compose names a project after its folder, so a main checkout's project can share its name with a worktree's. `stop-servers.sh` runs `down` only for the project whose config files include the entry's compose file and all lie inside the worktree. Compose v1 has no `ls` to check that with: its entries are skipped and named, to bring down by hand.
- `stop-servers.sh` takes a ticket worktree only. A listener in a main checkout may be a server Quinn runs.
- A killed process stays a zombie until its parent reaps it; that counts as stopped.
- When another folder holds an entry's port, `start.py` moves the entry to a free port by editing the run file: only that entry's port value and its arguments, and only the number. `/send`'s preflight can then tell a moved port from a real edit: a run file that differs from the index only in numbers is restored, so the move is neither committed nor a reason to send.

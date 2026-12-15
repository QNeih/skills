# A ticket session's status lives in a file the skills write

Three readers need the same facts about a ticket session: the session title, the Claude app's ticket row, and later a skill that verifies the work. The facts are the ticket, its step, the ticket's link, the PR's link and the proof. `ticket-status.sh` owns them: the list of steps, the format of the title, and the status file, one per session, under the Claude config folder. `/work` and `/send` record a step through `ticket-status.sh set`; the ticket row reads the file.

The file is named after the session, and it stays out of the ticket files, for two reasons. `/send` deletes the ticket files and the ticket worktree once the send has landed, and that is the moment Quinn comes back to open the PR from the session. And a session started in the main checkout works in a ticket worktree, so the session's folder does not say which ticket it is on. The session id reaches both sides: a script reads it from `CLAUDE_CODE_SESSION_ID`, a mod from `$.session.id()`.

Rejected: a tool the mod registers and the skills call at each step. The skills would work only where the mod is loaded, so a terminal session, a live test and a Factory run would need a second way to get the title. Only the model can call a tool, so a script could neither write the proof nor read the step. And a tool has no script test.

## Consequences

- The status file carries the list of steps, so the ticket row holds no copy of it: a new step is a change to `ticket-status.sh` alone.
- The ticket row learns of a change without watching the file: it reads the file again after every Bash call that names `ticket-status.sh`, and at the end of each turn.
- The proof is the `proof` key, a file or a URL, set with `ticket-status.sh set --proof`. It stays empty until a verification skill exists and sets it.
- A send that ends without a PR is still on the last step; `--as` replaces the step's name in the title with `closed`, `done` or `pushed`.
- Without a session id nothing is stored and `set` still prints the title, so a caller needs no branch for it.
- A terminal session has nothing to rename itself with: `/rename` and `claude --name` are Quinn's. There the skills record the step and leave the title.
- Nothing ends a status file's life, so `set` deletes the ones untouched for 30 days.

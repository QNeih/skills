# One script owns each piece of state

A skill is text a model follows, and a model that reads or writes a file format by hand does it a little differently each run. So every format and every rule with an invariant has one owning script, and skills and other scripts go through it:

- `settings.sh`: the front matter of the settings file.
- `ticket-files.sh`: the ticket header and the ticket files.
- `worktree.sh`: a ticket worktree from its first branch to its removal.
- `tickets.sh`: every `gh` call on a ticket of a GitHub board.
- `project.sh`: which project a folder belongs to, its layout and its board.

`decision-note.sh` reads a ticket header through `ticket-files.sh read`; `project.sh`, `board.sh` and `sentry-projects.sh` read settings through `settings.sh get`.

## Consequences

- A script's contract is its `--help` text: its arguments, the lines it prints and its exit codes. A skill names the lines it reads.
- Scripts answer in `key: value` lines. A lookup exits 0 also when it finds nothing and prints `reason:`, so the caller reads the reason instead of a bare failure. Exit 1 comes with an `error:` line. Exit 3 comes with a `stop:` line or `candidate:` lines: the script could go on either way, and Quinn decides.
- A script several skills run sits in each of their folders under the same name. `tests/shared-copies.sh` fails when the copies differ, so a change goes into every copy.

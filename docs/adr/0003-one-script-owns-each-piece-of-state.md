# One script owns each piece of state

A skill is text a model follows, and a model that reads or writes a file format by hand does it a little differently each run. So every format and every rule with an invariant has one owning script, and skills and other scripts go through it:

- `settings.sh`: the front matter of the settings file.
- `ticket-files.sh`: the ticket header and the ticket files.
- `worktree.sh`: a ticket worktree from its first branch to its removal.
- `tickets.sh`: every `gh` call on a ticket of a GitHub board.
- `claim.sh`: the claim on a GitHub issue, the label `in-progress`.
- `project.sh`: which project a folder belongs to, its layout and its board.
- `origin.sh`: the URL of a checkout's origin: its host, the owner and repo in its path, and whether the host is GitHub.
- `checkout.sh`: which folder is a project's main checkout, and the root of the work tree a folder is in.
- `ticket-status.sh`: the steps of a ticket session, its title and its status file.
- `push.sh`: `/send`'s push, and the step a send ends on where the host takes no PR.

`decision-note.sh` reads a ticket header through `ticket-files.sh read`; `project.sh`, `board.sh` and `sentry-projects.sh` read settings through `settings.sh get`; `project.sh`, `settings.sh`, `board.sh` and `worktree.sh` read the origin through `origin.sh`; `project.sh`, `settings.sh`, `board.sh`, `worktree.sh` and `ticket-files.sh` find the main checkout through `checkout.sh`.

## Consequences

- A script's contract is its `--help` text: its arguments, the lines it prints and its exit codes. A skill names the lines it reads.
- Scripts answer in `key: value` lines. A lookup exits 0 also when it finds nothing and prints `reason:`, so the caller reads the reason instead of a bare failure. Exit 1 comes with an `error:` line. Exit 3 comes with a `stop:` line or `candidate:` lines: the script could go on either way, and Quinn decides.
- A script several skills run sits in each of their folders under the same name. `tests/shared-copies.sh` fails when the copies differ, so a change goes into every copy.
- Before `origin.sh`, three scripts read the origin's URL, each with its own pattern, and they disagreed: an SSH alias without `user@` had no owner, so a customer repo behind one counted as Quinn's own, and `GitHub.com` took a PR but got no merged-PR lookup. With one reader, `/send`'s mode, the customer repo check and the merged-PR lookup rest on the same host and owner.
- Before `checkout.sh`, five scripts each read `git rev-parse --git-common-dir` and cut off its last part. Inside a `.git` folder `project.sh` and `settings.sh` counted the repository's parent as the main checkout, while `ticket-files.sh` counted the folder as no git. With one reader they answer alike.

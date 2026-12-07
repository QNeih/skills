# Scripts run on macOS and on Git for Windows

The skills are written on macOS and also run under Git Bash on Windows. The scripts stay plain Bash with `git`, `jq`, `perl` and `python3`, and absorb each platform's quirks where they bite:

- Git for Windows prints paths as `C:/...` where `pwd` prints `/c/...`. A path from git that is compared with one from `pwd` goes through `cygpath -u` when `cygpath` exists (`worktree.sh`, `project.sh`, `tests/lib.sh`).
- Git for Windows prints line-ending warnings before the real message. `settings.sh` reports the first line that is no warning as the cause.
- `jq` on Windows ends its lines with CR. `sentry-projects.sh` strips it, so slugs and ids compare.
- On Windows `python3` can be the Store's placeholder that runs nothing. The tests use `python` there.
- A folder name can hold decomposed umlauts where a title or a note name holds composed ones. Names are compared after NFC normalisation (the name lookups in `project.sh`, `decision-note.sh` and `vault-lookup.sh`, the Project title in `board.sh`).
- A test of something that exists on macOS only (`lsof` listeners, `sandbox-exec`) calls `macos_only`: elsewhere it prints one skip line and exits 0, so a run there passes without testing what cannot work there.

# Live tests use the real Claude config inside a sandbox

A live test runs a whole skill through `claude -p`. A temporary `CLAUDE_CONFIG_DIR` is not logged in, so the run uses Quinn's real config, which knows the real vault, the real skills and the real projects. Three things keep the run inside its fixture:

- The skill under test is installed in the fixture project as `t-<name>`: under its own name a personal skill of the same name would win.
- The fixture project's `CLAUDE.md` names the fixture's vault and projects root as the ones to use.
- The run happens under `sandbox-exec` with a profile that denies every write to the real vault, the real `~/.claude/skills` and the whole real projects root. The fixture under `/tmp` and Claude's own config stay writable. A blocked write that shows up in the run's record fails the test as `guard`.

## Consequences

- Live tests run on macOS only.
- The profile matches real paths, so each denied location is resolved through its symlinks, and an error is matched under both spellings.
- `~/.claude/skills/synced` stays writable: it is Claude Code's own skill-sync cache, rewritten on every start.
- Hooks are off for the run. The machine's own hooks act on real locations (a Stop hook syncs the real vault), which the sandbox would block.
- Claude Code's Bash tool loads the login profile, which puts the real `gh` ahead of the stand-ins. The run's `CLAUDE_ENV_FILE` is sourced after the profile and puts the test's PATH in front again. The profile skips `~/.zshrc`, so an nvm-installed `npm` is missing: nvm's newest node is added. A `claude` found outside PATH gets its folder as the very last entry, so the stand-ins and the profile's order still win.
- A run that ends at a usage limit is no result: the test file exits 3, and `run.sh` stops instead of reporting the remaining tests as failed.
- A sandbox cannot start inside another sandbox, so the harness breaks when Claude Code's own Bash sandbox is on.
- A blocked write is reported only when its error reaches a tool result and names the full path. A script that hides its error, or a write through a relative path, is blocked but not reported.

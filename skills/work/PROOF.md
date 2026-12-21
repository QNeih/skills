# Proof

Once the code is committed and before `code-review` runs, the session Quinn talks to shows him that the change works. A sub-agent leaves the proof to the session that started it.

The change touches **UI** (a web page, an app screen, a style) → the visual check. Any other change → the two lines.

## Visual check

1. Start the app with `preview_start`, naming the entry in the worktree's `.claude/launch.json`; `preview_start` is the only way this step starts a server. The API or database is needed and not running → the mock or seed the repo documents.
2. For each screen the ticket's acceptance criteria name, at each layout the ticket names (none named → desktop 1280 wide and mobile 375 wide): `resize_window`, then a full-scale screenshot. Read the console and the network requests of each screen for errors.
3. Save each screenshot as `<ticket files dir>/.scratch/<id>-<slug>/screenshots/<screen>-<width>.png`. The screenshot's result names its source file:

   ```bash
   sips -s format png <source file> --out <target png>
   ```

4. Compare each screenshot with the ticket and its attached prototype. What looks wrong, and every console or network error the change causes, goes to the implementer with SendMessage as a fix, like a review finding. After the fix, repeat steps 2 and 3 for that screen.
5. Send the PNGs to Quinn in order, one `SendUserFile` call per screenshot. Its `caption` is one sentence on what the screenshot shows of the change: "The new account view shows the balance above the list."
6. Close every browser tab you opened and stop every server you started (`preview_stop`).

A screen or width you could not check (no `preview_start` tool in this session, no mock for a missing API) → go on, and name it in the report with the reason.

**Done when:** every screen and width is sent with its sentence or noted as not checked, no finding is open with the implementer, and no tab or server of this check is left.

## Two lines

Send Quinn exactly two lines:

```
Change: <what the change does, one line>
Proof: <the one check you ran yourself in this session that shows it, and its result>
```

The proof is the check closest to the ticket's acceptance criteria: the command and its output line, the request and its answer, the test that was red and is now green.

**Done when:** both lines are sent, and the proof line holds a result you saw in this session.

## Review

When the visual check saved screenshots, the `code-review` call that follows adds to its Spec sub-agent's prompt the absolute path of each PNG and this brief: "Read every screenshot and compare it with the spec and its attached prototype. Report what a screen shows that the spec did not ask for, lacks, or gets wrong, naming the file."

A screenshot finding is fixed like a finding of the visual check: step 4, then step 5 for that screen.

## Report

The session's last message, after `code-review`, lists the screens and widths checked and those not checked with the reason, or repeats the two lines.

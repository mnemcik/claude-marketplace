# Plan — #65

Slices, each building and passing its tests before the next:

1. **`bin/pr-pane-close`** (R1, R2) and `tests/test-pr-pane-close.sh`. The test uses a stub `tmux` and real
   processes (`sleep`) as Claude pids:
   - create, discard, supersede;
   - every branch of the decision table for `watch` and `wait`;
   - ack and list (profile filter, acked and superseded skipped);
   - prune;
   - folder checks (a link root, wrong mode).
2. **`pr-session`** (R3) and `tests/test-pr-session.sh` additions:
   - a successor gets a watch on the caller's pane and the `predecessor-watch:` line;
   - an author gets a watch on the new pane;
   - none in manual mode, none for a first orchestrator (`--orchestrator` = `--window`);
   - discarded on exit 6 and on a late `die`;
   - `supersede` and `start` run.
3. **`hooks/done-gate.sh`** (R4), `hooks/pane-notices.sh` (R5) and `hooks.json`, with `tests/test-hooks.sh`
   additions. They use stub `gh` and `ps`:
   - SessionStart recording;
   - the `DONE` line match;
   - each item ticked and unticked;
   - block vs allow on `stop_hook_active`;
   - `done` and `done-unverified` written into the matching watch only;
   - PreToolUse deny;
   - notices once, filtered by profile.
4. **One live check on a throwaway tmux server** (`tmux -L <tmp>`): `pr-pane-close start` closes a pane on `done`.
   Run once and reported in the PR, not part of the offline suite.
5. **Skill text, README, CHANGELOG, versions** (R6) and `tests/test-skill-text.sh` pins.
6. **Own review** (`independent-review`, code, container tests, security lens: the hook runs a command named in a
   workspace file and writes state), until a round is clean. Then the PR.

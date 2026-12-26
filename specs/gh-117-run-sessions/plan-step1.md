# Plan: #117, step 1

One pull request. Each slice builds and passes its tests before the next.

1. **`bin/pr-pane-close`** (R3) with `tests/test-pr-pane-close.sh`:
   - `works`: a running watcher, a dead one, a notice, an acked one, a bad ID, a failing `ps`;
   - `rearm`: the old watches superseded only after the start; a failing start leaves the old notice readable; cut off
     before and after the start;
   - a process one, two and three levels below the pane's own; one that isn't below it; one below another Claude Code process;
     an orchestrator's watch with today's rule.
2. **`bin/pr-session`** (R1) with `tests/test-pr-session.sh`: the ID in the arguments equals the one in the file, for each role;
   two starts get different IDs; the profile; the file also when the watch couldn't be made or its watcher not started; no file
   and no `--session-id` in manual mode; no file while the screen is watched, after exit 6 or after a failed `new-window`; an
   author with the identity on.
3. **`hooks/done-gate.sh`** (R2) with `tests/test-done-gate.sh`: criteria 3 to 9, 11 and 12, with a `tmux` that hangs (at
   `display` and at `run-shell`, with and without `timeout` installed), a `ps` that fails, and a `rearm` cut off at both points.
   Each case that changes behaviour is also run once without the change, to show that the test fails there.
4. **A test with real tmux** on a throwaway server (`tmux -L <temp name>`), `tests/test-pane-rearm.sh`, for criteria 2, 5, 8 and
   10: start, end the server, resume with a stand-in for Claude Code, `DONE`, the window closes, its neighbour stays. Without
   tmux it says that it was skipped.
5. **By hand, once, with real Claude Code** (an empty config folder, a local stand-in for the API, a throwaway tmux server):
   criterion 2 with a plain resume. The result goes into the pull request.
6. **Text and version** (R4), with pins in `tests/test-skill-text.sh`.
7. **Own review** with the security lens (the change touches a hook that closes windows), tests in a container for Linux, then
   the pull request.

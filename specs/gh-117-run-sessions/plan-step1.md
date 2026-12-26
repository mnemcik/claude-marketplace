# Plan: #117, step 1

One pull request. Each slice builds and passes its tests before the next.

1. **`bin/pr-pane-close`** (R3) with `tests/test-pr-pane-close.sh`: `works` for an open watch with a running watcher, one whose
   watcher died, one with a notice, an acked one and a bad ID; a process one, two and three levels below the pane's own, and
   one that isn't below it.
2. **`bin/pr-session`** (R1) with `tests/test-pr-session.sh`: the ID in the arguments equals the one in the file, for each role;
   two starts get different IDs; the profile; no file and no `--session-id` in manual mode; no file after exit 6 or a failed
   `new-window`; an author with the identity on.
3. **`hooks/done-gate.sh`** (R2) with `tests/test-done-gate.sh`: criteria 3 to 9, each case also run once without the change to
   show that the test fails there.
4. **A test with real tmux** on a throwaway server (`tmux -L <temp name>`), `tests/test-pane-rearm.sh`, for criteria 2, 5, 8 and
   10: start, end the server, resume with a stand-in for Claude Code, `DONE`, the window closes, its neighbour stays. Without
   tmux it says that it was skipped.
5. **By hand, once, with real Claude Code** (an empty config folder, a local stand-in for the API, a throwaway tmux server):
   criterion 2 with a plain resume. The result goes into the pull request.
6. **Text and version** (R4), with pins in `tests/test-skill-text.sh`.
7. **Own review** with the security lens (the change touches a hook that closes windows), tests in a container for Linux, then
   the pull request.

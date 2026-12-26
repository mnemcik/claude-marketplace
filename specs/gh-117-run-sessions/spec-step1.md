# Spec: a resumed author's window closes after its `DONE` (#117, step 1 of 2)

- **Item:** https://github.com/mnemcik/claude-marketplace/issues/117
- **Direction:** https://github.com/mnemcik/claude-marketplace/issues/117#issuecomment-8061238902 (both steps, as two pull
  requests, step 1 first). Reasons and evidence: [analysis.md](analysis.md).
- **Version:** `pr-workflow` 0.27.0 (the next free minor), not breaking.
- **Based on:** `main` at `eb20073` (0.26.0). Paths are under `plugins/pr-workflow/`.

## What changes

An author's window closes after its `DONE` because a small background process, the watcher, waits for it. After a restart
that process is gone, so the window stays open. With this change the `DONE` check itself makes a new watch when no working
one exists. It knows that the session is one that `pr-session` started by its Claude Code session ID, which stays the same
when a session is resumed.

What the check asks for doesn't change, and it still closes nothing before every item passes.

## Terms

As in [#65's spec](../gh-65-orchestrator-session-end/spec.md), and:

- **Start folder:** the folder `pr-session` makes for each start, `<state>/sessions/prompts/<window>.XXXXXX/`, with
  `<state>` = `${XDG_STATE_HOME:-~/.local/state}/pr-workflow`.
- **The gate:** `hooks/done-gate.sh`.
- **Working watch:** an open watch without a `notice` whose watcher runs.

## R1: `pr-session` records the session ID

1. In full mode every role's session starts with `--session-id <uuid>`, a random version 4 UUID in lower case that
   `pr-session` makes from `/dev/urandom`. If it can't make one, the start is refused before any window opens.
2. Once the start counts as done (exit 0, or 5 at a trust prompt) and `pr-session` has tried to start the watcher, whether or
   not that worked, it writes the file `session` into the start folder, through a temp file, with two lines: `id=<uuid>` and
   `profile=<name>` (empty without a profile). A failed or interrupted start leaves no such file. So the gate never steps in
   while a start is still going on, and nothing else about the start changes.
3. If the file can't be written, the start still counts, and a line on stderr says that a lost watch can't be replaced. The two
   lines that an author's watch or watcher couldn't be started now say that the `DONE` check tries again.
4. Manual mode and `--print` stay as they are: no `--session-id`, no file.

The record is written for all three roles, because step 2 lists them all. In this step only an author's is read.

## R2: the gate makes the watch it misses

On a `Stop` whose last line is a `DONE` line, in an author session, after the checklist has run:

1. It looks for the start folder of this session: exactly one folder directly under `<state>/sessions/prompts` whose
   `session` file has this session's ID. With none, or more than one, it goes on as today.
2. It looks for the session's open watches as today (this pane, this process) and asks `pr-pane-close works` about each. If
   one works, or it can't be told, nothing changes. The order of 1 and 2 matters: the file is written after the watcher's
   start, so once the folder is found, "doesn't work" can't mean "not started yet".
3. It calls `pr-pane-close rearm` (R3) with this pane, this Claude Code process, the window name from the start folder's name,
   the profile from the `session` file, and the old open watches it found.
4. Then it looks for its open watches again, whatever `rearm` answered, and treats each one as if it had been there from the
   start: a passed `DONE` that carries its name writes `done`, and the watcher closes the window; a refused one writes
   `done-unverified`, and after 15 minutes the orchestrator of that profile is told.

A `DONE` with another name closes nothing, as today. The gate's `SendMessage` part creates nothing: it only allows or denies.

**Reading the start folders.** `<state>/sessions/prompts` has to be a real folder of the user's. Links are skipped, for the
folder and for the file. The ID has to be a UUID, the name has to match `[A-Za-z0-9._-]+`, and the profile has to be
empty or match `[A-Za-z0-9][A-Za-z0-9_]{0,31}`. A folder that fails this doesn't count. Nothing in a start folder is executed.

**On any error** the gate goes on with the watches it found, as today. A failure here never blocks a `DONE` and never lets one
pass. The calls of `works` and `rearm` together get 10 seconds, and their output isn't waited for, so that a hanging `tmux`
can't keep the gate from giving its answer.

## R3: `pr-pane-close`

1. **New: `works ID`** exits 0 for a working watch, 1 for one that doesn't work, and 2 when it can't tell (a bad ID, a `target`
   that can't be read, `ps` failed). The watcher runs when a process has `pr-pane-close watch <ID>` in its command line. The full
   command line is read (`ps -ww`), and the search doesn't find itself. This also holds for watches made by an older version.
2. **New: `rearm --pane P --pid N --name W [--profile X] [OLD…]`** makes an author watch in place of the watches `OLD…`:
   - it refuses unless the process runs in that pane (3);
   - it creates the watch and starts its watcher; if the start fails, it discards the new watch, and the old ones stay as they are;
   - only then it marks each `OLD` superseded by the new one. It prints nothing.

   Cut off before the start, it leaves a watch without a watcher: that one doesn't work, so the next `DONE` replaces it. Cut
   off after the start, the new watch works, and the gate finds it when it looks again (R2.4).
3. **When a process runs in a pane, for an author's watch:** the pane's own process is that process or one of its ancestors,
   at most 12 levels up, and no other Claude Code process stands between them or is the pane's own. Today only the process
   itself and its parent count. A script that resumes the session puts one more process between them, and the watcher would
   report the window as gone at once. The second half of the rule keeps a Claude Code process that another session started from
   its own pane from closing that pane. For an orchestrator's watch, today's rule stays.

## R4: text

- **README:** "Ending a session" and "pr-pane-close" say that an author's lost watch is made again at its `DONE`, and that an
  orchestrator's isn't. The start folder's new file, the two new subcommands and the new test are named. The scripts' own usage
  texts say the same.
- **`pr-orchestrator` section 8, "Closing ended sessions":** an author's window closes after its `DONE` also when it was
  resumed after a restart. The orchestrator still closes no author window.
- `CHANGELOG.md`, `plugin.json`, `marketplace.json`: the version.

## Acceptance criteria

The numbers in brackets are the criteria of the [analysis](analysis.md#acceptance-criteria).

1. (1) WHEN `pr-session` starts a session in a window, for any role, THEN Claude Code gets a session ID, and the start folder's `session` file
   holds the same ID and the profile. WHEN it only prints the command, or the start fails, THEN there is no such file, and the
   printed command is the same as before.
2. (2) WHEN an author's tmux server ended, the session was resumed in a new window, and its `DONE` passes, THEN that window
   closes. This holds with and without its start settings, and when a shell or a script started it.
3. (3) WHEN an author's `DONE` passes after its watch gave up (24 hours, or 15 minutes after a refused `DONE`) or after its
   watcher died, THEN its window closes, and the orchestrator gets no later notice for the old watch.
4. (4) WHEN a resumed author's `DONE` is refused, THEN the window stays open, and after 15 minutes the orchestrator of the
   profile it was started with is told once for that watch, also when the resumed session has lost its profile.
5. (4) WHEN that author then deals with the items and its `DONE` passes, THEN its window closes.
6. (5) WHEN a session has a working watch, THEN no second one is made.
7. (6) WHEN an intake, an orchestrator, an ordinary session, a subagent, or an author without a recorded ID ends with a `DONE`
   line, THEN no watch is made and no window closes because of this change. The same holds for an author started by hand under
   the name of a recorded one.
8. (7) WHEN an old watch names a pane or a process number that something else uses now, THEN nothing closes that.
9. WHEN the start folders can't be read, a value in one is not valid, two hold the same ID, `tmux` fails or
   hangs, or `ps` fails, THEN the gate answers the `DONE` as before, no working watch is replaced, and
   a notice of the old watch still reaches the orchestrator.
10. WHEN another window is open on the same tmux server, THEN it stays open in every case above.
11. WHEN a Claude Code process with a recorded author's ID was started from inside another session's pane and its `DONE` passes,
    THEN that pane stays open and no watch is made.
12. WHEN a `DONE` comes while `pr-session` still watches the new window's screen, THEN everything happens as before this change,
    and the gate makes no watch.
13. (8) The README and the orchestrator's rule say what now happens.
14. The existing tests pass. Only setup lines may change, and the pull request lists them.

## Known limits

- **Only sessions started after the update** have a recorded ID. Older ones behave as today, so update between runs.
- **`/clear`, `/branch` and a resume with `--fork-session`** give a session a new ID. A watch that works still closes the
  window. A lost one isn't replaced, so the owner closes the window.
- **A `pr-session` that is interrupted** while it watches the new window's screen leaves no recorded ID and no watch, though
  the author may go on running. The owner closes that window, as today.
- **`--state-dir`:** the gate reads only the default state folder. A session started with another one behaves as today.
- **With a profile**, a plain resume loses the profile's settings, its end check among them. The `DONE` is then refused, unless
  the user settings hold a check that passes; the orchestrator is told, and the owner closes the window. Step 2 brings the
  settings back.
- **When `tmux` hangs or fails at the very `DONE` that passes,** the window stays open, as today. If the
  10 seconds end right after the new watcher's start, the window closes, but the orchestrator can still get the old notice.
- **Outside tmux** there is no window to close.
- **A session can write the state folder,** as the README already says. A made-up start folder can at most make a session's
  own pane close, and only after its `DONE` passed. One that repeats another author's ID keeps that author's lost watch from
  being replaced; its window then stays open, as today.

## Not in this step

- Listing the run's sessions, and bringing one back with its settings: step 2, its own queue entry.
- With the author identity switched on, an author that was resumed plainly works on GitHub without it. That is one of the
  lost settings, so it belongs to step 2.
- An orchestrator's lost watch: its window closes only when a successor waits for it, as agreed in #65.

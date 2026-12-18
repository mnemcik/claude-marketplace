---
title: "Analysis — pr-orchestrator: a rotating orchestrator can end without the workspace's session end, and its window stays open (#65)"
created: 2026-12-18
updated: 2026-12-18
item: "https://github.com/mnemcik/claude-marketplace/issues/65"
depth: standard
change_size: M
verdict: valid
---

# Analysis — closing out a rotated orchestrator, deterministically

Line references are to `main` at `84b1326` (`pr-workflow` 0.16.0); `:NN` alone is `skills/pr-orchestrator/SKILL.md`.

**Revision 2.** The first version (blob `a87ce54`, commit `9e85e8a`) recommended skill text only (option A). The owner
declined it (https://github.com/mnemcik/claude-marketplace/issues/65#issuecomment-7850837558): "make it deterministic
instead of relying on the agent remembering". His direction, quoted in short:

1. **Closing the predecessor: a script, not the agent.** `pr-session`, when it starts the successor, starts a
   background watcher on the predecessor's pane. It closes the pane once its last line is `DONE <name>` and it waits
   at its prompt. If that hasn't happened 15 minutes after `DONE`, it notifies the successor and leaves the pane.
2. **A checklist enforced by a hook before `DONE`.** `DONE` is refused, with the unticked items listed, until:
   - a hand-over comment is on the tracker, posted after this session started;
   - the workspace's end step has run (the preamble names a check command for it);
   - its background timers and keep-awake are stopped.
3. **Optional:** a hook that blocks the successor's first author start until it has read the hand-over and notified
   the running sessions.

Size M and `pr-workflow` 0.17.0 are fine. The mechanism may also cover author windows. The hand-over's content stays
the agent's judgement.

His earlier word (comment 7850480636) still holds: the successor side closes the predecessor without asking him.

This revision works out that direction: the mechanisms, what each relies on, and the decisions left.

## Current state (evidence)

**1. The end step depends on what the session remembers** (`:108`, "Yourself": "run the workspace's end step if its
preamble names one"). A session can lack its preamble in three ways:

- the owner's README start command carries none (`:41`);
- the workspace has no `.claude/pr-workflow/preamble.md` (issue body, "Why it was skipped" 2);
- a compaction lost it (issue body, "Why" 1: the session "had started from a compacted summary").

The 2026-12-18 run had a preamble, and its end step ran (issue comment 2).

**2. Nobody closes the predecessor.** "As a successor" (`:109`) has no close step. The intake's rotation has one
(`:107`).

After `DONE`, the old session keeps running. On 2026-12-18 it:

- woke on an idle notice it had armed (~14:25Z);
- printed `DONE orchestrator` again;
- held a background shell.

The owner closed it by hand (issue comments 2, 3). Nothing closes an author's window after its `DONE` either
(sections 8–9 are silent).

**3. Window names aren't safe targets; pane ids are.**

- `pr-session` names its windows `-n <window>` (`bin/pr-session:452`).
- The owner's first orchestrator is started by hand (`:41`, README "Start"): `-n orchestrator` names the Claude Code
  session, not the tmux window. That window may hold the owner's other panes.
- `$TMUX_PANE` is in Claude Code's tool environment (checked: the Bash tool sees `%61` in this session; tmux 3.8). A
  pane id is unique while the tmux server runs.
- `tmux kill-pane` ends only that pane and closes the window only when it was the last pane.

**4. What Claude Code gives a plugin** (https://code.claude.com/docs/en/hooks, read 2026-12-18; field names also
found in the 2.1.352 binary):

- A **`Stop` hook** gets `last_assistant_message` ("the final assistant text of the current turn") and
  `stop_hook_active`.
  - `decision: "block"` with a `reason` keeps Claude from stopping and tells it why.
  - After eight continuations in a row the turn ends anyway.
  - A turn's end is the "waits at its prompt" moment, read from Claude Code itself instead of from the screen.
- **`PreToolUse`** matches tools by exact name and can deny with a reason shown to Claude. The docs list built-in
  tools but not `SendMessage` by name. Whether `PreToolUse` fires for `SendMessage` is **not verified**. The design
  below doesn't depend on it.
- **`SessionStart`** (`source: startup`) can write the session's start time.
- Hooks inherit the session's environment. Plugin hooks get `CLAUDE_PLUGIN_ROOT`, `CLAUDE_PLUGIN_DATA` and
  `CLAUDE_PLUGIN_OPTION_<KEY>`.
- `agent_type` names the role for a session started with `--agent` (as `context-level.sh` already uses it).
- **`tmux run-shell -b`** runs a command under the tmux server, outside any pane. So a watcher started that way
  outlives the pane it closes, and the Claude Code process that started it.

**5. State the pieces would share.**

- `pr-session` keeps its state under `${XDG_STATE_HOME:-~/.local/state}/pr-workflow/sessions` (`bin/pr-session:54`).
- The hooks use `CLAUDE_PLUGIN_DATA` (`hooks/context-level.sh`).
- A watcher started by `pr-session` and a hook in the predecessor must meet in one folder. The XDG one is the folder
  both can compute.

## Recommended design (size M)

Three parts that meet in one state folder.

### The watch folders (state and lifecycle)

Pane ids come back after a tmux restart, and window names repeat with every rotation. So no state file is keyed by
either. Each watch gets a folder of its own, under a unique id: `panes/<watch id>/`, made with `mktemp -d` as `pr-session`'s prompt folders are
(`bin/pr-session:421`).

| File in `panes/<watch id>/` | Written by | Holds | Removed |
|---|---|---|---|
| `target` | `pr-session`, when it starts the watch | the pane id, the session's Claude Code pid (below), the expected name, the role, the profile, and for a successor the successor's window name | with the folder |
| `done-unverified` | the `DONE` gate, at the first refused `DONE` of that pane | the time, the unticked items | with the folder |
| `done` | the `DONE` gate, when every item is ticked | the time, the session id | with the folder |
| `notice` | the watcher, when it gives up | the reason | with the folder |
| `acked` | the successor (`pr-pane-close ack <watch id>`), once it has acted on its wait's exit (exit 0, or the owner's word after 3–5); for an author watch, the `PostToolBatch` hook once it has shown the notice | the time | with the folder |
| `superseded` | `pr-session`, on older un-acked watches when it starts a new one (below) | the new watch id | with the folder |

- **Session identity: the Claude Code process, not the pane.** A watch names the session by its pane id *and* the pid
  of its Claude Code process. In a `pr-session` pane that is `#{pane_pid}`: the launcher `exec`s `claude`
  (`bin/pr-session:450`), so the pid stays the same. For the session that runs `pr-session` (the predecessor), it is
  the first ancestor of `pr-session` whose command is `claude`, as cold-start step 2 finds it (`:42`). `#{pane_pid}`
  alone would not do: in a pane the owner started by hand (`:41`), it is his shell, which outlives a Claude crash and
  restart in that pane. A restarted session has a new Claude pid, so it never counts as the old one. A pid reused by an
  unrelated process in the same pane is not a realistic case.
- **Open watch.** A watch is open while it has neither `acked` nor `superseded`.
- **Superseding.** Once a start has succeeded (exit 0 or 5), `pr-session` writes `superseded` into every open watch for the same pane and
  Claude pid, and, for an orchestrator watch, into every open orchestrator watch of the same profile. At most one
  orchestrator runs per profile (section 3), so at most one orchestrator watch is open per profile, and one per pane.
- **Matching.** The gate finds its watch by the open folder whose `target` names this session's pane (`$TMUX_PANE`)
  and its own Claude pid (its first `claude` ancestor). An old folder for a reused pane id never matches: its process
  differs. With no
  match (a session with no watch), the gate still blocks or allows, and writes nothing. With more than one match
  (superseding failed), it writes into each.
- **Creation and failure.** `pr-session` creates the folder before it writes the first message, which names it. If the
  start then fails (exit 1 or 6), it removes the folder and supersedes nothing. On exit 5 (a trust prompt) the session
  exists: the folder stays, and the watcher is started as on exit 0.
- **Pruning.** `pr-session` removes watch folders older than 7 days at each start, as `context-level.sh` prunes its
  files (`-mtime +7`). Nothing else deletes a live one.
- **Re-arming.** An orchestrator finds its predecessor's open watch as the one open orchestrator watch of its own
  profile (`pr-pane-close wait --open [--profile <p>]`), never by window name. A restarted orchestrator comes back as
  `orchestrator` through the README command (`:41`) and still finds it. `wait --open` skips a watch whose `target`
  pane and Claude pid are both the caller's own (a restarted session, in the same pane or a reused pane id, has
  another Claude pid, so it isn't skipped), so a predecessor that compacts during its end step never waits on, or acks,
  its own watch. With more than one open, `wait --open` refuses and names them; the session tells the owner.
- **Precedence.** When `wait` finds several conditions at once, `done` wins (exit 0), then `notice` (3), then a pane
  gone (4).
- **The folder itself.** `panes/` and every watch folder are mode 0700, owned by the user, real folders (not links),
  as `context-level.sh` checks its own. Files are regular files, never links. `panes/` sits at
  `${XDG_STATE_HOME:-~/.local/state}/pr-workflow/panes/`, which follows `XDG_STATE_HOME` (tests set it) but never
  `pr-session --state-dir`, because the hook can't see that.

### Part 1 — the `DONE` gate (a `Stop` hook, plus `PreToolUse` on `SendMessage` where it fires)

A new hook, `hooks/done-gate.sh`.

**When it acts.** It acts in a role session (`agent_type` `pr-workflow:pr-orchestrator`, or `pr-author` per decision
5) when the last non-blank line of `last_assistant_message` is `DONE <something>`. It then runs the checklist:

- **Hand-over** (orchestrator only):
  - which tracker: the one open issue titled `PR flow batch:` in the tracker repo (`tracker_repo`, else the first
    `intake_repos` entry, section 4);
  - which comment: one on it by the authenticated account (`gh api user`) whose first line is exactly
    `Orchestrator hand-over`;
  - when: created after this session's start. A `SessionStart` hook (any source) records the start time and `cwd` per
    session id, only if none is recorded yet. With none recorded (a session started before the update), the item is
    unticked: "session start unknown".
  - `gh` runs with a 20-second timeout. No answer leaves the item unticked: "can't reach GitHub".
- **End step** (orchestrator, and authors per decision 5):
  - which check: the workspace's preamble (`<start>/.claude/pr-workflow/preamble.md`, `<start>` the folder the
    session started in, which the `SessionStart` hook records from its `cwd`) names it on a line
    `end-check: <command>`;
  - how: it runs in that folder with a 60-second timeout;
  - when it's ticked: exit 0.
  - With no preamble, or no `end-check:` line: decision 3.
- **Timers and keep-awake** (orchestrator only):
  - the `Stop` input's `background_tasks` and `session_crons` are empty. The docs give these so a hook can tell "done"
    from "waiting for background work"; their exact shape is checked first in the implementation;
  - no `caffeinate` or `systemd-inhibit` process waits below this session's Claude Code process (the first ancestor
    named `claude`, as cold start step 2 finds it, `:42`). It may have been started outside a background task.

**On a failed item.**

- The hook blocks the stop with the unticked items listed, so Claude goes on and deals with them.
- At the first refused `DONE` it also writes `done-unverified` in its watch folder, unless one exists already there.
  Part 2's watcher starts its 15-minute clock from that file, whatever the session's later last lines say.
- With `stop_hook_active` already true, it still lists them, but lets the stop through. This avoids a loop that can't
  resolve. The pane stays open, and the watcher's clock runs.
- **The same check on `PreToolUse` for `SendMessage`** with a message starting `DONE ` denies the message with the same
  list, so the successor isn't told `DONE` early. Whether `PreToolUse` fires for `SendMessage` is checked first in the
  implementation. Either way, the successor's wait doesn't depend on the message: part 2's wait task does.

**When every item is ticked** (whatever `stop_hook_active` says), and the `DONE` line names the watch's expected
name, it writes `done` (the record) in its watch folder. Then it lets the stop through.

The record means: this session printed `DONE <its name>`, its checklist passed, and its turn has ended.

### Part 2 — the pane watcher (`bin/pr-pane-close`, started by `pr-session`)

`pr-session` starts it with `tmux run-shell -b`, so it lives outside the pane it closes:

- **for a successor orchestrator**: on the calling pane (`$TMUX_PANE` of the session that runs `pr-session`, the
  predecessor), expected name the `--orchestrator` value. `pr-session` knows it's a successor: `--role orchestrator`
  with `--orchestrator` different from `--window`;
- **for an author** (decision 5): on the new window's pane (`#{pane_id}`, read with `tmux display -p -t <window id>`),
  expected name its `--window`.

Its output goes to `/dev/null` (`run-shell -b` would otherwise show it in a pane).

`pr-session` creates the watch folder and its `target` first, then starts the watcher with the watch id as an
argument. The profile is in `target`, because a `run-shell -b` command runs in the tmux server's environment, not
`pr-session`'s. For a successor, it also adds a line `predecessor-watch: <watch id>` to the successor's first
message.

The watcher polls every 15 seconds:

- **Closes the pane** when its watch folder has `done` and the pane still exists and the Claude pid in `target` still runs in it. It closes it with `tmux kill-pane -t <pane>`, without asking anyone (the owner's word). The process
  check means a pane id reused after a tmux restart is never closed by mistake.
- **Writes a notice and leaves the pane** in these cases:
  - 15 minutes pass after a `done-unverified` file without a record;
  - the Claude process in `target` is gone while the pane stays (a crash; the owner's shell remains);
  - the pane is gone without a record (closed by hand, a tmux restart);
  - 24 hours pass with neither file (decision 2).

  No screen is read.
- **The notice** is `notice` in its watch folder.
- The watcher exits once it closes the pane or writes its notice.

**How the waiting side learns of it (an idle session calls no tools, so no hook fires in it):**

- **The successor** starts, as its first act, a background task `pr-pane-close wait <watch id>` with the id from its
  first message's `predecessor-watch:` line. It exits:
  - exit 0 when the record appears: the predecessor's `DONE` passed its gate, and its pane is closing;
  - exit 3 when a notice appears, printing it;
  - exit 4 when the pane or its Claude process is gone, without either;
  - exit 5 after its own 24-hour ceiling.

  Waking: a background Bash task (`run_in_background`) "keeps running across turns and re-invokes you when it exits",
  as Claude Code's own Bash tool contract says. This is checked first in the implementation, on a throwaway session.
  That exit, not the `DONE` message, is what the successor waits on before posting or starting anything (`:39`,
  `:109`).

  On exit 3, 4 or 5, `:109`'s rule applies, as for a window gone without the signal: tell the owner what it finds
  (the notice, the hand-over or its absence), and go on only when he says so.

  Once it has acted on the exit, it runs `pr-pane-close ack <watch id>`: on exit 0 right away, before cold-start step
  2; on 3–5 after the owner's word.
  Until then the wait is safe to run again. After a compaction (added to `:104`'s list), and at a cold start whose
  first message has no `predecessor-watch:` line (a new line in cold-start step 2: a restart, or the owner's own
  start), an orchestrator runs `pr-pane-close wait --open` in the background (decision 8). A successor's cold start
  doesn't: it already holds the wait from its `predecessor-watch:` line. After a compaction, it re-arms only when
  that wait task no longer runs, so the same watch is never raised twice. With no open
  orchestrator watch it exits at once (exit 0, "none open"). An acked or superseded watch is never re-armed, so the
  owner isn't asked twice.
- **An author's notice** is for whichever orchestrator runs. The `PostToolBatch` hook adds it once, as a statement of
  fact ("pr-workflow: pane %N (author a-x) not closed: …"), to an orchestrator session whose profile matches the
  profile in the watch's `target`, then writes `acked` there. It reads only watches whose `target` role is `author`,
  so it never acks a predecessor's watch before the owner has answered.
  The orchestrator wakes at least every 30 minutes anyway (`:96`). Another profile's notices are never shown.
- **A tmux restart** ends every session and watcher with the server, so no "pane gone" notice is written and the
  successor's background wait dies too. The restarted orchestrator's cold-start `wait --open` finds the still-open
  watch and exits 4 at once (its pane is gone). Authors' panes are gone too, and the orchestrator's cold-start rebuild
  (`tmux list-windows`, `:104`) covers them.

**Manual mode** (no tmux, `:47`): `pr-session` starts no watcher. The skill text says the owner closes the window.

### Part 3 — skill text and docs

- Section 10 "Yourself":
  - the `DONE` gate exists and lists what it checks;
  - the end step is the one `end-check:` checks;
  - after `DONE` the session acts on nothing.
- "As a successor":
  - the watcher closes the predecessor;
  - a pr-workflow notice about a pane is reported to the owner;
  - its first act is the background `pr-pane-close wait`; it waits on that task's exit, not on the `DONE` message;
  - exit 0 goes on as now; exits 3–5 go to the owner as `:109` says; then `ack`;
  - "After a compaction" (`:104`) and cold-start step 2 run `pr-pane-close wait --open` in the background;
  - a hand-started first orchestrator has no successor relation to anyone; its own successor gets the watcher as
    above.
- Section 8: authors' panes close on their `DONE` (decision 5).
- README:
  - the new hook and its folder;
  - `pr-pane-close`;
  - the `end-check:` line a workspace puts in its preamble;
  - "Long sessions".
- CHANGELOG; version 0.17.0 in the three places.

### Not recommended now: part 3 of the direction (the successor's first-author gate)

The direction marks it optional. A deterministic check would have to read from the successor's transcript that it
read the hand-over and sent a notice to every running window. The transcript's format is internal to Claude Code
(README "Long sessions"), and "read the hand-over" can't be told from fetching it. The cost it saves is small: an
author started before the notices doesn't lose a signal, because the new author signals the successor by name from its
first message. Running authors keep signalling the old name until notified, which the gate wouldn't fix. Proposed: a
follow-up issue if the owner wants it (decision 6).

## Alternatives considered for the parts

- **Screen-read idle instead of the `Stop` record** (`capture-pane` last line plus a prompt pattern). It needs no hook,
  but Claude Code's screen isn't a contract: a prompt pattern breaks on a UI change and can't tell "printed DONE, then
  started a tool". The record comes from Claude Code's own turn end, and the 15-minute clock from the
  `done-unverified` file, so the design reads no screen at all.
- **The watcher started by the successor** (from its first command) instead of by `pr-session`. It's later and
  depends on the successor; `pr-session` runs in the predecessor's pane already and knows both names.
- **One watcher per tmux session** instead of one per pane. It's fewer processes, but one crash stops every close.
  Per-pane watchers are small and exit on their own.

## Acceptance criteria

1. **`DONE` gate.**
   - A role session whose final message ends `DONE <x>` can't end its turn while an item fails (the `Stop` block lists
     the items).
   - A `SendMessage` starting `DONE ` is denied the same way where `PreToolUse` fires for it. The implementation
     checks whether it fires and says which.
   - With everything ticked, the record is written.
   - `stop_hook_active` lets a failed stop through with a `done-unverified` file instead of the record.
2. **Items.**
   - Hand-over: the newest marked comment by the authenticated account, after the recorded session start, on the one
     open tracker. None, or more than one open tracker: unticked, with the reason.
   - End step: `end-check:` from the preamble, run in the start folder with a timeout.
   - Timers: empty `background_tasks` and `session_crons`, and no `caffeinate` or `systemd-inhibit` below this
     session's Claude Code process.
3. **Watcher.**
   - Closes the pane on a matching record while the same Claude pid runs in it, and only then.
   - A mismatched pid, a missing pane or a timeout writes a notice and closes nothing.
   - It survives the pane's close (`run-shell -b`).
   - In manual mode, none is started.
4. **Waking.**
   - The successor's `pr-pane-close wait` exits 0 on the record, 3 on a notice, 4 on a pane gone without a record, 5
     after 24 hours. It can be re-armed until `ack`, and never after.
   - A finished background task wakes an idle session (checked first).
   - `pr-session` gives the successor its `predecessor-watch:` line.
   - Author notices reach an orchestrator session of the same profile once, as a `PostToolBatch` context line.
5. **Tests**, offline with stubbed `tmux`, `gh` and `ps`, in the existing style:
   - `test-hooks.sh`: the gate's items, the block, the `stop_hook_active` pass-through, the record;
   - `test-pr-session.sh`: the watcher started for a successor and an author, none in manual mode;
   - a new `test-pr-pane-close.sh`:
     - the watcher: close, pid mismatch, pane gone, the 15-minute and 24-hour notices;
     - `wait` exits 0, 3, 4 and 5;
     - `ack`; `wait --open` that skips acked and superseded watches and the caller's own pane (id and pid; a reused id with another
       pid is not skipped), exits at once with none,
       and refuses with two; the precedence of `done` over a notice over a pane gone;
     - superseding by `pr-session` only after a successful start (same pane and pid; same profile for an orchestrator
       watch);
     - the folder removed when `pr-session` fails after creating it;
     - an old folder for a reused pane id not matched; an owner-started pane (a shell running `claude`) where Claude
       restarts: the new session is neither matched nor skipped as the old one;
     - pruning.
   - Plus one check on a throwaway tmux server (`tmux -L <tmp>`) that `kill-pane` from a `run-shell -b` watcher
     closes the pane and leaves no child of the pane behind.
6. **Docs.** Skill text (sections 8 and 10), README, `test-skill-text.sh` pins.
7. **Version.** `pr-workflow` 0.17.0 in `plugin.json`, `marketplace.json` and `CHANGELOG.md`, one commit whose message
   starts `pr-workflow 0.17.0 — `.

## Decisions for the owner

| # | Decision | Proposed |
|---|---|---|
| 1 | How "printed `DONE` and waits at its prompt" is read | The `Stop` hook's record: the final message's last line, written only when the checklist passed, at Claude Code's own turn end. Not a screen pattern. The watcher closes the pane as soon as the record exists. **Risk:** a stray wake (as on 2026-12-18) may have started a new turn by then, and that turn is cut off mid-step. The checklist already passed, so that turn is one the session shouldn't take anyway. Alternative: a `UserPromptSubmit`/`PreToolUse` hook marks the record stale, and the watcher waits for the next `Stop`. |
| 2 | The watcher's clocks | Notice after 15 minutes from a `done-unverified` file without a record. Notice and stop after 24 hours with neither file. |
| 3 | A workspace with no preamble, or none naming `end-check:` | The end-step item is unticked ("no end-check named"), so `DONE` fails its gate until the workspace names one. The hook says what to add. **Consequence:** in such a workspace every rotation ends with a notice after 15 minutes. The successor then waits for the owner's word before it goes on (`:109`), and the pane stays open until he closes it. Alternative: ticked with a note, so such a workspace rotates without a stop. |
| 4 | The timers item | Empty `background_tasks` and `session_crons` in the `Stop` input, and no `caffeinate` or `systemd-inhibit` below this session's Claude Code process. Not process names for timers (a workspace's own watch, `:96`, has any name). |
| 5 | Authors | The watcher also closes every author pane `pr-session` starts, on that author's own `DONE <window>` record. Authors' `DONE` gets the gate's end-step item only (no hand-over, no timers item), with decision 3's rule for a missing `end-check:`. The intake keeps its own rotation rule (`:107`). |
| 6 | The optional successor gate (direction part 3) | Not now; a follow-up issue if wanted (reason above). |
| 7 | Version | `pr-workflow` 0.17.0, as the owner said. With decision 3 as proposed it is **breaking** (marked "(breaking)" in the changelog, the repo's rule below 1.0.0): in a workspace without an `end-check:` line, every rotation stalls for the owner's word, the rotated pane stays open, and (decision 5) no author's pane is closed either, each adding a notice for the orchestrator, until the workspace adds one. With 3's alternative, it is not breaking. |
| 8 | Re-arming after a restart or a compaction | Automatic: `wait --open` finds the profile's one open orchestrator watch, keyed on the Claude pid as above. Alternative: no automatic re-arm after a restart; the restarted orchestrator's cold start only lists open orchestrator watches to the owner, who says how to go on. Simpler, and it removes the path four review rounds kept finding edges in, at the cost of one more question to the owner after each crash during a rotation. |

## Review

Revision 1 (option A, declined): three rounds, the last clean (commit `9e85e8a`).

Revision 2, doc-reviewer rounds on 2026-12-18:
- **Round 1** @ 5bda354: 1 blocker (an idle successor never sees a notice), 5 should-fix, 3 nit. All fixed: a
  background wait task, decision 7 marked breaking, `done-unverified` as the clock, `background_tasks`, profile
  filter, the risk in decision 1.
- **Round 2** @ 4ba9bf3: 1 blocker (wait could hang when the pane is gone), 3 should-fix, 1 nit. All fixed.
- **Round 3** @ 685afd6: 2 should-fix, 2 nit, and a named design cause (state keyed by reusable ids with no
  lifecycle). Fixed by per-watch folders and the lifecycle table.
- **Round 4** @ 7de7398: 2 should-fix (re-arm keyed by window name; restart), 2 nit. Fixed.
- **Round 5** @ f06d263: 1 should-fix (a predecessor re-arming on its own watch), 2 nit. Fixed. The reviewer judged
  the design ready for the owner.
- **Round 6** @ 73c27ea: 1 should-fix (self-skip on pane id alone), 1 nit. Fixed.
- **Round 7** @ b92d562: 1 should-fix (`#{pane_pid}` is the owner's shell in a hand-started pane), 1 nit.
  - Rounds 4–7 each found an edge in the re-arm and identity path. The shared cause: pane id plus pane pid stood in
    for session identity.
  - Per the owner's rule on review loops (claude-marketplace#61), no further round ran. The cause is fixed by keying
    on the Claude Code pid, and the remaining choice is decision 8.
  - This last change was not reviewed again here. It is reviewed with the spec and the implementation.


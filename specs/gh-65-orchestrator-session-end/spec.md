# Spec — a rotated orchestrator (and an ended author) is closed out by a hook and a script, not by memory (#65)

- **Item:** https://github.com/mnemcik/claude-marketplace/issues/65
- **Direction:** https://github.com/mnemcik/claude-marketplace/issues/65#issuecomment-7850837558 (deterministic: a
  watcher script closes the predecessor's pane; a hook-enforced checklist before `DONE`; size M, 0.17.0).
- **Agreed:** https://github.com/mnemcik/claude-marketplace/issues/65#issuecomment-7851380710: decisions 1–7 of the
  [analysis](analysis.md) as proposed, 8 the alternative (no automatic re-arming; list open watches to the owner).
- **Version:** `pr-workflow` 0.17.0, breaking.

The design and its reasons are in [analysis.md](analysis.md) (revision 2). This spec states what gets built. Where the
two differ, the agreed decision 8 wins: there is no `wait --open` re-arm.

## Terms

- **State root:** `${XDG_STATE_HOME:-$HOME/.local/state}/pr-workflow/panes`. Mode 0700, owned by the user, a real
  folder (not a link). Anything else there that isn't a watch folder is ignored.
- **Watch:** a folder `<root>/w.XXXXXX` (from `mktemp -d`). Its name is the **watch id**.
- **Claude pid of a session:** the pid of its Claude Code process. From a process inside the session (a hook, a
  command a tool runs), it is the first ancestor whose `ps -o comm=` basename is `claude`, at most 12 levels up.
- **Open watch:** a watch with neither `acked` nor `superseded`.

## R1 — watch files

`target` holds `key=value` lines:

- `pane`: `%<digits>`;
- `pid`: the session's Claude pid;
- `name`: the window name its `DONE` must carry;
- `role`: `orchestrator` or `author`;
- `profile`: empty without one;
- `successor`: for an orchestrator watch, the successor's window name;
- `created`: epoch seconds.

Every other file holds one line:

- `done-unverified`: the time and the unticked items;
- `done`: the time and the session id;
- `notice`: the reason;
- `acked`: the time;
- `superseded`: the new watch id.

Files are written through a temp file in the same folder, renamed into place. Readers accept only regular files,
never links.

## R2 — `bin/pr-pane-close`

| Subcommand | Effect | Exit |
|---|---|---|
| `create --pane P --pid N --name W --role R [--profile X] [--successor S]` | makes a watch and its `target`; prints the id | 0; 1 on bad input |
| `discard ID` | removes the watch | 0 |
| `supersede ID` | writes `superseded` (holding `ID`) into every other open watch with the same `pane` and `pid`; for an orchestrator watch, also into every other open orchestrator watch of the same `profile` | 0 |
| `start ID` | runs `watch ID` under the tmux server (`tmux run-shell -b`), output to `/dev/null` | 0; 1 without tmux |
| `watch ID` | the watcher, below | 0 |
| `wait ID` | waits until the watch decides, below | 0, 3, 4, 5 |
| `ack ID` | writes `acked` | 0 |
| `list [--profile X]` | prints every open orchestrator watch of that profile (id, pane, name, successor, created, state) | 0 |
| `prune` | removes watch folders older than 7 days (`-mtime +7` on the folder) | 0 |

**`watch` and `wait` share one decision on each poll** (every 15 s; `PR_PANE_CLOSE_POLL` overrides it for tests). The
first that holds wins:

1. `done` exists, and the pane exists with the `target` pid running in it → `watch` closes the pane
   (`tmux kill-pane -t <pane>`, the pane read once from `target`), writing `closed` first; `wait` exits 0 only once
   `closed` exists (so an `ack` after its exit can't stop the close), and exits 3 when `done` has had no `closed` for
   15 minutes. `wait` also exits 3 on a superseded or acked watch.
2. `notice` exists → `watch` exits; `wait` exits 3 and prints it.
3. The pane or its Claude process is gone. "Gone" means: `tmux display -p -t <pane> '#{pane_id}'` fails, or the pid
   doesn't run, or `pane_pid` neither equals the pid nor is its parent. → `watch` writes `notice` ("pane gone"); `wait`
   exits 4.
4. `done-unverified` is older than 15 minutes (`PR_PANE_CLOSE_UNVERIFIED` seconds) → `watch` writes `notice`; `wait`
   then exits 3.
5. The watch (its `target`) is older than 24 hours (`PR_PANE_CLOSE_CEILING`) with neither `done` nor
   `done-unverified` → `watch` writes `notice`; `wait` exits 5.

## R3 — `pr-session`

In full mode, before it writes the first message:

- **For an author:** no watch yet; it is created after `new-window`, from the new pane (below).
- **For an orchestrator whose `--orchestrator` differs from `--window`** (a successor), called inside tmux
  (`$TMUX_PANE` set) with the caller's Claude pid found:
  - it creates a watch on `$TMUX_PANE` with that pid, name `--orchestrator`, role `orchestrator`, the profile, and
    successor `--window`;
  - it adds the line `predecessor-watch: <id>` to the first message.
  - If the pane or the pid can't be found, no watch is made and a line on stderr says so. The start still goes on.

After `new-window` succeeds:

- for an author, it creates a watch on the new window's pane (`tmux display -p -t <window id> '#{pane_id}
  #{pane_pid}'`), name `--window`, role `author`;
- on exit 0 or 5, it runs `supersede` for the watch, then `start`;
- if the start fails after the watch was created (any `die`, or exit 6), it runs `discard`;
- it runs `prune` once per start.

Manual mode creates no watch and adds no line.

## R4 — the `DONE` gate (`hooks/done-gate.sh`)

The hook is registered for:

- `Stop`;
- `PreToolUse` with matcher `SendMessage`;
- `SessionStart` (every source).

It acts only in a role session: `agent_type` `pr-workflow:pr-orchestrator` (or `pr-orchestrator`) or
`pr-workflow:pr-author` (`pr-author`), and no `agent_id`.

**`SessionStart`.** It writes `<CLAUDE_PLUGIN_DATA>/sessions/<session id>` (start epoch and `cwd`), only if none
exists.

**`Stop`.**
- **The `DONE` line:** the last non-blank line of `last_assistant_message` matches `^DONE [A-Za-z0-9._-]+$`. Without
  one, the hook allows the stop and does nothing else.
- **The checklist:**
  - *hand-over* (orchestrator only):
    - which tracker: the open issues titled `PR flow batch:` in the tracker repo (`CLAUDE_PLUGIN_OPTION_TRACKER_REPO`,
      else the first `CLAUDE_PLUGIN_OPTION_INTAKE_REPOS` entry). Exactly one must be open;
    - ticked when that tracker has a comment by `gh api user`'s login whose first line is exactly
      `Orchestrator hand-over`, created at or after the session's recorded start;
    - each `gh` call runs under a 20 s timeout;
    - unticked with a reason for: no start recorded, `gh` failing, zero or more than one tracker, no such comment.
  - *end step* (both roles):
    - which check: the plugin setting `end_check` (`CLAUDE_PLUGIN_OPTION_END_CHECK`; a profile may set it), never a
      file the session can write (amended by the owner, issue comment 7852253452);
    - ticked when that command, run with `bash -c` in the recorded `cwd`, exits 0 within 60 s;
    - unticked "no end check is set" with the setting empty or blank.
  - *timers* (orchestrator only):
    - `background_tasks` and `session_crons` are empty or absent;
    - no `caffeinate` or `systemd-inhibit` process is a descendant of the Claude pid.
- **All ticked** (whatever `stop_hook_active` says): it finds the session's watch (the open watch whose `target`
  pane is `$TMUX_PANE` and pid the Claude pid; one or more). If the `DONE` name equals the watch's `name`, it writes
  `done` there. Then it allows the stop.
- **Any unticked:**
  - it writes `done-unverified` into each matching watch that has none;
  - with `stop_hook_active` false, it blocks (`decision: "block"`), the `reason` listing the unticked items;
  - with it true, it allows the stop with a `systemMessage` listing them.

**`PreToolUse` `SendMessage`.** When `tool_input.message`'s first line matches `^DONE [A-Za-z0-9._-]+$`, it runs the
same checklist. Any unticked item denies the message (`permissionDecision: "deny"`) and lists them. It writes no file.

On any error of its own (bad input, no `jq`), the hook allows.

## R5 — author notices (`hooks/pane-notices.sh`, `PostToolBatch`)

In an orchestrator session, it looks at each open watch with role `author`, a `notice`, and a `target` profile equal to
`PR_WORKFLOW_PROFILE` (empty equals empty). For each, it adds one `additionalContext` line, a statement of fact:
`pr-workflow: author pane <pane> (<name>) was not closed (watch <id>).`, then the watcher's note quoted as data. Then it writes `acked`. An orchestrator with an open watch (not acked, superseded or closed) on its own pane and Claude process (rotating) is shown nothing.

## R6 — skill text, README, version

- **`pr-orchestrator`:**
  - section 3 step 2: at a cold start, `pr-pane-close list` (with the profile). Any open orchestrator watch goes to
    the owner, and the session acts on his word before it starts anything;
  - section 8: author panes close on their gated `DONE`; a `pr-workflow: author pane … was not closed` line goes to
    the owner;
  - section 10:
    - "Yourself": the gate and its items; the `end_check` setting checks the end step; after `DONE`, act on nothing;
    - "As a successor": first act `pr-pane-close wait <predecessor-watch>` in the background; exit 0 → go on (then
      `ack`); 3/4/5 → the owner, as now for a window gone without the signal (then `ack` on his word);
    - after a compaction: `list` to the owner, no re-arm.
- **`pr-author`:** its `DONE` passes the gate's end-step item, and its pane is then closed.
- **README:**
  - "Long sessions": the close-out;
  - a `pr-pane-close` section;
  - the `end_check` setting in Settings and in profiles;
  - the hooks list;
  - the breaking note.
- **Version:** 0.17.0 in `plugin.json`, `marketplace.json` and `CHANGELOG.md` (marked "(breaking)").

## Checked first in the implementation

- That `PreToolUse` fires for `SendMessage`. If not, R4's `PreToolUse` part stays as a harmless extra.
- That a background `run_in_background` task's exit wakes an idle session. This is Claude Code's own Bash tool
  contract. A live check is noted in the PR.
- That `kill-pane` from a `run-shell -b` job closes the pane. Tested on a throwaway tmux server.

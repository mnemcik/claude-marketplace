# Spec — the intake and the orchestrator rotate on a context threshold, told by a hook

- **Item:** https://github.com/mnemcik/claude-marketplace/issues/81
- **Agreed direction:** https://github.com/mnemcik/claude-marketplace/issues/81#issuecomment-7589701343 (authors keep
  compaction first; the intake and the orchestrator rotate fully, draining from about 50% and rotating by about 70%;
  the trigger is structural; the hand-over carries what only the running session holds). It partly reverses the
  #68 agreement for these two roles only.
- **Size:** M
- **Status:** proposed, waiting on the owner's agreement (decisions R1–R7 below)

Line references are to `main` at `8da6abf` (`pr-workflow` 0.13.0).

## Why

The issue's evidence: an orchestrator ran to about 91% waiting for auto-compaction and rotated only when the owner
asked; the owner's instruction to rotate by context had no effect because the skill says to ignore percentages; and
when the rule existed it was text only, so it depended on the session remembering to check. The direction settles
the rule; this spec settles the numbers and the mechanism that tells the session its level.

## What Claude Code offers (checked 2026-12-10)

- **No hook input carries context usage.** The common hook fields are `session_id`, `transcript_path`, `cwd`,
  `permission_mode`, `hook_event_name`, `agent_id`/`agent_type` and a few others; token counts appear only on
  `SessionStart` for `resume`/`fork`. A hook can't read the model's context-window size either.
  https://code.claude.com/docs/en/hooks#common-input-fields
- **The status line does.** Its JSON has `session_id`, `agent.name` ("when running with the `--agent` flag") and
  `context_window.used_percentage`: "`total_input_tokens` as a percentage of your auto-compact window, or of
  `context_window_size` when auto-compact is off"; it "may be `null`" early. It runs again on each new assistant
  message and when `/compact` finishes. https://code.claude.com/docs/en/statusline
- **`--settings` wins over user settings** ("applies it above your user, project, and local files and below managed
  settings"), so `pr-session`'s settings JSON can set a role window's `statusLine`.
  https://code.claude.com/docs/en/settings#settings-precedence
- **A `PostToolUse` hook can add text to the context** with `hookSpecificOutput.additionalContext`; hook context
  should be "factual statements rather than imperative system instructions" (as for #68's compaction line).
  https://code.claude.com/docs/en/hooks
- `PreCompact` can block compaction but can't add context, and fires only at the compaction point: too late for a
  70% rule. The transcript's per-message usage isn't documented, and the window size isn't known to a hook, so
  reading the transcript is not proposed.

## Terms

- **Context level:** the status line's `context_window.used_percentage` for the session, a percentage of the
  auto-compact window (so 70% is well before auto-compaction).
- **Role session:** a session whose agent is `pr-workflow:pr-intake` or `pr-workflow:pr-orchestrator` (the bare
  names `pr-intake`, `pr-orchestrator` count too: how Claude Code names a plugin agent started with `--agent` isn't
  documented). Authors are not role sessions here.
- **Drain level** 50%, **rotation level** 70% (decision R1).

## Behaviour

### 1. The recorder: `bin/pr-context-record` (new)

The status-line command of every window `pr-session` starts (all three roles; the hook decides who is told).

- Reads the status line's JSON from stdin. If `session_id` is a safe name (letters, digits, `-`, `_`) and
  `context_window.used_percentage` is a number, writes one line `<integer percent> <agent.name or empty>` to
  `<state>/context/<session_id>` (`<state>` = `${XDG_STATE_HOME:-$HOME/.local/state}/pr-workflow`, `pr-session`'s
  state root), atomically (temp file, then `mv`). A `null` level writes nothing. It removes records in that folder
  older than 7 days.
- **The owner's own status line keeps working:** if the user settings
  (`${CLAUDE_CONFIG_DIR:-$HOME/.claude}/settings.json`) have a `statusLine` of type `command` whose command isn't
  `pr-context-record` itself, the recorder runs it with `sh -c`, gives it the same JSON on stdin and prints its
  output. Otherwise it prints one short line: `<agent name without the plugin prefix> · ctx <n>%`.
- Never fails the status line: any error (unreadable JSON, unwritable folder) is ignored and it exits 0.

### 2. `pr-session` sets it

The settings JSON (`bin/pr-session:391`) gains `"statusLine": {"type": "command", "command": "<absolute path of
this script's folder>/pr-context-record"}` for every role. The manual-mode command carries it the same way. Nothing
else changes.

The README's plain `claude --agent pr-workflow:pr-orchestrator …` start command (README "The orchestrator") gains
the same `statusLine` entry with the path written as the plugin's installed `bin/pr-context-record`, and the README
says to prefer `pr-session --role orchestrator` (which fills the path in). An intake or orchestrator started without
the recorder has no level to be told; the hook says so once (section 3).

### 3. The hook: `hooks/context-level.sh` (new), on `PostToolUse` (all tools)

Reads `session_id` and `agent_type` from its input and the session's record (section 1).

- **Who is told:** only a role session, judged from the record's agent name, else the input's `agent_type`.
  Authors, subagents (`agent_id` present) and sessions with no role get nothing.
- **When:** the hook keeps, per session, the last level it reported (`<state>/context/<session_id>.told`). It
  prints a line when the level first reaches 50%, when it reaches 70%, and at each further 5 points (75, 80, …).
  When the level falls below the last reported one (a compaction), the record is reset to the new level's step, so
  the next crossing is reported again.
- **The lines** (facts, no instructions), as `hookSpecificOutput.additionalContext`:
  - from 50% to below 70%: `pr-workflow: context at <n>% (<role>). The <role> skill's rotation rule drains from 50% and rotates by 70%.`
  - from 70%: `pr-workflow: context at <n>% (<role>), at or past the 70% rotation level of the <role> skill.`
- **No record:** a role session (by `agent_type`) with no record gets one line, once per session:
  `pr-workflow: this <role> session's context level isn't recorded (its status line isn't pr-context-record), so no rotation level can be reported.`
- Exit 0 always; any error prints nothing.

`hooks.json` gains the `PostToolUse` entry with no matcher. The `SessionStart` compaction line (#68) stays.

### 4. `pr-intake`: "Rotating the session" again

"Long sessions: compaction first" (`skills/pr-intake/SKILL.md:145-153`) becomes **"Rotating the session"**:

- **The trigger is the hook's line** (or the owner's word): the session doesn't measure context itself.
- **From the drain level (50%)**: rotate at the next wake boundary (as defined today, `:151`; with the watcher
  polling and nothing reported, that is right away). Until then, start no new correctness-review round on a PR
  that has none in progress; finish the one in progress.
- **From the rotation level (70%)**: finish only the step in progress (a review round, a post, a merge already
  checked), then rotate, even mid-wake: post the hand-over (below) for every change of the wake not yet acted on,
  and don't run `--handled`, so the successor sees the wake again.
- **A compaction** (it happened anyway): apply the compaction rule (`:153`, unchanged), then rotate at the next wake
  boundary.
- **The owner's or coordinating side's word** to rotate: as today, at the next wake boundary.
- **Exit 4**: from the drain level, don't restart the watcher: rotate once `gh` works again (as the pre-0.12.0
  rule).
- **The hand-over** (what only the running session holds; GitHub carries the rest): before ending, on each item
  where the intake holds state a fresh session can't read from GitHub, post one comment whose first line is
  `Intake hand-over` and lists it: a correctness-review round in progress or abandoned (its head; the successor
  runs it again), a timed wait (CodeRabbit's rate-limit window before another `@coderabbitai approve`), a merge or
  approval checked but not done, a change of the wake not acted on. No item, no comment. The owner's words given only
  in this session are posted as today (`:151`). Advisory questions need no hand-over: the fresh session reads the
  draft advisories and sends `QUESTION` again at its start (`:168`).
- **The owner's words at every wake boundary** (`:147`) stay, so little is left for the hand-over.
- The rest of today's rotation procedure (`:151`) is unchanged: end without restarting the watcher, the last status
  block says it is safe to restart, `DONE intake` under an orchestrator.
- `:46`, `:119` ("when it rotates, after a compaction or at a wake boundary") are unchanged.

### 5. `pr-orchestrator` section 10 and the hand-over

Section 10 (`skills/pr-orchestrator/SKILL.md:94-100`) becomes the threshold rule for this session; the intake's
rule is `pr-intake`'s:

- **From the drain level**: start no new author session, finish the step in progress, and rotate at the next
  boundary between wakes.
- **From the rotation level**: rotate right after the step in progress.
- **A compaction**: rebuild as today (the list at `:96` stays), then rotate at the next boundary.
- **The hand-over comment** (`Orchestrator hand-over`, `:99`) lists what only this session holds: running windows
  and their items; signals received and not yet acted on; `notify_when_idle` messages armed (the successor re-arms
  them); owner's questions shown but not yet answered (`pr-owner-post` tokens don't carry over: the successor shows
  them again); starts waiting on a trigger (an entry's named wait); the machine-awake state. The successor's notice
  makes the intake send its advisory `QUESTION`s again (as today).
- **Rotating the intake** stays as at `:98`: on its `DONE intake`, close and start a fresh one.
- Section 9 is unchanged; section 3 step 3's "telling it to rotate (`pr-intake` 'Long sessions: compaction first',
  the fallback rotation)" names "Rotating the session".

### 6. `pr-author` is unchanged

#68's "Long items: compaction, not rotation" stays. The hook never speaks to an author (section 3).

### 7. Documentation

- README: "Long sessions" (`README.md:60`) says authors carry on through compaction and the intake and the
  orchestrator rotate at the drain and rotation levels, told by the hook from the recorder; the roles paragraph
  (`:12`) and the hook paragraph (`:14`) name the recorder and the new hook; the `pr-session` text names the
  `statusLine` it sets and that it passes through the owner's own status line; the orchestrator start command
  (section 2).
- The plugin is grepped for `compaction first`, `rotat`, `50%`, `70%`, `drain`, `context`; any text that
  contradicts this spec is fixed and listed in the PR description.

### 8. Version

`pr-workflow` 0.14.0, marked "(breaking)" in the changelog: the intake's and orchestrator's compaction-first rule
is removed behaviour (`CLAUDE.md`'s SemVer guidance; below 1.0 the minor bumps).

## Decisions for the owner

| # | Decision | Proposed answer |
|---|---|---|
| R1 | The numbers | Drain from 50%, rotate by 70% of the status line's `used_percentage` (of the auto-compact window); reminders at 50, 70 and every 5 points above |
| R2 | The trigger | A status-line recorder (`pr-context-record`, set by `pr-session`) plus a `PostToolUse` hook that tells only intake and orchestrator sessions. Not the transcript (undocumented format, unknown window size) and not `PreCompact` (fires only at compaction) |
| R3 | The owner's status line in role windows | Kept: the recorder runs the user settings' `statusLine` command with the same input and prints its output; without one, a one-line default |
| R4 | Sessions not started by `pr-session` | A stand-alone intake (no orchestrator) or a hand-started orchestrator without the recorder gets one "level isn't recorded" line and no reminders; the owner rotates it as today. The README's orchestrator command carries the recorder |
| R5 | What the intake does at each level | Section 4: 50% → rotate at the next wake boundary, no new review round; 70% → finish the step in progress and rotate even mid-wake, without `--handled`; a compaction → rotate at the next boundary |
| R6 | The hand-overs | The intake: one `Intake hand-over` comment per item it holds unpublished state for (section 4); the orchestrator: today's `Orchestrator hand-over` with the list in section 5 |
| R7 | Version | 0.14.0, "(breaking)" |

## Acceptance criteria

Scripted where noted; skill text checks in `tests/test-skill-text.sh`.

- WHEN `pr-context-record` gets status-line JSON with a session id and a numeric `used_percentage`, THEN it writes
  `<n> <agent name>` to the session's record and prints the default line; WITH a user `statusLine` command, THEN it
  prints that command's output; WITH a `null` level, an unsafe session id or bad JSON, THEN it writes nothing and
  exits 0 (`tests/test-pr-context-record.sh`, new, in a temp `XDG_STATE_HOME` and `CLAUDE_CONFIG_DIR`).
- WHEN `context-level.sh` runs for a `pr-workflow:pr-intake` or `pr-workflow:pr-orchestrator` session (bare names
  too) at 49%, THEN nothing; at 50–69%, THEN the drain line once; at 70%, THEN the rotation line; at 74% nothing
  new; at 75% the line again; after the level drops to 20% and rises to 50%, THEN the drain line again; FOR an
  author, a subagent (`agent_id`) or no role, THEN nothing; FOR a role session with no record, THEN the
  not-recorded line once (`tests/test-hooks.sh`).
- WHEN `pr-session` starts any role, THEN the settings JSON has `statusLine.command` ending in
  `/pr-context-record` (`tests/test-pr-session.sh`).
- `tests/test-skill-text.sh`: `pr-intake` has "Rotating the session", `50%`, `70%`, `Intake hand-over` and no
  "compaction first"; `pr-orchestrator` section 10 has `50%` and `70%` and the hand-over list; `pr-author` still has
  "Long items: compaction, not rotation".
- WHEN an intake under an orchestrator gets the 50% line, THEN it rotates at its next wake boundary and the
  orchestrator starts a fresh one (manual).
- **Unchanged:** authors' rules; signals; `pr-session`'s options and exit codes; the compaction line; the rotation
  procedures themselves apart from their triggers and the hand-over contents.

## Not verified

- The exact `agent_type` / `agent.name` value for a plugin agent started with `--agent` (both forms are accepted).
- That the status line runs in `--agent` sessions in a tmux window (the docs list `agent.name` "when running with
  the `--agent` flag", which suggests it does). Checked on the first real run; if it doesn't, the hook's "isn't
  recorded" line shows it at once.

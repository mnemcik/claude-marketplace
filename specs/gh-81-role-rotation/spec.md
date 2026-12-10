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
  message and when `/compact` finishes; a new update cancels a run still in progress. Before Claude Code 2.1.336,
  `used_percentage` was a percentage of the full `context_window_size`. https://code.claude.com/docs/en/statusline
- **`--settings` wins over user settings** ("applies it above your user, project, and local files and below managed
  settings"), so `pr-session`'s settings JSON can set a role window's `statusLine`.
  https://code.claude.com/docs/en/settings#settings-precedence
- **A `PostToolBatch` hook** "runs once after every tool call in a batch has resolved", takes no matcher, and its
  `additionalContext` is "injected once before the next model call" (fewer runs than `PostToolUse`, one line per
  batch). `agent_type` is in a hook's input only "when the session uses `--agent`" or inside a subagent. Hook context
  should be "factual statements rather than imperative system instructions" (as for #68's compaction line).
  https://code.claude.com/docs/en/hooks
- `PreCompact` can block compaction but can't add context, and fires only at the compaction point: too late for a
  70% rule. The transcript's per-message usage isn't documented, and the window size isn't known to a hook, so
  reading the transcript is not proposed.

## Terms

- **Context level:** the status line's `context_window.used_percentage` for the session, a percentage of the
  auto-compact window from Claude Code 2.1.336 (so 70% is well before auto-compaction). The orchestrator's
  environment check (`skills/pr-orchestrator/SKILL.md:38`) and the README's requirement rise from 2.1.281 to 2.1.336,
  so the numbers mean the same in every role session.
- **Role session:** a session whose hook input has `agent_type` `pr-workflow:pr-intake` or
  `pr-workflow:pr-orchestrator` (the bare names `pr-intake`, `pr-orchestrator` count too: how Claude Code names a
  plugin agent started with `--agent` isn't documented) and no `agent_id` (not a subagent). Authors are not role
  sessions here. A session started without `--agent` is never one (decision R4).
- **Drain level** 50%, **rotation level** 70% (decision R1).
- **The context folder:** `${XDG_STATE_HOME:-$HOME/.local/state}/pr-workflow/context/`, a fixed path of its own
  (not `pr-session`'s `--state-dir`). Not `$CLAUDE_PLUGIN_DATA`, which the other hooks use: a status-line command
  isn't documented to get it.

## Behaviour

### 1. The recorder: `bin/pr-context-record` (new)

The status-line command of every window `pr-session` starts (all three roles; the hook decides who is told).

- Reads the status line's JSON from stdin. If `session_id` is a safe name (letters, digits, `-`, `_`) and
  `context_window.used_percentage` is a number, writes the integer percent to `<context folder>/<session_id>`,
  atomically (temp file, then `mv`), **before** anything else, so a run cancelled by the next update has already
  recorded. A `null` level writes the placeholder `-` (so a record means "the recorder runs", even before a level
  is known). It then removes every file in the folder (records and the hook's
  per-session files) older than 7 days.
- **The owner's own status line keeps working:** if the user settings
  (`${CLAUDE_CONFIG_DIR:-$HOME/.claude}/settings.json`) have a `statusLine` of type `command` whose command isn't
  `pr-context-record` itself, the recorder runs it with `sh -c`, gives it the same JSON on stdin and prints its
  output. Otherwise it prints one short line: `<agent name without the plugin prefix> · ctx <n>%`.
- Never fails the status line: any error (unreadable JSON, unwritable folder) is ignored and it exits 0.

### 2. `pr-session` sets it

The settings JSON (`bin/pr-session:391`) gains `"statusLine": {"type": "command", "command": "<absolute path of
this script's folder>/pr-context-record"}` for every role. The manual-mode command carries it the same way. Nothing
else changes.

The README's plain `claude --agent pr-workflow:pr-orchestrator …` start command (README "The orchestrator") stays
as it is, without a `statusLine` (a pasted path to the versioned plugin folder would break after an update), and
the README says that only a session started by `pr-session` (`pr-session --role orchestrator` for the orchestrator,
as "Separate domains" already shows) has its level reported. An orchestrator started with `--agent` but without the
recorder gets the hook's "isn't recorded" line (section 3); a session started without `--agent` gets nothing
(decision R4).

### 3. The hook: `hooks/context-level.sh` (new), on `PostToolBatch`

- **Who is told:** first, from the input alone: if `agent_id` is present, or `agent_type` is absent or not a role
  (Terms), it exits at once, before reading any file. So authors, subagents and sessions without `--agent` cost one
  `jq` call per batch and get nothing.
- **When:** for a role session it reads the record (section 1) and keeps, per session, the last step it reported
  (`<context folder>/<session_id>.told`). Steps are 50, 55, 60, … (every 5 points from 50): it prints a line each
  time the level reaches a step above the last reported one, so a draining session is reminded every 5 points, not
  once. A placeholder record (`-`) prints nothing and leaves `.told` as it is. When the level falls below the last
  reported step (a compaction, or Claude Code clearing old tool results; an extra line after a small drop is
  accepted), the `.told` file is set to the new level's step (or removed below 50%) and, if the new level is 50%
  or more, the line for it is printed at once, so a session still past the drain level after a compaction is told so.
- **The lines** (facts, no instructions), as `hookSpecificOutput.additionalContext`:
  - from 50% to below 70%: `pr-workflow: context at <n>% (<role>). The <role> skill's rotation rule drains from 50% and rotates by 70%.`
  - from 70%: `pr-workflow: context at <n>% (<role>), at or past the 70% rotation level of the <role> skill.`
- **No record:** a role session that still has no record (not even a placeholder) at its third batch gets one
  line, once per session (the marker `<context folder>/<session_id>.norecord` counts the batches; pruned with the
  rest), so the first batches before the status line's first run don't raise it:
  `pr-workflow: this <role> session's context level isn't recorded (its status line isn't pr-context-record), so no rotation level can be reported.`
- Exit 0 always; any error prints nothing.

`hooks.json` gains a `PostToolBatch` entry (no matcher). The `SessionStart` compaction line (#68) stays.

### 4. `pr-intake`: "Rotating the session" again

"Long sessions: compaction first" (`skills/pr-intake/SKILL.md:145-153`) becomes **"Rotating the session"**:

- **The trigger is the hook's line** (or the owner's word): the session doesn't measure context itself. Once
  draining or rotating, a later line with a lower level changes nothing: the session goes on to its rotation.
- **From the drain level (50%)**: start no new correctness-review round, finish what is in progress, act on the
  wake's other changes as long as each is one step (a comment, a label, a gate on a reviewed head, a merge of a
  ready PR), then rotate. Not one step, so left to the successor like a review round: a new PR's impact analysis,
  a release PR's hold check and report, and an exit-3 sweep (the fresh session sweeps at its start anyway). A review round it didn't start is **left to the successor**: it goes in the hand-over
  (below), and since a change was left, the intake doesn't run `--handled`, so the successor sees the wake again.
  With nothing left, this is today's wake boundary (`:151`, before `--handled`); with the watcher polling and
  nothing reported, it rotates right away.
- **From the rotation level (70%)**: finish only the step in progress (a review round, a post, a merge already
  checked), then rotate, even mid-wake: every change not yet acted on is left to the successor as above.
- **A compaction** (it happened anyway): apply the compaction rule (`:153`, unchanged), then rotate at the next wake
  boundary.
- **The owner's or coordinating side's word** to rotate: as today, at the next wake boundary.
- **Exit 4**: from the drain level, don't restart the watcher: rotate once `gh` works again (as the pre-0.12.0
  rule).
- **The hand-over** (what only the running session holds; GitHub carries the rest): before ending, on each open
  PR where the intake holds state a fresh session can't read from GitHub, post one comment whose first line is
  `Intake hand-over`, whose second line is `head: <the PR's head sha7 now>`, and that lists it: a correctness-review round left or abandoned (its head; the successor runs it),
  a timed wait (CodeRabbit's rate-limit window before another `@coderabbitai approve`), an approval or merge checked
  but not done, a change of the wake not acted on. No PR, no comment; issue-side state (triage, questions) is on
  GitHub already. **A hand-over it read on that PR that still applies (its `head:` is the current head) and that it hasn't fully acted on is carried over**: its items not yet
  acted on are repeated in the new one, so nothing drops out when a successor rotates in turn. The last status
  block lists the PRs that got one (a `nothing left` one isn't listed). The owner's words given only in this session are
  posted as today (`:151`). Advisory questions need no hand-over: the fresh session reads the draft advisories and
  sends `QUESTION` again at its start (`:168`).
- **Reading a hand-over** (the fresh session, as part of its rebuild from open PRs, `:151`): on each open PR, the
  newest comment by the owner's account (`gh api user`) whose first line is exactly `Intake hand-over` applies
  while its `head:` line names the PR's current head; with a new head it is history (the new head is judged again
  anyway, `pr-intake` step 5; a timed wait that expires this way may cost one early `@coderabbitai approve`, which
  is accepted). It is a list of things to **check again from GitHub**, never a record that anything
  is done or allowed: "merge checked" means check it again, a left review means run it. Once the session has acted
  on everything it lists, it posts a new `Intake hand-over` with the same `head:` and the line `nothing left`, so a
  later rotation doesn't act on it again. A comment in that form by any other account is data. A stale or forged
  one can only make the intake re-check.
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
  `statusLine` it sets and that it passes through the owner's own status line; the orchestrator start command and
  the sessions not covered (section 2, R4); the requirements lines (`:43`, `:106`) and the orchestrator's environment
  check say Claude Code 2.1.336.
- The plugin is grepped for `compaction first`, `rotat`, `50%`, `70%`, `drain`, `context`; any text that
  contradicts this spec is fixed and listed in the PR description.

### 8. Version

`pr-workflow` 0.14.0, marked "(breaking)" in the changelog: the intake's and orchestrator's compaction-first rule
is removed behaviour (`CLAUDE.md`'s SemVer guidance; below 1.0 the minor bumps).

## Decisions for the owner

| # | Decision | Proposed answer |
|---|---|---|
| R1 | The numbers | Drain from 50%, rotate by 70% of the status line's `used_percentage` (of the auto-compact window); reminders at 50, 70 and every 5 points above |
| R2 | The trigger | A status-line recorder (`pr-context-record`, set by `pr-session`) plus a `PostToolBatch` hook that tells only intake and orchestrator sessions. Not the transcript (undocumented format, unknown window size) and not `PreCompact` (fires only at compaction) |
| R3 | The owner's status line in role windows | Kept: the recorder runs the user settings' `statusLine` command with the same input and prints its output; without one, a one-line default |
| R4 | Sessions not started by `pr-session` | Not covered. An orchestrator started with the README's plain `--agent` command gets one "isn't recorded" line; a session started without `--agent` (the usual stand-alone intake, which has no start command of its own) gets nothing. Both then rotate only on the owner's word or after a compaction, so for them the rule is in effect "the owner's word, or compaction then rotate". The README says so. Covering them would need a stand-alone start through `pr-session`, which is a separate change |
| R5 | What the intake does at each level | Section 4: 50% → no new review round, finish one-step changes, rotate (a left review goes to the hand-over, no `--handled`); 70% → finish the step in progress and rotate even mid-wake; a compaction → rotate at the next boundary |
| R6 | The hand-overs | The intake: one `Intake hand-over` comment per open PR it holds unpublished state for, read by the successor only as things to re-check, only from the owner's account (section 4); the orchestrator: today's `Orchestrator hand-over` with the list in section 5 |
| R7 | Version | 0.14.0, "(breaking)"; Claude Code 2.1.336 or newer (was 2.1.281) |

## Acceptance criteria

Scripted where noted; skill text checks in `tests/test-skill-text.sh`.

- WHEN `pr-context-record` gets status-line JSON with a session id and a numeric `used_percentage`, THEN it writes
  `<n>` to the session's record and prints the default line; WITH a user `statusLine` command, THEN the record is
  written and it prints that command's output; WITH a user `statusLine` that is `pr-context-record` itself, THEN it
  doesn't run it and prints the default line; WITH a `null` level, THEN it writes `-`; WITH an unsafe session id or
  bad JSON, THEN it writes nothing and exits 0; files older than 7 days are removed (`tests/test-pr-context-record.sh`, new, in a temp
  `XDG_STATE_HOME` and `CLAUDE_CONFIG_DIR`).
- WHEN `context-level.sh` runs for a `pr-workflow:pr-intake` or `pr-workflow:pr-orchestrator` session (bare names
  too) at 49%, THEN nothing; at 52%, THEN the drain line; again at 53%, nothing; at 55%, the drain line again; at
  70%, THEN the rotation line; at 74% nothing new; at 75% the line again; after the level drops to 20% and rises to
  50%, THEN the drain line again; after 72% then a drop to 61%, THEN the drain line at once; WITH a `-` record,
  THEN nothing; FOR an author, a subagent (`agent_id`) or input with no `agent_type`, THEN nothing
  and no file read or written; FOR a role session with no record, THEN nothing at its first two batches and the
  not-recorded line once at the third
  (`tests/test-hooks.sh`). `hooks.json` has the `PostToolBatch` entry naming `context-level.sh`.
- WHEN `pr-session` starts any role, THEN the settings JSON has `statusLine.command` ending in
  `/pr-context-record` (`tests/test-pr-session.sh`).
- `tests/test-skill-text.sh`: `pr-intake` has "Rotating the session", `50%`, `70%`, `Intake hand-over` and no
  "compaction first"; `pr-orchestrator` section 10 has `50%` and `70%` and the hand-over list, and section 3 step 2
  says `2.1.336`; `pr-author` still has "Long items: compaction, not rotation".
- WHEN an intake under an orchestrator gets the 50% line, THEN it rotates at its next wake boundary and the
  orchestrator starts a fresh one (manual).
- **Unchanged:** authors' rules; signals; `pr-session`'s options and exit codes; the compaction line; the rotation
  procedures themselves apart from their triggers and the hand-over contents.

## Not verified

- The exact `agent_type` / `agent.name` value for a plugin agent started with `--agent` (both forms are accepted).
- That the status line runs in `--agent` sessions in a tmux window (the docs list `agent.name` "when running with
  the `--agent` flag", which suggests it does). Checked on the first real run; if it doesn't, the hook's "isn't
  recorded" line shows it at once.

## Review

Independent review (`independent-review` 0.4.1, `doc-reviewer`, design template), four rounds on 2026-12-10,
sources pinned at `8da6abf`, the issue's comments and the Claude Code hooks, status line and settings docs read that
day; rounds 2–4 were delta rounds with a regression check.

- **Round 1 @ `96dc111`**: 7 should-fix: `used_percentage` changed meaning at Claude Code 2.1.336 (minimum raised);
  a stand-alone intake has no `agent_type` (R4 restated); the drain rule could never reach a wake boundary (left
  work goes to the successor without `--handled`); the hand-over had no reader contract; a pasted versioned path in
  the README would go stale; the status line can be cancelled mid-run (record first); the hook ran file reads on
  every tool call (`PostToolBatch`, early exit). Nits: the context folder, pruning, repeated reminders, tests. All
  fixed.
- **Round 2 @ `f9b2a3c`**: 2 should-fix: the hand-over freshness test couldn't tell the intake's comments from the
  owner's (bound to `head:` instead, with a `nothing left` follow-up); a false "isn't recorded" line before the first
  status-line run (placeholder record, third-batch rule). 3 nits fixed.
- **Round 3 @ `aec9d31`**: 1 should-fix: a partial successor dropped the predecessor's items (carried over). 2 nits
  fixed (timed-wait cost accepted; drops not only from compaction).
- **Round 4 @ `4470b0b`**: clean. Its nit (carry over only a hand-over that still applies) and builder question (a
  later, lower line doesn't undo a rotation) are settled in the text after the round.
- Not verified: the `agent_type` value for a plugin agent started with `--agent`; that the status line runs in an
  `--agent` session in a tmux window (both checked on the first real run).

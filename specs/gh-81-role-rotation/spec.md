# Spec — the intake and the orchestrator rotate on a context threshold, told by a hook

- **Item:** https://github.com/mnemcik/claude-marketplace/issues/81
- **Agreed direction:** https://github.com/mnemcik/claude-marketplace/issues/81#issuecomment-7589701343 (authors keep
  compaction first; the intake and the orchestrator rotate fully, draining from about 50% and rotating by about 70%;
  the trigger is structural; the hand-over carries what only the running session holds). It partly reverses the
  #68 agreement for these two roles only.
- **First proposal not agreed:** https://github.com/mnemcik/claude-marketplace/issues/81#issuecomment-7598809427 (no
  dependency on the status line; compare the options for getting the context size). The options are compared in
  [analysis.md](analysis.md); this spec follows its recommendation.
- **Size:** M
- **Agreed:** https://github.com/mnemcik/claude-marketplace/issues/81#issuecomment-7616931641: R2–R7 as proposed; R1
  changed to fixed levels, 200,000 tokens (drain) and 280,000 tokens (rotate), changed by one plugin setting, with
  the window derivation and its "not seen by the hook" list dropped. This spec is updated to it.
- **The setting and profiles agreed:** https://github.com/mnemcik/claude-marketplace/issues/81#issuecomment-7618540797
  (as proposed in 7616969018: one `number` option `context_budget_tokens`, optional in a profile file, the default
  when absent, never the user-scope value).

Line references are to `main` at `8da6abf` (`pr-workflow` 0.13.0).

## Why

The issue's evidence: an orchestrator ran to about 91% waiting for auto-compaction and rotated only when the owner
asked; the owner's instruction to rotate by context had no effect because the skill says to ignore percentages; and
when the rule existed it was text only, so it depended on the session remembering to check. The direction settles
the rule; this spec settles the numbers and the mechanism that tells the session its level.

## What Claude Code offers (checked 2026-12-10)

The sources are compared in [analysis.md](analysis.md). In short:

- **No hook input carries context usage**, but every hook gets `transcript_path`
  (https://code.claude.com/docs/en/hooks#common-input-fields). The transcript's main-thread assistant entries carry
  the API response's `message.usage`; the sum of its `input_tokens`, `cache_creation_input_tokens` and
  `cache_read_input_tokens` is what the status line reports as `total_input_tokens`
  (https://code.claude.com/docs/en/statusline). A compaction writes a `compact_boundary` entry. The entry format is
  "internal to Claude Code and changes between versions" (https://code.claude.com/docs/en/sessions): checked in
  transcripts of 2.1.319–2.1.341.
- **No hook can read the auto-compact window** (default 400K "on current models with a native 1M context window",
  compaction "at about 367K tokens", https://code.claude.com/docs/en/model-config). So the levels are fixed numbers
  (R1), equal to 50% and 70% of that default window, changed by one plugin setting. A plugin option reaches a hook
  as `CLAUDE_PLUGIN_OPTION_<KEY>`; options are `string`, `number`, `boolean`, `directory` or `file`, a `number` with
  optional `min`/`max` (https://code.claude.com/docs/en/plugins-reference).
- **A `PostToolBatch` hook** "runs once after every tool call in a batch has resolved", takes no matcher, and its
  `additionalContext` is "injected once before the next model call". `agent_type` is in a hook's input only "when the
  session uses `--agent`" or inside a subagent (`agent_id` then present). Hook context should be "factual statements
  rather than imperative system instructions" (as for #68's compaction line). https://code.claude.com/docs/en/hooks
- A session started with `--agent` by `pr-session` records `"agentSetting": "pr-workflow:pr-author"` in its
  transcript: the agent name is namespaced.

## Terms

- **Context tokens:** the sum above, from the newest main-thread assistant entry (`isSidechain` not true) with a
  usage block in the session's transcript.
- **The context budget:** the `context_budget_tokens` plugin option (a `number`, default 400,000, `min` 100,000),
  read by the hook from `CLAUDE_PLUGIN_OPTION_CONTEXT_BUDGET_TOKENS`; a value that isn't a whole number from
  100,000 to below 10^12 (or none) means 400,000 (a whole number in decimal or exponent form, `400000.0`, `4e5`,
  counts).
- **Context level:** context tokens as a whole percentage of the budget (it can pass 100).
- **Role session:** a session whose hook input has `agent_type` `pr-workflow:pr-intake` or
  `pr-workflow:pr-orchestrator` (the bare names `pr-intake`, `pr-orchestrator` count too) and no `agent_id` (not a
  subagent). Authors are not role sessions here. A session started without `--agent` is never one (decision R4).
- **Drain level** 50%, **rotation level** 70% of the budget (decision R1): 200,000 and 280,000 tokens by default.
- **The context folder:** `$CLAUDE_PLUGIN_DATA/context/`, as the other hooks keep their records (without it the hook
  keeps no state and prints nothing).

## Behaviour

### 1. The hook: `hooks/context-level.sh` (new), on `PostToolBatch`

- **Who is told:** first, from the input alone: if `agent_id` is present, or `agent_type` is absent or not a role
  (Terms), it exits at once, before reading any file. So authors, subagents and sessions without `--agent` cost one
  `jq` call per batch and get nothing.
- **Reading the level:** for a role session it reads `transcript_path` from the end (the last 1 MiB, then 4, 16
  and 32 MiB until it finds one) and takes, from the end, the first line that parses as JSON and is either a main-thread assistant entry whose three usage fields are
  numbers (context tokens) or a `compact_boundary` entry (level unknown until the next response: nothing printed,
  `.told` reset as for a drop below 50%). Lines that don't parse, or other entries, are skipped.
- **When:** it keeps, per session, the last step it reported (`<context folder>/<session_id>.told`). Steps are 50,
  55, 60, … (every 5 points from 50): it prints a line each time the level reaches a step above the last reported
  one, so a draining session is reminded every 5 points, not once. When the level falls below the last reported
  step (a compaction, or Claude Code clearing old tool results; an extra line after a small drop is accepted), the
  `.told` file is set to the new level's step (or removed below 50%) and, if the new level is 50% or more, the line
  for it is printed at once, so a session still past the drain level after a compaction is told so.
- **The lines** (facts, no instructions), as `hookSpecificOutput.additionalContext`:
  - from 50% to below 70%: `pr-workflow: context at <tokens> tokens, <n>% of the <budget>-token budget (<role>). The <role> skill's rotation rule drains from 50% and rotates by 70%.`
  - from 70%: `pr-workflow: context at <tokens> tokens, <n>% of the <budget>-token budget (<role>), at or past the 70% rotation level of the <role> skill.`
- **No reading:** a role session whose transcript is missing, or yields neither a usage entry nor a boundary within
  32 MiB, at its third such batch in a row gets one line, once per session (the marker
  `<context folder>/<session_id>.noread` counts the batches in a row; a reading resets the count, not the once), so
  the first batches before the first response don't raise it:
  `pr-workflow: this <role> session's context level can't be read from its transcript (the transcript format may have changed in this Claude Code version), so no rotation level can be reported.`
- State is per `session_id`: after `/clear` (a new session id) it starts fresh. `.told`, `.noread` and the hook's own `.tmp.*`
  files at the top of the context folder older than 7 days are removed on each run of a role session that gets
  that far. A linked context folder, or a state file that is a link or not a regular file (checked at the start
  and again before each read), gets no write and no read (the hook prints nothing); writes go through a temp file
  renamed into place; a token count from the transcript that isn't 1 to 15 digits counts as no reading.
- Exit 0 always; any other error prints nothing.

`hooks.json` gains a `PostToolBatch` entry (no matcher). The `SessionStart` compaction line (#68) stays.

### 2. The setting, and what is started differently

- `plugin.json` gains `context_budget_tokens` (Terms), before `profile` (which stays last). The README's Settings
  table gets its row.
- `pr-session` and the README's start commands are unchanged for sessions without a profile: any role session
  started with `--agent` is covered, whoever started it (decision R4).
- **Profiles** (agreed): `context_budget_tokens` is an optional key in a profile file; the other seven stay
  required; any other value than a whole number of at least 100,000 is refused. `pr-session` always passes it in a
  profiled run's `pluginConfigs`, the profile's value or 400,000 when absent (whether Claude Code would otherwise
  fall back to the user-scope value isn't documented), so profiles stay separate from user scope. README
  "Separate domains" says so.

### 3. `pr-intake`: "Rotating the session" again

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

### 4. `pr-orchestrator` section 10 and the hand-over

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

### 5. `pr-author` is unchanged

#68's "Long items: compaction, not rotation" stays. The hook never speaks to an author (section 1).

### 6. Documentation

- README: "Long sessions" (`README.md:60`) says authors carry on through compaction and the intake and the
  orchestrator rotate at the drain and rotation levels, told by the hook from the session's transcript, measured
  against the context budget (400,000 tokens by default: 200,000 and 280,000); that it relies on the transcript's
  internal format (checked on 2.1.319–2.1.341) and says so in the session when it can't read it; that a session
  without `--agent` isn't covered (R4); that sessions compacting well before 400,000 tokens (a smaller auto-compact
  window, a 200K model) should set the budget to their window. The hook paragraph (`:14`) names the new hook. The
  requirements lines (`:43`, `:106`) and the orchestrator's environment check (`skills/pr-orchestrator/SKILL.md:38`)
  say Claude Code 2.1.334.
- The plugin is grepped for `compaction first`, `rotat`, `50%`, `70%`, `drain`, `context`; any text that
  contradicts this spec is fixed and listed in the PR description.

### 7. Version

`pr-workflow` 0.14.0, marked "(breaking)" in the changelog: the intake's and orchestrator's compaction-first rule
is removed behaviour (`CLAUDE.md`'s SemVer guidance; below 1.0 the minor bumps).

## Decisions for the owner

| # | Decision | Proposed answer |
|---|---|---|
| R1 | The numbers | **Agreed with a change:** fixed levels, 200,000 tokens (drain) and 280,000 tokens (rotate), changed by one plugin setting (Terms: `context_budget_tokens`, 50% and 70% of it); a line at every 5 points from 50. The window derivation is dropped |
| R2 | The source of the level | The session's transcript: the last main-thread API usage, the same number the status line shows, read by a `PostToolBatch` hook that tells only intake and orchestrator sessions. Not OpenTelemetry (a collector per user), not the Agent SDK (a different way to run sessions), not `/context` (no caller), not the status line ([analysis.md](analysis.md), "Options") |
| R3 | The transcript format risk | Accepted: the format is internal to Claude Code. A role session that can't get a reading is told so once (section 1), the parser is tested on fixture transcripts of the shapes seen, and a compaction still makes the session rotate, so a broken reading costs a late rotation, not a lost one |
| R4 | Sessions without `--agent` | Not covered: a stand-alone intake started without `--agent` has no `agent_type` and gets nothing; it rotates on the owner's word or after a compaction. Any session started with `--agent` (by `pr-session` or the README's plain orchestrator command) is covered |
| R5 | What the intake does at each level | Section 3: 50% → no new review round, finish one-step changes, rotate (a left review goes to the hand-over, no `--handled`); 70% → finish the step in progress and rotate even mid-wake; a compaction → rotate at the next boundary |
| R6 | The hand-overs | The intake: one `Intake hand-over` comment per open PR it holds unpublished state for, read by the successor only as things to re-check, only from the owner's account (section 3); the orchestrator: today's `Orchestrator hand-over` with the list in section 4 |
| R7 | Version | 0.14.0, "(breaking)"; Claude Code 2.1.334 or newer (was 2.1.281): the 400K `auto` default dates from it, and `PostToolBatch` is in every installed version checked (2.1.332–2.1.341) |

## Acceptance criteria

Scripted where noted; skill text checks in `tests/test-skill-text.sh`.

- WHEN `context-level.sh` runs for a `pr-workflow:pr-intake` or `pr-workflow:pr-orchestrator` session (bare names
  too), with no budget option and a fixture transcript whose last main-thread usage sums to 196,000
  tokens, THEN nothing; 208,000, THEN the drain line (208000 tokens, 52% of the 400000-token budget); 212,000, nothing; 220,000, the drain line
  again; 280,000, THEN the rotation line; 296,000 nothing new; 300,000 the line again; after a drop to 80,000 and a
  rise to 200,000, THEN the drain line again; after 288,000 then 244,000, THEN the drain line at once; WITH a
  `compact_boundary` after the last usage, THEN nothing; WITH a newer sidechain entry after the main-thread one,
  THEN the main-thread value counts; WITH the last usage entry 6 MiB before the end, THEN it is still found.
- Budget: WITH `CLAUDE_PLUGIN_OPTION_CONTEXT_BUDGET_TOKENS` 1000000 and 250,000 tokens, THEN nothing (25%); 300000,
  THEN the rotation line (83% of 300000); `abc` or 50000, THEN the default 400,000.
- FOR an author, a subagent (`agent_id`, with or without `agent_type`) or input with no `agent_type`, THEN nothing
  and no file read or written; FOR a role session whose transcript is missing or has no usage entry, THEN nothing at
  its first two batches, the can't-read line at the third, and never again in that session; a reading between
  resets the count; WITHOUT `CLAUDE_PLUGIN_DATA`, THEN nothing (`tests/test-hooks.sh`, fixtures in a temp folder).
  `hooks.json` has the `PostToolBatch` entry naming `context-level.sh`.
- `tests/test-skill-text.sh`: `pr-intake` has "Rotating the session", `50%`, `70%`, `Intake hand-over` and no
  "compaction first"; `pr-orchestrator` section 10 has `50%` and `70%` and the hand-over list, and section 3 step 2
  says `2.1.334`; `pr-author` still has "Long items: compaction, not rotation"; `plugin.json` has
  `context_budget_tokens` (number, 400000, min 100000) and the README Settings table its row.
- WHEN an intake under an orchestrator gets the 50% line, THEN it rotates at its next wake boundary and the
  orchestrator starts a fresh one (manual).
- Profiles: a profile with `context_budget_tokens` 300000 starts and passes it; without it, 400000 is passed; a
  string, 50000, 300000.5, 1e12 or null is refused (`tests/test-pr-session.sh`).
- **Unchanged:** authors' rules; signals; `pr-session` apart from the profile key and its settings; the compaction line; the rotation
  procedures themselves apart from their triggers and the hand-over contents.

## Not verified

- That `agent_type` in hook input is the namespaced name (the transcript's `agentSetting` is, and the hooks docs give
  the plugin-scoped form for plugin subagents; both forms are accepted).
- Whether Claude Code applies an option's `default` when a `pluginConfigs` passed with `--settings` lacks the key
  (not documented); the hook falls back to 400,000 itself, so it doesn't matter for the hook.
- The transcript format beyond 2.1.341: a change shows as the can't-read line.

## Review

**First proposal** (status-line recorder, not agreed). Independent review (`independent-review` 0.4.1, `doc-reviewer`, design template), four rounds on 2026-12-10,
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
- The first proposal (status-line recorder) was not agreed; rounds after it review this version (below).

**This proposal** (transcript reading, after the owner's answer). Six rounds on 2026-12-10, same reviewer and
template; round 1 full, rounds 2–6 delta with a regression check.

- **Round 1 @ `5f7ec1f`**: 1 blocker: the levels were measured against a 200k fallback while current sessions default
  to a 400K auto-compact window (compaction at about 367K) → the window follows Claude Code's documented rules. 4
  should-fix (variable parsing, section references, the minimum version unverified, environment inheritance
  documented) fixed; nits fixed.
- **Rounds 2–5 @ `6eef8ab`, `517e712`, `48df239`, `f6e234a`**: the window rules completed against the docs: the
  percentage override (default 1M, measured at its compaction point, only for 1–100), digit separators and
  exponents, the 200K models matched by "contains", the cases the hook can't see listed in one place and in the
  README, tests pinned to a named fixture model. All fixed.
- **Round 6 @ `48ee28a`**: clean. Its nit (a per-model window saved under another id on Bedrock or Vertex) is added to
  "Not seen by the hook" after the round.
- Not verified: listed under "Not verified" above.

**After the agreement** (R1 changed by the owner): the window derivation, its terms and tests are replaced by the
`context_budget_tokens` setting. The implementation's own review covers this version.

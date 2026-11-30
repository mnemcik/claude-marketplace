---
title: "Analysis — an orchestrator role in the pr-workflow plugin, with a cold start (#17)"
created: 2026-11-30
item: "https://github.com/mnemcik/claude-marketplace/issues/17"
size: full
verdict: needs clarification
---

# Analysis — an orchestrator role in the `pr-workflow` plugin, with a cold start

Line references are to `main` at `acf692a` (`pr-workflow` 0.6.0). "A run" means the orchestrated runs whose findings
are on #17 (2026-11-26..30): one orchestrator session, one long-running intake (rotated by context), and short author
sessions, each in its own terminal window. What those runs used lives outside this repo, in one workspace's notes and
scripts; it is described here in generic terms only.

## Question

`pr-workflow` defines two roles, `pr-author` and `pr-intake`. When several issues move at once, a third job comes up
that no role covers: planning the order, starting one author session per item when it can start, watching them,
noticing stalls, carrying the owner's decisions to GitHub, and keeping the long-running sessions (the intake and the
orchestrator itself) alive by rotating them. Today that job runs from one workspace's notes, briefs and scripts, so it
can't be started anywhere else, and even there it needs hand-maintained briefs that drift from the plugin.

The owner wants to **start the whole process (intake, orchestrator, authors) from nothing, with the instructions in
the plugin itself**. This is treated as a **how** item: the issue's triage (Feature, "a new role") and the owner's
direction in a run (a role skill in this plugin, through this issue) point that way, but that direction isn't
recorded on this issue, so *where* the role lives is still decision 1. The analysis answers six questions: what the
plugin ships, the cold start and rotation, environment assumptions, how owner decisions flow, keeping briefs in step
with the plugin, and the delivery order.

**On evidence from the runs.** Several rules below come from what the owner said during a run (in a session, not on
GitHub). This plugin's own rule is that an owner's decision counts only when it is on the issue. So every such rule is
cited here as *the owner's direction in a run (not on GitHub)* and appears in the Open decisions table for the owner to
confirm on this issue; none is treated as decided.

## Current state (evidence)

### What the plugin has today

- **Two roles and a hook.** `pr-author` (39 lines), `pr-intake` (145 lines), `hooks/pr-guard.sh` (reminder before the
  first `gh` call per repo), `hooks/session-reset.sh`, `bin/pr-watch` (PR snapshot watcher for the intake)
  (`plugins/pr-workflow/`).
- **The orchestrator is referred to, never defined.** `pr-author/SKILL.md:31`: under an orchestrator the author
  reports *"PR open, review clean at `<sha>`"* in its own output; "its channel and format belong to the orchestrator
  role". `pr-intake/SKILL.md:84`: "the coordinating side (the owner, or a session acting for them)" creates and edits a
  release's tracker. `pr-intake/SKILL.md:123`: the coordinating side "(the user, or a coordinating session; see #17)"
  reads the intake's context use "from the session's status bar" and tells the intake where it stands.
- **Rotation rule for the intake only** (`pr-intake/SKILL.md:123-132`): below 50% no rotation; at 50% drain; at 70%
  rotate at the next wake boundary; post in-session owner words first; the fresh session rebuilds from GitHub. Nothing
  covers the orchestrator's own rotation, or who starts the fresh intake.
- **Owner's word** (`pr-intake/SKILL.md:42`): posted under the owner's account, or "Posted for the owner; agreed in
  session." for agreements, or "said in session." on rotation. An instruction relayed from another session isn't
  covered: that is #24 (open, Bug/Medium/S).
- **No cold start.** Nothing in the plugin starts a session, writes a brief, or keeps the machine awake.

### What a run used (outside the plugin)

| Piece | What it does | Plugin-ready? |
|---|---|---|
| Orchestrator brief (~24 lines) | role limits, read-first list, standing go, take-over steps (wait for the predecessor's `DONE`, keep the machine awake, windows, watch, intake check), rotation, open state at hand-over | Half rules (portable), half live state (queue, running tabs) |
| Intake brief (~12 lines) | start the intake fresh: load `pr-intake`, start `pr-watch`, rebuild each PR from GitHub, accept relayed owner instructions on conditions, rotation | Mostly portable; names one workspace's project and paths |
| Common author rules (~8 lines) + six brief shapes | analysis only; spec to proposed agreement; implementation after spec; agreed implementation; spec→agreement→implementation for a deadline; stand-in carry to release | The shapes are portable; the common block restates plugin rules |
| Launcher (2 lines) | `cd <dir>; exec claude --disallowedTools AskUserQuestion -- "$(cat <brief>)"` | Portable |
| Stall watch (~60 lines, bash) | wakes on an author's `DONE`/`READY`/`QUESTION` line, a gone window, a human prompt on screen, a screen+PR stall, a PR left `BEHIND`/`DIRTY` 20 min, activity on `needs-owner` items (by `updatedAt`), a "head ready" comment the intake hasn't answered in 30 min, a session's context crossing 50%/70% | Portable logic, but repo list hard-coded, context read by grepping a **custom status line's** emoji, macOS `date -j` |
| Post-for-owner script (~30 lines) | posts an owner's answer only if nothing non-bot was posted after the comment the owner was shown, and every commit it names is in that comment; then removes `needs-owner` | Portable |

**Evidence for each need**, from the #17 thread and the run's notes:

- **Planning before starting** (findings comment 2026-11-28): rebuild state from the forge, dependency graph with a
  source per edge, name disagreements, waves with triggers, independent review of the plan (3 rounds caught an
  unowned cross-repo step, a release hold that would deadlock, and a stale agreement).
- **Signals**: `READY <tab> <url> @ <sha7>`, `QUESTION <tab> <url>`, `DONE <tab>` lines on the author's screen. A
  plain grep for the marker fired at once because the brief, shown on screen, contains it; the watch matches the
  session's own final line only.
- **Stalls**: a screen-change watch missed two authors idle for over an hour after a merge (one blocked on an
  SSH-agent approval it couldn't answer, one whose PR watch had stopped), because the client keeps redrawing; watching
  the forge for PRs left behind or conflicting caught it (findings, "Where the time went" 2).
- **Machine sleep**: idle-sleep prevention didn't stop lid or forced sleep; every session paused ~11 h (item 3).
- **Owner posts from a stale read** (run notes, 2026-11-29): the orchestrator posted an agreement the owner had given
  hours earlier, after the author had posted a revised proposal and the owner had answered it in the author's window:
  two contradicting agreements on one issue. Fixed in the run by the post-for-owner script, by keying owner items on
  `updatedAt`, and by putting every question only on GitHub.
- **Questions in author windows** (run notes, 2026-11-30): an author asked four spec questions in a dialog in its own
  window; the owner had to switch windows and nothing reached GitHub. The owner's direction in the run (not on
  GitHub): decisions and specs live only on GitHub issues, agents may coordinate directly, and author windows start
  without the question dialog.
- **Relayed decisions**: the owner's direction in an earlier run (2026-11-28, given in the intake session, not on
  GitHub) was that he may decide from the orchestrator session, and that its relayed instruction counts as his word
  when it says he approved that specific action there and names the item exactly (repo and number; for a merge, the
  head SHA). This is #24's gap; the run used it as a local rule, and #24's own triage approval was relayed that way.
  It reverses what #17's findings list under "What held up" for the run before (owner answers "never relayed between
  sessions; the release go typed in the intake's own session"): that run kept every decision on GitHub or in the
  deciding session and worked, at the cost of the owner switching windows. Q4 weighs both.
- **Relays and signals travelled as typed text.** The orchestrator typed relays and notices into other sessions'
  windows (marked "[Sent by the orchestrator …]", a marker any text can carry), and read signals from their screens.
  Text typed into a window can't be told from the owner's own input.
- **Context**: the intake reached 91% after a day of ~10 PRs (item 4); the owner's two needs on 2026-11-29 (watching
  the intake's context; restarting the orchestrator). The run's orchestrator rotated itself on 2026-11-30 by updating
  its own brief by hand, starting a successor window, and wrapping; the successor waited for the `DONE` line.
- **Brief drift**: at this analysis, the run's common author block still says "load `pr-author` (plugin 0.3.0)" while
  0.6.0 is installed, and the intake brief says 0.5.0. A brief that names a version or restates a rule is a second
  copy that goes stale; the run's notes record a run where a brief, written from rules that contradicted the owner's
  decisions, made sessions wait on each other.

### Environment facts (verified 2026-11-30, Claude Code 2.1.332)

- **No hook input carries context use.** Every hook gets `session_id`, `transcript_path`, `cwd`, `hook_event_name`
  (and more); none carries tokens used or the window size. https://code.claude.com/docs/en/hooks.md
- **The status line gets it.** Its JSON has `context_window.used_percentage` (input tokens: `input_tokens +
  cache_creation_input_tokens + cache_read_input_tokens`), `context_window_size`, and may be null early.
  https://code.claude.com/docs/en/statusline.md. A plugin can't ship a status line (no `statusLine` key in the plugin
  manifest). https://code.claude.com/docs/en/plugins/manifest-reference.md
- **The transcript has the same numbers**: each assistant message records its `usage` (checked in a local transcript, 2026-11-30) (the three input fields above).
  So a hook can compute the same percentage from `transcript_path`, given the window size. *Assumption (med): the
  last assistant message's usage equals what the status line reports; the transcript "may lag the turn" (hooks doc).*
  *Assumption (low): the window size can be derived from the `model` that `SessionStart` reports; the hooks doc says
  `model` isn't always included, so a setting (`context_window_tokens`) must be the fallback.* Hooks also fire inside
  subagents (input carries `agent_id`), and after a compaction the usage drops; the plugin's current `SessionStart`
  hook matches only `compact|clear` (`hooks/hooks.json`).
- **Hooks can inject text** into the session (`hookSpecificOutput.additionalContext`) on `SessionStart`,
  `UserPromptSubmit`, `PostToolUse`, `PostToolBatch`, `Stop` and others, capped at 10,000 characters. (hooks doc)
- **Plugin updates** load in the next session, or in a running one after `/reload-plugins`; until then hooks and
  `bin/` stay on the old version's path. https://code.claude.com/docs/en/plugins/cli-reference.md,
  https://code.claude.com/docs/en/plugins/loading.md. *Assumption (med): a skill loaded before the reload stays in the
  conversation as the old text; the session needs to load the skill again to follow the new one.*
- **Variables**: `${CLAUDE_PLUGIN_ROOT}`, `${CLAUDE_PLUGIN_DATA}`, `${user_config.KEY}` are substituted in skill text;
  `bin/` is on the Bash tool's `PATH` (Claude Code only). (manifest reference)
- **Sessions without tmux**: `claude --bg "<prompt>"` starts a background session; `claude agents`, `claude attach`,
  `claude logs`, `claude stop` manage them. https://code.claude.com/docs/en/agent-view.md. The run used tmux
  throughout; background sessions were only tried, not used for a run.
- **Cross-session messaging works between ordinary interactive sessions too** (any local session with an inbox,
  v2.1.224+; not bare mode): `ListAgents` lists them, `SendMessage` delivers, and "Claude Code tells B's Claude that the
  message came from another session, not from you", with the sender's name and a reply address. `notify_when_idle`
  (v2.1.236+) gives one notice when the target next goes idle or exits.
  https://code.claude.com/docs/en/cross-session-messaging.md. So, unlike typed text, a message can't pass for the
  owner's input. Session names are chosen by the sessions, so the mark proves "another session", not which one.
  The run's notes record `SendMessage` reaching a session as a peer message and the one-shot idle notice.
- **Plugin monitors** (`experimental.monitors`, `when: "on-skill-invoke:<skill>"`): a background command for the whole
  session whose output "reaches Claude as notifications"; experimental ("manifest shape may still change"), no
  `user_config` or `CLAUDE_PLUGIN_OPTION_*` for the command, not in `-p` mode.
  https://code.claude.com/docs/en/plugins/manifest-reference.md, https://code.claude.com/docs/en/plugins/components.md
- **Installed version:** `claude plugin list` prints `Version: 0.6.0` per plugin (checked 2026-11-30).
- **`--disallowedTools <name>`** removes a tool from the session's context (CLI reference, permissions doc). It is
  how the run's author windows lose `AskUserQuestion`.
- **Not documented:** whether a skill may start another interactive session through Bash. The run did it (tmux
  `new-window` running `claude`) many times; it is ordinary shell use, but the docs don't promise it.

**Recon checked:** `pr-author`, `pr-intake`, README, hooks and `pr-watch` on `main` (above); #17 body and its five
comments; #5, #6, #8, #2, #22, #23, #24, #27, #29 (open; overlap below); `specs/pr-workflow-gaps/` (analysis and the
PR A / PR B specs: the rotation rule and the author's ready sentence came from there); the run's orchestrator, intake
and author briefs, launcher, stall watch and post-for-owner script, run report and notes (outside this repo);
Claude Code docs (above); the cg framework's `tmux` launcher extension (installed in the owner's workspace: it starts
the workspace's AI session in a tmux server; it doesn't start role sessions or briefs, and this plugin must not
depend on cg, #8); mnemcik/cg-extensions#44 and mnemcik/cg-extensions#45 (open: the whole PR workflow as one cg extension, of which this plugin is the
starting point). External tools: none found that plan forge issues into waves and drive Claude Code sessions; Claude
Code's own agent view manages background sessions but knows nothing of roles, briefs or the forge.

## Validity

| Question | Answer | Evidence |
|---|---|---|
| Does the problem exist? | Yes. No orchestrator role, no cold start, no rotation for anything but the intake, and nothing starts the fresh intake | `pr-intake:123` points to #17; `pr-author:31` leaves the signal's format to it; nothing in `plugins/pr-workflow/` starts a session |
| Is the expected behaviour right? | Yes, with one correction: "the intake can't measure its own context" (`pr-intake:123`) is a fact about the model, not about the plugin. A plugin hook can compute it from the transcript and tell the session itself | hooks doc; status line doc |
| Is it still current? | Yes. PR A and PR B (0.5.0, 0.6.0) closed the neighbouring gaps (#18–#21) and point here; #24 is still open | `CHANGELOG.md`; #24 |
| Is it the right problem? | Partly widened: the issue asks for planning, starting and watching; the owner's later needs add the cold start, rotating both long-running sessions, and keeping briefs in step with the plugin. All are the same role's job | #17 comments 2026-11-29; this session's brief |

**Verdict:** valid (scope as widened above).

## Options

Each question gets one recommendation; alternatives follow where they are credible. The recommendations fit
together as one design, summarised first.

**The design in one paragraph.** A third skill, `pr-workflow:pr-orchestrator`, holds the role's rules, the planning
steps, the brief shapes and the signal grammar. Three new `bin/` scripts do the mechanical parts: `pr-session`
(start a role session in a new window, with the brief and without the question dialog), `pr-flow-watch` (the stall
watch, generalised) and `pr-owner-post` (the post-for-owner check). A small hook records each session's context use
from its transcript and tells the session itself when it crosses 50% and 70%. The owner starts everything by
opening one Claude Code session in tmux and loading `pr-orchestrator`; it starts the intake if none runs, rebuilds
state from GitHub, and plans. The live state (queue, standing go, running items) lives on one **batch tracker issue**
on GitHub, so a successor orchestrator, or a cold start after a reboot, rebuilds it from there. A workspace adds only
its own preamble (its session-start steps), in a file in its repo.

### Q1 — What the plugin ships, and what stays per workspace

#### Recommended — a `pr-orchestrator` skill, brief shapes generated from the plugin, three scripts; the workspace keeps only a preamble

- **What:**
  - **`skills/pr-orchestrator/SKILL.md`**: the role (never authors, reviews, gates, approves, merges or decides for
    the owner; one role per session, as `pr-author:8` and `pr-intake:8`); planning (rebuild from GitHub: Priority,
    types, native links, claim and agreement comments; a dependency graph with a source per edge; disagreements
    between sources named and left to the owner; waves with triggers; an independent review of the plan until
    clean); stop points per item (analysis to decisions, spec to proposed agreement, implementation to merge, and the
    combined deadline shape); the signals (`READY <tab> <url> @ <sha7>`, `QUESTION <tab> <url>`, `DONE <tab>`), sent
    by the author to the orchestrator as a cross-session message (`SendMessage`, the orchestrator's name given in the
    brief) **and** printed as the session's own last line, so a watch that reads screens still sees them where
    messaging is off; the orchestrator also asks for `notify_when_idle` on each author it starts, which covers authors that went
    idle (one-shot, re-armed after each notice; it doesn't fire for a session stuck at a prompt, which the watch's
    screen check covers); watching; owner decisions (Q4); rotation of the intake and of itself (Q2); status block.
  - **Brief shapes** as files under the skill (`skills/pr-orchestrator/briefs/`): `author-*.md` (the stop-point
    shapes), `intake.md`, `orchestrator-successor.md`. They hold only what varies per item (item URL, stop point,
    checkout, overlap) and **point to the skills instead of restating rules** ("load `pr-workflow:pr-author` and follow
    it"). The orchestrator fills them in; it never copies rule text into a brief (Q5).
  - **`bin/pr-session`**: starts a session for a role in a new window with a brief file, `--disallowedTools
    AskUserQuestion` for authors, a window name, and a check for the trust prompt right after start (Q3).
  - **`bin/pr-flow-watch`**: the run's stall watch, with the repo list from the plugin's settings, the context level
    read from the hook's state file (Q2) instead of a status line, and portable date handling. It exits on the first
    event and prints one line naming it; the orchestrator re-arms it after each wake, as the intake does `pr-watch`.
    Like `pr-watch`, it takes a lock, so only one runs per repo set (two orchestrators overlap during a hand-over).
  - **`bin/pr-owner-post`**: the post-for-owner check (Q4), with tests.
  - **`hooks/context-level.sh`** (Q2).
- **Per workspace:** only (a) a **preamble file** in the workspace's repo, at a fixed path the skill names
  (`.claude/pr-workflow/preamble.md`), that every brief starts with: the workspace's own session-start steps
  (project, worktree, what not to edit); and (b) the existing plugin settings. Nothing else; the queue moves to
  GitHub (Q2).
- **Trade-off:** the plugin grows from two roles to three and from one script to four; in exchange a workspace needs
  one optional file, and the role runs anywhere the plugin is installed.
- **Wrong choice when:** the cg extension (cg-extensions#45) is about to replace the plugin; then build it there. It
  isn't (open, no PR), and the plugin is its starting point (#8), so work here carries over.
- **Rabbit holes:** a generic "workflow engine"; brief templating beyond plain placeholders; making the watch a
  daemon. Keep the watch a one-shot that exits on the first event.

#### Alternative — the skill only; scripts and briefs stay per workspace

- **What:** ship the rules and the brief shapes as text in the skill; each workspace keeps its own watch, launcher
  and post script.
- **Trade-off:** smallest change to the plugin; but it doesn't meet the owner's aim (start from nothing anywhere), and
  the scripts are where the run's defects were fixed (the stale-read post, the idle-author miss).
- **Wrong choice when:** the aim is the cold start (it is).
- **Wins instead if** the owner wants the rules first and the scripts after a second workspace has tried them.

#### Alternative — a separate `pr-orchestrator` plugin

- **What:** the same content in its own plugin depending on `pr-workflow`.
- **Trade-off:** keeps `pr-workflow` smaller and lets someone install the two roles without the orchestrator; but the
  signal grammar, the rotation rule and the owner's-word rules are shared with `pr-author`/`pr-intake`, so the two
  plugins would have to move in lockstep, and #8's retirement path becomes two plugins.
- **Wins instead if** other users install `pr-workflow` without wanting sessions started for them.

#### Alternative (for the watch only) — a plugin monitor instead of a re-armed one-shot

- **What:** `pr-flow-watch` declared as an `experimental.monitors` entry with `when: "on-skill-invoke:pr-orchestrator"`,
  so it runs for the whole orchestrator session and each line it prints reaches the session as a notification; no
  re-arming.
- **Trade-off:** removes the re-arm step the run sometimes forgot or doubled; but the shape is experimental, the command
  gets no `user_config` (the script would read the repo list itself), and it can't exit and be restarted per wake the
  way `pr-watch`'s handled-snapshot model works.
- **Wins instead if** monitors leave experimental status; the script can be written so it runs either way (one event
  per line, no exit).

### Q2 — Cold start, rotation of each long-running session, and the successor hand-over

#### Recommended — one entry point (load `pr-orchestrator`), state on a batch tracker issue, a context hook that tells each session its own level

- **Cold start:**
  1. The owner opens Claude Code in a tmux session (any workspace or folder) and runs
     `/pr-workflow:pr-orchestrator` (or asks for it; the skill's description triggers on "start the PR flow").
  2. The skill checks the environment (Q3) and keeps the machine awake.
  3. **Intake:** if no intake runs (no window named `intake`, no `pr-watch` lock held by a live process), it starts one
     with `pr-session intake` and the plugin's `intake.md` brief; the intake rebuilds from GitHub as
     `pr-intake:130` already says.
  4. **State:** it reads the batch tracker (below); if there is none, it plans from the open issues and posts the
     proposed queue as a new tracker issue headed "Proposed queue (waiting on the owner)" with `needs-owner`; the owner
     agrees it in the orchestrator session and the orchestrator posts that with `pr-owner-post` ("Posted for the
     owner; agreed in session."), as for any agreement. If he agrees on the issue himself, the orchestrator confirms
     with him in its session first (his comment is unmarked, Q4 rule 1).
  5. It starts authors as the standing go on the tracker allows, arms `pr-flow-watch`, and reports.

  A restart after a reboot or a crash is the same steps: nothing needed lives only in a dead session.
- **The batch tracker:** one GitHub issue per batch (in a repo the owner names once, as a setting; default the first
  intake repo; it is public wherever the repo is), with the
  queue as a checklist in order, the standing go quoted from the owner ("keep two authors running; start the next
  without asking"), and native links to the items. The orchestrator edits its body (it is the coordinating side; the
  intake never does, as for release trackers, `pr-intake:84`), and posts one comment per state change worth keeping
  (item started in window X at branch Y; item done). This is the same shape as #19's release tracker, and it follows
  the owner's direction that decisions live on GitHub (decision 11). The queue's **contents, order and go are the owner's**, so adding, removing or reordering entries changes only on
  his word (posted as Q4 says). **Ticking an entry is the orchestrator's bookkeeping** under that go: an entry names its
  stop point (for example "analysis to decisions", "implementation to merge"), and the orchestrator ticks it when the
  item reaches that stop point on GitHub (the decisions comment posted, the PR merged), not on the author's `DONE`
  alone. A question an author raised before its stop point keeps the entry open.
- **Context levels, read by the session itself:** a plugin hook (`PostToolBatch` or `UserPromptSubmit`, and
  `SessionStart` on every source for the model) reads the last assistant message's usage from `transcript_path`,
  divides by the window size (from the model where `SessionStart` names it, else the `context_window_tokens` setting;
  without either the hook records tokens only and says nothing), writes `${CLAUDE_PLUGIN_DATA}/context/<session_id>`
  (percentage and time), and, the first time a session crosses 50% and 70%, adds one `additionalContext` line:
  "context at N%: if this session holds the intake or orchestrator role, the rotation rule's drain (or rotate)
  applies". It ignores events from subagents (input with `agent_id`), and resets its "crossed" marks after a
  compaction (usage drops). It runs for every session with the plugin enabled, since a hook can't tell a session's
  role; the line names the roles and costs two short injections per session at most. `pr-intake:123`'s "can't measure its own context;
  the coordinating side tells it" becomes "the hook tells it; the coordinating side is a backup". The orchestrator's
  watch reads the same files for the intake. This removes the dependency on one owner's custom status line.
- **Rotation, the same rule for both** (the rule in `pr-intake:123-128`): below 50% none; at 50% drain; at 70%
  rotate at the next boundary. The orchestrator's drain: start no new author session; finish the current step; its
  boundary is between watch wakes.
- **Successor hand-over:**
  - **Intake:** unchanged in `pr-intake`, plus who starts the fresh one: the orchestrator, on the intake's "safe to
    restart" status block (`pr-intake:130`), with `pr-session intake`. Without an orchestrator, the owner.
  - **Orchestrator:** before rotating, it posts on the batch tracker one comment headed `Orchestrator hand-over`
    with everything only it knows (after stopping its own watch, so the lock is free): running windows and their items, pending `QUESTION`s, owner words given only in its
    session (posted for the owner first, as Q4 says), the watch's pending events. Then it starts its successor with
    `pr-session orchestrator` and the plugin's `orchestrator-successor.md` brief (which names the tracker), wraps, and
    prints `DONE orchestrator` (and messages it). The successor does nothing but wait for that signal: it starts no
    author, no watch and posts nothing until it arrives (the watch's lock backs this up); then it takes the window
    name and runs the cold start's steps 2–5, reading the hand-over comment. No workspace file is edited by hand for
    the hand-over.
- **Trade-off:** one new GitHub issue per batch; the hook adds a small cost to every tool batch of every session where
  the plugin is enabled (one file read, one write).
- **Wrong choice when:** the owner doesn't want the queue public. Every item already has a public issue (the owner's
  rule), so the queue only adds their order.
- **Rabbit holes:** computing exact tokens (the 50%/70% levels have slack; a turn's lag is fine); a tracker that
  mirrors every event (post only what a successor needs); auto-rotating without the boundary rules.

#### Alternative — state stays in the workspace; the watch keeps reading the status bar

- **What:** the queue and standing go stay in a workspace file the orchestrator keeps current; the context level comes
  from the screen, with the status-line pattern as a setting.
- **Trade-off:** no new issue and no hook; but a cold start needs that workspace, the successor depends on a
  hand-edited file (the run did exactly this), and a status line that doesn't show context breaks the rotation.
- **Wins instead if** the owner wants the queue private, or the transcript-based number proves wrong in the spec's
  check (then the status line is the source, and a documented status-line snippet that writes the percentage to the
  same state file is the fallback).

### Q3 — What the plugin assumes about the environment, and what it does where an assumption fails

#### Recommended — require Claude Code, `gh`, `jq`, git; use tmux for windows; detect the rest and degrade, telling the owner

| Assumption | Check | Where it fails |
|---|---|---|
| Claude Code (not claude.ai / Cowork) | already required by `bin/` (README) | n/a |
| `gh` authenticated, `jq` | `gh auth status`, `command -v jq` | stop and tell the owner (as `pr-watch` exit 4) |
| A GitHub forge | the configured repos | other forges out of scope; the cg extension (#45) is where a forge abstraction would go |
| tmux, the orchestrator running inside it | `$TMUX` set | **manual mode:** the orchestrator writes each brief and prints the exact `claude` command for the owner to start in a terminal; signals arrive as messages (or from the forge only, where messaging is off), so the watch keeps its forge checks |
| Cross-session messaging (v2.1.224+; idle notices v2.1.236+) | `ListAgents` finds the started session; `pr-session` starts each session with `--settings '{"crossSessionInbound":"accept"}'` (the default otherwise depends on both sessions' permission modes: a session that bypasses prompts holds incoming messages behind a dialog in its own window, dropped after five minutes; `refuse` drops them with no visible change) | messages carry only signals and notices, never decisions (Q4), so a lost one costs a delay: screen lines and the forge checks back them up; typed text with the input-box check as the last fallback |
| Windows opened in the owner's attached tmux session | `tmux display -p '#S'` from the orchestrator's pane | never `new-session` (windows there are invisible to the owner, a run finding) |
| Trust prompt for a new repository | screen check right after `pr-session` | report to the owner; never answer it |
| Prompts a session can't answer (SSH agent, credential managers, permission dialogs) | the watch's prompt-on-screen check, and PRs left behind | report to the owner; never press keys in a dialog |
| Machine stays awake | macOS: `caffeinate -i -s -w <pid>` (`-s` only on AC; lid must stay open); Linux: `systemd-inhibit` if present | otherwise tell the owner the run pauses when the machine sleeps; after a quiet spell, check the system's sleep log before blaming a session |
| Context level | the plugin's own hook (Q2) | if the hook's file is missing (old session, hook disabled), fall back to asking the owner to read the status bar |
| A session launcher (cg's or other) | none needed | the plugin uses plain tmux and `claude`; a workspace may pass a different start command in its preamble |

- **Trade-off:** tmux is a hard assumption for the full mode; the manual mode keeps the role usable without it.
- **Wrong choice when:** the owner moves to Claude Code's background sessions as the normal way to run agents.
- **Rabbit holes:** supporting several terminal multiplexers; sleep handling beyond a warning; answering prompts
  automatically.

#### Alternative — Claude Code background sessions instead of tmux

- **What:** `claude --bg` per author, `claude agents` / `attach` for the owner, `claude logs` instead of reading
  screens (messaging, recommended above in tmux too, carries over unchanged).
- **Trade-off:** no tmux, documented by Claude Code; but untried in a run, and whether a background session accepts
  `--disallowedTools` isn't stated in the agent-view doc; also untried (a trial of background sessions exists, its busy path untested), and the owner reads
  authors in tmux windows today.
- **Wins instead if** a trial run shows it works end to end; then `pr-session` gains a `--bg` mode and the watch reads
  `claude logs` or messages. The spec should keep `pr-session` as the one place that knows how sessions start, so this
  switch stays local.

### Q4 — How owner decisions flow

#### Recommended — write the owner's rules into the skills, with `pr-owner-post` as the only way to post for the owner; fix #24 in the same change

- **What:**
  - **Decisions and specs only on GitHub issues** (the owner's direction in a run, 2026-11-30, not on GitHub; decision
    11): every item has a public issue before its
    spec; nothing private in the decision text; no private-only decision records. In `pr-orchestrator`, and one line
    in `pr-author` (part 2 already says every hand-over is on the issue or PR, `pr-author:26`).
  - **The owner works from the orchestrator session.** Authors ask on the issue or PR (`needs-owner` + proposed
    answer) and print `QUESTION <tab> <url>`; they never ask in their window: `pr-session` starts authors with
    `--disallowedTools AskUserQuestion`, and `pr-author` says so for sessions an orchestrator started. The orchestrator
    triages the questions with the owner and posts each answer.
  - **Posting for the owner goes through `pr-owner-post` only**: it refuses when, since the owner was shown the
    comment, anything changed on the item: a newer comment from anyone other than the review bots (every agent posts
    under the owner's account, so "who" separates nothing), an **edit** of the shown comment, of any later comment or
    of the issue body (`updated_at`, and the comment's edit history where GitHub keeps one; a proposal revised in place
    adds no comment), or when the answer names a commit the shown comment doesn't; it handles `needs-owner` by four rules (the spec
    settles the mechanics):
    1. **"Answered" means a post for the owner, made with `pr-owner-post`, follows the question**: never "the newest
       comment". Every agent posts under the owner's account, so no check can tell a comment the owner typed on GitHub
       himself from an author's revised proposal. When an unmarked comment follows a question, the orchestrator shows
       it to the owner in its session and asks whether it is his answer; only his yes, posted for him, closes it.
    2. **The label comes off only when no question on the item is still open**, whoever asked it. One label carries
       every party's questions on an item; the intake's are found only through its labelled sweep (`pr-intake:48`;
       `pr-watch` watches PRs only), so removing it while one of them is open would hide it.
    3. **Otherwise the remover is whoever acts on the answer**: the intake for its own items (`pr-intake:65`); for an
       author's question (known from its `QUESTION` signal), the orchestrator, when it posts, since only the author acts
       on it and the author may have ended.
    4. **An answer whose author has ended** (its window gone): the item's queue entry is still open (the question came
       before its stop point, so it isn't ticked; see the batch tracker), so under the owner's standing go the
       orchestrator starts the next author for it, which reads the answer on the issue or PR where it was posted; no
       entry changes.
    The watch records the item's `updatedAt` after the orchestrator's own post and label change, so neither wakes it. The run's script checked new comments only. When the owner's answer arrives long after the question, the orchestrator shows
    the question's time again before posting. *This is a structural check, replacing "re-read first", which failed
    twice in one run.*
  - **Owner decisions reach the intake through GitHub, not through a session (#24):** when the owner approves in the
    orchestrator session something the intake needs (a triage, a deviation, a merge, a release "merge it"), the
    orchestrator posts it on the item with `pr-owner-post`, in the forms `pr-intake` already counts: "Posted for the
    owner; agreed in session." for agreements, "Posted for the owner; said in session." for his other words, and for a
    release go the quoted "merge it" layout with its head (`pr-intake:97`). Most of these already count from any agent
    (`pr-intake:42`: anything posted under the owner's account; agreements "when an agent posted" them). Only the
    release form is limited to a rotating or compacted intake (`pr-intake:94` "No session posts a comment in this form
    except as the posted form", `:97`), so `pr-intake` gains one sentence there: a coordinating session may post it
    too. For a release go the orchestrator shows the owner the head named in the intake's latest hold report on the
    release PR (the head `:94` counts a go at), and collects the go in the layout itself (`merge it`, then one
    `override: <hold>` line per hold), since a free-form "merge it, ignore the hold" overrides nothing. The orchestrator then sends the intake a **notice** (a message: "posted the owner's go on X"), which
    only wakes it; the intake acts on what is on GitHub, after its usual checks. *Why not a relayed instruction:*
    Claude Code's messaging doc says of an incoming message "It can't approve anything: a message from another session
    never counts as your consent"; a rule making such a message the owner's word would contradict what the platform
    tells the receiving model. Typed text is worse: it can't be told from the owner's own input. A post on GitHub is
    what the flow already trusts (`pr-intake:42`, `:97`), it is visible, and `pr-owner-post` refuses a stale one.
  - **Agents coordinate directly** for everything that isn't a decision: notices (a restart, a missed merge, "posted
    the owner's answer on X", "start your next local step"), and signals, as messages. A message carries no approval,
    so anything that needs the owner's go goes through GitHub as above. Typed text only where messaging is off, marked "[Sent by the orchestrator at
    the owner's request, <date> …]", after checking the input box (dimmed text is a suggested prompt, not the
    owner's); never clear it without looking.
  - **Against the earlier run's evidence:** the run before kept every decision in the deciding session or on GitHub,
    and #17 lists that under "What held up". This keeps it: every decision the intake acts on is on GitHub; the change
    is only that the owner types it in one place.
- **Trade-off:** fixes #24 with a smaller rule than the run's local one (no relayed instruction counts; only posts).
  It costs no extra comment: the run's rule also ended in one ("On the owner's go, relayed from the orchestrator
  session."), only after the act instead of before it.
- **Wrong choice when:** the owner doesn't want his merge and release gos as comments on GitHub (in an earlier run he
  said posting merge approvals on GitHub himself made no sense to him; here the orchestrator posts them, he doesn't).
- **Rabbit holes:** a signed channel between sessions (all agents post under one account; the rule rests on the
  orchestrator never deciding for the owner, which `pr-intake:94`'s last sentence already accepts for "merge it").

#### Alternative — a relayed instruction counts as the owner's word (the run's local rule)

- **What:** the intake accepts an instruction from the orchestrator (a message) as the owner's word when it says he
  approved that action in the orchestrator session and names the item (head SHA for a merge), and records it on
  GitHub afterwards.
- **Trade-off:** one step less (no post before the intake acts); but it asks the intake to treat as consent the very
  message the platform says isn't consent, and the record comes after the act.
- **Wins instead if** a trial shows the intake reliably follows the rule over the platform's framing, and the owner
  wants no comment before a merge.

#### Alternative — the owner always types decisions where they are needed

- **What:** no posting for the owner beyond agreements; the owner answers in the intake window or on GitHub himself.
- **Trade-off:** the simplest trust model, and what held up in the earlier run (#17 findings); the owner's later
  direction in a run moved away from it, wanting one place to operate from.
- **Wins instead if** a post for the owner is ever misused.

### Q5 — Keeping briefs in step with the plugin version

#### Recommended — briefs never restate rules or name versions; a version change rotates the long-running sessions

- **What:**
  - Briefs come from the plugin's shapes (Q1), say "load `pr-workflow:<role>`" without a version, and contain only
    item facts, the stop point and the workspace preamble. A rule appears in a brief only as a pointer to its skill.
  - Every role session states the version it loaded (from the skill's base directory, as `pr-intake:76` already does
    for dismissals) in its first status block.
  - **After a plugin update:** new sessions get the new version at start. For the long-running ones, the orchestrator
    compares each session's loaded version (the version in its first status block; for itself, its skill's base
    directory) with the installed one (`claude plugin list`, `Version:` line) on every watch wake; a difference is a **rotation trigger** like 50%: the intake drains and
    rotates (`/reload-plugins` alone is not enough, since the old skill text stays in the conversation; assumption,
    med, to confirm in the spec), and the orchestrator rotates itself the same way. Running authors finish on the
    version they started with, unless the change's changelog says it affects work in flight; then the orchestrator
    tells them (information) to reload and load the skill again.
- **Trade-off:** a rotation after each plugin update costs a fresh intake (cheap: it rebuilds from GitHub); in return
  no session runs on rules that changed under it.
- **Wrong choice when:** updates come several times a day; then batch them (the orchestrator drains first).
- **Rabbit holes:** diffing skill text; per-rule version pins.

#### Alternative — `/reload-plugins` plus loading the skill again, no rotation

- **What:** on an update, the orchestrator types `/reload-plugins` into the intake and asks it to load `pr-intake`
  again.
- **Trade-off:** no restart; but the conversation then holds two versions of the rules, and the hooks and `bin/`
  switch mid-wake.
- **Wins instead if** the spec's check shows a reloaded, re-loaded skill fully replaces the old text in practice.

### Q6 — Order of delivery, and how it relates to #5

#### Recommended — two PRs, both after the open marketplace work that touches the same files

- **PR 1 — the role and the decision flow** (`pr-workflow` minor): `pr-orchestrator` skill with planning, signals,
  stop points, owner decisions, rotation for both roles, cold start steps; the brief shapes and `intake.md` /
  `orchestrator-successor.md`; `bin/pr-session`; `bin/pr-owner-post` with tests; #24's rule in `pr-intake` (the `:94` sentence, and one line at `:65`: the label comes off only when no question on the item is open); the
  `pr-author` lines (no question dialog under an orchestrator; signal grammar pointer). With PR 1 the role runs from
  the plugin; the watch can still be a workspace script.
- **PR 2 — watching and context** (`pr-workflow` minor): `bin/pr-flow-watch` with tests; the context hook and its
  state files; `pr-intake:123` changed to "the hook tells the session; the coordinating side is a backup"; the
  version-change trigger (Q5). With PR 2 a cold start needs nothing from the workspace but its preamble.
- **#5 (one context for all intake work):** independent. Its decided first step (the rotation rule) shipped in 0.5.0;
  its next step is a measurement of where an intake day's context goes. PR 2's context files give that measurement for
  free (per-session percentage over time), so PR 2 should come before #5's per-PR worker; #17 doesn't wait for #5,
  and #5's worker changes nothing here (the orchestrator talks to the intake session, not its workers).
- **Overlap and waits:** marketplace PRs share `.claude-plugin/marketplace.json` and `CHANGELOG.md`, so one at a time.
  Open at this writing: no PRs; #12's implementation (`analysis` plugin, branch pushed, two PRs agreed) and #27's
  plugin PR (private-data check; touches `pr-workflow`'s hooks or skills, so it shares files with PR 2's hook) are
  queued. #29 touches `pr-intake:94` (the "merge it" form) near #24's addition. #22 (`pr-watch` wakes) and #2 (issue
  watching) overlap `pr-flow-watch`'s owner-item checks; if #2 lands first, the watch should use it.
- **Trade-off:** two reviews instead of one, but each is reviewable (PR 1 mostly text; PR 2 mostly scripts with tests).
- **Wrong choice when:** the owner wants the cold start before anything else; then PR 2's hook and watch move into
  PR 1 (one larger PR).

#### Alternative — one PR

- **What:** everything above at once.
- **Trade-off:** one review and one version; but a large PR in this repo took 17 review rounds in a run (findings, "Where
  the time went" 1), and the scripts and the skill text are reviewed with different lenses.
- **Wins instead if** the owner wants one release that does the cold start end to end.

## Hidden constraints

- **Reversibility:** all additive. The context hook only writes state files and adds one line twice per session; it
  can be disabled by removing its entry. The batch tracker is an ordinary issue.
- **Failure mid-operation:** an orchestrator that dies mid-batch loses nothing but its watch state, if the tracker and
  the hand-over comment are kept current; the cold start rebuilds. A `pr-session` that starts a window whose session
  stops at a trust prompt is caught by its own post-start check.
- **Data and compliance:** the batch tracker and every brief that reaches GitHub are public; the workspace preamble
  stays local (it is in the brief, which is only on the owner's machine). Private data in tracker comments is #27's
  check's job once it ships; until then the role's rules repeat "nothing private".
- **Security:** a message from another session is marked as such and never counts as consent (messaging doc);
  typed text is input under the owner's identity. So neither carries a decision: decisions go through GitHub posts
  that `pr-owner-post` checks (Q4); messages and, as a fallback, typed text carry only notices and signals. `--disallowedTools AskUserQuestion` removes a
  dialog, not a permission. The hook reads the session's own transcript only.
- **Performance:** the hook runs on every tool batch in every session with the plugin enabled; reading the last line
  of a JSONL file is cheap, but the spec should measure it. The watch polls `gh` every 2 minutes per check: rate
  limits are far away for a handful of repos.
- **Dependencies:** `independent-review` (plan review); tmux (full mode); Claude Code ≥ the versions that have
  `PostToolBatch` and `additionalContext` on it (spec to pin); `--disallowedTools`.
- **Operations:** the owner must start the first session inside tmux; the machine-awake caveat (lid) stays the
  owner's.
- **Who else is affected:** any user of `pr-workflow`. The new skill loads only on request; the hook runs for
  everyone with the plugin enabled, so its added line must name roles ("if this session holds the intake or
  orchestrator role") and stay silent otherwise. The cg extension (#45) inherits all of it.

## Open decisions

| # | Q | Decision | Recommended answer | Status |
|---|---|---|---|---|
| 1 | Q1 | Where the role lives | A `pr-orchestrator` skill in `pr-workflow` (not a separate plugin) | open |
| 2 | Q1 | What ships with it | Brief shapes under the skill; `bin/pr-session`, `bin/pr-flow-watch`, `bin/pr-owner-post`; a context hook | open |
| 3 | Q1 | What stays per workspace | Only a preamble file at `.claude/pr-workflow/preamble.md` (the workspace's session-start steps) plus the existing settings | open |
| 4 | Q2 | The entry point | One: the owner loads `pr-orchestrator` in a Claude Code session inside tmux; it starts the intake if none runs | open |
| 5 | Q2 | Where the live state lives | One batch tracker issue on GitHub per batch (queue in order, each entry naming its stop point, the owner's standing go quoted, native links); its contents, order and go change only on the owner's word; the orchestrator ticks an entry when the item reaches its stop point on GitHub (bookkeeping under the go; a question before the stop point keeps it open); hand-over comments on it; a new queue is proposed on the tracker and agreed in the orchestrator session, posted for the owner (an agreement he types on the issue himself is confirmed in the session first) | open |
| 5a | Q2 | Which repo holds the tracker | A setting the owner sets once; default the first intake repo (public there) | open |
| 6 | Q2 | How a session learns its context level | A plugin hook computes it from the transcript (window size from the model, else a `context_window_tokens` setting), tells the session itself at 50% and 70%, skips subagent events, resets after compaction, runs for every session with role-worded text; the orchestrator's watch reads the same state; the status bar is a fallback (check against the status line's number in the spec) | open |
| 7 | Q2 | Rotation of the orchestrator | The same 50%/70% rule as the intake; hand-over comment on the tracker, successor started by the old orchestrator from the plugin's successor brief; the successor does nothing until `DONE orchestrator`; `pr-flow-watch` takes a lock | open |
| 8 | Q2 | Who starts the fresh intake | The orchestrator, on the intake's "safe to restart" status block; the owner when no orchestrator runs | open |
| 9 | Q3 | tmux | Required for the full mode; without it a manual mode that prints the start commands; background sessions (`claude --bg`) only after a trial run | open |
| 9a | Q1, Q3 | Channel between sessions | Cross-session messages (`SendMessage`) for signals and notices only, sessions started with `crossSessionInbound: accept`, `notify_when_idle` on each started author; screen lines and typed text as the fallback where messaging is off | open |
| 10 | Q3 | Keeping the machine awake | The skill holds `caffeinate -i -s -w` on macOS (`systemd-inhibit` on Linux where present) and tells the owner the lid/battery caveat; elsewhere a warning | open |
| 11 | Q4 | The owner's GitHub-only rule and no question dialogs (his direction in a run, not yet on GitHub) | Confirm it on this issue; then into `pr-orchestrator` and `pr-author` (part 2); `pr-session` disables `AskUserQuestion` for authors | open |
| 12 | Q4 | Posting for the owner | Only through `bin/pr-owner-post` (refuses on any newer non-bot comment, any edit of the shown comment, a later comment or the issue body since it was shown, or a commit the shown comment doesn't name; handles `needs-owner` by four rules: answered = a `pr-owner-post` post follows the question (an unmarked comment is shown to the owner to confirm); the label comes off only when no question on the item is open; the intake removes its own, the orchestrator an author's; an answer to an ended author is picked up by the next author the standing go starts for the still-open entry) | open |
| 13 | Q4 | #24: how an owner decision given in the orchestrator session reaches the intake (the owner's direction in a run, not on GitHub, was a relayed instruction) | Fixed in PR 1: the orchestrator posts it on the item with `pr-owner-post` in the forms `pr-intake` already counts (release go quoted in the "merge it" layout with its head); `pr-intake:94` accepts the posted release form from a coordinating session (the other forms already count from any agent); a message only wakes the intake. No relayed instruction counts (the messaging doc: a message "never counts as your consent") | open |
| 14 | Q5 | Briefs and versions | Briefs never restate rules or name a version; each role session states its loaded version; a version change rotates the intake and the orchestrator (drain first); authors finish on their version unless the changelog says otherwise | open |
| 15 | Q6 | Delivery | Two PRs: PR 1 role + decision flow + `pr-session` + `pr-owner-post` + #24; PR 2 watch + context hook + version trigger; one marketplace PR at a time, after #12's and #27's PRs as queued | open |
| 16 | Q6 | Relation to #5 | Independent; PR 2's context files are #5's measurement, so PR 2 comes before #5's worker | open |

## Review

**Review 1** — `specs/pr-orchestrator/analysis.md` @ `991b1e8` (content hash `dfe53c1`) · 2026-11-30
- Reviewers: doc-reviewer (builder check, claim check, missed option, hidden constraints, governing rules, public-repo check)
- Tests: n/a (analysis)
- Findings: 0 blocker, 6 should-fix, 1 nit → fixed: cross-session messaging as the channel inside tmux, not only for background sessions (verified in the messaging doc: a message is marked as from another session; Q1, Q3, Q4, decision 9a); rules from the owner's run-time direction tagged as not on GitHub and listed for confirmation, the earlier run's "never relayed" weighed (Question, evidence, Q4, decisions 1, 11, 13); `pr-owner-post` checks edits, not only new comments (decision 12); context hook's window size lowered to an assumption with a setting fallback, subagent events skipped, reset after compaction (decision 6); hand-over lock and a waiting successor (decision 7); plugin monitors named as an alternative (verified: experimental, no `user_config`); nit: full `mnemcik/cg-extensions#NN` references; owner's: none; rejected: none; dropped in validation: none
- Builder questions: 6 → answered by the fixes: relay channel (messages), where the queue is agreed (on the tracker, or posted for the owner), tracker repo (decision 5a), window-size source (setting), installed version (`claude plugin list`, verified); minor (my call): the hook runs for every session with role-worded text, since a hook can't tell a session's role
- Verified true: the `pr-author` / `pr-intake` line citations; #24, #5, #8, #2, #22, #12 states; CHANGELOG 0.5.0/0.6.0; hooks, status line, manifest, loading, CLI and agent-view doc claims; version-bump fit with `CLAUDE.md`; no author-side forbidden step
- Not verified: #29's text (its saved copy was empty); the private run evidence (testimony by design); whether a `--bg` session accepts `--disallowedTools`

**Review 2** — @ `1d4b489` (content hash `4571526`, delta from `dfe53c1`) · 2026-11-30
- Reviewers: doc-reviewer (same lenses, delta)
- Findings: 0 blocker, 2 should-fix, 2 nit → fixed: the relay rule contradicted the messaging doc ("It can't approve anything: a message from another session never counts as your consent", verified), so owner decisions now reach the intake as GitHub posts through `pr-owner-post` and a message only wakes it (Q4 rewritten, the relayed instruction kept as an alternative, decision 13, Security); inbound controls can hold or drop messages (verified: default by permission mode, dialog dropped after five minutes, `refuse` silent), so `pr-session` sets `crossSessionInbound: accept` via `--settings` (verified: takes a JSON string) and messages carry no decisions (Q3 row, decision 9a); nits: `notify_when_idle` covers idle sessions only (one-shot; not a session stuck at a prompt); leftover "the owner's rule" wording and the Security bullet; owner's: none; rejected: none; dropped in validation: none
- Builder questions: 2 → answered: the old orchestrator stops its watch before the hand-over (Q2); the permission mode no longer matters for decisions, and `pr-session` fixes the inbound setting
- Regression check: all round-1 findings resolved (reviewer confirmed each, and the table matches the text)
- Not verified: the run's notes on `SendMessage` (testimony); `claude plugin list` output (checked locally by the author, not by the reviewer)

**Review 3** — @ `78c57dc` (content hash `ded1cff`, delta from `4571526`) · 2026-11-30
- Reviewers: doc-reviewer (same lenses, delta; checked each decision kind against `pr-intake`)
- Findings: 0 blocker, 1 should-fix, 3 nit → fixed: `pr-owner-post` no longer removes `needs-owner` (the intake finds issue answers only through its labelled sweep, `pr-intake:48`, and removes labels itself, `:65`; verified); nits: the new `pr-intake` sentence scoped to the release form (`:94`/`:97`; the other forms already count from any agent, `:42`), the "local step go" is a notice, the trade-off's comment count made consistent; owner's: none; rejected: none; dropped in validation: none
- Builder questions: 2 → answered: a posted release go uses the head from the intake's latest hold report, and the orchestrator collects the go in the `merge it` / `override:` layout
- Regression check: all round-2 findings resolved; every decision kind (triage, deviation, merge with and without `standing_merge`, agreements, release go) fits a posted form, and nothing needs a relayed instruction
- Not verified: docs not re-fetched this round (quotes verified in round 2); whether a message wakes a session waiting on a background `pr-watch`

**Review 4** — @ `f5b059a` (content hash `d48c733`, delta from `ded1cff`) · 2026-11-30
- Reviewers: doc-reviewer (same lenses, delta)
- Findings: 0 blocker, 2 should-fix, 1 nit → fixed: leaving the label to "the author" relied on a duty `pr-author` doesn't have and on a session that may have ended (verified: `pr-author` doesn't mention `needs-owner`), so the orchestrator now removes it on authors' questions when posting and keeps it only on the intake's items; answered items are told from open ones (newest comment after the question is the owner's or a post for him) and the watch ignores its own post's `updatedAt`; nit (the intake's sweep picking up author questions) resolved by the same change; owner's: none; rejected: none; dropped in validation: none
- Builder questions: 2 → answered: who removes the label on an ended author (the orchestrator, at posting); the watch compares `updatedAt` against the last value it saw per item (as the run's watch does)
- Regression check: all round-3 findings resolved
- Not verified: the watch's handling (not yet written)

**Review 5** — @ `dae0fd1` (content hash `f2815fb`, delta from `d48c733`) · 2026-11-30
- Reviewers: doc-reviewer (same lenses, delta)
- Findings: 0 blocker, 3 should-fix, 2 nit → fixed together as four rules in Q4 and decision 12: "answered" means a post for the owner (or the owner's own comment) follows the question, not the newest comment (all agents post under one account); the label comes off only when no question on the item is open (one label, several parties); an answer to an ended author re-queues the item on the batch tracker; nits: the answer may be on a PR, and the watch also ignores its own label change; owner's: none; rejected: none; dropped in validation: none
- Builder questions: none beyond the findings
- Regression check: round-4 findings 1 and 3 resolved; finding 2 completed by rule 1
- Not verified: the watch's handling (not yet written)

**Review 6** — @ `e4e94a3` (content hash `e2e7fef`, delta from `f2815fb`) · 2026-11-30
- Reviewers: doc-reviewer (same lenses, delta)
- Findings: 0 blocker, 2 should-fix, 1 nit → fixed: rule 1 counts only `pr-owner-post` posts as answers, and an unmarked comment is shown to the owner to confirm (one account: no check can tell his own comment from an agent's); rule 4 changes no tracker entry (an entry is ticked only on `DONE`, so the standing go restarts the item); nit: PR 1 adds the matching line at `pr-intake:65`; owner's: none; rejected: none; dropped in validation: none
- Builder questions: none
- Regression check: all round-5 findings resolved, apart from the two fixed here
- Not verified: the watch's handling (not yet written)

**Review 7** — @ `3f63088` (content hash `3d1bd61`, delta from `e2e7fef`) · 2026-11-30
- Reviewers: doc-reviewer (same lenses, delta)
- Findings: 0 blocker, 1 should-fix, 1 nit → fixed: the tick rule is now defined in the batch tracker paragraph (the owner's word governs contents, order and go; ticking is the orchestrator's bookkeeping when the item reaches its named stop point on GitHub, not on `DONE` alone; a question before the stop point keeps the entry open), and rule 4 points to it; nit: a queue the owner agrees on the issue himself is confirmed in the orchestrator session (Q2 step 4); owner's: none; rejected: none; dropped in validation: none
- Builder questions: 1 → answered by the fix (`DONE` doesn't tick an entry; the stop point does)
- Regression check: all round-6 findings resolved
- Not verified: the watch's handling (not yet written)

**Review 8** — @ `17b164d` (content hash `20e372b`, delta from `3d1bd61`) · 2026-11-30
- Reviewers: doc-reviewer (same lenses, delta)
- Findings: 0 blocker, 1 should-fix, 0 nit → fixed: decision 5's row now matches the tick rule and Q2 step 4; owner's: none; rejected: none; dropped in validation: none
- Builder questions: none
- Regression check: both round-7 findings resolved

**Review 9** — @ `6043b2a` (content hash `3f71e42`, delta from `20e372b`) · 2026-11-30 — **clean**
- Reviewers: doc-reviewer (claim check row vs text, governing rules, public-repo check; one pass over the whole decisions table)
- Findings: 0 blocker, 0 should-fix, 0 nit
- Regression check: the round-8 finding resolved; every table row agrees with the text it summarises
- Not verified: the `pr-intake` line citations this round (verified in round 1 and spot-checked in rounds 3–6); earlier review entries describe rules since replaced, kept as history

## Verdict

**needs clarification**: every recommendation waits on the owner's decisions 1–16 (with 5a and 9a). Several rest on
the owner's direction in a run that isn't on GitHub yet (decisions 11 and 13 in particular), and three assumptions
should be checked first in the spec: the transcript-based context number matches the status line's (decision 6), a
skill loaded again after `/reload-plugins` replaces the old text (decision 14), and background sessions accept
`--disallowedTools` (only if decision 9 changes). Nothing is implemented.

## Q→A log

- (none yet)

---
title: "Analysis — pr-workflow: nothing records which sessions belong to a run (#117)"
created: 2026-12-24
item: "https://github.com/mnemcik/claude-marketplace/issues/117"
depth: full
change_size: L
verdict: proceed
---

# Analysis — which sessions belong to a run, and managing them after a restart

Line references are to `main` at `6403e81` (`pr-workflow` 0.22.0), under `plugins/pr-workflow/`.

## Question

After the machine or the tmux server restarts in the middle of a run, the plugin no longer knows which sessions are part
of the run. Resumed sessions that finish stay open, the orchestrator can't tell with certainty that a window is the run's,
and there is no supported way to bring the run's sessions back. The owner does that work by hand.

It is a "how" item. What he wants is settled: the run's sessions are identifiable, and the orchestrator manages them, also
after a restart. A tmux server per run was his idea of one way; the mechanism is decided here.

## Current state (evidence)

**1. What is recorded today, in three places that don't know each other.**

| Where | Holds | Key | After a restart |
|---|---|---|---|
| start folder `sessions/prompts/<window>.XXXXXX/` (`bin/pr-session:464`) | first message (role, window, item, stop, folders) and the launcher with the settings | window name plus a random part | still there, but nothing links it to a running session |
| pane watch `panes/w.XXXXXXXX/target` (`bin/pr-pane-close:146`) | pane ID, process ID, name, role, profile | pane ID + process ID | names a pane and a process that no longer exist |
| the `DONE` gate's record, `sessions/<session id>` in the plugin's data folder (`hooks/done-gate.sh:51`) | start time and folder | Claude Code's session ID | still right |

None of them holds the session ID together with the role, the item and the pane.

**2. The watch can't come back.**

- Its watcher runs under the tmux server (`bin/pr-pane-close:175`) and ends with it.
- `pr-session` creates an author's watch only when it opens the window (`bin/pr-session:498-502`).
- The `DONE` gate runs again in a resumed session and can pass. It then looks for a watch with this pane and this process
  (`hooks/done-gate.sh:178-190`), finds none, and writes nothing. So nothing closes the pane and nothing reports it.

**3. It happened as the issue says.** On the machine concerned, after the restart of 2026-12-23 18:46 UTC, four author
watches from before it have no `closed`, `notice`, `acked` or `superseded` file, and their processes are gone. The four
sessions' transcripts go on after the restart in the same files, so under the same session IDs, and each later ends with
its `DONE` line. In an earlier incident, seven watches got the notice "pane gone" in the same second (2026-12-22 18:36
UTC). So this isn't a single case. The batch tracker recorded both: the terminal had brought the windows back "with a
plain resume, without the start settings", and each hand-over listed the windows that no longer close by themselves
(https://github.com/mnemcik/consigliere/issues/423).

**4. A watch also gives up on a slow session.** After 24 hours without a `DONE` the watcher writes a notice and exits
(`bin/pr-pane-close:191`). A `DONE` that passes later closes nothing.

**5. `list` shows only orchestrator watches** (`bin/pr-pane-close:228`), as the issue says. The rules rebuild the rest
from window names (`skills/pr-orchestrator/SKILL.md:45`, `:109`).

**6. The first orchestrator has no record at all.** Without a profile the owner starts it with a plain `claude --agent …`
command (`skills/pr-orchestrator/SKILL.md:43`), not with `pr-session`.

**7. What Claude Code gives, and doesn't.** From its documentation (read 2026-12-24) and a test of version 2.1.358 (an
empty config folder, a local stand-in for the API, its own tmux server):

| Fact | Source |
|---|---|
| `--session-id <uuid>` sets a new session's ID | [CLI reference](https://code.claude.com/docs/en/cli-reference.md); tested |
| `claude --resume <id>` keeps the session ID and the name | tested |
| `SessionStart` runs on start, resume, `/clear`, compaction and fork, and names which (`source`) | [hooks](https://code.claude.com/docs/en/hooks.md#sessionstart); tested for the first three |
| after a resume without `--agent`, the `SessionStart` input has **no** `agent_type`; the later `Stop` input has it | tested, headless; the missing one also in tmux |
| a hook sees the new pane (`TMUX_PANE`) and the process (`CLAUDE_PID`), and can start a command under the tmux server | tested in tmux |
| `/clear` gives a new session ID in the same process and pane, and keeps the role | tested in tmux |
| `/branch` moves the same process to a copy with a new ID | hooks page (`source: fork`); not tested |
| `--resume <id>` together with `--agent`, `--name`, `--settings` and a message works: the role is there from `SessionStart` on, the settings apply, the message arrives | tested in tmux |
| hooks for one event run in parallel | hooks page |
| a resume does **not** restore `--settings` or `--add-dir` | [sessions](https://code.claude.com/docs/en/sessions.md#flags-to-pass-again-when-you-resume) |

The last row matters most for resuming. `pr-session` puts these into `--settings` (`bin/pr-session:436-457`): accepting
messages from other sessions, the ban on starting role agents as subagents, the working folders, and a profile's options.
The profile's environment variable is in the launcher (`:493`). A session resumed by hand has lost all of it.

A window opened later also takes `CLAUDE_CONFIG_DIR` from tmux, not from the session it continues. The launcher doesn't
set it. For sessions started with `cg` the same problem was solved in cg-extensions#92.

**8. A run already has an identity: its profile.** The code already assumes one orchestrator per profile, or one without
a profile: a new orchestrator watch replaces every older one of that profile (`bin/pr-pane-close:164`). `pr-session` refuses two
profiles that share an intake repo or a tracker. Records are therefore told apart by profile already; no new number is
needed. One gap: two Claude Code config folders without a profile look alike.

**Recon checked:**

- this repo: the scripts, hooks, skills, tests and specs of `pr-workflow`; the parts above;
- the state folders on the machine (read only): point 3;
- the `tmux` extension in cg-extensions: it starts sessions on a tmux server of its own, and has no record of them;
- Claude Code: the table above. `claude agents --json` lists running sessions but knows nothing of roles or items;
- tmux plugins that save and restore sessions: not looked at. They restore windows, not a session's role or settings.

## Related issues

**Searched 2026-12-24:**

- the titles of all open issues and of those closed since 2026-09-25, in claude-marketplace (68 open, 29 closed),
  cg-extensions (49, 22) and consigliere (136, 60);
- the text of all their issues for `pr-session`, `pr-pane-close`, "pane watch", "restart", "resume", "tmux",
  "orchestrator window", "session id", "run-shell" and "DONE gate";
- the links in the item and in the issues below.

No other tracker was searched.

| Issue | What they have in common | What happens to it |
|---|---|---|
| https://github.com/mnemcik/claude-marketplace/issues/98 (open) | nits in the pane watch, its `list` and its `wait` | **partly solved here:** the points about `list`, `wait` and a failed close are settled in the code that replaces them. The time-limit race, the Linux test and the start-folder points stay |
| https://github.com/mnemcik/claude-marketplace/issues/79 (open) | one point: the state folder gets no owner or mode check | **that point is solved here**, because the record lives there. The rest stays |
| https://github.com/mnemcik/claude-marketplace/issues/55 (open) | its PR 2 ([agreed](https://github.com/mnemcik/claude-marketplace/issues/55#issuecomment-8048086563)) finds a run's sessions by start folder and window name, and says this item can replace that | stays its own and can go first. This item then replaces that one rule with the record |
| https://github.com/mnemcik/claude-marketplace/issues/58 (open) | the orchestrator doesn't notice ended sessions, and writes to sessions that have ended | stays its own. The record tells it which sessions exist and which run; noticing a stalled one stays there |
| https://github.com/mnemcik/claude-marketplace/issues/114 (open) | the owner's view after the old orchestrator's pane closes | stays its own. The place that closes the pane moves (below), so the fix belongs in the new place |
| https://github.com/mnemcik/claude-marketplace/issues/94 (open) | a window next to the run that nobody closes | stays its own. That session has no role, so it gets no record and this item never closes it |
| https://github.com/mnemcik/claude-marketplace/issues/102 (open) | an ordinary session acting as orchestrator | stays its own. It gets no record either, which makes the case detectable |
| https://github.com/mnemcik/claude-marketplace/issues/99 (open) | which plugin version a session runs | stays its own. The record holds the version; telling somebody is that item |
| https://github.com/mnemcik/claude-marketplace/issues/57 (open) | a pause has to reach every session, and end again | stays its own; it can use the list and the resume command |
| https://github.com/mnemcik/claude-marketplace/issues/67 (open) | what an item leaves behind | stays its own. The record names the checkout and the branch |
| https://github.com/mnemcik/claude-marketplace/issues/77 (open) | where a run's state is kept | stays its own. The queue isn't in the record, so nothing here depends on the tracker |
| https://github.com/mnemcik/consigliere/issues/456 (open) | sessions will start with an identity of their own | stays its own. `--resume` goes through the start code, so it gets the identity a start gets; a resume by hand doesn't, and is reported (criterion 21). Its step 2 plans two pull requests in the same start code ("Order" below) |
| https://github.com/mnemcik/consigliere/issues/423 (open) | the running batch's tracker; its hand-overs carry by hand which windows run and which have no watch | stays as it is. Hand-overs no longer need those lists |
| https://github.com/mnemcik/cg-extensions/issues/92 (closed) | the config folder of a window opened later | history that limits the design: the launcher sets it, not tmux |
| https://github.com/mnemcik/cg-extensions/issues/93 (open) | finished sessions stay open on the shared tmux server | stays its own; it covers sessions outside the PR flow |
| https://github.com/mnemcik/cg-extensions/issues/106 (open) | opening a session in the right window, with the right settings | stays its own; for sessions outside the PR flow |
| https://github.com/mnemcik/consigliere/issues/417, https://github.com/mnemcik/consigliere/issues/232 (open) | a record per session, and whether its process still runs | stay their own. That record belongs to a cg workspace; the plugin also runs without cg |
| https://github.com/mnemcik/cg-extensions/issues/45 (open) | the whole flow as an extension | stays its own; the record moves there with the rest |
| https://github.com/mnemcik/claude-marketplace/issues/65 (closed) | added the watches and the gate | history that limits the design: a pane closes only on a passed gate, by a script and not from an agent's memory. Both stay |
| https://github.com/mnemcik/claude-marketplace/issues/74 (closed) | profiles | history that limits the design: one run per profile |

**Looked at, left out:** claude-marketplace#81 and #88 (when a session rotates), #83 (a missing second checkout), #89 and
cg-extensions#97 (cost), #101 (a refused merge), #6 (two roles in one session), cg-extensions#119 (keeping a cache warm),
consigliere#205, #275 and #418 (a session's last message, its follow-up and its length).

## Validity

| Question | Answer | Evidence |
|---|---|---|
| Does the problem exist? | yes | points 1–3 |
| Is the expected behaviour right? | yes | an author's pane is meant to close by itself after its `DONE` (`skills/pr-orchestrator/SKILL.md:93`); after a restart it can't |
| Is it still current? | yes | the code on `main`; no other item covers it |
| Is it the right problem? | yes, and wider than a missing watch | a new watch alone would close the panes, but a resumed session would still lack its settings (point 7) |

**Verdict:** valid

## Options

### Recommended — A: one record per session, found by its session ID

**What.**

1. **One record per session.** The start folder that `pr-session` already makes becomes the record. It holds:
   - **the start**, written once by `pr-session`: session ID (chosen there, passed as `--session-id`), name, role, profile,
     Claude Code config folder, item, stop, folders;
   - **where it runs**, written only by the plugin's hooks inside the session itself: tmux server, pane, process and its start time, plugin
     version. Until the hook has run (a trust prompt, for example) the record says "starting";
   - **how it ended**: today's watch files (`done`, `done-unverified`, `closed`, `notice`), and for an orchestrator its
     successor's name once there is one.

   The `DONE` gate's start time moves in too, so it survives a `/clear`. Each file has one writer and is replaced in one
   step. `panes/` and the gate's own `sessions/` files go away.
2. **The session keeps its record current itself.** The `SessionStart` hook finds the record by session ID, and writes the
   new place on a start or a resume, by hand too. After `/clear` or `/branch` the ID is new, but the process is the same: the
   record follows the process and takes the new ID. A copy in another process gets no record. A resume clears an old
   `notice` or refused `DONE`.
   A role session without a record gets one at the first hook that sees its role: the first orchestrator at its start, a
   session from before the update at its first tool call or stop. Two kinds never get one: a copy in another process, which
   the hook marks as a copy when it starts (`source: fork`), and a session started with another `--state-dir`, which its launcher
   marks.
3. **The gate closes the pane.** When a `DONE` passes, the hook writes `done` and starts one short command under the tmux
   server. That command waits 15 seconds, so other hooks can finish, checks that the pane still runs this process, closes
   it, and then writes `closed`. An author always closes this way, an orchestrator only when its record names a successor.
   No watcher has to stay alive in between. If `done` stands without `closed` after a minute, the notice hook starts the
   command again, and tells the orchestrator when that fails too.
   "Gone", "refused for 15 minutes" and "no `DONE` in 24 hours" are worked out from the open records by that same hook
   (today `hooks/pane-notices.sh`), at most every 15 seconds.
4. **`pr-sessions`, a new command** that replaces `pr-pane-close`:
   - `list`: the run's open sessions with role, item, stop, pane, and whether each one runs; `--all` adds finished ones;
   - `wait <name>`: what a successor runs on its predecessor. The outcomes stay as today: closed, refused or not closed,
     gone, 24 hours over;
   - `cancel`: the predecessor takes a rotation back, or the successor goes on after the owner's word (today's `ack`);
   - `close <name>`: closes a session's pane, or only ends the record when the session no longer runs. It refuses a name
     without an open record and the caller's own, and never touches a pane that runs something else. Without a passed `DONE` it also asks for `--owner-agreed`; that he did agree is a rule
     for the orchestrator, which no script can check.
5. **`pr-session --resume <name>`** opens a window that continues the session with everything a start gives it: role,
   settings, folders, profile, config folder. It builds them again from the recorded values with the checks of a new start,
   and never runs the stored launcher. It refuses a session that is starting, runs, or has finished. The session gets one
   message: it was resumed, who the orchestrator is now, and to check GitHub and git first, as after a compaction.
6. **The orchestrator's rules:** at a cold start it reads `pr-sessions list` instead of window names, resumes the authors
   that were cut off, and starts a fresh intake.

**The run** is all records with the same profile and the same config folder. A window without a record is never the run's,
whatever its name.

**Names and lifetime.** A record is open until its session has closed, somebody ends it with `close`, or a new start
replaces it. A new start replaces the records of sessions that no longer run and that have the same name (a fresh
`intake`), the same item (a continuation under a new window name), or the orchestrator role (a new orchestrator). So a
session that was replaced is never resumed beside its replacement. `pr-session` refuses a name whose session still runs, so
a name selects at most one open record. Finished records are deleted after 30 days.

**Without tmux**, the printed command carries the session ID too, so there is a record. It has no pane: `list` shows it,
`close` refuses it while it runs. **The first orchestrator's** record has no start values, so `--resume` refuses it and the owner uses
his start command again.

- **Trade-off:** it touches most of the plugin's session code at once, and that code was only recently settled. In return,
  three places become one, and the background watcher goes away instead of getting a supervisor.
- **Wrong choice when:** restarts in the middle of a run were rare and the flow was about to be replaced.
- **Rabbit holes:**
  - bringing back the owner's window layout. Resumed sessions open as new windows, that's all;
  - resuming without the owner's orchestrator. Something has to run first; he starts that one himself;
  - sessions outside the PR flow. They get no record.

### Alternative — B: a tmux server per run

- **What:** the run's sessions live on a server of their own (`tmux -L pr-<name>`). What is on it belongs to the run.
- **Trade-off:** easy to see, and the whole run can be closed at once. But the server ends with the machine, and that is
  the case this item is about. Afterwards a session may be resumed on any server. Roles, items and settings would still
  need a record. The owner would also have to attach to a second server, and his own tmux setup wouldn't apply to it by
  itself.
- **Wrong choice when:** the run has to survive a restart.
- **Rabbit holes:** key bindings, terminal tabs and status line for the second server; moving him between the two.
- **Wins instead if:** he mainly wants the run's windows apart from his own ones. It can be added to A later, as a place to
  open windows, without changing the record.

### Alternative — C: keep the watcher and bring it back (runner-up)

- **What:** the session ID goes into the watch and the start folder; the `SessionStart` hook starts a new watcher when a
  known session is resumed; `list` shows authors too. With `pr-session --resume` added, it covers most of what the issue
  asks.
- **Trade-off:** less change to code that works (M without `--resume`, close to L with it). But a session's state stays in
  three places, which is how this gap arose. And closing still depends on a background process that has to live as long as
  the session: it also ends after 24 hours today (point 4), and nothing notices when it dies.
- **Wrong choice when:** the record is meant to be the one source for #55, #58 and others.
- **Rabbit holes:** noticing that a watcher died, and restarting it.
- **Wins instead if:** the flow moves into the cg extension (cg-extensions#45) soon, so that only the tabs are worth fixing
  here.

**Doing nothing** costs the owner a round of closing and resuming by hand after every restart: twice in two days here.

## Acceptance criteria

**The record**

1. WHEN `pr-session` starts an author, an intake or an orchestrator, THEN one record holds its session ID, role, name,
   profile, item, stop, folders, tmux server, pane and process.
2. WHEN the owner starts the first orchestrator with the README's command, THEN it has a record too.
3. WHEN a recorded session is resumed with plain `claude --resume <id>` on another tmux server, THEN its record names the
   new server, pane and process, although the hook's input carries no role.
4. WHEN a recorded session runs `/clear` or `/branch`, THEN the same record holds the new session ID, and the gate's start
   time is unchanged.
5. WHEN a copy of a recorded session is started in another process (`--fork-session`), THEN the copy gets no record, also not
   at a later tool call or stop, and the original's is unchanged.
6. WHEN an ordinary session runs next to the run, also in a window named like a role session, THEN `pr-sessions list`
   doesn't show it, and `close` refuses it.
7. WHEN two profiles run on one machine, THEN each `list` shows only its own sessions.
8. WHEN a new `intake` starts after an old one ended, or a continuation starts under a new name for the item of an author
   that was cut off, THEN `list` shows only the new one.

**Closing**

9. WHEN an author's `DONE` passes the gate, THEN its pane closes: after a normal start, after a resume by hand, and
   more than 24 hours after its start. (With a profile, a resume by hand loses the profile's `end_check`, so its `DONE` may
   not pass; that session needs `--resume`.)
10. WHEN the gate refuses the `DONE`, THEN the pane stays open, and after 15 minutes the orchestrator is told once.
11. WHEN a session's process ends without a passed `DONE`, THEN the orchestrator is told once, also when the whole tmux
    server ended.
12. WHEN a pane ID or process ID was used again by something else, THEN nothing closes it.
13. WHEN closing a pane fails, THEN the record doesn't say `closed`, it is tried once more, and then the orchestrator is told.
14. WHEN `close` is run on a session of the run without a passed `DONE`, THEN it refuses without `--owner-agreed` and closes
    the pane with it. It always refuses the caller's own pane. WHEN that session no longer runs, THEN only its record
    ends, under the same condition.

**Rotation**

15. WHEN an orchestrator has started a successor and its `DONE` passes, THEN its pane closes, and the successor's `wait`
    ends with "closed" only after that.
16. WHEN an orchestrator without a successor passes its `DONE`, THEN its pane stays open, as today.
17. WHEN the predecessor's `DONE` is refused for 15 minutes, or its process ends first, THEN `wait` ends with that outcome,
    and the successor starts nothing.
18. WHEN the predecessor cancels the rotation, THEN `wait` ends and the predecessor's pane isn't closed.

**Resuming**

19. WHEN `pr-session --resume <name>` runs for a session that was cut off, THEN a window opens with the same session ID,
    role, name, folders, settings, profile and config folder as its first start, also when tmux has another config folder,
    and its pane closes after its `DONE`.
20. WHEN that session is starting, still runs, has passed its `DONE`, was replaced, or one of its folders is gone, or WHEN a recorded value
    is one a start refuses (the home folder as a working folder, another profile), THEN `--resume` refuses and says why.
    The stored launcher is never run.
21. WHEN a session was resumed by hand without its settings, THEN it and the orchestrator are told, with the command that
    brings them back.
22. WHEN the machine restarts in the middle of a run and the owner starts the orchestrator, THEN it gets one list of the
    sessions that were cut off, the authors among them run again and signal to it, and a fresh intake runs (a manual check,
    with throwaway sessions on their own tmux server).

**Unchanged:** what the gate checks; a pane closes only after a passed gate, on the owner's word, or for an intake after
its `DONE` (which the gate doesn't check, and the orchestrator closes); manual mode; the start folder still holds the first
message, which #55's script reads.

**Change size:** L: the record, the hooks, two commands, the orchestrator's rules and most of the session tests; confirmed.

## Hidden constraints

- **Order.** Two pull requests: first the record, closing, rotation and `pr-sessions` (criteria 1–18), which ends the open
  tabs; then resuming (19–22). #55's PR 2 can merge before, between or after them. consigliere#456's step 2 changes the same
  start code, so the two items run one after the other, not at once.
- **Version.** Each is a minor version. The first is marked "(breaking)", because `pr-pane-close` goes away.
- **Updating.** Sessions that run during the update keep the old hooks and their old watch. Update between runs. For
  one version, the new notice hook also reads what is left in `panes/`.
- **Security.** A session can write the state folder; the README already names that limit. So a record is only data: every
  value is checked when read, nothing in it is executed, and `--resume` applies the checks of a new start. The folder must
  be the user's own and closed to others.
- **Two sessions on one conversation.** Claude Code lets the same session be resumed twice at once, and both then write to
  one transcript. `--resume` refuses while the recorded process runs.
- **Process IDs** repeat after a restart. The record also holds the process's start time.
- **Cost.** A resumed session sends its whole context again. An author far into its work can be expensive to bring back;
  the alternative is a continuation from its pushed branch, which the rules already have
  (`skills/pr-orchestrator/SKILL.md:97`).
- **A prompt at the resume** ("Resume this conversation?") stops the session until the owner answers. `--resume` reports it
  like a trust prompt.
- **`--state-dir`** points `pr-session` at another folder, where the hook can't look. Such a session has no managed
  record, as today.
- **Reversible:** going back to the older version leaves unused files. Sessions started in between keep working, without
  automatic closing.
- **Not verified:** `/branch`; the resume prompt's text on screen; Linux (the tests ran on macOS).

## Open decisions

| # | Decision | Recommended answer | Status |
|---|---|---|---|
| 1 | Which option | A: one record per session. No tmux server per run | open |
| 2 | After a restart, does the orchestrator resume the authors that were cut off without asking? | Yes, those whose queue entry isn't finished; it says which. Your standing go already covers that work | open |
| 3 | Is a cut-off intake resumed too? | No, a fresh one starts. Its state is on GitHub, and it rotates often anyway | open |
| 4 | May the orchestrator close a session that hasn't passed its `DONE`? | Only on your word, with `pr-sessions close --owner-agreed`, so you never have to do it by hand. After an intake's `DONE` it closes the window without asking, as today | open |
| 5 | One pull request or two | Two: closing first, then resuming | open |

## Review

**Review 1**: `specs/gh-117-run-sessions/analysis.md` @ content hash `ba4ac1c24177c341bee210b9f71d07e7c5235a0c` · 2026-12-24
- Reviewer: doc-reviewer (builder check, claim check, missed option, hidden constraints, governing rules, acceptance
  criteria, related issues)
- Tests: not run: a document
- Findings: 1 blocker, 10 should-fix, 4 nits → all fixed: the successor's wait and its cancelling; `/clear` and `/branch`;
  names and lifetime of records; the tmux server and the config folder; the full resume tested; sessions without a record;
  one writer per file; the order of closing; missing criteria; cg-extensions#92 and consigliere#423; the four nits.
  Owner's: none. Rejected: none
- Builder questions: 8, all answered in the text
- Verified true: the cited code, the tmux test's log, the documentation on resuming, what #55's PR 2 says
- Not verified: the incident's counts and times and the headless test (only the author saw them); Linux

**Review 2**: same file @ content hash `d14a1d206770c511d97bcb44990a2ca1a6043e24` · 2026-12-24
- Reviewer: doc-reviewer (same lenses, on what changed)
- Tests: not run: a document
- Findings: 0 blocker, 3 should-fix, 2 nits → all fixed: a replaced session's record ends; copies never get a record; what a
  profile loses on a resume by hand; the reason for the order with consigliere#456; which pull request a criterion belongs
  to. Owner's: none. Rejected: none
- Builder questions: 2, both answered in the text
- Verified true: both tmux test logs; `/branch` stays in its process (documentation); the quotes from consigliere#423
- Not verified: `/branch` in practice; Linux; the incident's transcripts and state folders

**Review 3**: same file @ content hash `a46f050fe503000c61aa7b9d2b96f3712e7221d2` · 2026-12-24 · clean
- Reviewer: doc-reviewer (same lenses, on what changed)
- Tests: not run: a document
- Findings: 0 blocker, 0 should-fix, 3 nits → all fixed after the round: a clause moved from criterion 8 to 20, `close`
  without tmux, how a `--state-dir` session is recognised
- Builder questions: 1 minor (author's call: ending the record of a session without a passed `DONE` also needs
  `--owner-agreed`)
- Verified true: which copies are `source: fork`; a profile's `end_check` comes only through the settings
- Not verified: `/branch` and `--fork-session` in practice; what consigliere#456's step 2 changes in `pr-session`

## Verdict

proceed: the problem is real and still current, no assumption is left that could change the recommendation, and the last
review round was clean. The five decisions above are the owner's.

## Q→A log

- none yet

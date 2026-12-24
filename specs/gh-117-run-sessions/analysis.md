---
title: "Analysis — pr-workflow: nothing records which sessions belong to a run (#117)"
created: 2026-12-24
item: "https://github.com/mnemcik/claude-marketplace/issues/117"
depth: full
change_size: L
verdict: pending review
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
UTC). So this isn't a single case.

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
| a resume does **not** restore `--settings` or `--add-dir` | [sessions](https://code.claude.com/docs/en/sessions.md#flags-to-pass-again-when-you-resume) |

The last row matters most for resuming. `pr-session` puts these into `--settings` (`bin/pr-session:436-457`): accepting
messages from other sessions, the ban on starting role agents as subagents, the working folders, and a profile's options.
The profile's environment variable is in the launcher (`:493`). A session resumed by hand has lost all of it.

**8. A run already has an identity: its profile.** At most one orchestrator is meant to run per profile, or without one
(`skills/pr-orchestrator/SKILL.md:44-45`, and the watch's own matching, `bin/pr-pane-close:164`). `pr-session` refuses two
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
| https://github.com/mnemcik/claude-marketplace/issues/98 (open) | nits in the pane watch and its `list` | **partly solved here:** the points about `list`, `wait` and a failed close go away with the code they are about. The time-limit race, the Linux test and the start-folder points stay |
| https://github.com/mnemcik/claude-marketplace/issues/79 (open) | one point: the state folder gets no owner or mode check | **that point is solved here**, because the record lives there. The rest stays |
| https://github.com/mnemcik/claude-marketplace/issues/55 (open) | its proposed PR 2 finds a run's sessions by start folder and window name, and says this item can replace that | stays its own and can go first. This item then replaces that one rule with the record |
| https://github.com/mnemcik/claude-marketplace/issues/58 (open) | the orchestrator doesn't notice ended sessions, and writes to sessions that have ended | stays its own. The record tells it which sessions exist and which run; noticing a stalled one stays there |
| https://github.com/mnemcik/claude-marketplace/issues/114 (open) | the owner's view after the old orchestrator's pane closes | stays its own. The place that closes the pane moves (below), so the fix belongs in the new place |
| https://github.com/mnemcik/claude-marketplace/issues/94 (open) | a window next to the run that nobody closes | stays its own. That session has no role, so it gets no record and this item never closes it |
| https://github.com/mnemcik/claude-marketplace/issues/102 (open) | an ordinary session acting as orchestrator | stays its own. It gets no record either, which makes the case detectable |
| https://github.com/mnemcik/claude-marketplace/issues/99 (open) | which plugin version a session runs | stays its own. The record holds the version; telling somebody is that item |
| https://github.com/mnemcik/claude-marketplace/issues/57 (open) | a pause has to reach every session, and end again | stays its own; it can use the list and the resume command |
| https://github.com/mnemcik/claude-marketplace/issues/67 (open) | what an item leaves behind | stays its own. The record names the checkout and the branch |
| https://github.com/mnemcik/claude-marketplace/issues/77 (open) | where a run's state is kept | stays its own. The queue isn't in the record, so nothing here depends on the tracker |
| https://github.com/mnemcik/consigliere/issues/456 (open) | sessions will start with an identity of their own | stays its own. A resume goes through the same start code, so it gets the identity a start gets |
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

1. **One record per session.** The start folder that `pr-session` already makes becomes the record. It gains the session
   ID (chosen by `pr-session`, passed as `--session-id`), the profile, the Claude Code config folder and the plugin
   version. Its live part holds the pane, the process and the process's start time. The files of today's watch (`done`,
   `closed`, `notice` and so on) move into it, and `panes/` goes away.
2. **The session keeps its record current itself.** The `SessionStart` hook finds the record by session ID and writes the
   new pane and process, on a start, a resume and a `/clear`. A resume by hand is covered too. A role session without a
   record (the first orchestrator) gets one there.
3. **The gate closes the pane.** When an author's `DONE` passes, the hook itself starts the short command that closes its
   own pane, after checking that the pane still runs this process. No watcher has to be alive, so none can be lost.
   A rotated orchestrator closes the same way, once its successor has been started. "Gone", "refused for 15 minutes" and
   "no `DONE` in 24 hours" are worked out from the record by the hook that already tells the orchestrator
   (`hooks/pane-notices.sh`).
4. **`pr-sessions`, a new command**, for the orchestrator:
   - `list`: every session of this run with its role, item, stop, pane, and whether it runs;
   - `close <name>`: closes a session's pane. It refuses a name without a record, a pane that no longer runs that session,
     and the orchestrator's own.
5. **`pr-session --resume <name>`** opens a window that continues the session with everything a start gives it: role,
   settings, folders, profile. It builds them again from the recorded values with the checks of a new start, and never
   runs the stored launcher. It refuses a session that still runs or has finished. The session gets one message: it was
   resumed, who the orchestrator is now, and to check GitHub and git first, as after a compaction.
6. **The orchestrator's rules:** at a cold start it reads `pr-sessions list` instead of window names, resumes the authors
   that were cut off, and starts a fresh intake.

**The run** is all records with the same profile and the same config folder. A window without a record is never the run's,
whatever its name.

- **Trade-off:** it touches most of the plugin's session code at once, and that code was only recently settled. In return,
  three records become one, and the background watcher goes away instead of getting a supervisor.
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

### Alternative — C: only bring the watch back (runner-up)

- **What:** add the session ID to the watch; the `SessionStart` hook makes a new watch when a known session is resumed.
  `list` shows authors too.
- **Trade-off:** small (size M), and finished tabs close again. But a session resumed by hand still accepts no messages
  and lacks its folders and its profile, there is still no way to resume a run, and the state stays in three places.
- **Wrong choice when:** the orchestrator is to manage the sessions, as the issue asks.
- **Rabbit holes:** noticing that a watcher died, and restarting it.
- **Wins instead if:** the flow moves into the cg extension (cg-extensions#45) soon, so that only the tabs are worth fixing
  here.

**Doing nothing** costs the owner a round of closing and resuming by hand after every restart: twice in two days here.

## Acceptance criteria

**The record**

1. WHEN `pr-session` starts an author, an intake or an orchestrator, THEN one record holds its session ID, role, name,
   profile, item, stop, folders, pane and process.
2. WHEN the owner starts the first orchestrator with the README's command, THEN it has a record too.
3. WHEN a recorded session is resumed with plain `claude --resume <id>` on a new tmux server, THEN its record names the new
   pane and process, although the hook's input carries no role.
4. WHEN a recorded session runs `/clear`, THEN its record holds the new session ID and stays the same record.
5. WHEN a copy of a recorded session is started with `--fork-session`, THEN the copy gets no record and the original's is
   unchanged.
6. WHEN an ordinary session runs next to the run, also in a window named like a role session, THEN `pr-sessions list`
   doesn't show it as the run's, and `close` refuses it.
7. WHEN two profiles run on one machine, THEN each `list` shows only its own sessions.

**Closing**

8. WHEN an author's `DONE` passes the gate, THEN its pane closes: after a normal start, after a resume by hand, after
   `--resume`, and more than 24 hours after its start.
9. WHEN the gate refuses the `DONE`, THEN the pane stays open, and after 15 minutes the orchestrator is told once.
10. WHEN a session's process ends without a passed `DONE`, THEN the orchestrator is told once, also when the whole tmux
    server ended.
11. WHEN a pane ID or process ID was used again by something else, THEN nothing closes it.
12. WHEN closing a pane fails, THEN the record doesn't say `closed`, and the orchestrator is told.

**Resuming**

13. WHEN `pr-session --resume <name>` runs for a session that was cut off, THEN a window opens with the same session ID,
    role, name, folders, settings and profile as its first start.
14. WHEN that session still runs, has passed its `DONE`, or one of its folders is gone, THEN `--resume` refuses and says
    why.
15. WHEN a recorded value was changed to one a start refuses (the home folder as a working folder, another profile), THEN
    `--resume` refuses it. The stored launcher is never run.
16. WHEN a session was resumed by hand without its settings, THEN it and the orchestrator are told, with the command that
    brings them back.
17. WHEN the machine restarts in the middle of a run and the owner starts the orchestrator, THEN the authors that were cut
    off run again and signal to it, and a fresh intake runs (a manual check, with throwaway sessions on their own tmux
    server).

**Unchanged:** what the gate checks; a successor waits until its predecessor's pane has closed; a pane closes only after a
passed gate or on the owner's word; manual mode without tmux; the start folder still holds the first message, which #55's
script reads.

**Change size:** L: the record, the hooks, two commands, the orchestrator's rules and most of the session tests; confirmed.

## Hidden constraints

- **Order.** Two pull requests: first the record, closing and `pr-sessions` (criteria 1–12), which ends the open tabs; then
  resuming (13–17). #55's PR 2 can merge before, between or after them.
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
- **Not verified:** the resume prompt's text on screen; Linux (the test ran on macOS).

## Open decisions

| # | Decision | Recommended answer | Status |
|---|---|---|---|
| 1 | Which option | A: one record per session. No tmux server per run | open |
| 2 | After a restart, does the orchestrator resume the authors that were cut off without asking? | Yes, those whose queue entry isn't finished; it says which. Your standing go already covers that work | open |
| 3 | Is a cut-off intake resumed too? | No, a fresh one starts. Its state is on GitHub, and it rotates often anyway | open |
| 4 | May the orchestrator close a session that hasn't passed its `DONE`? | Only on your word, with `pr-sessions close`, so you never have to do it by hand. After an intake's `DONE` it closes the window without asking, as today | open |
| 5 | One pull request or two | Two: closing first, then resuming | open |

## Review

Pending.

## Verdict

pending review

## Q→A log

- none yet

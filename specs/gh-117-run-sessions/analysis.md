---
title: "Analysis — pr-workflow: nothing records which sessions belong to a run (#117)"
created: 2026-12-24
item: "https://github.com/mnemcik/claude-marketplace/issues/117"
depth: full
change_size: M
verdict: proceed
---

# Analysis — which sessions belong to a run, and managing them after a restart

Line references are to `main` at `6403e81` (`pr-workflow` 0.22.0), under `plugins/pr-workflow/`.

The first version (`b8b7fa9`) recommended a new record for every session, size L. The owner asked for two gaps to be closed
first ([answer](https://github.com/mnemcik/claude-marketplace/issues/117#issuecomment-8048805656)): what really brought the
sessions back, and whether a smaller solution is then enough. It is. This version replaces the recommendation.

## Question

After the machine or the tmux server restarts in the middle of a run, the plugin no longer manages the run's sessions.
Resumed sessions that finish stay open, the orchestrator can't tell with certainty that a window is the run's, and there is
no supported way to bring the run's sessions back. The owner does that work by hand.

It is a "how" item. What the owner wants is settled: the run's sessions are identifiable, and the orchestrator manages
them, also after a restart. A tmux server per run was the owner's idea of one way; the mechanism is decided here.

## Current state (evidence)

**1. What brought the sessions back.** From the sessions' transcripts, the process list, the watch files and the restore
script itself, on the machine concerned (read only). There were two restarts, and they went differently:

| | 22 December (18:40 UTC) | 23 December (18:46 UTC, the one in the issue) |
|---|---|---|
| Who | a restore script of the owner's | one of the owner's sessions, asked to restore everything |
| How the run's sessions were started | `claude --resume <id>`, nothing else | the launcher that `pr-session` had stored for each one, with `--resume <id>` in place of the first message |
| Message settings, folders, role on the command line | lost | **all there**: seen in the process list for all six role sessions |
| Watch that closes the window | gone | gone |
| What followed | a new orchestrator and new authors; the owner was asked to close eight windows | the run went on; the four authors finished, and their windows stayed open |

- **The terminal app restarted none of these sessions by itself.** It restores windows, tabs and recent output
  ([its documentation](https://docs.warp.dev/terminal/sessions/session-restoration.md) names no programs). After the second
  restart it ran for 13 minutes without one of them, until the owner asked.
- The script saves which conversation runs in which window, and reopens each with a plain resume. It knows nothing of roles.
- No tmux save-and-restore plugin is set up there. A common one, tmux-resurrect, restarts only
  [a fixed list of programs](https://github.com/tmux-plugins/tmux-resurrect/blob/master/docs/restoring_programs.md) unless it is
  told more; Claude Code isn't on it.

So the first version was wrong in one place: "a plain resume, without the start settings" is what the batch tracker
[says about 22 December](https://github.com/mnemcik/consigliere/issues/423#issuecomment-7963895109), not about the restart in the
issue. [For 23 December](https://github.com/mnemcik/consigliere/issues/423#issuecomment-8005347357) it names only the watches.

**2. Why the windows stayed open.** A watch names a pane and a process (`bin/pr-pane-close:146-149`). Its watcher runs under
the tmux server (`:175`) and ends with it. `pr-session` creates an author's watch only when it opens the window
(`bin/pr-session:498-502`). In a resumed session the `DONE` gate still runs, and can pass. It then looks for a watch with
this pane and this process (`hooks/done-gate.sh:178-190`), finds none, and writes nothing. The four watches from before the
restart have no `done`, `closed` or `notice` file.

**3. A watch can also fail without a restart.** After 24 hours without a `DONE` the watcher writes a notice and exits
(`bin/pr-pane-close:191`). A `DONE` that passes later closes nothing. The same goes for a `DONE` that passes more than 15
minutes after a refused one, and for a watcher that dies.

**4. The gate has what it needs to repair this itself.** At the `Stop` it knows the role, the session ID, the pane and the
process. The role is there after a plain resume too: the `Stop` hook's input names the agent even when the session was resumed
without `--agent`.

**Tried with real Claude Code** (2.1.358, macOS; an empty config folder, a local stand-in for the API, throwaway tmux servers):
an author session started, its tmux server was ended, a plain `claude --resume <id>` brought it back on a second server, and it
ended with `DONE`. With today's gate its window stayed open. With 20 more lines in `hooks/done-gate.sh`, and the session ID in
the start folder, it closed. The test wrote that ID itself and let the end check pass.

The other cases ran against the same change with a stand-in process, so the hook got its input from the test:

| Case | Today | With the change |
|---|---|---|
| author's `DONE` passes after the 24-hour notice | stays open | closes |
| author's `DONE` passes; the watcher had died | stays open | closes |
| author's `DONE` is refused, no watch | stays open, nobody is told | stays open, a notice is written, with the profile it was started with |
| author with a working watch | closes | closes, no second watch |
| ordinary session, intake, or an author whose ID `pr-session` didn't record (started by hand, or from a printed command) | stays open | stays open |

A second window on the same server stayed open every time. The existing tests of the gate, the watch, `pr-session` and the
hooks pass with the change (648 checks, macOS).

**5. Which sessions run can be asked, not recorded.** `claude agents --json` prints the running sessions with process, session
ID, name, folder and status. Its documentation calls it
["the supported way"](https://code.claude.com/docs/en/agent-view.md#read-session-state-from-a-script) to read session state from outside.
It knows no roles or items. Those are in the start folder that `pr-session` keeps for each start
(`sessions/prompts/<window>.XXXXXX/`, `bin/pr-session:464`): the first message and the launcher. What is missing is the session
ID that links the two. `--session-id <uuid>` lets `pr-session` choose it, and `claude --resume <id>` keeps it (both seen in the
test above).

**6. `pr-pane-close list` shows only orchestrator watches** (`bin/pr-pane-close:228`), as the issue says. The rules find
the rest by window name (`skills/pr-orchestrator/SKILL.md:45`, `:109`).

**7. A plain resume loses the start settings.** Claude Code doesn't restore `--settings` or `--add-dir`
([sessions](https://code.claude.com/docs/en/sessions.md#flags-to-pass-again-when-you-resume)). `pr-session` puts there: accepting
messages from other sessions, the ban on role agents as subagents, the working folders and a profile's options
(`bin/pr-session:436-457`). The profile's environment variable is in the launcher. `--resume <id>` together with `--agent`,
`--name`, `--settings` and a message works (tested in tmux). Without the message, six real sessions ran that way from 23 December on.

## Related issues

**Searched 2026-12-24, and again before this version:**

- the titles of all open issues and of those closed since 2026-09-25, in claude-marketplace, cg-extensions and consigliere;
- the text of all their issues for `pr-session`, `pr-pane-close`, "pane watch", "restart", "resume", "tmux",
  "orchestrator window", "session id", "run-shell" and "DONE gate";
- the second time: "terminal restore", "session restore", "tmux resurrect" and the names of three terminal programs, and the
  titles of the issues changed since the first search (up to 60 for each repo);
- the links in the item and in the issues below.

No other tracker was searched. The second search found no further issue to include.

| Issue | What they have in common | What happens to it |
|---|---|---|
| https://github.com/mnemcik/claude-marketplace/issues/98 (open) | nits in the pane watch and its `list` | stays its own |
| https://github.com/mnemcik/claude-marketplace/issues/79 (open) | one point: the state folder gets no owner or mode check | stays its own. Step 2 checks only the start folders it reads |
| https://github.com/mnemcik/claude-marketplace/issues/55 (open) | its PR 2 ([agreed](https://github.com/mnemcik/claude-marketplace/issues/55#issuecomment-8048086563), being implemented) finds a run's sessions by start folder and window name, and says this item can replace that | stays its own and goes first. Step 2 replaces that one rule with the session ID |
| https://github.com/mnemcik/claude-marketplace/issues/58 (open) | the orchestrator doesn't notice ended sessions, and writes to sessions that have ended | stays its own. Step 2's list tells it which sessions run |
| https://github.com/mnemcik/claude-marketplace/issues/114 (open) | the owner's view after the old orchestrator's pane closes | stays its own. The place that closes the pane doesn't move |
| https://github.com/mnemcik/claude-marketplace/issues/94 (open) | a window next to the run that nobody closes | stays its own. That session has no role, so nothing here closes it |
| https://github.com/mnemcik/claude-marketplace/issues/102 (open) | an ordinary session acting as orchestrator | stays its own. The list doesn't show it, which makes the case detectable |
| https://github.com/mnemcik/claude-marketplace/issues/57 (open) | a pause has to reach every session, and end again | stays its own; it can use the list and the resume command |
| https://github.com/mnemcik/claude-marketplace/issues/99, https://github.com/mnemcik/claude-marketplace/issues/67, https://github.com/mnemcik/claude-marketplace/issues/77 (open) | a session's plugin version, what an item leaves behind, where a run's state is kept | stay their own; nothing here depends on them |
| https://github.com/mnemcik/consigliere/issues/456 (open) | author sessions get an identity of their own ([agreed](https://github.com/mnemcik/consigliere/issues/456#issuecomment-8048685521)); it changes the same start code | stays its own. `--resume` goes through the start code, so it gets the identity a start gets. "Order" below |
| https://github.com/mnemcik/consigliere/issues/423 (open) | the running batch's tracker; its hand-overs carry by hand which windows run and which have no watch | stays as it is. Hand-overs no longer need to say which have no watch |
| https://github.com/mnemcik/cg-extensions/issues/92 (closed) | the config folder of a window opened later | history that limits the design: the launcher sets it, not tmux |
| https://github.com/mnemcik/cg-extensions/issues/93, https://github.com/mnemcik/cg-extensions/issues/106 (open) | finished sessions stay open; opening a session in the right window | stay their own; they cover sessions outside the PR flow |
| https://github.com/mnemcik/consigliere/issues/417, https://github.com/mnemcik/consigliere/issues/232 (open) | a record per session, and whether its process still runs | stay their own. That record belongs to a cg workspace; the plugin also runs without cg |
| https://github.com/mnemcik/cg-extensions/issues/45 (open) | the whole flow as an extension | stays its own. The smaller the change here, the less has to move |
| https://github.com/mnemcik/claude-marketplace/issues/65 (closed) | added the watches and the gate | history that limits the design: a pane closes only on a passed gate, by a script and not from an agent's memory. Both stay |
| https://github.com/mnemcik/claude-marketplace/issues/74 (closed) | profiles | history that limits the design: one run per profile |

**Looked at, left out:** claude-marketplace#81, #88 and #123 (when a session rotates, and what fills it), #83 (a missing second
checkout), #89 and cg-extensions#97 (cost), #101 (a refused merge), #122 (an author on an issue that already has a pull
request), #6 (two roles in one session), cg-extensions#119 (keeping a cache warm), consigliere#205, #275 and #418 (a session's
last message, its follow-up and its length).

## Validity

| Question | Answer | Evidence |
|---|---|---|
| Does the problem exist? | yes | points 1–3 |
| Is the expected behaviour right? | yes | an author's pane is meant to close by itself after its `DONE` (`skills/pr-orchestrator/SKILL.md:93`); after a restart it can't |
| Is it still current? | yes | the code on `main`; no other item covers it |
| Is it the right problem? | yes, and it is two problems | the open windows (23 December) need only the watch; the lost settings (22 December) need a proper resume |

**Verdict:** valid

## Options

### Recommended — A: two small steps on what is there

**Step 1: the gate makes the watch it misses (S).** `pr-session` chooses the session ID and writes it, with the profile, into the
start folder once the window is open. When an author's last message ends with its `DONE` line and no working watch names its pane
and process, the gate looks for a start folder with this session's ID. If there is one, it creates the watch with the tools
`pr-pane-close` has, then goes on as today: a passed `DONE` closes the window, a refused one is reported after 15 minutes.

- A watch works when it has no notice and its watcher runs. So a restart, any kind of resume, a watch that gave up and a watcher
  that died are all covered.
- The gate goes by the ID, never by a name, and only ever closes the session's own pane. A session started by hand or from a
  printed command has no recorded ID, so its window stays the owner's, as today.
- An orchestrator gets no watch this way: its window closes only when a successor waits, as today.

This would have closed the four windows, whatever had brought the sessions back.

**Step 2: the run's sessions can be listed and brought back (S to M).**

1. **`pr-session --list`** shows the running sessions whose ID is in a start folder of this profile: role, name, item, pane, status,
   and whether each has its start settings (its command line names the role agent and has `--settings`). It is worked out each
   time, so nothing can be out of date.
2. **`pr-session --resume <session ID or name>`** opens a window that continues a session that doesn't run, with everything a start
   gives it: role, settings, folders, profile, config folder, watch. It builds them from the recorded values with the checks of a
   new start, and never runs the stored launcher. The session gets one message: it was resumed, and to check GitHub and git
   first, as after a compaction. A name means its newest start.
3. **It refuses** a session that runs, one whose `DONE` passed (the gate notes that in the start folder), and one with a newer
   start for the same item, or for an intake or an orchestrator a newer start of that role. Only starts of the same profile that
   opened a window count. A lock for the session ID, held as long as the process it started lives or until the call has failed,
   keeps two callers from opening it twice. `--check` runs every check except the ones the session's own process, window and name would fail,
   and changes nothing.
4. **For restore tools:** a tool outside tmux names the tmux server and session to open the window in; without that, `--resume`
   refuses there. An ID that isn't the run's gets an exit code of its own, and the tool falls back to its plain resume. The README
   says so. The owner's script has to be changed to do this, outside this repo.
5. **The orchestrator's rules** at a cold start:
   - The list tells it which of the run's sessions run. The tracker tells it which should: each queue entry that isn't finished has an "item
     started" comment with the author's window name.
   - An author that should run and doesn't is resumed by that name, and the owner is told which. Where `--resume` refuses, the
     continuation from the pushed branch applies, as today.
   - An intake that runs with its settings goes on; otherwise a fresh one starts, because its state is on GitHub.
   - An orchestrator that came back without its own settings first starts a successor. With a profile, its `DONE` may be refused,
     because the profile's options are gone; the owner then closes its window.
   - Other sessions that run without their settings are named in one question to the owner. On the owner's word it runs `--check` for each,
     and only where that passes closes the window and resumes the session.

**A restart, case by case:**

| What brought a session back | Settings | What happens | The owner |
|---|---|---|---|
| a restore tool that calls `--resume` | there | an author's window closes after its `DONE` | nothing |
| nothing | – | the orchestrator brings the author back with its settings | nothing |
| a tool or a person with a plain resume | missing | an author's window closes after its `DONE` (step 1; with a profile only if the end check still passes). The orchestrator can close it and resume it with its settings (step 2) | one yes for all of them |
| the first orchestrator of a run without a profile, started with the owner's plain command: it has no recorded ID, so any tool resumes it plainly | missing | it starts a successor with full settings, as the orchestrator did on 22 December, and its own window then closes. Every later orchestrator has a recorded ID | nothing |

Ending a session that runs without its settings, without asking, was considered and dropped: Claude Code's `idle` isn't
documented to exclude work in the background, and text typed but not sent would be lost.

The owner still starts the orchestrator, or has it brought back. A prompt from Claude Code at the resume also waits for the owner.

- **Trade-off:** the start folder, the watch and the gate's own file stay three places, joined by the session ID.
- **Wrong choice when:** other tools need a live record of every session, kept current all the time.
- **Rabbit holes:** bringing back the owner's window layout; sessions outside the PR flow; ending sessions that run.

**What step 2 adds over step 1 alone.** With step 1 the open windows are solved. A cut-off author could then be carried on in two
ways that exist today:

- **A continuation** (`skills/pr-orchestrator/SKILL.md:97`): a new author starts from the pushed branch. It loses what wasn't pushed, and
  everything the old one had read and worked out.
- **The stored launcher**, as on 23 December: a session worked out by hand which folder belongs to which conversation, and ran
  a file that any session can write.

Step 2 makes the second way a supported command with checks, and gives the orchestrator and #55 a list that doesn't go by window
names. That is the part of the wish ("we should be able to tell which sessions are part of that workflow and manage them") that
step 1 leaves open. If it isn't worth a second pull request, step 1 alone is a sound stopping point.

### Alternative — B: one new record per session (the first version's recommendation)

- **What:** a record that hooks keep current (pane, process, state), a new command in place of `pr-pane-close`, no
  background watcher. Details in [`b8b7fa9`](https://github.com/mnemcik/claude-marketplace/blob/b8b7fa98022d2b961f91cd5d3c199e26f6bad00e/specs/gh-117-run-sessions/analysis.md).
- **Trade-off:** one place in place of three. But it rewrites session code that was only recently settled (L), and stores what
  `claude agents --json` can answer. It has no answer for a session that runs
  without its settings either.
- **Wins instead if:** #58 turns out to need a live record that the list can't give.

### Alternative — C: a tmux server per run

- **What:** the run's sessions live on a server of their own. What is on it belongs to the run.
- **Trade-off:** easy to see, and the whole run can be closed at once. But that server ends with the machine too, which is the
  case this item is about, and a restore tool may bring a session back on any server. The owner would have to attach to a
  second server.
- **Wins instead if:** the owner mainly wants the run's windows apart from their own. It can be added later.

### Alternative — D: only change the restore script

- **What:** the script starts the run's sessions from their stored launchers, as the session did on 23 December.
- **Trade-off:** no change in the plugin. But 23 December shows it isn't enough: the settings were there and the windows still
  stayed open. With step 1 as well, it would work for this one owner, but it depends on a file format inside the plugin.

**Doing nothing** costs the owner a round of closing windows by hand after every restart: twice in two days here.

## Acceptance criteria

**Step 1**

1. WHEN `pr-session` opens a session's window, THEN the start folder holds the session ID and the profile. WHEN it only prints the
   command, or the start fails, THEN it holds no ID.
2. WHEN an author that `pr-session` started was resumed after its tmux server ended, with or without its settings, and its
   `DONE` passes the gate, THEN its window closes.
3. WHEN an author's `DONE` passes after its watch gave up (24 hours, or 15 minutes after a refused `DONE`) or after its watcher
   died, THEN its window closes.
4. WHEN a resumed author's `DONE` is refused, THEN its window stays open, and after 15 minutes the orchestrator of the profile it
   was started with is told, once for each watch, also when the resumed session has lost its profile.
5. WHEN a session has a working watch, THEN the gate creates no second one.
6. WHEN an intake, an ordinary session, a subagent, or an author without a recorded ID (started by hand or from a printed command, also under the
   name of a started one) ends with a `DONE` line, THEN no watch is created and no window closes. An orchestrator without a
   successor keeps its window, as today.
7. WHEN something else now uses the pane or process number that an old watch names, THEN nothing closes that.
8. The README's sentence that nothing re-arms a watch after a restart, and the orchestrator's rule on closing ended sessions, say
   what now happens.

**Step 2**

9. WHEN `pr-session --list` runs, THEN it shows this profile's running sessions with role, name, item, pane, status and whether
   each has its settings. It shows no session of another profile, and none that `pr-session` didn't start, also when its window
   has the name of a role session. WHEN Claude Code can't be asked, THEN it says so and lists nothing as "not running".
10. WHEN `pr-session --resume` runs for a session that was cut off, THEN a window opens with the same session ID, role, name,
    folders, settings, profile and config folder as its first start, also when tmux has another config folder, and an author's
    window closes after its `DONE`.
11. WHEN that session runs, has passed its `DONE` or has a newer start, or one of its folders is gone, or a recorded value is one
    a start refuses, or it can't be told whether it runs, THEN `--resume` refuses, says why and opens nothing.
12. WHEN `--resume --check` runs, THEN it reports every ground for refusing except the session's own running process,
    window and name, and changes nothing.
    WHEN `--resume` is called outside tmux without naming a tmux session, THEN it refuses.
13. WHEN two `--resume` calls for one session run at the same time, THEN one window opens and the other call refuses. WHEN the
    first call fails, THEN a later one can try again.
14. WHEN the ID isn't one of the run's, THEN `--resume` changes nothing and exits with the code the README names.
15. WHEN the machine restarts in the middle of a run and the orchestrator is started, THEN the authors that were cut off run with
    their settings again and a fresh intake runs, without a question to the owner; sessions that came back without settings are
    named in one question, and on a yes are closed and resumed with them; an orchestrator that came back that way first starts a
    successor (a manual check without a profile, with throwaway sessions on their own tmux server).

**Unchanged:** what the gate checks; a window closes only after a passed gate, on the owner's word, or for an intake after its
`DONE`; how orchestrators hand over; manual mode; the start folder still holds the first message, which #55's script reads.

**Change size:** M in all; step 1 is S. The triage said L.

## Hidden constraints

- **Order.** Two pull requests, step 1 first: it is small and ends the open windows. Step 2 comes after #55's PR 2, and not at the
  same time as consigliere#456's change of the same start code.
- **Version.** A minor version each; nothing is removed, so neither is breaking.
- **Updating.** Only sessions started after the update have a recorded ID. Older ones behave as today, so update between runs.
- **`/clear` and `/branch`** give a session a new ID. A watch that works still closes its window. After a restart it has none,
  and the gate can't find the start folder, so that window stays the owner's to close. The list doesn't show such a session, so
  `--resume` also refuses while a running session has the recorded name.
- **The first orchestrator** of a run without a profile is started with a plain command, not by `pr-session`, so it has no start
  folder. The list doesn't show it, and `--resume` doesn't know it.
- **Security.** A session can write the state folder; the README already names that limit. In step 1 the gate takes from the start
  folder only the ID and the profile name, checks both, and closes only its own session's pane. In step 2 every recorded value is
  checked when read, nothing stored is executed, and `--resume` applies the checks of a new start.
- **Two processes on one conversation** would both write to one transcript. That is why `--resume` refuses while the session runs
  and holds a lock while it starts.
- **Config folders.** `claude agents --json` covers one Claude Code config folder at a time. The start folder records which one a
  session uses, and the list and `--resume` ask each of those.
- **Cost.** A resumed session sends its whole context again. An author far into its work can be expensive to bring back; the
  alternative is a continuation from its pushed branch, which the rules already have (`skills/pr-orchestrator/SKILL.md:97`).
- **A profile's end check** comes only through the settings, so after a plain resume with a profile the `DONE` may not pass, and
  the window stays open until the session is resumed with its settings.
- **A prompt at the resume** stops the session until the owner answers. `--resume` reports it like a trust prompt.
- **Reversible:** going back to the older version leaves unused files.
- **Not verified:** `pr-session` recording the ID; `--resume` as a command of `pr-session`; a resume prompt's text on screen; Linux; `/branch`. They belong to the
  specs.

## Open decisions

| # | Decision | Recommended answer | Status |
|---|---|---|---|
| 1 | Which solution | A, both steps: first the windows, then listing and bringing back. Step 1 alone also works | open |
| 2 | After a restart, may the orchestrator bring back the authors that were cut off without asking? | Yes, those whose work isn't finished; it says which. It asks once before it closes a session that runs without its settings | open |

Settled here, not asked: two pull requests; a fresh intake instead of a cut-off one; closing a session without a passed `DONE`
still needs the owner's word, as today.

## Review

The first version had three rounds (content hashes `ba4ac1c2`, `d14a1d20`, `a46f050f`; the last one clean). Their log is in
[`b8b7fa9`](https://github.com/mnemcik/claude-marketplace/blob/b8b7fa98022d2b961f91cd5d3c199e26f6bad00e/specs/gh-117-run-sessions/analysis.md#review).
This version's rounds:

**Review 1**: this version @ content hash `90ce80b709e0abf9747bba5e3389a8e92a57238a`
- Reviewer: doc-reviewer (builder check, claim check, missed option, hidden constraints, governing rules, acceptance criteria)
- Tests: not run by the reviewer; the author's prototype results were given as a source
- Findings: 0 blocker, 8 should-fix, 4 nits → all fixed. Four of the eight were about ending running sessions and marking
  finished or replaced ones, so that design was cut back instead: no ending of sessions without the owner, no such marks beyond a
  passed `DONE`. The others: the gate goes by the session ID instead of the name; the profile of a resumed session; what
  counts as having its settings; step 1 alone weighed against today's other ways
- Builder questions: 6, all answered in the text
- Verified true: the cited code; that a plain resume loses the settings; the timeline and the prototype against the author's notes
- Not verified: the related issues' table; Linux

**Review 2**: @ content hash `c95c7808b9c662dbd4043104434e0129d1f0fdb3`, on what changed
- Reviewer: doc-reviewer (builder check, claim check, criteria, hidden constraints)
- Tests: not run by the reviewer; the test scripts and their results were given as sources
- Findings: 0 blocker, 4 should-fix, 3 nits → all fixed: a restore tool outside tmux; an orchestrator that came back without its
  settings; where the orchestrator finds which authors to resume; all checks before a window is closed; the three nits
- Builder questions: 4, all answered in the text
- Verified true: the end-to-end results; matching by ID, with the recorded profile; what Claude Code documents about `idle`
- Not verified: the related issues' table; Linux; `/branch`

**Review 3**: @ content hash `91731797c2d0fef502236944d9453bcf29d0dd12`, on what changed · clean
- Reviewer: doc-reviewer (builder check, criteria, hidden constraints)
- Tests: not run by the reviewer
- Findings: 0 blocker, 0 should-fix, 3 nits → all fixed after the round: what `--check` leaves out; an orchestrator with a
  profile; the successor rule among the orchestrator's rules
- Builder questions: none left
- Verified true: a successor's start puts a watch on a resumed orchestrator's window; the "item started" comment names the window
- Not verified: the related issues' table; Linux; `/branch`

## Verdict

proceed: the problem is real and still current, the cause of both incidents is known, and the last review round was clean. The two decisions above are the
owner's.

## Q→A log

- 2026-12-24, "five points as proposed?" → first close the gap in the analysis: the restart that really happened, and what
  brings the windows back ([answer](https://github.com/mnemcik/claude-marketplace/issues/117#issuecomment-8048805656)). Points 1 to 5
  of the current state answer it, and the recommendation changed.

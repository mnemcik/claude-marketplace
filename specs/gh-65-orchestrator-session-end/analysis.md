---
title: "Analysis — pr-orchestrator: a rotating orchestrator can end without the workspace's session end, and its window stays open (#65)"
created: 2026-12-18
item: "https://github.com/mnemcik/claude-marketplace/issues/65"
depth: standard
change_size: S
verdict: valid
---

# Analysis — closing out a rotated orchestrator

Line references are to `main` at `84b1326` (`pr-workflow` 0.16.0).

## Question

When the orchestrator rotates, (1) does the predecessor run the workspace's session end, and (2) who closes its
window once it has ended? The issue reports two cases where (1) failed (2026-12-05) and one where (1) worked but
(2) was nobody's step (2026-12-18, issue comment 2).

## Current state (evidence)

**1. The rotating orchestrator's steps** (`skills/pr-orchestrator/SKILL.md:108`, "Yourself"): stop new starts and
background checks, post the owner's words, post the `Orchestrator hand-over`, start the successor with `pr-session`,
"run the workspace's end step **if its preamble names one**", then signal `DONE <your window>` as the last line.

- "If its preamble names one" reads as "none" when the session doesn't have a preamble in view. Three ways that happens:
  - the first orchestrator of a run is started by the owner with the README command (`:41`), whose first message
    is only "Load the pr-workflow:pr-orchestrator skill and start the PR flow." with no preamble; `pr-session` puts
    the preamble in a successor's first message (README "pr-session", line 47), but not in the owner's command;
  - the workspace has no `.claude/pr-workflow/preamble.md` (the 2026-12-05 case, issue body, "Why it was skipped" 2);
  - a session that received a preamble can lose it in a compaction. The 2026-12-05 session "had started from a
    compacted summary" (issue body, "Why it was skipped" 1), so it couldn't tell whether it ever had a preamble.
- In all three, the workspace's own session-end rule (its `CLAUDE.md`) still applies; the skill doesn't say so.
- The preamble is a file: `<dir>/.claude/pr-workflow/preamble.md` (`:88`, `bin/pr-session:424`), `<dir>` the
  workspace the orchestrator runs in (the `--dir` it passes to `pr-session`). A session can read it from disk at
  rotation, whatever its context remembers.
- The 2026-12-18 run had a preamble with an end step (`/wrap`), and the end step ran (issue comment 2). So (1) is
  fixed only where a preamble reaches the session and survives in its context.

**2. Nobody closes the predecessor's window.**

- The successor's steps (`:109`, "As a successor"): wait for the predecessor's `DONE`, read the hand-over, notify
  the running sessions, run cold-start steps 2–5. No step closes the predecessor's window.
- The orchestrator has that step for the intake (`:107`): on `DONE intake` and a "safe to restart" status block,
  "confirm its session has ended, close its window and start a fresh one". The issue says this works.
- An ended Claude Code session doesn't exit on its own. Its window stays open and the session keeps running. On
  2026-12-18 (issue comment 2):
  - it woke on an idle notice it had armed before the hand-over (~14:25Z);
  - it printed `DONE orchestrator` a second time;
  - it still held a background shell;
  - each wake costs tokens.

  The owner closed it by hand about 15 minutes after its `DONE` (issue comment 3).
- The predecessor's `notify_when_idle` messages stay armed on the running sessions and still notify its window until
  the window closes. The successor arms its own (`:108`, "the successor arms them again").
- The keep-awake process (`caffeinate -w <pid>`, cold start step 2, `:42`) waits on the session's Claude Code process.
  It ends when that process ends, so it also outlives `DONE` until the window closes. The successor runs cold-start
  step 2 and holds its own.

**3. What closing takes.**

- **Finding the target.** `pr-session` opens every role window in the owner's current tmux session, named after the
  session (`bin/pr-session:384`, `:452`), so a successor's own predecessor, if `pr-session` started it, is the window of
  that name. The first orchestrator of a run isn't: the owner starts it with the README command (`:41`), whose
  `-n orchestrator` names the Claude Code session, not a tmux window. Its window has whatever name tmux gave it, and
  it may hold the owner's other panes or his shell. A window name is therefore not a safe target. A tmux pane id is:
  every process in a pane has it as `$TMUX_PANE` (Claude Code's Bash tool included), it is unique on the server and
  never reused while the pane lives.
- **Closing only the session.** `tmux kill-pane -t <pane id>` ends the process in that pane (`pr-session`'s launcher
  `exec`s `claude`, `bin/pr-session:450`) and closes the window only when it was its last pane. The owner's other panes
  survive. Ending the Claude Code process ends its background shells, and the keep-awake process exits with the pid
  it waits on (not tested here; to be checked in the implementation).
- **When it is safe.** Killing too early (mid-`/wrap`) would lose the end step. `DONE` comes after the end step
  (`:108`), and a screen signal counts only as a session's own final line (`:80`). So the safe moment is: the pane's
  last line (`tmux capture-pane -p -t <pane id>`) is `DONE <its window>` and Claude Code waits at its prompt. The
  `DONE` message is sent before the final line is printed (`:108`), so a first look right after it often still shows
  the session working.
- **What wakes the successor to look again.** Nothing yet: before cold-start step 5, it has no 30-minute check
  (`:96`) and no `notify_when_idle` on the predecessor. A background `sleep` it re-arms is the existing pattern
  (`:96`).
- **Manual mode** (no tmux, `:47`): the successor can't read the predecessor's screen or close it; only the owner can.
- **Signals in the gap.** Running sessions signal the predecessor's name until the successor's notice (`:109`). A
  signal sent to the predecessor after its `DONE` is lost when nobody acts on it. Notifying the sessions first and
  closing after keeps the gap short; the successor's cold-start rebuild from GitHub (steps 4–5) and the `needs-owner`
  sweep (`:23`) recover what was lost.

**4. Out of scope, noticed.** No rule closes an author's window after its `DONE` either (sections 8–9 say nothing).
The issue doesn't report that, so this analysis leaves it out. It can be its own issue if the owner wants one.

## Options

**A. Recommended: the successor closes the predecessor's window. The end step names its fallback.**

- Section 10, "Yourself":
  - the hand-over comment also names the session's tmux pane (`pane: <$TMUX_PANE>`, or `pane: none` without tmux);
  - "run the workspace's end step: read `<dir>/.claude/pr-workflow/preamble.md` from disk and run the end step it
    names; with no such file or no end step in it, the session end the workspace's own rules require (its
    `CLAUDE.md`)". Then `DONE` as now;
  - after `DONE`, act on nothing: a later wake (an idle notice, a message) gets no action, no post and no second
    signal.
- Section 10, "As a successor", after the predecessor's `DONE <its window>`:
  1. read the hand-over and notify the running sessions, as now;
  2. then close the predecessor, without asking the owner (his word, below): take the pane from the `pane:` line of
     the newest `Orchestrator hand-over` on the tracker by the owner's account (`gh api user`); when its last line
     (`tmux capture-pane -p -t <pane>`) is that `DONE` and it waits at its prompt with no tool running, close it with
     `tmux kill-pane -t <pane>` (never `kill-window`: the owner's first orchestrator may share a window with his other
     panes). While the pane exists but doesn't show that yet, look again from a background `sleep 60` it re-arms;
     this runs alongside step 3 and never holds it up;
     - tell the owner at once, and leave it to him, when the hand-over has no `pane:` line, says `pane: none` (manual
       mode), or names a pane that doesn't exist (`tmux display -p -t <pane>` fails);
     - tell him too when the pane still hasn't shown that `DONE` at its prompt 15 minutes after the `DONE` message,
       and stop looking: he closes it;
     - a wake from this `sleep` checks only the pane, not the full watch (section 9);
  3. run cold-start steps 2–5, as now, without waiting for step 2's close.
- The same text covers both cases on the issue: no rule step to close the window (2026-12-18), and a cold-start path
  that skipped it (2026-12-03, issue "Related"). The successor's first message always has an `orchestrator:` line
  naming the predecessor (`:39`).
- **Matches the owner's word on the issue** (comment 7850480636, posted for him 2026-12-18): "the successor
  orchestrator closes its predecessor's window itself, without asking the owner, once the predecessor has sent its
  `DONE` and its session is idle. Asking the owner each time is not wanted." A pane is closed rather than the window
  only so that an owner-started first orchestrator's shared window keeps his other panes; a `pr-session` window has
  one pane, so closing the pane closes the window. The owner is told only when the close can't be done safely (no
  usable pane, manual mode, not idle after 15 minutes).
- **Mirrors the intake's rotation** (`:107`), which the owner reports works, but targets a pane id instead of a window
  name. It needs no new code.
- **Limits:** it's still a text rule, read at a fixed point (the successor's wait for `DONE`). If the successor
  itself fails to start, nobody closes the window; the owner sees the missing successor anyway.

**B. The predecessor closes its own window** as its last action: send `DONE` to the successor, then
`tmux kill-pane` on its own pane.

- No dependency on the successor; no idle wakes at all.
- The `DONE` line on its screen disappears with the window. The successor then gets `DONE` only as a message. If the
  message is dropped, the successor sees "window gone without the signal" (`:109`) and has to ask the owner.
- A session that kills its own process mid-tool-call leaves no trace that it finished.
- Not recommended: it gives up the screen signal, which section 7 makes the fallback when messages fail.

**C. A guarded close in `pr-session`** (for example `pr-session --close <pane>`). It refuses unless the pane's last
non-blank line is `DONE <window>`, then kills it. The orchestrator would use it for both the intake and its
predecessor.

- Makes the "ended?" check and the target mechanical instead of a screen read by hand.
- New code and tests in `bin/pr-session` (size M rather than S).
- It can't tell "waiting at the prompt" from "printed DONE, then started a tool" any better than a screen read.
- Not recommended now. It's the next step if A's screen check proves unreliable.

## Acceptance criteria (A)

1. `pr-orchestrator` section 10, "Yourself": the hand-over names the pane; the end step is read from the preamble
   file on disk, with the workspace's own session-end rules as the fallback; the predecessor acts on nothing after
   `DONE`.
2. Section 10, "As a successor": after reading the hand-over and notifying the sessions, confirm the predecessor ended
   (the hand-over's pane shows `DONE <its window>` as its last line and waits at its prompt), close that pane with
   `kill-pane`, without asking the owner. Cold-start steps 2–5 run at once, alongside. A predecessor still working
   is looked at again from a re-armed background `sleep`. The owner is told at once when the hand-over has no usable
   pane (no line, `pane: none`, a pane that doesn't exist), and after 15 minutes from the `DONE` message when the
   pane hasn't shown `DONE` at its prompt; the successor then stops looking and the owner closes it.
3. The README's "Long sessions" paragraph says the successor closes the predecessor's window.
4. `tests/test-skill-text.sh` pins the new sentences. The suite passes.
5. The version the owner picks (decision 3) in `plugin.json`, `marketplace.json` and `CHANGELOG.md`, one commit whose
   message starts `pr-workflow X.Y.Z — `.
6. In the implementation, check on a throwaway tmux server that `kill-pane` on a pane running a process with a
   background child and a `caffeinate -w`-style waiter leaves neither behind. If it leaves either, "Yourself" also
   stops the session's background shells and its keep-awake process after the end step, before `DONE` (it already stops its background
   checks), and the PR says so.

## Decisions for the owner

| # | Decision | Proposed |
|---|---|---|
| 1 | Option | A: the hand-over names the predecessor's pane; the successor, after notifying the sessions, closes that pane once it shows `DONE` at its prompt; the end step is read from the preamble file, with the workspace's own session-end rules as fallback; the predecessor acts on nothing after `DONE`. No new command (C) now. |
| 2 | How long the successor waits for a predecessor that hasn't ended before telling the owner | 15 minutes from the `DONE` message; the wait runs alongside the successor's cold start and never holds it up |
| 3 | Version | `pr-workflow` 0.17.0 (minor: the successor gets a new step, "behaviour added", `CLAUDE.md` SemVer guidance). 0.16.1 (patch, "bug fix") is defensible too. Not breaking either way. |

## Review

**Review 1** — analysis.md @ 1072673 (uncommitted) · 2026-12-18
- Reviewers: doc-reviewer (builder, claims, missed option, hidden constraints, governing rules)
- Findings: 1 blocker, 4 should-fix, 3 nit → fixed: window target replaced by the hand-over's pane id and `kill-pane`; a re-armed `sleep` as the re-check wake; compaction as a cause and the preamble read from disk; manual mode; version put to the owner and commit-message form in AC; notify before close; citation `:108`. Rejected: none.
- Not verified: tmux `kill-pane` effect on background children and `caffeinate -w` (left to AC6).

**Review 2** — @ 8dbaf76 (delta) · 2026-12-18
- Findings: 0 blocker, 2 should-fix, 2 nit → fixed: escalate-now vs re-check cases defined; the close check runs alongside cold start; newest hand-over by the owner's account; AC6 fallback. Owner's word 7850480636 added.

**Review 3** — @ 9000ee0 (delta) · 2026-12-18
- Findings: 0 blocker, 0 should-fix, 3 nit → fixed (wording): stop looking after the 15-minute notice; pane-poll wakes check only the pane; the AC6 fallback runs after the end step. Clean.


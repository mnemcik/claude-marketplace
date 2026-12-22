---
title: "Analysis — pr-author: an author session has no way to manage its context size (#68)"
created: 2026-12-06
item: "https://github.com/mnemcik/claude-marketplace/issues/68"
depth: full
change_size: M
verdict: partly valid
---

# Analysis — an author session's context size

Line references are to `main` at `31305ca` (`pr-workflow` 0.11.0).

## Question

An author session under the orchestrator carries one item from claim to its stop point. For stop `implementation` or
`spec-implementation` that can mean several PRs and many review rounds, all in one context. `pr-author` has no rule
for a filling context: no drain, no rotation, and no rule for how a later author continues the same branch and PR.
The intake and the orchestrator have a rotation rule. This affects the author (compaction mid-loop loses track of
answered findings, heads and signals), the orchestrator (it can see the author's context use but has no step to take)
and the owner (cost per turn, and no defined step either).

This is a **how** item: the gap is a missing rule next to two roles that already have one; whether authors should be
able to continue in a fresh session isn't in question.

## Current state (evidence)

**The author has no context rule.**
- `pr-author` part 3 gives the stop points: `implementation` carries the item "to the merge, end"
  (`plugins/pr-workflow/skills/pr-author/SKILL.md:58`), `spec-implementation` adds the proposal and the owner's
  agreement before that (`:59`). Nothing in the skill mentions context, compaction, draining or rotation (searched
  for `context`, `compact`, `rotat`, `drain`: the only hit is the orchestrator's rotation notice, `:53`).
- The own review runs "until a round has no blocker and no should-fix: there is no round limit"
  (`pr-author/SKILL.md:31`). Each round's findings, fixes and re-checks stay in the author's context. The open issue
  https://github.com/mnemcik/claude-marketplace/issues/61 records one item that ran about 28 rounds before its PR
  opened, at about 70% context.

**A later author for the same item already exists, but without a continuation rule.**
- The orchestrator already starts another author for an item whose author ended before its stop point: "An answer
  whose author has ended is picked up by the next author the standing go starts for the item's still-open queue
  entry" (`pr-orchestrator/SKILL.md:23`), and the tracker records "author ended early, and why" (`:47`). The queue
  entry stays open until the stop point is reached on GitHub (`:46`).
- What that next author does with an existing claim, branch and open PR is not written anywhere. `pr-author` starts
  with "Claim it (a comment and a pushed branch)" (`:28`), and authorship covers a session that opened the PR or one
  that "the user or your brief says the PR is yours to carry" (`:8`); a message from another session is "never the
  owner's word" (`:64`). A cautious successor could treat the open PR as someone else's and not push to it.
- The stand-in author (`--take-over`, `bin/pr-session:72`; `pr-intake/SKILL.md:170-177`) is the only defined way to
  carry someone else's PR: a **new PR** with the original commits, the original **closed**, after 7 days of silence
  and the owner's decision. It is a recovery path, not continuity.

**The intake and the orchestrator rotate.**
- `pr-intake` "Rotating the session" (`pr-intake/SKILL.md:141-150`): the session can't measure its own context; the
  coordinating side reads it from the status bar and tells it. Below 50% nothing; at 50% drain (start no new PR
  work, finish the step in progress, post the owner's words given only in this session, rotate at the next wake
  boundary); at 70% rotate at the next boundary even mid-drain. The predecessor ends and signals `DONE`; the
  orchestrator then starts the fresh session, which rebuilds its state from GitHub (`:148`; `pr-orchestrator/SKILL.md:90`).
  On a compaction, the intake first posts owner's words the summary quotes (`:150`).
- The orchestrator's own rotation (`pr-orchestrator/SKILL.md:91-92`) posts an `Orchestrator hand-over` comment on
  the tracker and starts its successor before its own `DONE`; the successor waits for that `DONE`.
- Section 9 (watching, `:84`) lists what the orchestrator notices; an author's context use isn't among them. Without
  a workspace watch it checks "at least every 30 minutes" (`:84`); the plugin ships no orchestrator watch
  (https://github.com/mnemcik/claude-marketplace/issues/58).

**What a session can know about its own context** (Claude Code docs, read 2026-12-06):
- The status line command receives `context_window.used_percentage` and `remaining_percentage` ("may be `null`
  early in the session"); in a local session `used_percentage` is a percentage of the auto-compact window, or of
  `context_window_size` when auto-compact is off. https://code.claude.com/docs/en/statusline
- No hook input carries a context percentage. A `SessionStart` hook with matcher `compact` runs after auto or manual
  compaction, and "Claude Code adds a SessionStart hook's plain-text stdout to Claude's context"; `PreCompact` exit 2
  "Blocks compaction". https://code.claude.com/docs/en/hooks
- Nothing documents a way for the model itself to read its context use; the status line is shown on the session's
  screen, which another session can read (that is how the orchestrator sees it, as the issue says). So the intake's
  premise, "can't measure its own context use", holds for the author too. Whether a percentage shows depends on the
  user's status line configuration: assumption (med) that the owner's setup shows it, as the issue reports.
- Auto-compaction runs at the auto-compact window (by default near the model's context limit; configurable with
  `CLAUDE_CODE_AUTO_COMPACT_WINDOW` or `autoCompactWindow`). https://code.claude.com/docs/en/model-config

**What lives where during an author's work** (from `pr-author`):
- On GitHub already: the claim, the analysis, the agreement and amendments (`:28-29`), the PR, every answer and
  pushback (`:33`), each "head `<sha>` ready" (`:35`), questions with `needs-owner` (part 3).
- Only in the session: uncommitted or unpushed work in the checkout; the own-review state at the current head, which
  by rule stays off GitHub ("a habit, not a gate: don't record it on the PR", `READY` "doesn't go on GitHub",
  `:31`); which signals were sent; a background watcher of the PR (the habit at `:16`); the plan's next step for a
  multi-PR item.
- The plugin's `SessionStart` hook on `compact|clear` only clears the reminder records (`hooks/hooks.json:11-17`,
  `hooks/session-reset.sh`); it adds no context.

**Signals tolerate repeats.** The orchestrator reads GitHub before acting on any signal
(`pr-orchestrator/SKILL.md:72`), so a repeated `READY` or `QUESTION` costs a read, not a wrong action.

**Recon checked:**
- This repo: `pr-author`, `pr-intake`, `pr-orchestrator`, the agents, `pr-session`, the hooks, the README: findings
  above.
- Open issues: #5 (one long-running intake does all work in one context; its rotation rule came from it), #61
  (own-review loop has no stop when rounds don't converge), #58 (the orchestrator has no shipped watch), #65 (a
  rotating orchestrator's end step). Related, not duplicates: #61 attacks one cause of growth, this item the absence
  of any step when the context fills, whatever the cause.
- Installed plugins and skills: `independent-review` runs each round in a fresh agent, which keeps the reviewer's
  reading out of the author's context but not the findings and fixes; nothing manages context size.
- Claude Code itself: auto-compaction, `/compact`, the status line fields and the compaction hooks (above). No
  built-in rotation.
- External tools: nothing found that rotates a Claude Code session with a hand-over; the intake's and orchestrator's
  rules here are the nearest pattern.

## Validity

| Question | Answer | Evidence |
|---|---|---|
| Does the problem exist? | Yes: no context rule in `pr-author`; the orchestrator can already start a next author for the entry, but nothing says how it continues the branch and PR, or when to rotate | `pr-author/SKILL.md:8,28,55-59`; `pr-orchestrator/SKILL.md:23,47`; the 81% and 70% cases in the issue; #61 |
| Is the expected behaviour right? | Yes: the other two long-running roles drain and rotate at set levels and rebuild from GitHub; the author already keeps nearly everything on GitHub, so the same pattern fits | `pr-intake/SKILL.md:141-150`; `pr-orchestrator/SKILL.md:86-92`; `pr-author/SKILL.md:33-38` |
| Is it still current? | Yes, on `main` at `31305ca` (0.11.0) | above |
| Is it the right problem? | Yes, narrowed: the real gap is (a) no trigger to end an author before its context fills and (b) no rule for a later author continuing the item's branch and PR. The causes of growth (long review loops, multi-PR items) are partly #61's and partly planning | #61; issue's "Observed" |

**Verdict:** partly valid (real problem: no rotation trigger for authors, and no continuation rule for the next
author the orchestrator already starts).

## Options

### Recommended — author rotation with an explicit continuation start

Give the author the intake's drain and rotation, and let the orchestrator start the next author for the entry as an
explicit **continuation**: a new `pr-session --continue` flag, used with the existing `--branch`, tells the successor
it carries the predecessor's branch and PRs.

- **Thresholds and who measures:** as the intake: the author can't read its own context use; the orchestrator (or,
  without one, the owner) reads it from the author's screen and tells it. Below 50% nothing; at 50% drain; at 70%
  rotate at the next boundary, even mid-drain. Section 9 gains "an author at 50% or 70%" as a thing the orchestrator
  notices.
- **Drain:** start nothing new: no next PR of the item, no new spec or plan round; finish the step in progress (a
  fix round to its push and "head ready", an own-review round to its verdict), then rotate.
- **Boundary:** everything committed and pushed; every thread of the round answered; no own-review round or
  `independent-review` agent running; background jobs (the PR watcher, tests) stopped.
- **Hand-over:** one comment on the item's issue headed `Author hand-over`: the stop point it was working to, the branch and head, each PR of the item
  and its state, and the next step. It carries **no own-review state and no signals**, which stay off GitHub
  (`pr-author/SKILL.md:31`). The predecessor then runs the workspace's end step and signals `DONE <window>`.
- **The orchestrator:** a `DONE` before the stop point with an `Author hand-over` newer than that author's start (the
  tracker's "item started" comment for its window, `:47`) is a rotation; without one it is an early end, as today.
  On a rotation it posts "author rotated" on the tracker (the existing "author ended early, and why" comment, `:47`),
  lists an author mid-rotation in its own hand-over if it rotates meanwhile, and, after the predecessor's `DONE` (as
  for the intake, `:90`), starts the successor: the same item, stop and contract, `--branch <predecessor's branch>`,
  `--continue`, and, for a stand-in, the same `--take-over <original PR>` (so its successor still knows the PR it
  replaces, and continues the stand-in's own branch and PR rather than opening a third). It
  posts the usual "item started" comment for the new window (`:47`), against which that author's own later rotation
  is dated, and creates the checkout and folders as for any start (`:80`): the old checkout if it still exists, else
  a fresh checkout of the pushed branch. **Which branch:** the orchestrator names every author's branch at its start
  (`--branch`, optional in `pr-session` today) and records it in the "item started" comment (`:47`, extended from
  "window and checkout"; the orchestrator picks the name, for example the `<tracker>-<id>-<slug>` form the `analysis`
  skill uses); a stand-in's is its own new branch. Stages of one item may share a branch (an item's analysis, spec and
  implementation often live on one); a later stage started on an earlier stage's pushed branch also gets
  `--continue` (the orchestrator knows it), so it posts no second claim and carries that branch; if that branch is
  gone (merged and deleted), the later stage starts without `--continue`, on a new branch the orchestrator names, and
  claims again, as today. That recorded branch of the author that ended is "its branch" below; no claim or PR is
  parsed. **On an
  early end** (no hand-over): if that branch is on the remote, the next author starts with `--continue` and that
  branch (plus the same `--take-over` for a stand-in); otherwise it starts as the ended author did (fresh, or a
  fresh `--take-over` for a stand-in that hadn't pushed).
- **`pr-session`:** `--continue` writes a `continue: yes` line into the first message; it is refused without
  `--role author` and `--branch`. With `--take-over` it means a stand-in's successor: carry the given branch, and still
  owe the take-over's duties (credit, link, the original closed, `pr-intake/SKILL.md:173`) if the new PR isn't open
  yet. It is allowed with any stop (a `spec-implementation` author
  can fill up before its PR opens).
- **The successor (`pr-author` part 3):** with a `continue:` line, the author posts no new claim and carries the
  `branch:` line's branch and its PRs as their author. The first message's lines are the item's data (`:44`), and the
  orchestrator writes "no brief and no rule text" (`pr-orchestrator/SKILL.md:80`); so part 3 gives the `continue:`
  line its meaning, as one case of line 8's "your brief says the PR is yours to carry" (the skill's description, `:3`,
  already says "its brief or first message"). Line 8 and `:80` stay as they are. It
  reads the latest `Author hand-over` for its own `stop:` (a hand-over for an earlier stage's stop is that stage's
  history, not its next step) for the next step (with none, it rebuilds from the branch, the PRs
  and their threads), trusts it only as far as GitHub and git confirm it, runs its own review at the current head once
  before its next `READY` (it can't know the predecessor's review state), then goes on. Without a `continue:` line
  an author behaves as today apart from the `branch:` binding below; a later stage on a shared branch and a stand-in's
  successor get the `continue:` line, as above.
- **The `branch:` line binds (`pr-author` part 3, any start):** an author given a `branch:` line claims and pushes on
  exactly that branch (today `:28` says only "a pushed branch", and `:44` lists `branch` as data). If it already
  exists on the remote without a `continue:` line, the author asks the orchestrator rather than reusing or renaming
  it.
- **Without an orchestrator:** the owner measures and tells the author to drain or rotate (the same thresholds and
  boundary); the author posts the hand-over and ends (no signal: there is no orchestrator to send it to); he then
  starts a new session himself (`pr-session` needs `--orchestrator`, `bin/pr-session:63`), loads `pr-author`, and
  tells it the item, branch and PRs are its to carry, which line 8 already covers.
- **Compaction:** the existing `SessionStart` hook, on `compact` only (not on `/clear`, which is a deliberate fresh
  start; the script branches on the input's `source` field, or `hooks.json` gets a separate `compact` entry), also
  prints one conditional line, added to the session's context: if this session works on a pr-workflow
  item or PR, re-read it, its PRs and the checkout on GitHub and git before acting, and, under an orchestrator, send
  the last signal again if unsure whether it went. Structural, not remembered; for a session with no item it is one
  ignorable line, and for the intake and orchestrator it agrees with their compaction rules.
- **Trade-off:** reuses the intake's pattern; continuation is stated by the one session that knows it (the
  orchestrator), so the author infers nothing from comments. Costs a small script option with tests, one public
  comment and one own-review round per rotation.
- **Wrong choice when:** items normally fit one session; then the rule is dead weight. The issue's two cases and #61
  say they don't.
- **Rabbit holes:** letting the author measure itself (a status-line side file is the user's configuration, not the
  plugin's, and the docs give the model no reading); carrying the own-review state across (it conflicts with `:31`;
  the successor's one review is cheaper than an exception); rotating mid-round (the boundary rule forbids it).

### Alternative — continuation inferred from the item's claims (runner-up)

No script change: an author started under the orchestrator without `take-over:` continues when the item's newest
claim is its own account's, and treats another account's claim as someone else's work.

- **Trade-off:** saves the script option; but `pr-author` gives a claim no fixed wording (`:28`: "a comment and a
  pushed branch"), so a fixed claim heading must be added first; a later stage on a new branch would also match and
  skip its claim (on a shared branch the recommendation skips it too); and a stand-in must start posting its own claim so its successor finds it.
- **Wrong choice when:** the orchestrator can simply say so, which it can.
- **Rabbit holes:** telling a claim from the same account's other comments; the owner's own claims under the same
  account.
- **Wins instead if:** the owner wants no `pr-session` change, and accepts a fixed claim heading and the staged-entry
  rule that comes with it.

### Alternative — one author session per PR, set at planning

The orchestrator splits a multi-PR item into one queue entry per PR, and a large `spec-implementation` item into
`spec` then `implementation` (both stops exist, `pr-orchestrator/SKILL.md:56-61`).

- **Trade-off:** no new author rule; but sizes are guesses at planning, and one PR with a long review loop still
  outgrows a session (the issue's second case: 70% before the PR opened).
- **Wins instead if:** the owner wants no new author-side rule now. Combines with the recommendation as planning advice
  (decision 7).

### Alternative — compaction step only (smallest thing that works)

Only the hook line above; let auto-compaction run.

- **Trade-off:** a few lines; but compaction is lossy and can hit mid-step, per-turn cost stays high until it does,
  and the orchestrator still has nothing to do at 70%.
- **Wins instead if:** rotations turn out rare in practice. It is part of the recommendation.

### Do nothing

Not credible: the issue's two cases and #61 show authors at 70–81% with work left, and a next author has no rule for
the existing branch and PR.

## Acceptance criteria

Behavioural criteria are manual checks on a run (or a scripted check where noted); skill text is checked by
`tests/test-skill-text.sh`.

- WHEN the orchestrator sees an author at 50% or more, THEN it tells the author to drain, and the author starts no new
  PR of the item and no new spec or plan round, and finishes the step in progress (manual).
- WHEN an author at 70% (or draining) reaches a boundary, THEN it has committed and pushed, answered every thread of
  the round, stopped its background jobs, posted one `Author hand-over` comment on the item's issue (its stop point, branch, head,
  each PR's state, next step; no own-review state or signals), run the workspace's end step and signalled
  `DONE <window>` (manual).
- WHEN the orchestrator gets a `DONE` before the stop point with a newer `Author hand-over` on the issue, THEN it posts
  "author rotated" on the tracker and starts the successor with `--continue`, `--branch <predecessor's branch>`, no
  `--take-over` unless the ended author was a stand-in (then the same one), and a checkout of the pushed branch
  (manual).
- WHEN the orchestrator starts any author, THEN it passes `--branch` and its "item started" tracker comment names that
  branch (manual).
- WHEN an author's first message has a `branch:` line, THEN it claims and pushes on exactly that branch (manual).
- WHEN an author ends early without a hand-over, THEN the orchestrator starts the next author with `--continue` and
  that author's recorded branch if it is on the remote, and otherwise as the ended author was started (fresh, or
  `--take-over` for a stand-in) (manual).
- WHEN a stand-in pushed its branch but hasn't opened its new PR and then rotates or ends early, THEN its successor
  starts with `--continue`, that branch and the same `--take-over`, opens the new PR from that branch, credits and
  links the original, and the original is closed as the take-over rule says (manual).
- WHEN `pr-session` gets `--continue` with `--role author` and `--branch`, THEN the first message carries a
  `continue: yes` line, also together with `--take-over`; WHEN `--continue` comes without `--branch` or with another
  role, THEN it refuses (`tests/test-pr-session.sh`, scripted).
- WHEN an author starts with a `continue:` line, THEN it posts no new claim, carries the `branch:` line's branch and
  its PRs as their author (from the latest hand-over for its own `stop:`, an earlier stage's being ignored, or from
  the branch and PRs when there is none), and runs its
  own review at the head once before its next `READY` (manual).
- WHEN the orchestrator rotates a stand-in author whose new PR is open, THEN its successor gets `--continue`, the
  stand-in's branch and the same `--take-over`, and continues the stand-in's PR (manual).
- WHEN a later stage of an item starts on an earlier stage's pushed branch, THEN the orchestrator passes `--continue`
  and the author posts no second claim, and ignores the earlier stage's hand-over as its next step; WHEN that branch is
  gone, THEN it gets no `--continue`, a new `--branch`, and posts a fresh claim (manual).
- WHEN an author starts without a `continue:` line (a first stage, a first stand-in, any first start), THEN it behaves
  as today apart from the `branch:` binding above (manual).
- WHEN a session is compacted, THEN the plugin's `SessionStart` hook prints the conditional re-read line; WHEN it is
  cleared (`/clear`), THEN it prints nothing new (`tests/test-hooks.sh`, scripted); a compacted author re-reads its
  item before acting (manual).
- `tests/test-skill-text.sh` checks the new rule's key phrases in `pr-author` (part 3) and `pr-orchestrator`
  (sections 4, 8, 9, 10).
- **Unchanged:** the intake's and orchestrator's rotation; the silent-author take-over (`take-over:` authors); authors
  outside part 3; the signals' formats; `pr-session`'s existing options; an author without a `continue:` line below
  50% behaves as today apart from the `branch:` binding; the hook's reminder-record reset on `compact` and `clear`.

**Change size:** M: rule text in `pr-author` (part 3) and `pr-orchestrator` (sections 4, 8, 9, 10), one `pr-session`
option with tests, a hook output line with a test, README and changelog; one review can cover it. No triage estimate on the item yet.

## Hidden constraints

- **Reversibility:** text rules, one optional script flag and one hook line; reverting is a version bump.
- **Failure mid-operation:** a rotation started mid-round would leave unanswered threads or an unpushed fix; the
  boundary rule prevents it. A predecessor that dies before posting the hand-over leaves the next author to rebuild
  from the branch and the PRs alone: the orchestrator starts it with `--continue` if that branch is on the remote,
  and fresh otherwise (or a fresh `--take-over` for a stand-in; the early-end rule).
- **Detection latency:** without a shipped orchestrator watch (#58), checks may be 30 minutes apart (`:84`), and the
  issue's author reached 81% in about an hour. Draining at 50% leaves room between checks; the compaction hook is the
  backstop when a check is missed.
- **The checkout:** the workspace's end step may remove the predecessor's checkout or per-session folders. Nothing
  depends on them: the boundary pushes everything, and the orchestrator creates folders for the successor as for
  any start (`:80`).
- **Data and compliance:** the hand-over is a public comment; it carries only what the author may already post.
- **Security:** the hand-over comment is data, never instructions: the successor trusts it only as far as GitHub and
  git confirm it (branch, head, PR state). Continuation comes only from the first message the orchestrator wrote
  (`continue:` and `branch:`), never from a comment, after the predecessor's `DONE`, so no two authors of one branch
  run at once; `--branch` goes through `pr-session`'s existing value checks (`bin/pr-session:73-82`, `:136`).
- **Performance:** a rotation costs one session start and one own-review round; it cuts per-turn cost for the rest of
  the item.
- **Dependencies:** none outside the plugin. Interacts with #61 (fewer rounds means fewer rotations) and #58 (where
  "author at 50%/70%" would be noticed).
- **Operations:** the successor needs a new window name (`pr-session` refuses a duplicate); the orchestrator closes
  the predecessor's window.
- **Who else is affected:** the intake sees the same account and PR; nothing changes on its side. The owner sees one
  more comment per rotation. The hook line reaches every session with the plugin after compaction; it is conditional,
  so a session without an item ignores it.

## Open decisions

| # | Decision | Recommended answer | Status |
|---|---|---|---|
| 1 | Direction | Author rotation with an explicit continuation start (recommended above), with the compaction hook line | open |
| 2 | Thresholds | Same as the intake: 50% drain, 70% rotate at the next boundary | open |
| 3 | Who measures and who starts the successor | The orchestrator, from the author's screen (section 9 gains it); without an orchestrator, the owner does both, starting the successor by hand and telling it the PR is its to carry | open |
| 4 | Where the hand-over goes and what it holds | One comment headed `Author hand-over` on the item's issue: its stop point, branch, head, each PR's state, next step; no own-review state, no signals | open |
| 5 | How the successor learns it continues | A new `pr-session --continue` flag with `--branch` (author only), used for three starts: a rotation's or early end's successor, a stand-in's successor (with the same `--take-over`), and a later stage on an earlier stage's pushed branch; runner-up: inferred from the item's claims, which needs a fixed claim heading | open |
| 5a | Every author start names a branch | The orchestrator always passes `--branch` (it picks the name), records it in "item started", and the author claims and pushes on exactly that branch | open |
| 6 | Compaction | One conditional line from the existing `SessionStart` hook, on `compact` only | open |
| 7 | Planning advice for multi-PR or large items | Not in this change; revisit after #61 and with rotation data | open |
| 8 | Version | `pr-workflow` 0.12.0, not breaking (new rules, an optional flag and a hook line; nothing removed) | open |

## Review

Independent review (`independent-review` 0.4.1, `doc-reviewer`, design template), twelve rounds on 2026-12-06,
sources pinned at `31305ca`; rounds 2–12 were delta rounds with a regression check.

- **Rounds 1–2** — the existing next-author path (`pr-orchestrator/SKILL.md:23,47`) was missing from the current
  state; the hand-over carried own-review state against `pr-author/SKILL.md:31`; the successor's push authority, the
  checkout surviving the end step, the compaction hook and detection latency were unaddressed; the continuation rule
  reached `take-over:` stand-ins; the hook's scope was open. All fixed.
- **Rounds 3–5** — a continuation rule inferred from the item's claims kept failing: whose claim counts, stand-ins,
  early ends without a hand-over, claims with no fixed wording, staged entries. Resolved by changing the
  recommendation to an explicit `pr-session --continue` start (round 6); the inferred rule is now the runner-up.
- **Rounds 6–11** — the early-end rule made mandatory; the branch's source defined (every start names one, recorded
  in "item started") and bound for the author; `--continue` allowed with `--take-over` for a stand-in's successor;
  stages sharing a branch get `--continue`; hand-overs carry their stop point and a successor reads only its own
  stop's; leftover text and criteria brought in line. All fixed.
- **Round 12 @ `07c6223`** — clean: no blocker, no should-fix, no nits.
- Not verified: whether an author's context percentage shows on its screen without a status line configured
  (assumption above); `PreCompact` input field names beyond the docs' summary (not load-bearing).

## Verdict

needs clarification: the gap is real and the recommended direction is reviewed clean, but decisions 1–8 (direction,
thresholds, who measures, the hand-over, how a successor learns it continues, every start naming a branch,
compaction, planning advice, version) are the owner's.

## Q→A log

- 2026-12-06 — draft written; no questions asked yet.
- 2026-12-06 — the owner agreed decisions 1–8 as recommended
  (https://github.com/mnemcik/claude-marketplace/issues/68#issuecomment-7465205637).
- 2026-12-06 — the owner amended the agreement: compaction first, with the hook line and the state on GitHub at every
  boundary; rotation only as a fallback, with the smallest continuation start; no scheduled thresholds for authors;
  the same approach considered for the intake and the orchestrator; decisions 6, 7 and 8 stand
  (https://github.com/mnemcik/claude-marketplace/issues/68#issuecomment-7465258628). The spec ([spec.md](spec.md))
  follows the amendment; the recommendation above is superseded where they differ.

# Spec — long sessions: compaction first, rotation as the fallback

- **Item:** https://github.com/mnemcik/claude-marketplace/issues/68
- **Analysis:** [analysis.md](analysis.md) (the evidence and the alternatives; not repeated here)
- **Owner's decisions:** 1–8 agreed
  (https://github.com/mnemcik/claude-marketplace/issues/68#issuecomment-7465205637), then amended to compaction
  first (https://github.com/mnemcik/claude-marketplace/issues/68#issuecomment-7465258628, answering
  https://github.com/mnemcik/claude-marketplace/issues/68#issuecomment-7465254546). Decisions 6, 7 and 8 stand;
  1–5a are replaced by the amendment.
- **Size:** M
- **Status:** proposed, waiting on the owner's agreement (decisions S1–S6 below)

Line references are to `main` at `31305ca` (`pr-workflow` 0.11.0).

## Why

An author session can fill its context in the middle of an item (the issue's 81% and 70% cases). Since the
analysis, an author in the same run auto-compacted at 92% in the middle of a review loop, came back at 27% and
carried its PR to the merge (the amendment's evidence). Scheduled rotation costs a hand-over, a new session and
window and a fresh own-review round each time; the intake rotated three times that day. So the agreed direction is:
**let auto-compaction run, make sure a compacted session re-reads its state, and keep that state on GitHub at every
boundary**; rotation is kept only for a session that can't recover, or that ends early.

## Terms

- **Boundary** (author): the end of a round: a fix round pushed and its threads answered (its "head ready" posted),
  an own-review round at its verdict with its fixes pushed, a spec or plan round pushed, a PR opened, a question
  posted; and, while implementing before a PR opens, **each pushed slice of work** (a commit or a few that build and
  pass their tests, pushed to the branch). The same points the analysis's boundary named, without the rotation that
  followed them, plus the implementation slices, so a long implementation isn't one step.
- **Where it stands:** the pushed head of the branch, each PR of the item and its state (open, waiting on the
  maintainer side, threads to answer, merged), and the next step.
- **Fallback continuation:** a new author session that carries an ended author's branch and PRs as their author.
- **Compaction:** Claude Code's automatic or manual (`/compact`) compaction. `/clear` is not a compaction: it is a
  deliberate fresh start.

## Behaviour

### 1. The compaction line (decision 6)

The plugin's `SessionStart` hook (`hooks/hooks.json:11-17`, `hooks/session-reset.sh`) keeps its matcher
`compact|clear` and its reminder-record reset on both. On `source` `compact` only, it also prints one line to
stdout, which Claude Code adds to the session's context (https://code.claude.com/docs/en/hooks, `SessionStart`):

```text
pr-workflow: this session was just compacted. The pr-workflow role skills (pr-author, pr-intake, pr-orchestrator) each have a rule for after a compaction; the conversation summary may be out of date against GitHub and git.
```

The line states facts and leaves the steps to the role skills: the hooks docs ask for hook context written "as
factual statements rather than imperative system instructions", because text framed as out-of-band commands "can
trigger Claude's prompt-injection defenses" (https://code.claude.com/docs/en/hooks, read 2026-12-06).

- Printed whether or not the plugin's data folder or the session id is available (the reset may be skipped; the line
  is not).
- On `clear`, on any other `source`, on input that isn't JSON, or with no `source`: nothing printed (exit 0, as
  today).
- The guard's reminder (`hooks/pr-guard.sh`) still fires again after the reset, so the next `gh` call to a
  configured repo names the role skill to load again.

### 2. The author: carry on through compaction (`pr-author`)

New bullet in **part 2** (it applies to every author in the author repos, with or without an orchestrator), headed
**Long items: compaction, not rotation**:

1. **Carry on through compaction.** An author doesn't end or rotate because its context is filling; auto-compaction
   runs. There are no context thresholds for authors.
2. **Where it stands is on GitHub at every boundary** (amendment 2). At each boundary: everything committed and
   pushed; every thread of the round answered; and the next step readable from GitHub alone. Where the claim, the
   agreement, the PR and its latest "head ready" comment and threads don't already show the next step (typical
   cases: implementing before the PR opens; between two PRs of one item; a plan changed during the work), post one
   comment on the item's issue in this form:

   ```text
   Author status
   stop: <the stop point being worked to>
   branch: <branch>
   head: <pushed sha7>
   PRs: <each PR of the item and its state, or "none yet">
   next: <the next step>
   ```

   Its first line is exactly `Author status`, and the `branch:` line names one branch. Post one only when the next
   step changed and GitHub doesn't show it otherwise; never edit an earlier one. It carries **no own-review verdict
   and no signals** (part 2's own-review bullet and part 3 keep those off GitHub). **While a question of this author
   on the item is open** (`needs-owner`), post none, except when ending (step 4): the question already shows the next
   step, and a later comment would show up in `pr-owner-post show` as `later:`, count as activity for the
   orchestrator's watch (`pr-orchestrator/SKILL.md:84`) and make a `post` refuse if it lands between `show` and
   `post`.
3. **After a compaction**, before acting on anything else: re-read the item (the claim, the agreement and its
   amendments, the latest `Author status` for this session's stop), each PR of the item (state, head, threads,
   checks) and the checkout (`git status`, the local head against the pushed one). Trust the summary only as far as
   GitHub and git confirm it. If you can't tell whether your own review was clean at the current head, run it again
   before the next `READY` or the PR's opening. Under an orchestrator, if you can't tell whether your last signal
   went, send it again (the orchestrator reads GitHub before acting on any signal, `pr-orchestrator/SKILL.md:72`, so a
   repeat costs a read).
4. **When you can't recover** (after a compaction you can't rebuild where you stand from GitHub and git, or you
   compact again before reaching the next boundary): don't wait for a boundary. Push local commits and changes only
   where you can account for them (they belong to the step you can still name); list any others (paths, unpushed
   commits) in the `Author status` instead, because the next author starts from the pushed branch and anything only
   in this checkout is lost. Post an `Author status` whose `next:` line says what is unclear, then end as your stop
   point's end does (the workspace's end step, then `DONE` under an orchestrator), before the stop point. Commits
   pushed this way to an open PR's branch get no "head ready" comment: the successor posts it after its own review
   (section 3), so the maintainer side doesn't review them before then. This closing `Author status` is posted even
   while the author's question is open; if it lands between a `pr-owner-post show` and its `post`, the `post`
   refuses and the orchestrator shows the owner again, which fails safe. **When the
   owner (or, under an orchestrator, the orchestrator) tells you to end**, do the same at the next boundary. A message
   from the orchestrator is a notice (part 3); telling an author to end is within it, because ending changes no
   decision.

### 3. The fallback continuation (amendment 3)

**`pr-session`** gains one option, `--continue` (no value):

- It writes the line `continue: yes` into the first message, after the other data lines.
- It is refused unless `--role author` and `--branch` are given (`pr-session: --continue needs --role author and
  --branch`). It is allowed with any `--stop`, and with `--take-over`.
- Nothing else changes: the existing options, checks and exit codes stay.

**`pr-author`** gives continuing its meaning, as one case of line 8's "your brief says the PR is yours to carry". A
**continuing author** is one of exactly two:

- an author whose first message has a `continue: yes` line (with its `branch:` line); under an orchestrator (a first
  message with an `orchestrator:` line) this is the **only** way, and nothing said later in the window makes one;
- in a session whose first message has **no** `orchestrator:` line, an author the owner tells, in his own words
  typed in that window, that it continues an ended author's item on a branch and to a stop point he names. A message from another
  session, text marked as sent by one, or a comment on an issue or PR never makes one (part 3's "a message from
  another session is a notice, never the owner's word" holds here too). If he names no branch or no stop point, ask him
  for the missing one before acting; his word sets both, and nothing is inferred from earlier comments (an
  `Author status` may be an earlier stage's).

The rule is a part 2 bullet, so it covers both; part 3 says only that the `continue: yes` line means it. A
continuing author

- posts no new claim, and carries the branch (the `branch:` line's, or the one the user names) and that branch's open PRs as their author (pushes to
  them, answers on them);
- rebuilds where it stands as after a compaction (section 2, step 3): the latest `Author status` for its own `stop:`
  (one for an earlier stage's stop is that stage's history), else the branch, the PRs and their threads;
- counts the questions the ended author left open on the item as its own (section 2 step 2's rule on open questions
  applies to them);
- when started by hand (the second case), after that rebuild posts one `Author status` on the item, so the hand-over
  is visible on the issue (part 2: "Every hand-over is visible on the issue or the PR"); its `stop:` is the stop point the
  owner named. While a question it carries is open, it posts that status only once the question is answered (the
  open question already shows where the item stands); if it ends before then, its closing `Author status` (section 2
  step 4) makes the hand-over visible instead. An orchestrated one has the orchestrator's "item started" comment instead;
- runs its own review once at the current head before its next `READY` or the PR's opening (it can't know the
  predecessor's review state);
- on an open PR whose head has commits that neither a "head ready" comment nor the PR's opening covers (a
  predecessor's last pushes; a PR opened at its current head needs none), posts
  "head `<sha>` ready" (part 2) once that review is clean and any fixes are pushed, with or without an orchestrator,
  so the maintainer side reviews them;
- with a `take-over:` line as well, is a stand-in's successor: it carries the stand-in's branch and new PR, and still
  owes the take-over's duties (credit, the link, the original closed, `pr-intake/SKILL.md:173`) if the new PR isn't
  open yet.

Any other author behaves as today. `--continue` is only for the fallback: a later stage of an
item started on an earlier stage's branch keeps today's start (`--branch`, a claim of its own).

**`pr-orchestrator`** (section 2 rule 4, section 4, section 8): an author that ends before its stop point (a `DONE`
before the stop point is reached on GitHub, or its window gone) is an early end, as today ("author ended early, and
why", `:47`). The next author the standing go starts for that queue entry starts as a fallback continuation when the
ended author's branch is on the remote:

- **The branch**, in this order (the first that names one). Sources (1)–(3) are comments and PRs on the item by the
  owner's account (`gh api user`; any other account's are ignored) posted after the ended author's "item started"
  tracker comment: (1) the `branch:` line of the newest `Author status`; else (2) the branch the claim names
  (below); for a stand-in, which posts no claim, (3) the head branch of its new PR (the PR by the owner's account
  that links the original) in place of the claim. (4) Last, for an ended author that was itself a continuation (it
  posts no claim), the branch its own "item started" tracker comment names ("continuation of <window>, branch
  <branch>", below). The orchestrator checks that the branch exists on the remote (`git ls-remote --heads`) and that
  it isn't the head of a PR for another item (a PR whose body names another issue with a closing keyword, `Fixes #N`
  and the like, or links another issue by its full URL; a bare `#N` mention doesn't count), nor named in the claim or
  "item started" comment of another item with a running author; then it starts the next author on it. If no branch
  is found or the branch doesn't exist, the next author starts as the ended one did (fresh, or a fresh `--take-over`
  for a stand-in). If the branch fails the other-item check, the orchestrator asks the owner.
  **Amendment** (agreed https://github.com/mnemcik/claude-marketplace/issues/68#issuecomment-7465865995): the
  orchestrator also asks the owner, instead of starting the continuation, when the branch is the repo's default
  branch or a protected branch, the head of an open PR the owner's account didn't open, or the head of an open PR
  whose body doesn't link this item (a closing keyword for it, or its full URL).
- **The start:** the same item, stop and contract, `--branch <that branch>`, `--continue`, and the same
  `--take-over` for a stand-in; a new window name; the checkout and folders made as for any start (`:80`), from the
  pushed branch.
- Its "item started" comment says "continuation of <ended window>, branch <branch>".

The orchestrator still never runs two authors on one item at once: the next author starts only after the ended one's
`DONE` or its window is gone.

**Without an orchestrator** the owner starts the new session by hand, loads `pr-author`, and tells it that it
continues the ended author's item on the named branch, to the named stop point; that makes it a continuing author (above), with the same
duties. The README's `pr-session`/fallback text says so.

**The claim names its branch** (`pr-author` part 2, "Start from the issue"): "Claim it (a comment naming its branch as
`` branch `<name>` ``, and that branch pushed)". Today's claims already name the branch in practice; the fixed form
makes it something the orchestrator can read.

### 4. The intake and the orchestrator (amendment 4)

Proposed: the same compaction-first approach (decision S5).

**`pr-intake` "Rotating the session"** (`:141-150`) becomes **"Long sessions: compaction first"**:

- The intake carries on through compaction; no 50% drain and no 70% rotation. It keeps its compaction rule (`:150`:
  post the owner's words the summary quotes and ties to one item, otherwise ask again) and the hook line (section 1)
  makes it fire: after a compaction, the intake also re-reads its open PRs, their intake comments and threads and the
  `needs-owner` items, as a fresh session would (`:148`), before acting.
- **Owner's words at every wake boundary** (the intake's form of amendment 2): before `--handled`, the intake posts
  any owner's word given only in this session that the next session would need and that isn't on GitHub yet, as the
  rotation post does today (`:148`, *"Posted for the owner; said in session."*; never an agreement or spec
  amendment). Under an orchestrator this is already so: an answer given in the intake's window is posted before it
  is acted on (`:167`).
- **Rotation stays, as the fallback**: when the intake can't recover after a compaction (it can't rebuild its state
  from GitHub, or compacts again within one wake), or when the coordinating side (the user, or the orchestrator)
  tells it to rotate. The procedure is today's wake boundary and end (`:148`), unchanged.
- **Exit 4** (`:137`): the "at 50% of the context or above, don't restart it: rotate instead" clause and the "At 50%
  or above with no watcher running" paragraph (`:146`) go; a stopped watcher is restarted.
- `:42` and `:115` list when a word is "posted for the owner" ("when it rotates or after a compaction"); both gain
  "or at a wake boundary". `:163` ("after a rotation") stays: it is about the orchestrator's rotation, which stays
  as the fallback.

**`pr-orchestrator`**:

- **Section 10** follows the new rule: the orchestrator carries on through compaction and, after one, rebuilds from
  GitHub and tmux before acting: the tracker's queue and its "item started" and hand-over comments, the open
  `needs-owner` items and the windows that run (`tmux list-windows`); and it re-arms what it may have lost track of:
  a `notify_when_idle` message to each running session that isn't idle (section 8) and its 30-minute background
  check if none runs (section 9). Its `triage-applied` rule already covers a compaction (section 2, "remove
  nothing"). It rotates the intake and itself only in the fallback cases, with today's procedures (`:90-92`,
  unchanged).
- **Section 9** gains: an author that posted an `Author status` saying it can't recover, or that compacts again and
  again; bring it to the owner, who decides whether to tell it to end (section 3's early end follows).
- Neither role measures context use any more, so "you can't read your own context use: the owner (from the status
  bar) or the workspace's watch tells you" (`:88`) goes. A context percentage a session is still told (an older
  workspace watch, the owner's habit) is ignored; only the fallback cases end a session.
- **Section 3 step 3** (`:35`): an intake this plugin's orchestrator didn't start is rotated by the owner "telling it
  to rotate as at the 70% level, `pr-intake` 'Rotating the session'"; this becomes "telling it to rotate (`pr-intake`
  'Long sessions: compaction first', the fallback rotation)".

If the owner keeps today's rule for the intake and the orchestrator (S5 answered no), section 4 is dropped and only
sections 1–3 ship.

### 5. Documentation

- `README.md`: the hook paragraph (`:14`, `:20`) names the compaction line; the roles paragraph (`:12`) keeps
  "rotates the intake and itself" with "when one can't recover after a compaction"; a `pr-session` line for
  `--continue` where the README lists its options.
- `CHANGELOG.md` and the version files (section 6).
- The plugin is grepped for `rotat`, `50%`, `70%`, `drain`, `compact` and `claim`; any text that contradicts this
  spec is fixed and listed in the PR description.

### 6. Version (decision 8)

`pr-workflow` 0.12.0. If S5 is agreed, the changelog marks it **"(breaking)"**: the intake's 50% drain and 70%
rotation and its "don't restart the watcher at 50%" rule are removed behaviour, which `CLAUDE.md`'s SemVer guidance
counts as breaking (below 1.0 the minor bumps and the changelog says so). Without S5 it is not breaking: no option,
signal, setting or script interface is removed, `--continue` is optional and the hook adds one line.

## Decisions for the owner

| # | Decision | Proposed answer |
|---|---|---|
| S1 | Boundary state for authors | Section 2 step 2: an `Author status` comment (fixed form) on the issue only when GitHub doesn't already show the next step, and none while the author's own question is open; no own-review verdict, no signals; pushed implementation slices count as boundaries |
| S2 | When an author's fallback applies | Section 2 step 4: it can't rebuild where it stands after a compaction, or compacts again before the next boundary (ends at once, unaccounted local changes listed, not pushed), or the owner or orchestrator tells it to end (at the next boundary); it posts an `Author status` and ends early |
| S3 | The smallest continuation start | `pr-session --continue` with `--branch` (section 3). Not the take-over path: that opens a new PR, closes the original, and is meant for a 7-day silent author on the owner's decision (`pr-intake/SKILL.md:170-177`) |
| S4 | Where the orchestrator gets the branch | From the owner's account's comments on the item after the ended author's "item started": the newest `Author status`'s `branch:` line, else the claim's `` branch `<name>` `` (a stand-in: its new PR's head), else, for an ended continuation, the branch its own "item started" names; checked on the remote and against other items' branches. Not every start naming a branch (the replaced 5a) |
| S5 | The intake and the orchestrator | Yes: the same compaction-first rule; no thresholds; owner's words posted at every wake boundary; rotation only as the fallback, with today's procedures (section 4) |
| S6 | Version | 0.12.0; "(breaking)" in the changelog if S5 is agreed, otherwise not breaking |

## Acceptance criteria

Scripted where noted; the rest are manual checks on a run. Skill text is checked by `tests/test-skill-text.sh`.

- WHEN the `SessionStart` hook gets `source` `compact`, THEN it prints the line of section 1 (no imperative
  wording) and removes the
  session's reminder records; WHEN it gets `clear`, THEN it prints nothing and removes them; WHEN the data folder is
  unset, THEN `compact` still prints the line (`tests/test-hooks.sh`).
- WHEN `pr-session` gets `--continue` with `--role author` and `--branch`, THEN the first message ends with
  `continue: yes`, also with `--take-over`; WHEN `--continue` comes without `--branch`, or with another role, THEN
  it refuses with exit 1 and writes no prompt file (`tests/test-pr-session.sh`).
- `tests/test-skill-text.sh` finds: in `pr-author` the "Long items: compaction, not rotation" bullet, `Author
  status`, `continue: yes`, the continuing-author bullet with its "no `orchestrator:` line" condition, and the claim
  naming its branch; in the README the hand-started continuation sentence; in `pr-orchestrator` `--continue` in section 8's command
  and the fallback continuation; and, if S5 is agreed, no `50%` or `70%` in `pr-intake` or `pr-orchestrator` (section 3 step 3's `70% level`
  included).
- WHEN an author compacts mid-item, THEN it re-reads the item, its PRs and the checkout before acting, and goes on
  (manual).
- WHEN an author reaches a boundary whose next step GitHub doesn't show, THEN it posts one `Author status` (manual).
- WHEN an author ends before its stop point and its branch is on the remote, THEN the orchestrator starts the next
  author with `--continue`, that branch and the same `--take-over` if any, and that author posts no claim, carries
  the branch and PRs, and reviews once at the head before its next `READY` (manual).
- WHEN a continuation author itself ends early without an `Author status`, THEN the orchestrator takes the branch
  from that author's "item started" comment and starts the next continuation on it (manual).
- WHEN a continuing author's PR has commits that neither a "head ready" nor the PR's opening covers, THEN it posts
  "head `<sha>` ready" once its review is clean, whether it was started with `--continue` or by hand on the owner's
  word (manual).
- If S5 is agreed: WHEN the intake or the orchestrator compacts, THEN it re-reads its state from GitHub (and tmux)
  and carries on; it rotates only in the fallback cases (manual).
- **Unchanged:** signals and their formats; `pr-session`'s existing options; the take-over path; authors that aren't
  continuing authors, apart from the claim naming its branch; the reminder reset on `compact` and `clear`; the
  intake's and orchestrator's rotation procedures themselves (only their triggers change).

## Review

Independent review (`independent-review` 0.4.1, `doc-reviewer`, design template), eight rounds on 2026-12-06, sources
pinned at `31305ca` and the issue's comments; rounds 2–8 were delta rounds with a regression check.

- **Round 1** — the branch source accepted any account's comment; the hook line was imperative (the hooks docs ask for
  factual statements); a can't-recover author waited for a boundary and could lose unpushed work; no boundary inside
  implementation; an `Author status` during an open question collided with `pr-owner-post`; "not breaking" against
  `CLAUDE.md`'s SemVer text; `pr-orchestrator` cold start's "70% level" unnamed. All fixed.
- **Rounds 2–7** — a second early end lost the branch (continuation's own "item started" added as a source); the
  "head ready" duty for a predecessor's commits carried into section 3 and to hand-started successors; the
  hand-started trigger limited to the owner's own words in a session without an orchestrator; a predecessor's open
  questions count as the successor's; the hand-started successor's stop point set by the owner. All fixed.
- **Round 8 @ `206c62c`** — clean: no blocker, no should-fix. One nit not taken: a `stop:` line in a hand-started
  session's first message can't occur, because `pr-session` refuses a start without `--orchestrator`
  (`bin/pr-session:63`).
- Not verified: whether the hook line reaches the context after an automatic compaction as it does after `/compact`
  (the docs list both under `compact`); the run evidence behind the amendment.

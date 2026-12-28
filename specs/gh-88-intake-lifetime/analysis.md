---
title: "Analysis — a busy intake rotates after about one review"
created: 2026-12-24
item: "https://github.com/mnemcik/claude-marketplace/issues/88"
depth: full
covers: "#88, #5"
change_size: M
verdict: needs clarification
---

# Analysis — a busy intake rotates after about one review

## Question

In a busy run the intake (the session that triages, reviews, gates and merges) is replaced by a fresh one every 10 to 20 minutes, after about one review. Each replacement pays for a full start again and shows the owner the same open advisory questions again. What fills its context, and which one change makes it last longer? A "how" item: the owner already agreed the direction in #5 (read-only workers per pull request) on the condition that a measurement supports it. This is that measurement.

## Current state (evidence)

**How it works today** (`main` at `a361c6c`): one long-running session does everything (`plugins/pr-workflow/skills/pr-intake/SKILL.md:223`). It prepares every review round itself and hands only the reading of the code to reviewer subagents (`SKILL.md:98`). It stops taking new reviews at 50% of the context budget and must rotate by 70% (`SKILL.md:237-240`); the budget is the `context_budget_tokens` setting, 400,000 by default, so 200,000 and 280,000 tokens.

**Measurement.** All 66 finished intake sessions of 2026-12-18 to 2026-12-24 on one machine, from Claude Code's local session logs (read only). The size of the context at each request is exact (it is the usage the API reports). How a growth step divides over the texts that caused it is an estimate by text length. Median, with the 10th and 90th percentile:

| | Median | p10 – p90 |
|---|---|---|
| Time from start to the 200,000 drain level | 11 min | 5 – 48 min |
| Session length | 17 min | 9 – 65 min |
| Largest context | 240,000 | 219,000 – 262,000 |
| Correctness-review rounds started per session (mean) | 1.08 | 0 – 3 (full range) |
| Context before any work (system prompt, tools, workspace rules) | 64,000 | 64,000 – 65,000 |
| Context once the role skill and the workspace's own records are also read | 117,000 | |

65 of the 66 sessions reached the drain level.

**What fills an average session** (239,000 tokens at its end):

| Part | Tokens | Share |
|---|---|---|
| Before any work: system prompt, tools, workspace rules | 64,000 | 27% |
| **Work on pull requests**: reading them and their issues, the `independent-review` skill and its templates, writing briefs and findings, reviewers' reports | 57,000 | 24% |
| The workspace's own records | 25,000 | 10% |
| The `pr-intake` skill | 24,000 | 10% |
| The end step and hand-over | 18,000 | 7% |
| Everything else: watcher output, triage, hook texts, notices, commands, messages | 51,000 | 21% |

Inside "everything else":

- **Watcher wakes that led to no action**: 105 of 141, about 4,000 tokens each, 7,000 per session (3% of the context, 8% of the session's cost, because each one reads the whole context again).
- **The workspace framework's session-start reminder**: injected again on every prompt and every notification, about 10 times per session, about 2,300 characters each, so roughly 7,000 tokens (counted separately from the table above). The cause is `cg session start-gate`: it skips slash commands and quick questions, but not notifications or sessions that already did the steps (`internal/session/gate.go`, `Gate` and `SkipsPrompt`, in mnemcik/consigliere at `a25548e`).
- **Pull request reading that isn't a review:** the 11 sessions without a review round still hold about 26,000 tokens of this kind (triage, gate checks, answers to threads). So of the 57,000, between about 30,000 and 57,000 belong to the reviews themselves.
- **Repeated reads inside one session**: 4% of what tools returned. Not a cause.

**What this says:**

1. The start takes 117,000 of the 200,000 tokens, so only about 83,000 are left for work. Work on pull requests uses up to 57,000 of that.
2. Of what grows after the start, work on a pull request is the largest part by far; wakes without action are small. So #5's condition for building the worker is met, and #22 doesn't have to come first.
3. Rotating later doesn't save much by itself. A simple cost model on these numbers (cache write 2, cache read 0.1, output 5 per input token) puts the cost per unit of work 7% lower at a drain level of 250,000, and flat from there to 300,000. It does make rotations rarer.

**What a rotation costs:** in input-token equivalents, about 170,000 for the start and 150,000 for the end step, out of about 1.2 million per session: about a quarter.

**Repeated questions:** a fresh intake sends every open advisory question again at its start (`SKILL.md:270`), because advisories carry no label the orchestrator could search for. The orchestrator has no rule for a `QUESTION` it already has (`plugins/pr-workflow/skills/pr-orchestrator/SKILL.md:25`).

**Workers are technically possible:** a subagent can start subagents of its own, by default up to three layers deep, and in an interactive session a subagent waits for their results before it finishes ([Claude Code docs, "Let subagents spawn their own subagents"](https://code.claude.com/docs/en/sub-agents.md), read 2026-12-24). A worker that starts the two reviewers needs two layers. A subagent starts with about 23,000 tokens here (median of 139 reviewer runs), against 64,000 for a session.

It was also tried on 2026-12-24 (Claude Code 2.1.358): in a session started with `claude --agent` in tmux, a subagent started an `independent-review:code-reviewer` subagent and got its answer. #89 estimates that review subagents cost 4.2 to 4.6 times less than the same work in the main session.

**Couldn't verify:** a full review round, with containers, run from inside a worker.

**Recon checked:** the plugin's three role skills, hooks and `pr-watch`; the `independent-review` skill; the shared analysis in `specs/pr-workflow-gaps/analysis.md`; the cost look-back in #89; the framework's session-start hook; Claude Code's subagent docs; 66 session logs.

## Related issues

**Searched 2026-12-24:** all titles, open and closed in the last 90 days, in mnemcik/claude-marketplace (63 open, 29 closed), mnemcik/consigliere (127, 56), mnemcik/cg-extensions (49, 22) and mnemcik/cg-extensions-registry (1, 1). Text search over all issues of the four repos (rotation, context, drain, `pr-watch`, compaction, subagent, token cost, cold start; in mnemcik/consigliere also `start-gate`, `UserPromptSubmit`). Links followed from #88 and #5.

| Issue | What they have in common | What happens to it |
|---|---|---|
| #5 one intake session does all work in a single context (open) | The same problem; its agreed direction is the recommendation here, and it waited for this measurement | Solved here. Splitting triage into its own session stays with #2 |
| #22 `pr-watch` wakes for changes that need no action (open) | Wakes fill the same context | Stays its own item, next after the worker: 3% today, but the largest part the plugin can still cut once review work has moved out |
| #89 token cost isn't measured (open) | Same cost, whole flow | Stays its own item; gets these numbers as its intake part |
| #2 `pr-watch` doesn't watch issues (open) | Needed before triage can leave the intake | Stays its own item, unchanged |
| #3 `--handled` can lose a change (open) | A worker's result arrives after the wake that started it | Stays its own item; the worker must not make it worse (criteria below) |
| #90 review containers are cleaned up by hand (open) | The worker runs that cleanup; one that is cut off leaves containers and checkouts behind | Stays its own item. A session that crashes leaves them today too; its fix must also cover a worker's |
| mnemcik/consigliere#396 which context a session loads (open) | The same start-up cost and the same hook | Stays its own item. The repeated reminder is a separate, small defect: decision 3 |
| mnemcik/consigliere#418 cost grows with context (open) | Its numbers favour a hand-over at 200,000–250,000 tokens | Stays its own item; with decision 2 the drain level (225,000) is inside that range, the latest rotation (315,000) isn't |
| mnemcik/cg-extensions#102 mechanical steps run as agent turns (open) | Would cut the part the worker doesn't touch: wakes, triage reads, status blocks | Stays its own item. With #22 it is the next place to look for the sessions without a review |
| mnemcik/cg-extensions#45 the PR workflow as an extension (open) | Takes over this plugin's rules later | Stays its own item; it inherits the worker |
| #81 rotation levels (closed) | Its levels and its one setting limit the design | Outcome kept; decision 2 only uses the setting |
| #100 a fresh intake drains after one review (closed, duplicate) | The same problem | History |

**Looked at, left out:** #68 (authors only), #61 and #115 (an author's own review rounds), #58 (the orchestrator's watch), #99 (version changes), #23 and #50 (more wakes from CI and updates, but their cause is elsewhere), mnemcik/consigliere#350 (model per task), mnemcik/cg-extensions#97 (a standing usage record), mnemcik/cg-extensions#119 (idle sessions).

## Validity

| Question | Answer | Evidence |
|---|---|---|
| Does the problem exist? | Yes, and it is worse than "hourly": 17 minutes | The measurement |
| Is the expected behaviour right? | Yes: rotation is intended, one review per session is not | #81, #5 |
| Is it still current? | Yes, on 0.21.0 | #88, comment of 2026-12-24 |
| Is it the right problem? | Yes. The cause is a large start plus review work kept in the same context, not the rotation rule | The measurement |

**Verdict:** valid

## Options

### Recommended — one worker subagent per review round, with the budget raised to 450,000

- **What:** the intake starts a worker for each round of a pull request. The worker does the impact analysis and runs the correctness review (with the security lens where required) through `independent-review`, checks the findings, and writes the comments to post into files. It returns a short result. When the impact analysis finds a deviation the owner hasn't accepted yet, it returns that first and starts no review, so the owner can be asked; the next worker gets the owner's answer. A release pull request is always reviewed, because the owner's go comes after the review. The intake checks that the head hasn't moved, reads the drafts, posts them (one comment for every round, a clean one included, naming the head) and does everything else as today: gate, approval, merge, triage, releases, questions.
- **As decided in #5:** a worker never comments, labels, gates, approves or merges. It reads only the pull request, the default branch, the agreement and the maintainer's own record, never the author side's files.
- **How it fits the watcher and the rotation:**
  - Before a round, the intake posts a short comment with a fixed first line (`Intake review started`) and the head. Only then does it mark the wake handled, so other changes still reach it while the worker runs. Every outcome (clean, findings, a deviation, a failure) ends in a comment that names the same head. A fresh intake looks at its start for a started round without an outcome and runs it again. This is a **new rule**. It replaces today's safety net, where an unfinished wake is reported again, and it needs no guess about which head is ready.
  - From the drain level the intake starts no new worker. A running one may finish at either level, as a review round in progress may today; waiting adds about 5,000 tokens.
  - At most two workers at once, because each runs test containers.
- **Where its rules live:** the review rules move out of the `pr-intake` skill into one file that the worker reads. The intake reads it only when it has to run a round itself. No rule exists twice.
- **Gain (estimate), in review rounds per session (today 1.1):**

  | | Low | High | Fewer rotations |
  |---|---|---|---|
  | Budget 450,000 alone | 1.35 | 1.35 | about a fifth |
  | Worker alone | 1.15 | 1.8 | 6% to 39% |
  | **Both** | **1.5** | **2.3** | **about a quarter to a half** |

  High: all 57,000 tokens leave the intake. Low: 26,000 of them stay (above); that is probably too pessimistic, because a session with a review has less room for other reading. Each round brings back 5,000. The worker rows count work up to the drain level plus one returning worker. Two rounds can also run at the same time. Token cost: probably the same or lower (#89's estimate; not measured for a worker).
- **Why both:** the budget alone beats the worker's low end and needs no code, so it comes first. It can't go much further, because of the automatic compaction. On top of it, the worker means another 10% to 42% fewer rotations, and two reviews can run at once.
- **Trade-off:** the intake posts findings it did not work out itself, and a worker has to read the pull request afresh each round.
- **Wrong choice when:** most sessions do triage and releases only. 11 of the 66 sessions had no review and still filled up.
- **Rabbit holes:** a complete technical lock against a worker writing to GitHub (a list of forbidden commands never ends; see #61); workers that keep running across rounds; one worker type per kind of pull request.

### Alternative — only raise the budget, then measure again (runner-up)

- **What:** set `context_budget_tokens` to 450,000: stop taking reviews at 225,000, rotate by 315,000. No code. The orchestrator uses the same setting, so it rotates later too. A profile needs the value in its own file.
- **Against #88's text:** the issue says raising the budget would move the levels past the automatic compaction. That is true for large values. At 450,000 both levels stay below it (about 367,000 tokens, #81).
- **Trade-off:** about 1.35 rounds instead of 1.1, so about a fifth fewer rotations. Every request reads a longer context; the model above says that is paid back.
- **Wrong choice when:** the levels get close to the automatic compaction. The end step needs about 18,000, so 500,000 (rotate by 350,000) would leave no margin.
- **Rabbit holes:** none.
- **Wins instead if:** a fifth fewer rotations is enough for now, or a full review round turns out not to work inside a worker.

### Alternative — make the start smaller

- **What:** split the `pr-intake` skill into a core and parts loaded when needed (triage switch-over, releases, bot pull requests), and shorten the workspace's own records.
- **Trade-off:** at best about 25,000 tokens (half of both), which gives about 1.35 rounds, for a rewrite of the rules every other change builds on. A part that isn't loaded when it is needed is a missed rule.
- **Wrong choice when:** the rules still change every few days, as now.
- **Rabbit holes:** deciding which rule belongs to which part.
- **Wins instead if:** triage and releases, not reviews, fill most sessions.

**Not credible:** a separate session per review (starts at 64,000 tokens instead of 23,000, and needs its own start, end and watching). Doing nothing: a quarter of the intake's cost is rotation.

## Acceptance criteria

- WHEN a pull request needs a review round, THEN the intake starts one worker for it (never more than two at once), and the `independent-review` skill, its templates and the diff don't appear in the intake's own context.
- WHEN a worker finishes, THEN its result names the full head SHA, whether the change matches the agreement and each deviation, the author changes nobody asked for, the verdict, each finding in one line, the coverage line and the draft files, in at most about 600 words.
- WHEN a finding is about code already on the default branch, THEN the result lists it separately as "not for the pull request", it is in no draft for the pull request, and the intake takes it to a draft advisory as today.
- WHEN the impact analysis finds a deviation the owner hasn't accepted, THEN the worker returns it without starting a review; WHEN the owner has accepted it, THEN the next worker runs the review.
- WHEN the head moved while the worker ran, THEN the intake posts no verdict for the new head from that result.
- WHEN a worker runs, THEN it changes nothing on GitHub and reads nothing of the author side's files (checked in the logs of the first five rounds).
- WHEN a worker can't start its reviewers, or fails, THEN the intake says so and runs that round itself, as today, or past the drain level leaves it to its successor; the round is never counted as clean.
- WHEN the intake is past the drain level, THEN it starts no new worker, lets a running one finish, posts its result and rotates.
- WHEN a session is cut off while a worker runs, THEN the next intake finds the started round without an outcome and runs it again, whoever opened the pull request; a round with an outcome isn't run again at the same head.
- WHEN the orchestrator gets a `QUESTION` for a question that its last full status block or its predecessor's hand-over lists, and that wasn't edited since, THEN it doesn't show it again in full. When it can't tell, it shows it.
- WHEN 20 intake sessions have run with both changes, THEN the `independent-review` skill, its templates, diff reads, briefs and worker results take at most 10,000 tokens per round in the intake's own context, and there are at least 1.5 review rounds per session (1.2 if the budget stays at 400,000). If not, #88 stays open. The token limit is the test of the worker; the number of rounds varies too much from session to session to prove it alone.
- **Unchanged:** who may post, gate, approve and merge; when a round is clean; the security lens; tests only in a container; authors.

**Change size:** M: one new agent file, the review rules moved into one shared file, changes to the watching, start-up and rotation steps of `pr-intake`, one rule in `pr-orchestrator`, tests of the texts; confirmed

## Hidden constraints

- **Reversibility:** remove the worker step and the intake reviews as before.
- **Failure mid-operation:** a worker ends with its session. Nothing half-done is on GitHub and the round is run again, but its checkouts and containers stay on the machine (#90).
- **Security:** the worker reads untrusted pull request text and has a shell, as the intake does today. "Never writes to GitHub" is a rule, not a lock. An unpublished weakness in a worker's result must not reach a public comment (criteria above).
- **Performance:** two workers can run test containers at the same time.
- **Dependencies:** nested subagents must be allowed (`CLAUDE_CODE_MAX_SUBAGENT_SPAWN_DEPTH` not set to 1).
- **Who else is affected:** nobody outside the maintainer side.

## Open decisions

| # | Decision | Recommended answer | Status |
|---|---|---|---|
| 1 | Which option? | A worker subagent for each review round, together with decision 2. Both mean about a quarter to a half fewer rotations, and the worker finishes what was agreed in #5 | open |
| 2 | Also raise the context budget from 400,000 to 450,000 now? | Yes. It is one setting, applies to the next session, and can be set back. About a fifth fewer rotations before any code is written. The orchestrator then rotates later too | open |
| 3 | The framework's session-start reminder comes back on every notification (about 7,000 tokens per intake session). File an issue for it in mnemcik/consigliere? | Yes. It costs every kind of session, not only the intake | open |
| 4 | Stop showing you the same advisory question after each rotation? | Yes, in the same pull request: the orchestrator shows a question again only if it changed | open |
| 5 | What comes after the worker? | #22 (fewer wakes without action: 3% of the context but 8% of the cost), as its own item. Splitting the skill only if the measurement after a week still falls short | open |

## Review

**Review 1** — `analysis.md` @ `ca9b05a` · 2026-12-24
- Reviewers: doc-reviewer (builder check, claim check, missed option, hidden constraints, governing rules, acceptance criteria, related issues)
- Findings: 0 blocker, 9 should-fix, 3 nit → fixed: all (the gain as a range, review work as a range, #88's own objection to the budget, the success criterion, a worker at the rotation level, when a wake is marked handled, unpublished security findings, what a worker may read, mnemcik/cg-extensions#102, three numbers)
- Builder questions: 6 answered in the text
- Verified true: the measurement table against the scripts' output, the line references, the docs on nested subagents, the earlier decisions on #5 and #81
- Not verified: the session logs themselves

**Review 2** — `analysis.md` @ `9a71053` · 2026-12-24
- Reviewers: doc-reviewer (the changes since review 1, and its findings)
- Findings: 0 blocker, 4 should-fix, 1 nit → fixed: all (the gain computed to the drain level, the success criterion, the impact analysis in the worker's result, a start-up rule for a round that was cut off, a failed worker past the drain level)
- Builder questions: 2 answered in the text
- Not verified: the session logs, a full review round inside a worker

**Review 3** (the last one: this run's limit is three rounds) — `analysis.md` @ `5863344` · 2026-12-24
- Reviewers: doc-reviewer (the changes since review 2, and its findings)
- Findings: 0 blocker, 2 should-fix, 2 nit → fixed: all (how a cut-off round is found again, how a pull request goes on after an accepted deviation, the worker's own gain, what the success criterion proves)
- Builder questions: 2 answered in the text
- **The fixes after this review were not reviewed again.** All three reviews had a finding about the same place: how a round survives a session that is cut off. The cause is that the watcher has one "handled" mark for a whole wake (#3), while a worker outlives the wake. The text now uses an explicit start comment instead of a guess. The spec's review has to check that part first

## Verdict

needs clarification: the direction, the numbers and the options are reviewed without a blocker. Open are the owner's decisions, and the last fixes (how a cut-off round is found again) had no review of their own.

## Q→A log


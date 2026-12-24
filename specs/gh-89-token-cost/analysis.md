---
title: "Analysis — where the PR flow spends tokens, and how large a session's start needs to be"
created: 2026-12-24
item: "https://github.com/mnemcik/claude-marketplace/issues/89"
depth: full
change_size: M
verdict: proceed
---

# Analysis — where the PR flow spends tokens, and how large a session's start needs to be

## Question

Nobody can see what a run of the PR flow costs or where the cost goes, and no part of the flow is built to keep it low. The owner's first question is whether the roughly 140,000 tokens an intake uses before it does any work are the right amount. A "how" item: measure, then say what can go, what that saves and what it costs.

## Current state (evidence)

**Measured:** the 187 role sessions with more than five requests of 2026-12-18 to 2026-12-24 on one machine (46 orchestrators, 89 intakes, 52 authors) and their 740 or so subagents, with a script over Claude Code's local logs. Context sizes and token counts are exact, as the API reported them. How growth divides over its causes is an estimate by text length. Test runs were left out.

**Cost unit:** input-token equivalents at the current prices of Claude Opus 5.6 and 5.5: 1-hour cache write 2, cache read **0.05**, output 5 ([price list](https://platform.claude.com/docs/en/about-claude/pricing.md), read 2026-12-24). The earlier numbers in #88 and #89 used 0.1 for cache reads, so they overstate what re-reading a long context costs. How the plan's usage limits count tokens is not known.

### 1. What a session uses before its first action

| Median tokens | Orchestrator | Intake | Author |
|---|---|---|---|
| First request, before any work | 64,000 | 64,000 | 63,000 |
| At its first write to GitHub or git | 138,000 | 132,000 | 127,000 |

What is added between the two rows (mean, estimate):

| | Orchestrator | Intake | Author |
|---|---|---|---|
| The role's skill | 13,000 | 25,000 | 8,000 |
| The workspace's own records | 22,000 | 20,000 | 14,000 |
| GitHub state | 12,000 | 8,000 | 10,000 |
| Other commands (an author's: mostly the code it works on) | 8,000 | 9,000 | 33,000 |
| Notices and hook texts | 8,000 | 5,000 | 4,000 |

**The first request holds much that no role uses.** Tested on 2026-12-24 (Claude Code 2.1.358) with interactive sessions started the same way, as the author role, differing only in settings and `--no-chrome`:

| | First request |
|---|---|
| As today | **62,399** |
| **The set this plugin can ship** (listed under Options), for that session only | **36,479** |
| The same, plus one machine's own unused skills and plugins off | 34,811 |

The shippable set saves 25,900 tokens (42%), by settings alone. Single switches, each tested in a headless session (52,000 as today, because a headless session has no artifact or browser tools):

| Off | Saves |
|---|---|
| claude.ai connectors (mail, calendar, chat, documents) | 8,300 |
| `Workflow`, `ScheduleWakeup`, `ReportFindings`, `ShareOnboardingGuide` | 5,100 |
| 20 built-in and workspace skills no role uses (from the listing) | about 3,300 |
| Three plugins the flow doesn't use | 500 |
| The workspace's own rules file, for comparison (not proposed) | 13,300 |

The rest is probably mostly the artifact tools, which only interactive sessions load (not tested alone).

**Were they used?** Counted over the calls of the 187 sessions and all their subagents: no connector, no artifact tool, none of the four tools above, and none of the skills the shippable set hides. At most two authors used the browser.

### 2. Where the cost of the whole flow goes

| Part | Share of the flow's cost |
|---|---|
| Authors, with their subagents | 59% |
| Intakes, with their subagents | 28% |
| Orchestrators | 13% |

Cuts through the same total (they overlap, so they don't add up):

| Part | Share | Note |
|---|---|---|
| Review subagents | 25% | 16 points are the authors' own reviews. An `implementation` session starts 16 reviewers on average |
| Sessions with the `implementation` stop | 34% | 15 sessions |
| Turns started by a wake or a message that led to no action | about 7% | Recognised by a word pattern, so an estimate |
| The end step (wrap-up) | 6% | |
| Rewriting the whole cache after more than 55 minutes idle | 4% | 46 times |
| The first request (64,000), written once and read again by every request | 14% | The start as a whole costs more |
| Authors' automatic compactions | 3% | 56, at a median of 368,000 tokens |

Inside the intake's own sessions, 43% of the cost is the first turn, from the start until it first waits.

**What a smaller start saves in cost:** each 10,000 tokens less is 2.2% of the flow's cost, so 25,900 is **about 6%** (orchestrator 11%, intake 7%, author 4%). It is worth more as room: see "What it means for #88".

**Authors, by phase** (`implementation` and `spec-implementation` sessions, without subagents): 15% before their first own review, 30% from there until the first pull request opens, 55% after that. The last part mixes answering reviews, waiting, and the next pull requests of the same item, so it says where to look, not what to cut.

**What this ranks:** review subagents (25%) and the first request (14%) are the largest single parts found. The owner's limit of three own-review rounds (#115) limits only the authors' part of it (16%), but the plugin's text doesn't say it yet; what it saves isn't estimated here.

**Couldn't verify:** the real effect of the settings on a full run; whether subagents also start smaller under them; the usage limits.

**Recon checked:** the three role skills and agents, `pr-session` and its settings, the `independent-review` skill's use, the analysis for #88, the look-back in this issue, Claude Code's docs on [settings](https://code.claude.com/docs/en/settings-reference), [connectors](https://code.claude.com/docs/en/mcp), [skills](https://code.claude.com/docs/en/skills), [permissions](https://code.claude.com/docs/en/permissions) and the [command line](https://code.claude.com/docs/en/cli-reference), 187 session logs. No existing tool reports cost per role.

## Related issues

**Searched 2026-12-24:** all titles, open and closed in the last 90 days, in mnemcik/claude-marketplace (68 open, 29 closed), mnemcik/consigliere (136, 60), mnemcik/cg-extensions (49, 22) and mnemcik/cg-extensions-registry (1, 1). Text search over all issues of the four repos (token cost, context window, session start tokens, skill list, connectors, startup context; in mnemcik/consigliere also start-gate). Links followed from this issue and #88.

| Issue | What they have in common | What happens to it |
|---|---|---|
| #88 a busy intake rotates hourly (open, analysis agreed, spec not started) | The same start; its worker and budget were sized with today's | Stays its own item. Decisions 2 and 3 |
| #5 one intake session does everything (open) | Its agreed direction is #88's worker | Stays open until the worker is built or dropped (decision 2) |
| #115 no limit on an author's review rounds (open) | The authors' own reviewers are 16% of the cost | Stays its own item, next after this one (decision 4) |
| #61 the review loop doesn't stop when it doesn't converge (open) | The same rounds | Stays its own item; #115's limit bounds its cost |
| #22 `pr-watch` wakes without need (open) | Part of the "no action" turns | Stays its own item; no longer waits for the worker if decision 2 is accepted |
| #102 an ordinary session can become the orchestrator (open) | Such a session has none of the role's settings, so no lean start either | Stays its own item; the README change here makes the right command the only one |
| #55 the status block's format (open; its fix #106 has shipped) | The repeated output this issue describes | Outcome kept: an unchanged status is one line since 0.19.0 |
| mnemcik/cg-extensions#97 no record of use per session (open) | How to measure | Stays its own item: a standing record for every kind of session. It can take over the script proposed here |
| mnemcik/cg-extensions#119 idle sessions rewrite their cache (open) | 4% of the flow's cost | Stays its own item; gets this number |
| mnemcik/cg-extensions#102 mechanical steps run as agent turns (open) | Turns without action | Stays its own item, unchanged |
| mnemcik/cg-extensions#45 the PR workflow as an extension (open) | Takes over `pr-session` later | Stays its own item; inherits the smaller start |
| mnemcik/consigliere#396 sessions start oversized (open) | The workspace's rules file (13,300) and records (14,000 to 22,000) | Stays its own item; gets these numbers |
| mnemcik/consigliere#263 no view of what loads (open) | How to measure a start | Stays its own item, unchanged |
| mnemcik/consigliere#418 cost grows with context (open) | Its saving was computed with the old cache price | Stays its own item; gets the corrected price |
| mnemcik/consigliere#350 model and effort per task (open) | Another way to lower cost | Stays its own item, unchanged |

**Looked at, left out:** #64 (the reminder hook stops read-only searches), #81 and #100 (closed, history of #88), #99, #114, mnemcik/consigliere#358 (the general rule behind mnemcik/cg-extensions#102).

## Validity

| Question | Answer | Evidence |
|---|---|---|
| Does the problem exist? | Yes. A role uses 127,000 to 138,000 tokens before its first write, and 25,900 of them serve nothing | Section 1 |
| Is the expected behaviour right? | Yes: the flow should load what its roles use | The 187 sessions |
| Is it still current? | Yes, on 0.22.0 | The test of 2026-12-24 |
| Is it the right problem? | Yes, but it is one cause of several: the start limits how long a session lasts, and most of the cost is in the authors' long sessions and in review subagents | Section 2 |

**Verdict:** valid

## Options

### Recommended — a lean start for role sessions, and a small cost report

- **What, 1:** `pr-session` adds this **lean set** to the settings it already passes to each role session:
  - `disableClaudeAiConnectors: true`, `enableArtifact: false`, `disableWorkflows: true`, and the flag `--no-chrome`;
  - `permissions.deny`: `ScheduleWakeup`, `ReportFindings`, `ShareOnboardingGuide`;
  - `skillOverrides: "off"` for these built-in skills: `dataviz`, `claude-api`, `update-config`, `keybindings-help`, `loop`, `schedule`, `run`, `eval-builder`, `plugin-authoring`, `fewer-permission-prompts`, `claude-approvals`, `claude-in-chrome`, `ship-local`, `steward`, `init`, `workflow-authoring`.

  It holds for that session only; the owner's other sessions don't change. `pr-session --full-start` starts a session without it. The orchestrator uses that when the item says it needs a browser or a connector, and passes it on when it starts a continuing author. A successor role session starts lean. The README tells the owner to start the first orchestrator with `pr-session --role orchestrator`, as it does for profiles, so there is one list only.
- **What, 2:** a read-only command, `pr-usage --since <date>`, that prints the tables above from the local logs: per role the first request, the size at the first write, cost, reviewers, review rounds per session (counted as in #88), idle rewrites, turns without action. It finds sessions by their role, never by size. It prints numbers and role names only, no text from a session.
- **Saves:** 25,900 tokens per session, measured; about 6% of the flow's cost. Switching off a machine's own unused skills and plugins gives 1,700 more; the plugin can't know those, so it leaves them alone.
- **Trade-off:** a role that does need a connector or the browser has to be started again with `--full-start`, or hand that part over. New tools in later Claude Code versions aren't on the list until someone adds them.
- **Wrong choice when:** items regularly need a browser or a connector. In this week at most 2 of 187 sessions did.
- **Rabbit holes:** a setting per role; keeping a complete list of every new built-in tool; exact attribution in the report.

### What it means for #88

The work room is what is left between the start (first request, role skill, records: 117,000 today) and the point where the intake stops taking reviews. Rounds are scaled from the 1.08 measured at 83,000 tokens of room, so they are estimates (#88 used a finer method, which gave 1.35 where this one gives 1.4):

| | Stops at | Room | Review rounds per session |
|---|---|---|---|
| Measured, budget 400,000 | 200,000 | 83,000 | 1.1 |
| Today, budget 500,000 | 250,000 | 133,000 | 1.7 |
| Lean start, budget 400,000 | 200,000 | 109,000 | 1.4 |
| **Lean start, budget 450,000** | 225,000 | 134,000 | **1.7** |
| Lean start, budget 500,000 | 250,000 | 159,000 | 2.1 |

- #88's target for the worker and the budget together is at least 1.5. A lean start with 450,000 may reach it **without the worker**, for much less work.
- 500,000 lets a session run to 350,000 before it must rotate, 18,000 below the automatic compaction (368,000), and the end step alone needs about 18,000. 450,000 gives the same room as today with 53,000 to spare.
- Cost per unit of review work, in a simple model of one session (start, work, end step; current prices), against stopping at 200,000 today: 17% lower at 250,000 today, 27% lower with a lean start at 225,000, 29% lower with a lean start at 250,000. So a later stop pays, but less and less.
- **The worker isn't the only thing agreed there.** The rule that an unchanged advisory question isn't shown again doesn't need the worker and can ship now in its own small pull request. #22 was to follow the worker; it needn't wait either. #5 stays open until the worker is built or dropped.

### Alternative — cut the start further: split the role skills and trim the records (runner-up)

- **What:** load only the part of a role's skill a session needs, and shorten the records a workspace makes each role read.
- **Saves:** at most about half of both: 11,000 (author) to 22,000 (intake) more tokens.
- **Trade-off:** a rule that isn't loaded is a missed rule, and these skills change every few days. The records belong to the workspace, not to this plugin.
- **Wrong choice when:** the rules still change this often.
- **Rabbit holes:** deciding which rule belongs to which part.
- **Wins instead if:** the lean start doesn't reach 1.5 rounds and the worker of #88 isn't built. If the worker is built, it moves the review rules out of the intake's skill anyway.

### Alternative — compact authors earlier

- **What:** let an author compact at 250,000 tokens instead of 368,000.
- **Saves:** about 8% of the authors' own sessions in a simulation, so about 3% of the flow's cost.
- **Trade-off:** more compactions, each of which can lose detail and needs a re-read; the simulation assumes 15,000 tokens for that.
- **Wrong choice when:** an item needs much code in view at once.
- **Rabbit holes:** a threshold per kind of item.
- **Wins instead if:** authors stay the largest cost after #115.

**Not credible:** doing nothing (the 25,900 tokens buy nothing); dropping the workspace's rules file (the roles follow rules in it).

## Acceptance criteria

- WHEN `pr-session` starts any role, THEN the session's settings hold the lean set, and the owner's settings files are unchanged.
- WHEN such a session makes its first request on the machine measured here, THEN it holds at most 42,000 tokens (today 62,000 to 64,000; 36,500 in the test).
- WHEN a role session runs, THEN every tool, skill and subagent its role skill names is available, the session messages, `independent-review`, `/code-review` and the workspace's end step included (checked by one started session per role).
- WHEN `pr-session --full-start` is used, THEN the session starts as today; WHEN the orchestrator starts an author for an item that says it needs a browser or a connector, THEN it uses the flag.
- WHEN the first orchestrator is started with the README's command, THEN it has the same lean set, from the same place in the code.
- WHEN `pr-usage --since <date>` runs, THEN it prints the tables per role, changes nothing, and prints no text from any session; an unreadable log is counted and reported, not skipped silently.
- WHEN 20 intake sessions have run with the lean start, THEN `pr-usage` counts all of them and shows two things for decision 2: the room left after the start, which doesn't depend on how much work there was, (about 134,000 tokens expected at a budget of 450,000), and the average review rounds of the sessions that did at least one and reached the stop level, so that sessions filled by triage or a release don't count.
- **Unchanged:** who may do what in the flow; the deny rules `pr-session` sets today; profiles; sessions outside the flow.

**Change size:** M: settings and one flag in `pr-session`, one rule and the start command in `pr-orchestrator`, the README's start command, one new read-only script, tests; proposed change from L (the analysis is this document, and the other causes stay with their own issues)

## Hidden constraints

- **Reversibility:** one flag, or removing the settings.
- **Failure mid-operation:** none; the settings apply at a session's start.
- **Security:** less untrusted text and fewer tools that reach private data in sessions that read public pull requests. A small gain, not the purpose.
- **Data:** the report reads private logs, so it prints numbers only.
- **Dependencies:** the setting names are Claude Code's; one it no longer knows would silently stop saving. The report shows that.
- **Who else is affected:** nobody outside role sessions.

## Open decisions

| # | Decision | Recommended answer | Status |
|---|---|---|---|
| 1 | Which option? | The lean start and the cost report, in one pull request | open |
| 2 | #88's worker: build it now, or measure the lean start first? | Measure first. The worker's spec waits until 20 intakes have run with the lean start. Build it if those with at least one review that reached the stop level did fewer than 1.8 on average (1.3 before; 1.8 is #88's target of 1.5 counted this way). Meanwhile the question rule ships in its own small pull request and #22 can start. This changes what was agreed on #88 | open |
| 3 | The context budget (500,000 now, until this analysis) | 450,000 once the lean start is released: the same room for work as today, with a safe distance to the automatic compaction | open |
| 4 | What comes next for cost? | #115 (at most three own-review rounds, written into the plugin): the authors' own reviewers are 16% of the cost, slightly more than all first requests together (14%) | open |

## Review

**Review 1** — `analysis.md` @ `1a13bf8` · 2026-12-24
- Reviewers: doc-reviewer (claim check, builder check, missed option, hidden constraints, acceptance criteria, related issues, governing rules)
- Findings: 0 blocker, 7 should-fix, 4 nit → fixed: all (what the cost ranking supports, the cost of a later stop, what the report has to count, the test for decision 2, the other agreements on #88, the count of tool use with subagents, the exact shipped set and its measurement, #102, three wordings)
- Builder questions: 3 answered in the text
- Verified true: the tables against the scripts' output, the #88 arithmetic, the prices, that `pr-session` can carry the settings, that no plugin skill names a removed tool
- Not verified: the session logs themselves

**Review 2** — `analysis.md` @ `5dd4119` · 2026-12-24
- Reviewers: doc-reviewer (the changes since review 1, and its findings)
- Findings: 0 blocker, 1 should-fix, 4 nit → fixed: all (the test for decision 2, the #88 table with the shippable saving, the first request's share, how much #115 covers, the second place with the start command)
- Not verified: the session logs, the lean start on a full run

**Review 3** (the last one: an author's review is limited to three rounds) — `analysis.md` @ `bd709c0` · 2026-12-24
- Reviewers: doc-reviewer (the changes since review 2, and its findings)
- Findings: 0 blocker, 0 should-fix, 2 nit → fixed: all (one definition for the test in decision 2, the comparison in decision 4)
- Not verified: the session logs, the lean start on a full run

## Verdict

proceed: the saving is measured on the exact set that would ship, and the last review is clean. The owner's four decisions are open.

## Q→A log

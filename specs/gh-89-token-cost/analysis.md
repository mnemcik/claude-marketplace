---
title: "Analysis — where the PR flow spends tokens, and how large a session's start needs to be"
created: 2026-12-24
item: "https://github.com/mnemcik/claude-marketplace/issues/89"
depth: full
change_size: M
verdict: pending review
---

# Analysis — where the PR flow spends tokens, and how large a session's start needs to be

## Question

Nobody can see what a run of the PR flow costs or where the cost goes, and no part of the flow is built to keep it low. The owner's first question is whether the roughly 140,000 tokens an intake uses before it does any work are the right amount. A "how" item: measure, then say what can go, what that saves and what it costs.

## Current state (evidence)

**Measured:** all 187 role sessions of 2026-12-18 to 2026-12-24 on one machine (46 orchestrators, 89 intakes, 52 authors) and their 740 or so subagents, with a script over Claude Code's local logs. Context sizes and token counts are exact, as the API reported them. How growth divides over its causes is an estimate by text length. Test runs were left out.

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

**The first request holds much that no role uses.** Tested on 2026-12-24 (Claude Code 2.1.358) with two interactive sessions started the same way, as the author role, one with extra settings:

| | First request |
|---|---|
| As today | **62,399** |
| Connectors, artifact tools, workflows, the browser and unused tools and skills off, for that session only | **34,811** |

That is 27,600 tokens (44%) less, by settings alone. Single switches, each tested in a headless session (52,000 as today, because a headless session has no artifact or browser tools):

| Off | Saves |
|---|---|
| claude.ai connectors (mail, calendar, chat, documents) | 8,300 |
| `Workflow`, `ScheduleWakeup`, `ReportFindings`, `ShareOnboardingGuide` | 5,100 |
| 20 built-in and workspace skills no role uses (from the listing) | about 3,300 |
| Three plugins the flow doesn't use | 500 |
| The workspace's own rules file, for comparison (not proposed) | 13,300 |

The rest of the 27,600 is mostly the artifact tools, which only interactive sessions load.

**Were they used?** In the 187 sessions no role ever called a connector, an artifact tool or one of the four tools above. One author used the browser.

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
| Turns started by a wake or a message that led to no action | up to 7% | Recognised by a word pattern, so an upper limit |
| The end step (wrap-up) | 6% | |
| Rewriting the whole cache after more than 55 minutes idle | 4% | 46 times |
| Authors' automatic compactions | 3% | 56, at a median of 368,000 tokens |

Inside the intake's own sessions, 43% of the cost is the first turn, from the start until it first waits.

**What a smaller start saves in cost:** each 10,000 tokens less is 2.2% of the flow's cost, so 27,600 is **about 6%** (orchestrator 11%, intake 8%, author 4%). It is worth more as room: see "What it means for #88".

**The start isn't the largest cost.** The authors' review rounds are. The owner's limit of three rounds (#115) addresses them, but the plugin's text doesn't say it yet.

**Couldn't verify:** the real effect of the settings on a full run; whether subagents also start smaller under them; the usage limits.

**Recon checked:** the three role skills and agents, `pr-session` and its settings, the `independent-review` skill's use, the analysis for #88, the look-back in this issue, Claude Code's docs on [settings](https://code.claude.com/docs/en/settings-reference), [connectors](https://code.claude.com/docs/en/mcp), [skills](https://code.claude.com/docs/en/skills), [permissions](https://code.claude.com/docs/en/permissions) and the [command line](https://code.claude.com/docs/en/cli-reference), 187 session logs. No existing tool reports cost per role.

## Related issues

**Searched 2026-12-24:** all titles, open and closed in the last 90 days, in mnemcik/claude-marketplace (68 open, 29 closed), mnemcik/consigliere (136, 60), mnemcik/cg-extensions (49, 22) and mnemcik/cg-extensions-registry (1, 1). Text search over all issues of the four repos (token cost, context window, session start tokens, skill list, connectors, startup context; in mnemcik/consigliere also start-gate). Links followed from this issue and #88.

| Issue | What they have in common | What happens to it |
|---|---|---|
| #88 a busy intake rotates hourly (open, analysis agreed, spec not started) | The same start; its worker and budget were sized with today's | Stays its own item. Decisions 2 and 3 |
| #5 one intake session does everything (open) | Solved through #88 | Follows #88 |
| #115 no limit on an author's review rounds (open) | The largest cost found here | Stays its own item, next after this one (decision 4) |
| #61 the review loop doesn't stop when it doesn't converge (open) | The same rounds | Stays its own item; #115's limit bounds its cost |
| #22 `pr-watch` wakes without need (open) | Part of the "no action" turns | Stays its own item, after #88 as agreed there |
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
| Does the problem exist? | Yes. A role uses 127,000 to 138,000 tokens before its first write, and 27,600 of them serve nothing | Section 1 |
| Is the expected behaviour right? | Yes: the flow should load what its roles use | The 187 sessions |
| Is it still current? | Yes, on 0.22.0 | The test of 2026-12-24 |
| Is it the right problem? | Partly. The start limits how long a session lasts; most of the cost is in the authors' review rounds | Section 2 |

**Verdict:** valid

## Options

### Recommended — a lean start for role sessions, and a small cost report

- **What, 1:** `pr-session` adds settings to the ones it already passes to each role session: `disableClaudeAiConnectors`, `enableArtifact: false`, `disableWorkflows`, `permissions.deny` for the unused tools, `skillOverrides` for the built-in skills no role uses, and `--no-chrome`. They hold for that session only; the owner's other sessions don't change. `pr-session --full-start` starts one without them, for an item that needs the browser or a connector. The README's command for the first orchestrator gets the same settings, because `pr-session` doesn't start that one.
- **What, 2:** a read-only command, `pr-usage --since <date>`, that prints the tables above from the local logs: per role the first request, the size at the first write, cost, reviewers, idle rewrites, turns without action. It prints numbers and role names only, no text from a session.
- **Saves:** 23,000 to 27,600 tokens per session. The tested set also switched off skills and plugins that belong to one workspace; the plugin can't know those, so its own list saves somewhat less. About 5 to 6% of the flow's cost.
- **Trade-off:** a role that does need a connector or the browser has to be started again with `--full-start`, or hand that part over. New tools in later Claude Code versions aren't on the list until someone adds them.
- **Wrong choice when:** items regularly need a browser or a connector. In this week 1 of 187 sessions did.
- **Rabbit holes:** a setting per role; keeping a complete list of every new built-in tool; exact attribution in the report.

### What it means for #88

The work room is what is left between the start (first request, role skill, records: 117,000 today) and the point where the intake stops taking reviews. Rounds are scaled from the 1.08 measured at 83,000 tokens of room, so they are estimates:

| | Stops at | Room | Review rounds per session |
|---|---|---|---|
| Measured, budget 400,000 | 200,000 | 83,000 | 1.1 |
| Today, budget 500,000 | 250,000 | 133,000 | 1.7 |
| Lean start, budget 400,000 | 200,000 | 111,000 | 1.4 |
| **Lean start, budget 450,000** | 225,000 | 136,000 | **1.8** |
| Lean start, budget 500,000 | 250,000 | 161,000 | 2.1 |

- #88's target for the worker and the budget together is at least 1.5. A lean start with 450,000 may reach it **without the worker**, for much less work.
- 500,000 lets a session run to 350,000 before it must rotate, 18,000 below the automatic compaction (368,000), and the end step alone needs about 18,000. 450,000 gives the same room as today with 53,000 to spare.
- A simulation on the 89 intakes shows almost no cost difference between stopping at 200,000 and at 300,000 (within 2%). So the budget decides how often the intake rotates, not what it costs.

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

**Not credible:** doing nothing (the 27,600 tokens buy nothing); dropping the workspace's rules file (the roles follow rules in it).

## Acceptance criteria

- WHEN `pr-session` starts any role, THEN the session's settings hold the lean set, and the owner's settings files are unchanged.
- WHEN such a session makes its first request on the machine measured here, THEN it holds at most 42,000 tokens (today 62,000 to 64,000).
- WHEN a role session runs, THEN every tool, skill and subagent its role skill names is available, the session messages, `independent-review`, `/code-review` and the workspace's end step included (checked by one started session per role).
- WHEN `pr-session --full-start` is used, THEN the session starts as today.
- WHEN the first orchestrator is started with the README's command, THEN it has the same lean set.
- WHEN `pr-usage --since <date>` runs, THEN it prints the tables per role, changes nothing, and prints no text from any session; an unreadable log is counted and reported, not skipped silently.
- WHEN 20 intake sessions have run with the lean start, THEN `pr-usage` shows the first request, and the review rounds per session decide about #88's worker (decision 2).
- **Unchanged:** who may do what in the flow; the deny rules `pr-session` sets today; profiles; sessions outside the flow.

**Change size:** M: settings and one flag in `pr-session`, the README's start command, one new read-only script, tests; proposed change from L (the analysis is this document, and the other causes stay with their own issues)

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
| 2 | #88's worker: build it now, or measure the lean start first? | Measure first. Its spec waits until 20 intakes have run with the lean start; build it only if they do fewer than 1.5 review rounds each. This changes what was agreed on #88 | open |
| 3 | The context budget (500,000 now, until this analysis) | 450,000 once the lean start is released: the same room for work as today, with a safe distance to the automatic compaction | open |
| 4 | What comes next for cost? | #115 (at most three own-review rounds, written into the plugin): the authors' reviewers are 16% of the cost, the largest part found | open |

## Review

pending

## Verdict

pending review

## Q→A log

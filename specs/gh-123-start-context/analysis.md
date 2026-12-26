---
title: "Analysis — what fills a PR-flow session's context at its start"
created: 2026-12-26
item: "https://github.com/mnemcik/claude-marketplace/issues/123"
depth: full
change_size: S
verdict: proceed
---

# Analysis — what fills a PR-flow session's context at its start

## Question

Since 0.24.0 the flow's sessions start without the tools they never use (#89). They still hold 113,000 to 133,000 tokens before their first real work, and nobody has listed what that is, whether the role needs it then, and what could be smaller. Review subagents were never measured. A "how" item: list every part, then propose what gets smaller.

## Current state (evidence)

**Measured:** all lean sessions with a start on 2026-12-25 or 26 on one machine (13 to 15 orchestrators, as new ones started between two counts, 27 intakes, 17 authors; Claude Code 2.1.358, plugin 0.24.0 to 0.27.0) and their 139 to 142 review subagents (a few were still being started between two counts), from Claude Code's local logs.

- **Exact:** context sizes, as the API reported them, and the differences between test sessions.
- **Estimated:** how a size divides over its parts, by text length (about 2.8 characters per token). Marked "est."

### 1. The first request, before any work

| Part | Orchestrator, intake | Author | Reviewer (code) | Needed at the start? |
|---|---|---|---|---|
| The workspace's rules file | 13,300 (exact) | 13,300 | 13,300 | Roles: yes, they follow rules in it. **Reviewers: no** (below) |
| List of skills with descriptions, est. | 8,400 | 8,400 | none | The names, yes. The descriptions, no: a role calls its skills by name |
| Tool definitions, est. | 8,000 | 6,500 | 3,800 | Yes |
| Claude Code's own instructions, est. | 3,500 | 3,600 | 2,300, with the reviewer's rules | Yes; not ours to change |
| List of subagent types, est. | 2,100 | 2,100 | none | Mostly no: of 10 types, the roles used 3. Hiding four of them saves only 182 (section 6) |
| Reminder text of the workspace's hook, est. | 900 | 900 | none | Once, yes (section 3) |
| Start message, date, environment and so on, est. | 2,600 | 2,600 | 1,300 | Yes |
| **Total (exact, median)** | **38,700** | **37,400** | **20,700 (from an intake), 21,500 (from an author)** | |

A document reviewer starts with 20,900.

**The rules file is 64% of what a reviewer starts with, and it is the wrong file for it.** It holds the rules of the workspace the session was started in: how to pick a project, take notes, land work. The rules a reviewer checks against are those of the repository under review, and its brief already names them (`skills/independent-review/SKILL.md:81`, `templates/code.md:21`, `templates/design.md:19`, `templates/document.md:18`).

### 2. From the first request to the first real work

"First real work" is the first write to GitHub, git or a file, or the start of a review, whichever comes first. Mean tokens, est.:

| Part | Orchestrator | Intake | Author | Needed at the start? |
|---|---|---|---|---|
| The role's skill | 17,200 | **32,700** | 14,000 | Partly (section 4) |
| The workspace's own records | **32,200** | **27,400** | 16,000 | Partly; the workspace decides (section 5) |
| State read from GitHub | 21,500 | 12,800 | 20,400 | Yes: this is the work |
| The repository's files | 400 | 1,600 | 17,600 | Yes: this is the work |
| Other commands | 3,400 | 10,800 | 10,100 | Not looked at one by one |
| Hook texts and notices | 8,700 | 3,000 | 2,300 | Mostly no (section 3) |
| Its own text and commands | 8,700 | 4,200 | 3,200 | Yes |
| Messages and the rest | 7,300 | 400 | 800 | Yes |
| **Context at that point (exact, median; the rows are means, so they don't add up to it)** | **133,400** | **129,100** | **113,100** | |

### 3. One text is repeated all session long

A hook of the workspace's framework (mnemcik/consigliere) adds the same reminder, about 2,500 characters, to **every** incoming message, also to a notice from a background task and also after the session has done what it asks. Mean per session: 30 times in an orchestrator, 26 in an author, 14 in an intake. That is about 25,000, 21,000 and 12,000 tokens (est.) by the end of a session.

### 4. The role skills grow faster than anything was saved

| `SKILL.md`, characters | 30 Nov | 11 Dec | 22 Dec | 26 Dec |
|---|---|---|---|---|
| Intake | 23,061 | 53,241 | 62,975 | **95,319** |
| Orchestrator | none | 26,097 | 31,006 | **46,445** |
| Author | 7,821 | 16,706 | 18,568 | **41,551** |

Since the count for #89, the intake's skill alone grew by about 11,000 tokens (est.), which is over 40% of the 25,900 the lean start saved. Nothing in the repository limits or shows this.

**Parts that not every session needs:**

| Part | Size, est. | Who needed it |
|---|---|---|
| Rules for settling a gap without the owner ("Standing decisions"), in the intake's skill | 12,000 characters, 4,100 tokens | No intake of the 27 recorded one. The setting is off by default. Old decisions and overturns still have to be checked when it is off |
| The same, in the author's skill | 9,400 characters, 3,200 tokens | Only an item that has such a decision, or where the setting is on |
| Rules for release PRs and their holds, in the intake's skill | 9,700 characters, 3,300 tokens | 2 of 27 intakes put a release to the owner. But the holds are also checked whenever an open release PR is listed in a message, so up to 26 of 27 may need them |
| Triage rules, in the intake's skill | 15,700 characters, 5,300 tokens | 14 of 27 posted a triage; **all** have to notice an untriaged issue |
| Review, approval and merge rules without releases | the largest part | All 27 reviewed, 16 merged |

### 5. The workspace's records

They aren't this plugin's files, so only sizes and kinds are given here. An intake reads a description of the whole domain (27,000 characters), the current state (30,000) and a task list (44,000), or parts of them. The orchestrator reads parts of a file of 203,000 characters. Two patterns stand out:

- **Read twice.** Of the 69,000 characters of records an intake reads, 21,600 come from files it had already opened. Some of that is another part of the same file. Some is the same text again: Claude Code shortens a long command output, and the session reads it once more.
- **Read by the wrong role.** The start text the workspace gives an author tells it to read state files kept for the intake.

### 6. Tests of what can go

Headless test sessions with the lean set, 2026-12-26, Claude Code 2.1.358. Each ran once; the sizes are exact.

| Change | First request | Saves |
|---|---|---|
| Lean set as shipped | 32,448 | |
| Skill descriptions cut to 100 characters (`skillListingMaxDescChars: 100`) | 27,815 | **4,633** |
| Share for the skill list cut to 0.1% (`skillListingBudgetFraction: 0.001`) | 27,465 | 4,983 |
| Four unused subagent types hidden (`permissions.deny`) | 32,266 | 182 |
| Without the rules file (for comparison, not proposed for roles) | 19,132 | 13,316 |
| Code reviewer as shipped → with `omitClaudeMd: true` | 20,009 → 6,693 | **13,316** |
| Document reviewer as shipped → with `omitClaudeMd: true` | 19,264 → 5,948 | **13,316** |

The reviewers were loaded from a copy of the plugin, so the field works in a plugin's agent. A headless session starts smaller than a role session. The role sessions' skill list is longer than the test's (23,700 against 19,500 characters), so they should save slightly more.

`omitClaudeMd` is [documented](https://code.claude.com/docs/en/sub-agents) (read 2026-12-26): "Use it for subagents that take everything they need from the delegation prompt." It needs Claude Code 2.1.271; an older one ignores it, and the reviewer starts as today. Both list settings are [documented](https://code.claude.com/docs/en/settings-reference) as well.

### 7. What it is worth

At the price ratios of #89 (cache write 2, or 1.25 for the subagents' 5-minute cache; cache read 0.05; output 5), over the same sessions:

| Each 10,000 tokens less at the start of | Share of the flow's cost |
|---|---|
| Orchestrators | 0.6% |
| Intakes | 0.9% |
| Authors | 0.8% |

Reviewers are 24% of the flow's cost. The rules file is 10% of that, so **2.3% of the flow's cost**. As in #89, the money is modest; the larger gain is room to work before a session has to rotate.

**What it means for #88.** Its agreed test has its numbers now. `pr-usage` counts 25 lean intakes that reached the stop level, with 1.48 review rounds on average. The rule says: after 20 intakes, build the worker if the average is below 1.8. So it gets built.

The lean start also left less room than expected. The spec of #89 expected about 119,000 tokens between an intake's first write and its stop at 225,000; `pr-usage` measures 69,000. That measure is strict, because an intake often starts a review before its first write. Counted from the first real work (section 2), about 96,000 are left. Both are lower than expected, partly because the intake's skill and the records it reads have grown.

**Couldn't verify:** the effect on a full run; whether a reviewer finds as much without the workspace's rules (expected: yes, its brief names the repository's rules); how the plan's limits count tokens.

**Recon checked:** the role skills, `pr-session` and its lean set, `pr-usage`, the `independent-review` skill with its agents and briefs, the analysis and spec of #89, the spec of #54, the logs named above, Claude Code's docs on [subagents](https://code.claude.com/docs/en/sub-agents), [memory](https://code.claude.com/docs/en/memory), [skills](https://code.claude.com/docs/en/skills) and [settings](https://code.claude.com/docs/en/settings-reference). `pr-usage` reports sizes per role; nothing splits a start into its parts.

## Related issues

**Searched 2026-12-26:** all titles, open and closed in the last 90 days, in mnemcik/claude-marketplace (74 open, 32 closed), mnemcik/consigliere (144, 80), mnemcik/cg-extensions (51, 22) and mnemcik/cg-extensions-registry (1, 1). Text search over all issues of the four (context window, session start tokens, startup context, CLAUDE.md size, reviewer context, subagent tokens, skill list, token cost); in mnemcik/consigliere also for the repeated reminder. Links followed from this issue and #89.

| Issue | What they have in common | What happens to it |
|---|---|---|
| #89 the flow's token cost (closed) | Its lean set and `pr-usage` are what this builds on | Outcome kept; the lean set gets one more setting |
| #88 a busy intake rotates hourly (open) | The same start, and its test for the worker | Stays its own item; gets the numbers of section 7. Its agreement stays as it is: the worker takes the review rules out of the intake's skill, and more is split only if the numbers after it still fall short. Its agreed issue about the repeated reminder hasn't been filed yet |
| #5 one intake session does everything (open) | Its direction is #88's worker | Stays its own item; follows #88 |
| #54 gaps within the agreed design (open, second pull request to come) | The largest block of rules that few sessions need | Stays its own item; nothing here touches its text. The size limit applies to its second pull request |
| #121 gaps in handling an overturn, #135 a "yes" to a release question, #29 the reply to a "merge it" (all open) | They change the text a later split would move | Stay their own items, unchanged; they can land before the split |
| #115 no limit on an author's review rounds (open) | The number of reviewers, each with the start measured here | Stays its own item; each round gets cheaper |
| #99 a running session isn't told of a new version (open) | A rule file read later can come from another version than the loaded skill | Stays its own item; matters only once rules are split |
| #132 script names run an older version (open) | The same question of versions | Stays its own item, unchanged |
| mnemcik/consigliere#396 what a session reads is decided by prose (open) | The rules file and the records | Stays its own item; gets sections 1, 2 and 5 |
| mnemcik/consigliere#263 no view of what loads (open) | How to measure a start | Stays its own item; gets the method and the sizes |
| mnemcik/cg-extensions#97 no record of use per session (open) | The same logs | Stays its own item, unchanged |
| mnemcik/cg-extensions#45 the PR workflow as an extension (open) | It takes over these skills later | Stays its own item; inherits the changes |

**Looked at, left out:** #119 (a reviewer's disk use), #61 (rounds that don't converge; #115 bounds them), mnemcik/consigliere#418 and mnemcik/consigliere#350 (cost by session length and by model), mnemcik/cg-extensions#102. No issue in mnemcik/consigliere covers the repeated reminder of section 3, though #88 agreed on one.

## Validity

| Question | Answer | Evidence |
|---|---|---|
| Does the problem exist? | Yes. A reviewer spends 64% of its start on a file it doesn't need, and every role loads long descriptions of skills it calls by name | Sections 1, 6 |
| Is the expected behaviour right? | Yes: list each part, then let the owner decide | The owner's answer on #89 |
| Is it still current? | Yes, on 0.27.0 | Logs of 2026-12-25 and 26 |
| Is it the right problem? | Yes, with one shift: what loads matters less than that nothing stops it from growing | Section 4 |

**Verdict:** valid

## Options

### Recommended — two small changes now, no further split of the rules yet

**A, in `independent-review`:** both reviewer agents get `omitClaudeMd: true`. The brief for code gets a field for the rules to check against, as the briefs for designs and documents have. It replaces the line that names `CLAUDE.md` and `CONTRIBUTING` without a version (`templates/code.md:21`). It lists the rule files of the repository under review, read from the base commit, so a change can't weaken the rules it is checked against. The security brief stays as it is: it has its own probes and already reads the repository's docs from the base.

**B, in `pr-workflow`:**
1. The lean set also cuts skill descriptions to 100 characters (`skillListingMaxDescChars`). It works for every skill, also those of a machine's own plugins, which the lean set can't switch off by name. The other setting, a smaller share for the whole list, saves 350 tokens more but drops the descriptions of whichever skills were used least, so what a role sees would vary. `--full-start` stays without either.
2. A test fails when a role's `SKILL.md` is larger than a fixed number of bytes: about 5% above today (100,000, 49,000 and 44,000 for intake, orchestrator and author). Raising a number is allowed, but the pull request has to say so.

**Saves** at a session's start: a reviewer 13,300 tokens, a role session about 4,600. In cost about 3.4% of the flow, 2.3 points of it from A.

- **Trade-off:** the intake's rules, 32,700 tokens, stay as they are for now. #88's worker takes out the review rules, not the rest. The rules for standing decisions stay in the author's skill too (3,200). The limit doesn't make anything smaller; it makes growth a decision.
- **Wrong choice when:** the worker isn't built after all. Then the first alternative below is next.
- **Rabbit holes:** splitting the rules now; tuning the limit.

**If a further split is needed later** (#88 agreed to look at that once the worker has been measured), the candidates are the rules for standing decisions, in both skills, and for releases (section 4). What it has to respect:
- a file opened with Read doesn't get the plugin's settings filled in, so the setting's value stays in the skill;
- decisions also show on the PR (review comments, threads) and through a linked overturn, after the issue's label is gone;
- the orchestrator's skill and the tests point into these sections by name.

**Outside this plugin:**
- **C, the repeated reminder** (section 3): the owner agreed on #88 to an issue in mnemcik/consigliere. It isn't filed yet, and should get the numbers of section 3: 12,000 to 25,000 tokens by the end of a session.
- **D, the workspace's records** (section 5): the workspace's own clean-up. An author's start text names only what an author needs, and the task list and the domain description get shorter. An intake reads 27,400 tokens of records, so halving them saves it three times what B does.

### Alternative — also move the two blocks of rules now (runner-up)

- **What:** A and B, and the rules for standing decisions and for releases go into files of their own at once.
- **Saves more:** up to 4,100 tokens for an intake and 3,200 for an author from the first block. The second (3,300) loads in most intakes anyway.
- **Trade-off:** a rule that isn't loaded is a missed rule, and the moments for these are hard to name completely. The intake's skill is changed twice, now and for the worker, and #88 agreed to measure the worker first.
- **Wrong choice when:** the worker is built soon.
- **Rabbit holes:** the list of triggers; the tests and pointers that name these sections.
- **Wins instead if:** the worker is dropped or put off for long.

### Alternative — split the role skills fully

- **What:** a short core per role, and a file for each of triage, review, merge, release, hand-over.
- **Trade-off:** up to about half of the intake's 32,700 tokens, but all 27 intakes reviewed, 16 merged and 14 triaged, so much of it would only load later. More moments at which a rule can be missed.
- **Wrong choice when:** the rules still change several times a week, as now.
- **Rabbit holes:** rules that belong to two parts; the tests that check the skill's text.

**Not credible:** doing nothing (the reviewers' saving is nearly free); hiding subagent types (182 tokens); roles without the rules file (they follow rules in it); fewer tools (what is left is used).

## Acceptance criteria

- WHEN a reviewer subagent of `independent-review` starts in a folder with a rules file, THEN its first request doesn't hold that file (check: its first request is at least as much smaller as that file is long, in one started session).
- WHEN a brief for code, a design or a document is filled in, THEN it names the rule files of the repository or workspace under review; for code, as read from the base commit.
- WHEN a change edits the target's own rule file, THEN the reviewer checks it against the version on the base (one manual check).
- WHEN a review runs on a change that breaks a rule of the target's own `CLAUDE.md`, THEN the reviewer still reports it (one manual check).
- WHEN `pr-session` starts a role without `--full-start`, THEN its settings hold `skillListingMaxDescChars: 100`, and each skill the role skills name can still be called by name (one started session per role).
- WHEN a role session makes its first request on the machine measured here, THEN it is at least 4,000 tokens smaller than today's median for that role.
- WHEN a `SKILL.md` is larger than its limit, THEN the tests fail and name the file, its size and the limit.
- **Unchanged:** who may do what; every rule's wording; the security brief; sessions outside the flow; `--full-start`.

**Change size:** S: two agent fields and one brief field, one setting, one test, in two pull requests; proposed change from M (the analysis is this document, and no rules are split)

## Hidden constraints

- **Reversibility:** each part can be undone on its own.
- **Failure mid-operation:** none; everything applies at a session's start.
- **Security:** a reviewer no longer sees the workspace's private rules while it reads untrusted code. A small gain.
- **Dependencies:** the three setting names are Claude Code's. If one stops working, `pr-usage` shows a larger first request.
- **Operations:** each plugin gets its version in the three places the repository's `CLAUDE.md` names.
- **Who else is affected:** everyone who uses `independent-review`. A personal rule in someone's own `CLAUDE.md` no longer reaches the reviewer unless the brief names it; the changelog says so. Managed policy files still load, and so does a `CLAUDE.md` in a subfolder the reviewer works in.

## Open decisions

| # | Decision | Recommended answer | Status |
|---|---|---|---|
| 1 | Which option? | A and B, each in its own small pull request, A first. No further split of the rules now; #88's agreement stays as it is | open |
| 2 | A size limit for the role skills | Yes, about 5% above today's size. Raising it is allowed when the pull request says so | open |
| 3 | The workspace's records (D) | Yes: clean them up in the workspace, starting with what an author is told to read | open |

## Review

**Review 1** — `analysis.md` @ `50bdaaa` · 2026-12-26
- Reviewers: doc-reviewer (builder check, claim check, missed option, hidden constraints, governing rules, acceptance criteria, related issues)
- Findings: 0 blocker, 10 should-fix, 5 nit → fixed: all (the split of the rules was dropped instead of being patched, the two measures of room, the reminder issue already agreed on #88, three related issues, the brief for code, the subagent list tested, the cost shares, the limit's headroom)
- Builder questions: 4 answered by the smaller recommendation
- Verified true: the tables against the measurement output, the skill sizes, the savings of section 6, the reviewer shares, the numbers for #88, the documented fields
- Not verified: the session logs themselves

**Review 2** — `analysis.md` @ `bf09fa1` · 2026-12-26
- Reviewers: doc-reviewer (the changes since review 1, and its findings)
- Findings: 0 blocker, 2 should-fix, 2 nit → fixed: the first three (no scope added to #88, the author's rules named, the brief's new line replaces the old one); no change needed: the fourth (the search for the repeated reminder was run, only its output wasn't saved)
- Not verified: the session logs, whether shorter descriptions change what a role does

**Review 3** — `analysis.md` @ `e518a79` · 2026-12-26
- Reviewers: doc-reviewer (the changes since review 2, and its findings)
- Findings: none
- Not verified: the session logs, whether shorter descriptions change what a role does

## Verdict

proceed: both savings are measured on real starts, and the last review is clean. Three decisions are open.

## Q→A log

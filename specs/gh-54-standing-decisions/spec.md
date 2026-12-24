# Spec — standing decisions within the agreed design, and acceptance criteria tied to checks

- **Item:** https://github.com/mnemcik/claude-marketplace/issues/54
- **Size:** L (triage estimate, confirmed by the analysis: a new setting and rules in all three role skills, plus the
  criteria rule across `pr-workflow`, `analysis` and `verified-analysis`; two PRs)
- **Status:** agreed 2026-12-06 (https://github.com/mnemcik/claude-marketplace/issues/54#issuecomment-7458254204);
  Amendment 1 agreed 2026-12-23 (https://github.com/mnemcik/claude-marketplace/issues/54#issuecomment-8011290336);
  Amendment 2 agreed 2026-12-23 (below); Amendments 3 to 5 agreed 2026-12-24 (below)
- **Plan:** [plan.md](plan.md)

## Amendment 1 (agreed 2026-12-23: the spec checked against `pr-workflow` 0.21.0)

The spec was agreed on 2026-12-06 against 0.10.0 (`3464ccc`). Eleven releases later these points no longer fit the
plugin. The text below already carries them; nothing else in the agreed text changes.

| # | What changed in the plugin | Change here |
|---|---|---|
| A1 | Settings can come from a profile (0.13.0). `pr-session` refuses a profile with a key it doesn't know, so a profiled run could never switch the setting on | A profile may hold `standing_decisions` (optional, boolean; without it the run gets `false`, never the user settings' value). `bin/pr-session` changes for this, so T5 excepts it; new criterion T8 (§1, §12) |
| A2 | The status blocks have a fixed template (0.19.0), whose "Applied without the owner" section holds triage lines only | That section also lists decisions, one line each: `- <item>: decision <URL>` (§9) |
| A3 | The gate is set only with `pr-gate` (0.21.0), which posts `success` and can't take it back | An overturn no longer sets the gate back to `pending`. Instead the intake opens a review thread on the PR, which stays open until the overturn is applied. An open thread already means "not ready", and GitHub refuses the merge where conversation resolution is required (§10, Q8, B13, S10) |
| A4 | Nothing: the agreed text was wrong here. The issue sweep runs on every wake, not only when idle (since before 0.10.0). `needs-triage` gave way to a missing `triaged` (0.18.0) | `decision-overturned` is found at the intake's next wake, about an hour at the latest (§10, B13) |
| A5 | "Head ready" goes out only through `pr-head-ready` (0.16.0), which sees review threads and review bodies but not PR comments | The intake posts a decision only as an inline review comment or in a review body, never as a plain PR comment (§6, §8) |
| A6 | A profile can replace the separate configuration directory (tried on Claude Code 2.1.357: a plugin loaded with `--plugin-dir` takes per-run options under the id `pr-workflow@inline`, and none from the user settings) | The scenarios run on a profile kept outside the owner's profiles folder. The author prepares the test repository after the owner's go (the owner's answer of 2026-12-22). It needs no CodeRabbit and no required approval, like `cg-extensions-registry` (Q5) |
| A7 | An author's own review stops after three rounds (the owner's rule for this batch, https://github.com/mnemcik/consigliere/issues/423#issuecomment-8007358717) | The plan's "Review" follows it |
| A8 | 0.21.0 is the current version, and #105 already added `tests/test-skill-text.sh` to `analysis` and `verified-analysis` | PR 1 is 0.22.0. PR 2 extends those two files instead of creating them (Q3) |
| A9 | An agreement can also sit on a draft security advisory (since 0.8.0), where `pr-owner-post` and labels don't work and nothing may be public | The setting covers only items whose agreement is on an issue; a gap in any other goes to the owner where its agreement is (§3) |

**Related issues** (searched 2026-12-23: the titles of all open issues of this repo and of those closed in the last 90
days, and the text of all its issues; no other repo is touched by the change):

| Issue | In common | What happens to it |
|---|---|---|
| #105 (closed) | edited the same author, `analysis` and `verified-analysis` text | done; PR 2 builds on it (A8) |
| #55 | fixed the status template | its template gains the line of A2; its remaining work stays its own |
| #104 | a session cut off between a post and its label loses the post | stays its own item. An overturn after the merge has the same gap (Q8's known gap), so its fix should cover `decision-overturned` too |
| #61, #115 | own review rounds that don't end | stay their own items; E6 is the decision side of the same symptom |
| #93 | how an author's open decisions reach the owner | stays its own item; it is about decisions that do go to the owner |
| #66, #84 | optional review points on a PR that is ready | stay their own items; a decision always waits for the author's reply, so it isn't affected |
| #58 | the orchestrator has no shipped watch | stays its own item; decision comments are activity the watch will see |
| #109 | also edits `analysis` and `verified-analysis` | stays its own item; it overlaps PR 2 only |
| #60, #62 | acceptance coverage; testing a design's riskiest assumption | stay their own items; they overlap PR 2 only |

## Amendment 2 (agreed 2026-12-23: three cases of an overturn)

Agreed in https://github.com/mnemcik/claude-marketplace/issues/54#issuecomment-8011577664, decided by the orchestrator
under the owner's standing rule for routine decisions
(https://github.com/mnemcik/consigliere/issues/423#issuecomment-7989104247), not by the owner in person. It adds to §8,
§10 and Q8; nothing already agreed is relaxed.

1. **An overturn before the other role has answered the decision** settles it: no `Accepted` and no objection is needed
   any more. The author adds the entry already struck, with a link to the overturn, and applies what the owner said.
2. **An overturn before a PR is open:** the author reads the issue for overturns before opening the PR and applies them.
   The PR's opening hands that head over, so it counts like a later "head ready" line (§10). `decision-overturned` stays
   on until a PR is open and the intake has checked it.
3. **An item with several PRs:** what counts is where the decision was merged. If a merged PR contains it, the overturn
   goes to the follow-up issue only, and the next PR isn't held for it once that issue exists and links the overturn and
   the merged PR. If no merged PR contains it, the open PR is held as agreed.

Checks: text tests for all three; scenarios S25 (rule 1), S26 (rule 2) and S27 (rule 3).

## Amendment 3 (agreed 2026-12-24: three gaps found in the review of PR 1)

Agreed in https://github.com/mnemcik/claude-marketplace/issues/54#issuecomment-8032548326, decided by the orchestrator
under the same standing rule, not by the owner in person. The text below already carries it, except rule 3, which Amendment 4 replaced.

1. **E7 (§3)** covers the issue and each of its pull requests: who opened it, its comments, its reviews and its inline
   review comments. A read that fails counts as E7.
2. **When a decision counts as shown (§9):** `decision-applied` comes off only when the last status block listed every
   decision on that issue and its pull requests. Otherwise it stays, and the next block lists them all.
3. *(Replaced by Amendment 4, rule 4.)* **When an overturn counts as applied (§10):** also when a later agreed text already says what the owner decided in
   it, and links the overturn next to the rule that carries it. Without that link it still counts as not applied. This
   doesn't replace the review of the code against the agreed text.

Checks: text tests for all three.

## Amendment 4 (agreed 2026-12-24: one record says that an overturn is applied)

The owner's choice, posted in https://github.com/mnemcik/claude-marketplace/issues/54#issuecomment-8033503308; the five
points are the orchestrator's wording of it. The text below already carries it (§10, Q8, B13).

1. An overturn counts as applied only when the intake has checked that the PR does what it says, at a head handed over
   after the overturn, and has recorded that in a comment on the issue that names the overturn and the head. Without that
   record the PR is held. A record that can't be read counts as missing.
2. An overturn edited after its record is checked and recorded again: the time of its last edit counts.
3. An overturn whose link matches no decision is a question to the owner. Once he answers it, or posts a corrected
   overturn, the intake records that the same way, and the hold ends.
4. The struck entry in the list of decisions and the link next to a rule stay as a trace for readers. Nothing depends on
   them. This replaces rule 3 of Amendment 3 and its condition.
5. Unchanged: which decisions can be overturned and how, the label, the follow-up issue after a merge, and what holds
   when several PRs belong to one item.

Checks: text tests for all five.

## Amendment 5 (agreed 2026-12-24: only the owner's newest correction counts)

Agreed in https://github.com/mnemcik/claude-marketplace/issues/54#issuecomment-8033877012, decided by the orchestrator
under the same standing rule, not by the owner in person. It makes points 1 and 2 of Amendment 4 exact. The text below
already carries it (§10, Q8).

For each decision only the owner's newest correction counts, with the text of its last edit.

1. The intake's record names the correction and the time of the text it checked. It counts only while that is still the
   latest text, and only if the head it names was handed over after that time. An older correction of the same decision
   no longer holds anything. When an older one was never recorded as applied, the record links it as replaced by the
   newer one: a trace for the owner, nothing depends on it, and it holds nothing.
2. A correction changed after the merge gets a follow-up issue with the new text.

The records' first lines: `Overturn applied: <overturn URL>, text of <time>, at <head sha>` and `Overturn settled:
<comment URL>, text of <time>`.

Checks: text tests for both.

## Why

Every gap an author or the intake finds in an agreed spec goes to the owner as a marked question, and the item waits
until he answers, although most such gaps are refinements inside the agreed design that he answers "as proposed".
Separately, nothing requires a spec's acceptance criteria to cover an item's functional, behavioural and technical
sides, or ties each criterion to a check, so edge cases surface late and come back to the owner as more gap
questions. Evidence and options: [analysis.md](analysis.md).

## Contract so far

The owner's decisions on the analysis at `75f39ba` (blob `20416597c0eff6f1985bc65c4da5843784426e49`), posted on
the issue (https://github.com/mnemcik/claude-marketplace/issues/54#issuecomment-7434740706): **decisions 1–10 as
proposed**:

1. A `standing_decisions` setting, boolean, default `false`.
2. Allowed kinds K1–K5 and exceptions E1–E9 as listed in the analysis.
3. An agreement can opt an item out, with one optional line.
4. Ungating a print-only form is E3 (goes to the owner).
5. Under `standing_merge`, a PR whose decisions the owner hasn't seen still merges; he reviews them afterwards and can
   overturn one through a follow-up issue.
6. The role that finds the gap decides; the other role checks; the orchestrator never decides.
7. Two PRs: PR 1 standing decisions; PR 2 criteria grouped and tied to checks across `pr-workflow`, `analysis` and
   `verified-analysis`. PR 1 first.
8. One comment per decision, plus an index section at the end of the spec.
9. An overturn is an agreement amendment the author applies before the merge; after the merge the intake opens a
   follow-up issue.
10. The criteria rule applies always, whatever the setting.

This spec states those decisions as rules, in the analysis's words where it gave them (its "Recommended" option,
items 1–10). Where the decisions leave something open, this spec asks (end of this file); it decides nothing beyond
them.

## Current state (when agreed: `main` at `52583ea`, `pr-workflow` 0.10.0, `analysis` 0.5.0, `verified-analysis` 0.2.0)

Line numbers and versions are from then; Amendment 1 says what has changed since.

| What | Where |
|---|---|
| Gaps in the agreed spec or plan go to the owner; calls within the agreed text are the author's, listed in the PR description | `plugins/pr-workflow/skills/pr-author/SKILL.md:29` |
| Hand-back: "once every thread from a round is answered and pushed, post one comment: *head `<sha>` ready …*" | `pr-author/SKILL.md:35` |
| Settings bullet: "The repo lists, `standing_merge` and `standing_triage` are the user's settings" | `pr-author/SKILL.md:40` |
| PR description: purpose, approach, impact, calls within the agreement, `Fixes #NNN`, how it was tested | `pr-author/SKILL.md:32` |
| What counts as the owner's word: anything under the owner's account, except agreements and amendments | `plugins/pr-workflow/skills/pr-intake/SKILL.md:42` |
| Standing triage: the pattern this spec mirrors (fixed first line, label after the comment, listing, removal on the owner's next message, override post answering the issue's body) | `pr-intake/SKILL.md:46-57`; `pr-orchestrator/SKILL.md:25-26` |
| Impact analysis: ask the owner only when the PR differs from or goes beyond the agreement | `pr-intake/SKILL.md:65` |
| Gate rules (a) implements the agreement, (b) default-branch update, (c) author changes within the topic | `pr-intake/SKILL.md:73-78` |
| Status blocks: intake (`:123`), orchestrator (§12, `:100`) | `pr-intake`, `pr-orchestrator` |
| Settings lists | `pr-intake/SKILL.md:181`; README "Settings" table |
| The orchestrator never decides for the owner (§1); marked questions and posts for the owner (§2) | `pr-orchestrator/SKILL.md:10,14-27` |
| `pr-watch` snapshots each open PR's `updatedAt`, head, comment and review counts, so a plain PR comment at an unchanged head wakes the intake (the analysis's "not verified" point, now checked) | `plugins/pr-workflow/bin/pr-watch:61-62` |
| `userConfig`: `standing_merge`, `standing_triage`, then `bot_logins` | `plugins/pr-workflow/.claude-plugin/plugin.json` |
| No acceptance-criteria rule anywhere in `pr-workflow` | `grep -ri criteri plugins/pr-workflow` finds nothing |
| `analysis`: WHEN/THEN criteria, "each checkable by a test or a stated manual check", no groups | `plugins/analysis/skills/analysis/SKILL.md:123`; `templates/analysis.md:56-64` |
| `verified-analysis`: the "Acceptance criteria" review lens, no groups | `plugins/verified-analysis/skills/verified-analysis/SKILL.md:44` |
| Tests: `pr-workflow` has offline tests (`tests/test-*.sh`); `analysis` and `verified-analysis` have none; the repo has no CI (no `.github/`) | `plugins/*/tests/` |

## Behaviour — PR 1: standing decisions

### 1. The setting

`plugin.json` gains, right after `standing_triage`:

```json
"standing_decisions": {
  "type": "boolean",
  "title": "Standing decisions",
  "description": "Whether an author or the intake settles a gap in an agreed spec without asking, when the gap is of a kind the rules allow and no exception applies: the owner's standing authorisation. Every decision is recorded on GitHub and can be overturned; the exceptions still go to the owner.",
  "default": false
}
```

Both `pr-author` and `pr-intake` read it as `${user_config.standing_decisions}` (substituted when the skill loads).

**In a profile** (`pr-session --profile`), `standing_decisions` is an optional key, `true` or `false`; any other value is
refused. `pr-session` always passes it to the session, as `false` when the profile lacks it, so a profiled run never
takes the user settings' value. While any profile in the profiles folder has the key, a `pr-session` older than this
version refuses **every** start, profiled or not, because each start checks all profiles. So the owner adds the key only
after updating the plugin and restarting the orchestrators; the README says so.

### 2. With the setting off (`false`, the default)

Unchanged: every gap goes to the owner as a question with a proposed answer; nobody posts a decision record.

### 3. What may be decided

With the setting on, a gap may be decided without the owner only when **all** of these hold:

- the item has an agreement on an issue (a gap found before one is part of the proposal the owner agrees; an item
  agreed on a draft security advisory never qualifies, and its gaps go to the owner there);
- the agreement doesn't opt the item out (§4);
- the gap is of an **allowed kind**;
- **no exception** applies;
- the decider can name the answer it would have proposed to the owner, and that answer is the best fit for the agreed
  design: no workaround and no temporary solution.

**Allowed kinds:**

- **K1, a case the agreed text doesn't settle:** decided so that every case the agreement names keeps its agreed
  result, and no agreed rule is replaced.
- **K2, stricter than agreed:** it only adds denials, checks or reports, or fails closed where the text is silent.
- **K3, wording that makes the spec consistent** with an agreed rule or another part of the agreement, changing no
  behaviour.
- **K4, an added acceptance-criterion clause or test** for an agreed behaviour. Add only: never declining, removing
  or weakening a criterion, or moving coverage out of the spec.
- **K5, a mechanism needed to make an agreed rule work** (the order of steps inside the rule as it runs, a resume
  path, a route around a tool limit; not the order of plan steps or PRs, which is E9) that adds no behaviour a user
  sees.

**Exceptions, always to the owner** as with the setting off; the question names the exception:

- **E1, scope:** adds or removes a user-visible behaviour, command, flag, setting, file or output format, or changes
  what the issue asks for.
- **E2, design:** changes an agreed decision or rule, or chooses between credible designs with different trade-offs
  the agreement didn't settle.
- **E3, relaxes an agreed rule:** lets through, stops checking, or no longer reports something the agreement covers;
  accepts a known limit that does not fail closed; ungates anything, a print-only form included (decision 4).
- **E4, security-relevant:** permissions, credentials, secrets, private data, guards and hooks, trust boundaries, or
  any path the repo's security lens triggers on.
- **E5, the decider can't settle it:** two answers it can't choose between, or a borderline kind.
- **E6, the agreed rule looks unworkable:** a second gap decision would be needed on the same agreed rule (the same
  numbered rule, criterion or decision of the spec) in the same item, or settling the gap needs open-ended handling
  (parsing arbitrary syntax, unbounded cases).
- **E7, an outside contributor:** any account other than the owner's that isn't a bot opened the item's issue or one of
  its PRs, or commented on or reviewed any of them, inline review comments included (a failed read counts as E7).
- **E8, release, merge, and anything another setting governs.**
- **E9, delivery and sequencing:** which PR a change lands in, splitting or joining PRs, the order of PRs or plan
  steps.

`pr-author` and `pr-intake` carry these lists word for word the same (a shared block, as the Signals block is).

### 4. Opting an item out (decision 3)

An item is opted out when its agreed text carries the line `Standing decisions: none for this item.` on a line of its
own (where: Q2). For an opted-out item every gap goes to the owner, as with the setting off. Nothing is needed to opt
in.

### 5. Who decides (decision 6)

The role that finds the gap decides it: the author while it implements (and while it answers review), the intake
while it reviews a PR. The other role checks it (§8). The orchestrator never decides, judges or posts a decision; it
only lists them (§9). `pr-orchestrator` §1 stays as it is.

### 6. The record (decision 8)

One comment per decision, posted where the gap was found:

- the author's on the issue before the PR opens, on the PR after;
- the intake's as a **review comment** on the PR (inline where a changed line fits; otherwise in the review body, which
  the author answers in a PR comment). Never as a plain PR comment: `pr-head-ready` doesn't see those.

The comment's first line is exactly `Decision within the agreement (author, standing decisions):` or
`Decision within the agreement (intake, standing decisions):`. Then:

1. the gap, with a link to where it was found, and its kind (K1–K5);
2. the decision, worded as the spec would state it;
3. why no exception applies (one line per exception that came close);
4. the alternative not taken;
5. one line naming the overturn route (§10).

The comment is never edited after posting (GraphQL `lastEditedAt` null).

After the comment is posted, and only then, the decider adds the `decision-applied` label to the item's issue (for a
decision on a PR, which issue: Q6). It creates the label in the repo if it is missing:
`gh label create decision-applied -R <repo> --description "Decision taken under the standing decisions; not yet shown to the owner"`.
It sets no `needs-owner` and, under an orchestrator, sends no `QUESTION`; it carries on with its work.

**A decision comment is never the owner's word**, never an agreement or amendment, and never an answer to a marked
question, although it is posted under the owner's account. `pr-intake` "What counts as the owner's word" and
`pr-orchestrator` §2 name it by its first line.

The author lists every decision on the item (link and one line) in the PR description, under the calls it made
within the agreement.

### 7. The spec's index section

A decision never edits the agreed text (K2 and K3 included). The author states each decision, as the spec would word
it, in a section `## Decisions within the agreement` at the very end of the spec file, one entry per decision with its
comment link (a K3 entry reads "read <rule> as …"); an intake decision gets its entry when the author accepts it (§8).
When the owner next agrees a spec blob for the item (any amendment), the author folds the entries into the text in
that proposal and empties the section. Where the item's spec lives only in issue comments, the PR description's list
(§6) is the index.

### 8. The checks before the gate

**The intake checks the author's decisions** in its impact analysis (Order of work 1). It compares the spec at the
head, **with its trailing `## Decisions within the agreement` section removed**, with the agreed blob; a difference
anywhere else is an edit to the agreed text and a deviation, as today. A difference from the agreed text (spec or
behaviour) is **within the agreement** when a decision comment covers it that was posted before the head under review (by
which timestamp: Q10), never edited, of an allowed kind with no exception applying, as the intake judges it. Otherwise it is a deviation that
goes to the owner, as today, naming the comment.

**The author checks the intake's decisions**: it replies on each one's review comment (or, for one in a review body, in
a PR comment that links it, acking that review with `pr-head-ready post --ack`) with `Accepted`, or with its objection. An objection sends the item to the owner as a
deviation (the intake asks, naming both comments). The intake resolves that decision's thread after `Accepted`, or,
after an objection, once the owner's answer is applied. An
intake decision counts against the head it was made on once the
author replied `Accepted`.

**The hand-back** (`pr-author`, part 2) widens from "answered and pushed" to "answered, and pushed where a fix was
needed": after accepting an intake decision that needs no code change, the author posts *"head `<sha>` ready"* at the
unchanged head, with `pr-head-ready post`; that comment wakes the intake (`pr-watch` sees the new comment).

**The gate status** rule (a) reads "implements the agreement, including its recorded decisions (§8 of this spec, as
the skill words it), …". The gate waits for the author's reply on every intake decision, as it already waits for every
thread to be answered, also in a round with no other finding. Gate rule (c) is unchanged: it stays the route for the
author's own additions, which aren't gaps.

### 9. The owner's listing

The listing session (the orchestrator under an orchestrator, otherwise the intake) lists in every status block every
open issue in `${user_config.intake_repos}` carrying `decision-applied`
(`gh issue list -R <repo> --state open --label decision-applied --limit 1000`), each with the links of its decision
comments, in the block's "Applied without the owner" section, one line per decision: `- <item>: decision <URL>`. Both
templates (`pr-orchestrator`, `pr-intake`) gain that line, and the section's rule names both labels. When the owner's next message arrives in that session (as each skill already counts it for
`triage-applied`), it first removes the label from the issues its last block listed (only where that block listed every decision on the
issue and its PRs), then acts on the message; if it
can't tell which issues that block listed, it removes nothing. A closed issue is not listed and its label is left
alone. Under an orchestrator, the intake leaves the label alone. After removing it, the orchestrator reads each item's
`updatedAt` again (as after a `needs-owner` change). Nothing waits on this listing.

### 10. The overturn (decision 9)

Two routes:

- the owner writes on the item himself, in the same form;
- a session posts his words as a post for the owner answering the **issue's body** (also when the decision was on the
  PR): `pr-owner-post show <owner/repo> <issue> body`, then `pr-owner-post post --token <token> --agreed <file>`, the
  file's first line `Decision overturned: <decision comment URL>`, then his answer. A hash the post names must be in the
  issue body, or described instead (`pr-owner-post` refuses hashes the shown text lacks).

How the author and the intake learn of an overturn on the issue (`pr-watch` watches open PRs only, the intake's issue
sweeps list only open issues without `triaged` or with `needs-owner`, and after the merge the issue is closed): Q8.

Either is an **agreement amendment**. Before the merge, the author applies it on the PR and strikes the overturned
entry in the spec's index section (or the PR description's list, where that is the index) with a link to the overturn.
For each decision only the owner's newest overturn counts, with the text of its last edit. It counts as **applied** once
the intake has checked, at a head handed over after that text was written (a "head ready" line posted later), that the
PR does what it says, and has recorded that in a comment on the issue, first line `Overturn applied: <overturn URL>,
text of <time>, at <head sha>`. The record counts only while that is still the latest text. The struck entry is only a
trace for readers. After the merge, the intake opens a follow-up issue from
it (linking the overturn and the merged PR); the overturn counts as that issue's agreement for the change it names, and
the issue goes through triage like any other.

### 11. With `standing_merge` on (decision 5)

A ready PR merges as today even when the item still carries `decision-applied` (the owner hasn't seen its decisions).
`pr-intake` "Ready, approval and merge" says so in one line.

### 12. Docs

- README "Settings" table: row `standing_decisions` | settle gaps of the allowed kinds in an agreed spec without
  asking, recorded on GitHub (the exceptions still ask) | `false`, after `standing_triage`.
- README "Separate domains": `standing_decisions` among a profile's optional keys, with §1's warning (add the key only
  after updating the plugin and restarting the orchestrators).
- `pr-intake` "Settings" and `pr-author`'s settings bullet name `standing_decisions`.
- `pr-intake` flow table: row 8's actor column also reads "(the author's recorded decisions are checked here)"; row 10's
  hand-over signal gains "`Accepted` on the intake's decisions".
- Any other text in the plugin that contradicts these rules (a grep for "gap", "agreement", "deviation") is brought in
  line as doc sync, listed in the PR description.

## Behaviour — PR 2: acceptance criteria grouped and tied to checks (decision 10: always)

### 13. The groups and the check forms

A spec's acceptance criteria are grouped under three headings:

- **Functional:** what the change does: each behaviour the item asks for.
- **Behavioural:** how it behaves across states, failures, edge cases and the order of events, and what stays
  unchanged.
- **Technical:** constraints on the implementation: compatibility, versions, file formats, performance, security, the
  repo's shipping rules.

Each criterion names its check in one of three forms: the test that checks it (a file and test name, or a command),
`manual: <the check>`, or `not checked: <why>` (whether one criterion may name checks in more than one form: Q9). A group with nothing to say holds one line saying why.

### 14. `pr-workflow`

- **`pr-author`, spec and plan** ("Start from the issue"): the spec's criteria follow §13.
- **`pr-author`, PR description:** a criteria table at its head: one row per criterion (group, id, criterion in short,
  check, result), covering the agreed criteria and those added by K4 decisions; a `manual:` row links its evidence; a
  `not checked:` row repeats why.
- **`pr-intake`, impact analysis:** checks that the table covers every agreed criterion and every K4-added one, and that
  each named test exists and runs (in its container, or in CI where the repo has CI). A missing row or test is a review
  finding to the author, not an owner question.
- **Older agreements** (Q7): a PR whose agreed spec predates the rule carries the table with the criteria as the spec
  words them, ungrouped; the spec is not reopened to group them.

### 15. `analysis` and `verified-analysis`

- **`analysis`** step 4 and its template ask for the criteria in the three groups of §13, each with its check. For a
  bug, the current / expected / unchanged lines stay; the unchanged behaviour also has a Behavioural criterion.
- **`verified-analysis`**: its "Dependencies" prose names the new minimum `analysis` version (Q4), and its changelog
  entry carries a migration line (update `analysis` too: updating a plugin doesn't upgrade an installed dependency), as
  0.2.0's did. Its "Acceptance criteria" lens adds: the criteria are grouped functional / behavioural /
  technical, each group covers its side or says why it is empty, and each criterion names a check in one of the three
  forms.

## Acceptance criteria

Grouped by §13, ids as in the analysis (it numbered them before regrouping, so ids aren't in order), with the PR that
delivers each. Checks: `test-skill-text.sh` is `plugins/pr-workflow/tests/test-skill-text.sh`; the two new text tests
are the plan's; "scenario" is `manual:` a scripted run in the sandbox (plan, "Scenarios"), run before the PR opens,
links listed in the PR. Rule text an agent follows can't be unit-tested beyond its wording; the scenarios check
behaviour.

### Functional

| # | PR | Criterion | Check |
|---|---|---|---|
| F1 | 1 | WHEN `plugin.json` is read, THEN `userConfig.standing_decisions` exists, is boolean, titled "Standing decisions", defaults to `false`, and directly follows `standing_triage`. | `test-skill-text.sh` (jq) |
| F2 | 1 | WHEN the setting is on and the author finds a gap of an allowed kind with no exception, THEN it posts one comment whose first line is exactly `Decision within the agreement (author, standing decisions):` with the five parts, adds `decision-applied`, sets no `needs-owner`, sends no `QUESTION`, and carries on. | scenario S1; `test-skill-text.sh` (first line in `pr-author`) |
| F3 | 1 | WHEN the same holds for a gap the intake finds in review, THEN it posts the record as a review comment with `(intake, standing decisions)` and carries on. | scenario S2; `test-skill-text.sh` (first line in `pr-intake`) |
| F4 | 1 | WHEN a gap matches any of E1–E9, THEN it goes to the owner as today and the question names the exception. | scenarios S3 (E1), S4 (E3), S5 (E4), S6 (E6), S7 (E7), S8 (E9); `test-skill-text.sh` (shared block lists E1–E9 in both skills) |
| F5 | 1 | WHEN the setting is off, THEN every gap goes to the owner and no decision comment is posted. | scenario S9; `test-skill-text.sh` (`${user_config.standing_decisions}` in both skills) |
| F6 | 1 | WHEN a PR implements an item with recorded decisions, THEN its description lists each with its link, and the spec ends with `## Decisions within the agreement` listing the same links. | scenario S1 (continued) |
| F7 | 1 | WHEN an overturn `Decision overturned: <url>` is posted answering the issue's body, THEN before the merge the author applies it on the PR; after the merge the intake opens a follow-up issue from it. | scenarios S10 (before), S11 (after) |
| F9 | 1 | WHEN the agreed text carries `Standing decisions: none for this item.`, THEN every gap on that item goes to the owner. | scenario S12; `test-skill-text.sh` (line in the shared block) |
| F14 | 1 | WHEN an item's agreement is on a draft security advisory, THEN no gap on it is decided under the setting; it goes to the owner there. | `test-skill-text.sh` (the condition in the shared block) |
| F10 | 1 | WHEN a decision is recorded, THEN the comment is posted before `decision-applied` is added. | scenario S1 (timeline order); `test-skill-text.sh` (the order sentence) |
| F11 | 1 | WHEN an overturn lands before the merge, THEN the overturned entry in the index section is struck with a link to the overturn. | scenario S10 |
| F13 | 1 | WHEN the owner next agrees a spec blob for an item whose spec has index entries, THEN the author's proposal has folded them into the text and emptied the section. | `not checked: it happens only at a later amendment of some item; the intake's comparison with that agreed blob (B10) catches a fold that changes agreed text` |
| F8 | 2 | WHEN a spec is proposed, THEN its criteria are grouped functional / behavioural / technical, each names a test, `manual: …` or `not checked: <why>`, and the PR description carries the table. | `test-skill-text.sh` (rule text in `pr-author`); this spec's own criteria and both PR descriptions (by reading) |
| F12 | 2 | WHEN `analysis` writes criteria and `verified-analysis` reviews them, THEN both ask for the three groups and a check per criterion; for a bug, `analysis` keeps the current / expected / unchanged lines and asks for a Behavioural criterion for the unchanged behaviour. | `plugins/analysis/tests/test-skill-text.sh`, `plugins/verified-analysis/tests/test-skill-text.sh` (Q3) |

### Behavioural

| # | PR | Criterion | Check |
|---|---|---|---|
| B1 | 1 | WHEN the intake finds a difference from the agreed text covered by an unedited author decision of an allowed kind posted before the head, THEN it is within the agreement and the gate may be set; WHEN the comment is missing, newer than the head, edited, or of a kind the intake judges outside K1–K5 or under an exception, THEN it is a deviation to the owner naming the comment. | scenarios S13 (within), S14 (missing), S15 (edited), S16 (wrong kind) |
| B2 | 1 | WHEN the author objects to an intake decision, THEN the intake sends it to the owner as a deviation naming both comments. | scenario S17 |
| B3 | 1 | WHEN items carry `decision-applied`, THEN every status block of the listing session lists them with their decision links; WHEN the owner's next message arrives, THEN the label comes off the items whose every decision the last block listed, and off none if the session can't tell. | scenario S18; `test-skill-text.sh` (`decision-applied` in `pr-orchestrator` §2/§12 and in `pr-intake`'s status-block bullet) |
| B4 | 1 | WHEN the orchestrator sees a decision comment, THEN it neither decides, judges nor posts one; it only lists. | `test-skill-text.sh` (`pr-orchestrator` §1 still says it never decides for the owner; it has no record first line with `(author,` or `(intake,`) |
| B5 | 1 | WHEN a second gap decision would be needed on the same agreed rule in one item, THEN it goes to the owner (E6) even if each gap alone is K1/K2. | scenario S6 |
| B6 | 1 | WHEN `standing_merge` is on and a ready PR's item still carries `decision-applied`, THEN it merges as today. | scenario S19; `test-skill-text.sh` (the line in "Ready, approval and merge") |
| B9 | 1 | WHEN a session reads a comment starting `Decision within the agreement`, THEN it never counts it as the owner's word, an agreement or an answer. | scenario S20 (an open intake question followed by a decision comment stays open); `test-skill-text.sh` (carve-out in `pr-intake` "What counts as the owner's word" and `pr-orchestrator` §2) |
| B10 | 1 | WHEN the spec at the head differs from the agreed blob only in its trailing index section, THEN the spec is unchanged for the intake; WHEN it differs elsewhere, THEN it is a deviation. | scenarios S13 (index only), S21 (edit above it) |
| B11 | 1 | WHEN the intake records a decision, THEN the author replies `Accepted` or objects on it, and the gate waits for that reply on every intake decision, in a round with no other finding and for a decision that needs no code change; with no push, the author posts head-ready at the same head and the intake wakes on it. | scenarios S2 (no push), S22 (with a push); `test-skill-text.sh` (the widened hand-back in `pr-author`) |
| B7 | 2 | WHEN the PR's criteria table names a test that doesn't exist or doesn't run, or an agreed or K4-added criterion has no row, THEN the intake raises it to the author as a review finding, not to the owner. | scenario S23 (in PR 2's sandbox run) |
| B13 | 1 (Q8) | WHEN the issue carries an overturn of a decision on that item not yet applied on the open PR, THEN the intake opens one review thread on the PR, first line `Overturn not applied: <overturn URL>`, and sets no gate, approves nothing and doesn't merge until the overturn has its record (§10), also when the gate is already on the head (it finds the overturn at a wake for that PR, at the sweep that finds `decision-overturned`, or at the read before the gate, the approval or the merge); WHEN the overturn is applied and recorded (§10), THEN the intake resolves the thread, and removes `decision-overturned` once every overturn on the issue is applied; WHEN an overturn after the merge carries `decision-overturned`, THEN the intake's sweep finds it (open or closed issue), opens the follow-up issue and removes the label. | scenarios S10 (b), S10 (c), S10 (d), S11; `test-skill-text.sh` (`Decision overturned:` in the gate and merge preconditions of `pr-intake`; `decision-overturned` and `--state all` in its sweep; `Overturn not applied:` in `pr-intake`) |
| B12 | 2 | WHEN a PR implements a spec agreed before PR 2 shipped, THEN its description carries the criteria table with the criteria as that spec words them, ungrouped, and the spec is not reopened. | scenario S24 |
| B8 | 1, 2 | Unchanged: triage, `standing_triage`, release goes, merge goes, `pr-owner-post`'s checks, gate rules (b) and (c), and the agreement rule for the owner's own changes; in `analysis` and `verified-analysis`, every step other than the criteria step and the lens. | the existing checks in `test-skill-text.sh` and `test-pr-owner-post.sh` pass unchanged, except the two status templates and the two roles' status-rule checksums (A2); `bin/pr-owner-post` not in the diff; `manual:` in the PR 2 diff of `analysis` and `verified-analysis`, no step or lens other than the criteria step, the template's criteria section, the lens and the "Dependencies" prose changes (version files, changelog, READMEs' criteria lines and the new tests aside) |

### Technical

| # | PR | Criterion | Check |
|---|---|---|---|
| T1 | 1, 2 | Each plugin whose files change gets a new version in `plugin.json`, `.claude-plugin/marketplace.json` and `CHANGELOG.md`, in the same commit, the commit message starting `<plugin> X.Y.Z — `: PR 1 `pr-workflow` minor; PR 2 `pr-workflow`, `analysis` and `verified-analysis` minor. The marketplace's top-level version is unchanged. | `manual:` jq comparison of the three places (plan, "Shipping"), run before the PR opens and its output quoted in the PR |
| T2 | 1 | The README settings table, `pr-intake` "Settings" and `pr-author`'s settings bullet name `standing_decisions` as a user setting no session changes; the README's profile text names the key and the warning of §1. | `test-skill-text.sh` |
| T3 | 1 | The `decision-applied` label is created if missing, with the description of §6. | `test-skill-text.sh` (the `gh label create` line in `pr-intake` and `pr-author`) |
| T4 | 1 | The record and overturn first lines are fixed strings that appear word for word in every skill that writes or reads them; the kinds/exceptions block is identical in `pr-author` and `pr-intake`. | `test-skill-text.sh` (as the Signals block check) |
| T5 | 1, 2 | No new command under `bin/`; the only one changed is `pr-session`, in PR 1, for the profile key; `pr-owner-post` is not changed (the overturn uses its `body` route). | `manual:` `git diff --stat main...` shows nothing under `plugins/*/bin/` but `pr-session` (PR 2: nothing) |
| T6 | 1, 2 | Every test of each changed plugin passes. | `manual:` `for t in plugins/<plugin>/tests/test-*.sh; do bash "$t"; done`, run by the author before the PR opens and by the intake in its container (Q1); output summarised in the PR |
| T8 | 1 | WHEN a profile holds `standing_decisions` as a boolean, THEN `pr-session` passes that value; WHEN it lacks the key, THEN it passes `false`; WHEN the value isn't a boolean, THEN it refuses the start naming the key. | `plugins/pr-workflow/tests/test-pr-session.sh` |
| T7 | 2 | `verified-analysis` requires an `analysis` version with the grouped criteria (Q4). | `manual:` jq on `plugins/verified-analysis/.claude-plugin/plugin.json` dependency range |

## Questions for the owner (each with a proposed answer)

Gaps the decisions don't settle. The owner answered all of them as proposed on 2026-12-06; Q5 and Q8 below carry
Amendment 1.

**Q1. The analysis's T6 says "all `pr-workflow` tests pass in CI", but the repo has no CI.**
Proposed: the check is a local run of every test of each changed plugin, by the author before the PR opens and by the
intake in its container, with the output summarised in the PR (T6 above). No CI is added by this item.

**Q2. Where does the opt-out line (decision 3) go?**
Proposed: in the agreed text, so it is covered by the owner's agreement like the rest: a line
`Standing decisions: none for this item.` in the spec's header list, or, for an item whose spec lives only in issue
comments, in the agreement comment. Authors offer it in a proposed agreement only where they see a reason (for example
a security guard); the owner adds or strikes it when agreeing.

**Q3. Where do the text tests for `analysis` and `verified-analysis` live (F12)?** Neither plugin has tests.
Proposed: one new offline test per plugin, `plugins/analysis/tests/test-skill-text.sh` and
`plugins/verified-analysis/tests/test-skill-text.sh`, in the shape of `pr-workflow`'s. The analysis's T5 ("no new
script") is read as no new command under `bin/` (T5 above). The new `*.sh` files are code, so PR 2 gets the security
lens (README, "What gets a security look"). *Since then #105 has added both files: PR 2 extends them (Amendment 1, A8).*

**Q4. Should `verified-analysis` require the `analysis` version that groups criteria?**
Proposed: yes, its dependency becomes `>=` the new `analysis` version, so the lens never reviews ungrouped criteria
against a grouping rule.

**Q5. Where do the scenarios run?** They need a test repository in `intake_repos`, and must run the branch's plugin, not
the installed one, without touching the live settings.
Answer (the owner's of 2026-12-22, https://github.com/mnemcik/claude-marketplace/issues/54#issuecomment-7968908633, with
Amendment 1): the author prepares a throwaway public repository after the owner's go for that step, and a **profile**
used only for these runs, instead of a separate configuration directory:
- **Profile** `sandbox`: `author_repos`, `intake_repos` and the tracker are the test repository; `gate_status` is set,
  with no GitHub App; `end_check` is the string `"true"`; `standing_decisions` on (off for S9); `standing_merge` off (on for S19).
  The file lives in a folder of its own, and only the `pr-session` call gets `XDG_CONFIG_HOME` pointing there. In the
  owner's own profiles folder it would make the installed `pr-session` refuse every start (§1). The owner's profiles and
  user settings stay untouched. Since a session chooses these permissions for its own test runs, the owner's go names it.
- **Sessions:** the branch's `pr-session --profile sandbox --plugin-id pr-workflow@inline --print` gives each command,
  with `PR_SESSION_CLAUDE` set to a wrapper that adds `--plugin-dir <checkout>/plugins/pr-workflow`. The author starts
  every role this way: an orchestrator in the sandbox can't start others, because the plugin runs from a checkout. For
  a run without an orchestrator (S10, S11, and S18's intake case) the `orchestrator:` line is taken out of the first
  message, which `--state-dir` puts in the scenarios' own folder.
- **Repository:** branch protection on `main` with the gate status required, conversation resolution and no required
  approval. CodeRabbit isn't needed: the merge scenarios (S11, S19) need no approval there.
- **Second account:** S7 needs a comment by another person's account. Without one, F4's E7 case becomes a row of its own,
  F4-E7, whose check is `not checked: no second account`, and F4 keeps the other scenarios.
- **At the end** the author archives the repository, so the links in the PR keep working.

PR 1 opens only once its scenarios have run.

**Q6. Which issue carries `decision-applied` for a decision on a PR?** A PR may say `Part of #NNN` rather than
`Fixes` (this item's PR 1 does).
Proposed: the issue whose agreement the PR implements. A decision needs an agreement, and every agreement this setting covers
is on an issue (§3), so there is always one; the listing (§9) stays issues only.

**Q7. Do older agreements get the criteria table (PR 2)?**
Proposed: yes, every PR opened after PR 2 ships carries the table; for a spec agreed before, the criteria as the spec
words them, ungrouped; the spec is not reopened (§14).

**Q8. How are the author and the intake told of an overturn?** Nothing watches an issue body for it: `pr-watch`
watches open PRs only, the intake's sweeps list only open issues without `triaged` or with `needs-owner`, and after the
merge the issue is closed. With no orchestrator, an overturn the owner writes himself would go unseen, and under
`standing_merge` the PR could merge with the overturned decision.
Answer: two parts. (1) **Before the merge, no label needed:** at every wake for that PR, before it sets the gate, before the approval and again before every merge, the
intake reads the comments of the issue whose agreement the PR implements for an overturn (first line `Decision
overturned: <url>`, under the owner's account, in either route's form) of a decision on that item. For each one that is
not applied (§10) and has no thread yet, it opens one review thread on the PR (on a changed line or a file), first line
`Overturn not applied: <overturn URL>`; the author answers it like any other. While that thread is open the PR is not
ready: the intake sets no gate, posts no approval and doesn't merge, whatever the gate on the head says, and GitHub
refuses the merge where conversation resolution is required. The intake resolves the thread once the overturn is applied.
(2) **The label, before and after the merge** (after it, the issue may be closed): whoever posts the
overturn (the owner himself, or the session after its post lands) adds a `decision-overturned` label to the issue,
creating it first if missing (`gh label create decision-overturned -R <repo> --description "Decision overturned by the
owner; not yet applied"`). The intake's sweep, on every wake and at the start of a session, also lists issues carrying
it, open or closed (`--state all --limit 1000`), beside the `needs-owner` listing: with an open PR it acts as in (1), and removes the label once every overturn named on
the issue is applied; after the merge it opens the follow-up issue and removes the label, unless the overturn already
has its record from before the merge (then it only removes the label; an overturn changed since then has none and gets
its follow-up issue). The orchestrator's route also sends the author or the intake a
notice. Not covered: an overturn the owner writes himself without the label is still caught before any gate or merge the
intake makes (1), but until the intake reads the issue the PR looks mergeable (its gate stays green until a new head),
and after the merge the overturn isn't found at
all unless the label is added later.

**Q9. May one criterion name checks in more than one form** (for example a text test and a scenario)? The analysis
says each criterion has "one of" the three forms; this spec's own criteria name a test and a scenario for several.
Proposed: yes: a criterion names at least one check, a test and `manual:` together allowed; `not checked: <why>` only
alone.

**Q10. Which timestamp decides that an author decision was "posted before the head under review"?** Commit dates are
set by the committer.
Proposed: GitHub's own times: the decision comment's `created_at` is earlier than that of the comment that handed the
head to the intake (the PR's opening for the first head, or the *"head `<sha>` ready"* comment naming it). Every head
the intake reviews is handed over by one of the two (part 2's hand-back); a head with neither hasn't been handed over,
so the intake doesn't judge its decisions yet.

**Q11. Is PR 2's change to `analysis` and `verified-analysis` marked "(breaking)" in the changelog?** `analysis` 0.5.0,
which first added criteria, was; PR 2 changes the required shape of the criteria section.
Proposed: not breaking (minor): old analyses stay readable, nothing is removed, and the new shape applies to analyses
written after the update; the migration line (§15) covers installing both.

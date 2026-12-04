---
title: "Analysis — standing decisions within the agreed design, and acceptance criteria tied to tests"
created: 2026-12-04
item: "https://github.com/mnemcik/claude-marketplace/issues/54"
depth: full
change_size: L
verdict: proceed
---

# Analysis — standing decisions within the agreed design, and acceptance criteria tied to tests

## Question

Under the `pr-workflow` flow, every gap an author or the intake finds in an agreed spec becomes a marked question to the owner, and the item waits until he answers. Most of these gaps are refinements inside the agreed design (an edge case, a stricter rule, an extra criterion clause, a mechanism that makes an agreed rule robust), and the owner answers them "as proposed", so the question adds waiting without adding his input. The owner asked for a bounded authority for agents to settle such gaps without him, with a record on GitHub he can review and overturn later, while questions that really need him (scope, design, anything that relaxes an agreed rule, anything security-relevant) still reach him.

A related problem, to analyse together ([#54 comment](https://github.com/mnemcik/claude-marketplace/issues/54#issuecomment-7407715105)): nothing requires a spec's acceptance criteria to cover an item's functional, behavioural and technical sides, and nothing ties each criterion to a test or records which are checked by hand or not at all. Edge cases then surface only in implementation or review, and come back to the owner as gap questions: the same interruptions this item is about.

This is a **"how"** item: the owner has already said he wants the behaviour; the analysis settles its bounds, who decides, the record, and how it fits the existing settings. Depth: **Full** (several open decisions, a new setting and changes in all three role skills).

## Current state (evidence)

All `pr-workflow` references are to `main` at `52583ea` (pr-workflow 0.10.0).

**The rules leave no route for an agent to settle a gap in the agreed text** (two narrow after-the-fact routes exist for other changes, below):

- `pr-author` part 2: *"Gaps in the agreed spec or plan go to the owner as a question with a proposed answer. Any change to the agreed text needs the owner's explicit decision and a new agreement comment. Calls within the agreed text are yours; list them in the PR description."* (`plugins/pr-workflow/skills/pr-author/SKILL.md:29`). So the author may make *calls within the agreed text*, but a gap (the text doesn't settle the case) is not a call: it goes to the owner.
- `pr-orchestrator` §1: the orchestrator *"never authors, reviews, gates, approves, merges, or decides for the owner"* (`plugins/pr-workflow/skills/pr-orchestrator/SKILL.md:10`).
- `pr-intake` step 8 / Order of work 1: the intake asks the owner *"only when the PR differs from or goes beyond the agreement"* (`plugins/pr-workflow/skills/pr-intake/SKILL.md:29,65`); the gate status goes on a head only when it *"implements the agreement … or makes changes the intake or the owner requested"* (`:73-74`). A gap the author settled itself is "beyond the agreement" and goes to the owner as a deviation.
- Agreements and spec amendments count only when the owner posted them, or an agent posted a line he agreed to in its session (`pr-intake` "What counts as the owner's word", `:42`). The same paragraph counts *"whatever is posted under the owner's account"* as his statement, and every agent posts under that account (`pr-author:37`), so any new agent-written record needs an explicit carve-out.

**Two existing routes already accept agent changes without asking first, and are the nearest precedents:**

- Gate rule (c): the intake sets the gate without asking on a head that *"adds author changes nobody asked for that stay within the PR's topic and widen nothing (no new behaviour beyond the feature, no new files or areas, no relaxed rule). Name each (c) change to the owner."* (`pr-intake:76`). This is an after-the-fact route, but for the author's own additions, not for gaps in the agreed text: those still go to the owner under `pr-author:29`, and `:65` still counts anything "beyond the agreement" as a deviation. The two rules sit side by side without saying which wins for a gap.
- Doc-sync edits are *"within the agreement"* and need no question (`pr-author:30`, `pr-intake:65`).

**The standing settings that exist** (`plugins/pr-workflow/.claude-plugin/plugin.json`, `userConfig`):

- `standing_merge` (boolean, default `false`): the intake merges a ready PR without asking; release PRs always need the owner's explicit "merge it" (`pr-intake:98,101`).
- `standing_triage` (boolean, default `false`, added in 0.10.0 by #48/#53): the intake applies its own triage proposal, except named exceptions (High priority, security-related, a field it can't settle, an outside reporter or commenter), each posted as a comment whose first line is `Triage applied (intake, standing triage):`, with a `triage-applied` label; the listing session shows those issues in every status block and removes the label on the owner's next message; the owner overrides by editing the fields or through a `Triage override:` post for the owner answering the issue body (`pr-intake:46-57`, `pr-orchestrator:25-26`, `CHANGELOG.md:246-251`, spec `specs/gh-48-standing-triage/spec.md`).
- Both are user settings no session may change (`pr-intake:181`, `pr-author` part 2 last bullet).

**Nothing in `pr-workflow` mentions acceptance criteria**: `grep -i criteri` over `plugins/pr-workflow/skills` and its README finds nothing. The `analysis` skill requires WHEN/THEN criteria, each *"checkable by a test or a stated manual check"* (`plugins/analysis/skills/analysis/SKILL.md:123`), and `verified-analysis` reviews them with an "Acceptance criteria" lens (`plugins/verified-analysis/skills/verified-analysis/SKILL.md:44`). Neither asks for the three sides, and neither carries the criteria into the PR: the spec step (`pr-intake` flow row 4) and the PR description (`pr-author` part 2: purpose, approach, impact, calls, `Fixes`, how it was tested) have no criteria-to-test record, so the intake can't check from the PR that every criterion is met.

**Evidence that the gap questions are mostly answered as proposed** (all on GitHub, 2026-12-03/04):

| Question | Kind of gap | Answer |
|---|---|---|
| [consigliere#353 Q1](https://github.com/mnemcik/consigliere/pull/353#issuecomment-7419542721) (intake) | three places stricter than the agreed text; each "denies, or reports, more"; "none of them relaxes a rule" | [accepted, recorded as an amendment](https://github.com/mnemcik/consigliere/pull/353#issuecomment-7421341092) |
| [consigliere#353 Q2](https://github.com/mnemcik/consigliere/pull/353#issuecomment-7421388248) (intake) | three more behaviours beyond the text; two only add denials, one ungates two print-only forms | [accepted](https://github.com/mnemcik/consigliere/pull/353#issuecomment-7421673137) |
| [consigliere#353 Q3](https://github.com/mnemcik/consigliere/pull/353#issuecomment-7423166872) (intake) | (1) agree the amended spec text; (2) a form that does **not** fail closed: accept as a limit, or close it | [(1) agreed; (2) accepted as a limit, recorded on a follow-up](https://github.com/mnemcik/consigliere/pull/353#issuecomment-7424564645) |
| [consigliere#277 edge cases](https://github.com/mnemcik/consigliere/issues/277#issuecomment-7406027682) (author) | two edge cases in agreed rules | [agreed as proposed](https://github.com/mnemcik/consigliere/issues/277#issuecomment-7406992470) |
| [consigliere#290 amendments 1–3](https://github.com/mnemcik/consigliere/issues/290#issuecomment-7390899828) (author) | three gaps found by a bot review; "not a behaviour change" for one; proposed to land the amendment in the open PR | [the three amendments agreed; **where it lands not as proposed**: "does not land in #341", a separate docs PR instead](https://github.com/mnemcik/consigliere/issues/290#issuecomment-7391682036) |
| [consigliere#290 amended spec](https://github.com/mnemcik/consigliere/issues/290#issuecomment-7406877567) (author) | proposed to **leave the criteria as they are** and make the tests for the amended rules "the author's call within the agreement" | [**not as proposed**: extend criteria 9, 11 and 14 so they check the three amended behaviours](https://github.com/mnemcik/consigliere/issues/290#issuecomment-7406993807) |
| [#48 override route](https://github.com/mnemcik/claude-marketplace/issues/48#issuecomment-7405607004) (author) | an agreed route can't be used once anyone comments | [agreed as proposed](https://github.com/mnemcik/claude-marketplace/issues/48#issuecomment-7406562707) |

Three observations bear on the design:

1. **The answers that went "as proposed" were refinements that kept or tightened the agreed behaviour**: stricter matching, extra denials, wording consistent with an agreed rule, a route around a tool limit that left the agreed outcome intact. That is the class the owner wants settled without him.
2. **The two "not as proposed" answers were both on #290, and both went the other way from the agent's proposal on coverage and delivery**: the agent proposed to *leave* the criteria as they were and make the tests its own call; the owner required the criteria in the spec. The agent proposed to land an amendment in the open PR; the owner moved it to a separate docs PR. So an agent left alone would have settled both the way the owner rejected. Two consequences for the design: a criteria decision may only **add** criteria or tests, never decline them or move coverage out of the spec; and **where and when** something lands (which PR, the order of PRs) stays with the owner. It also ties the two problems of this item together: criteria that cover the three sides would have carried those clauses from the start.
3. **An "as proposed" answer can still be wrong, and costly.** Point 2 of the #277 answer replaced the agreed L4 rule ("the first `cd`") with "the last `cd`" for lands. It was agreed as proposed on 2026-12-04 09:12; the rule it produced led the author's own review into ~28 non-converging rounds, and the owner amended it at 14:46 to read only plain literal paths ([amendment](https://github.com/mnemcik/consigliere/issues/277#issuecomment-7414836616); #61). That decision **changed an agreed rule**, so it is not a refinement: under the bounds below it stays with the owner (E2). The lesson that remains: even inside the bounds, a decision taken without the owner must stay reviewable and overturnable, and "the agreed rule itself turns out to be unworkable" must go to him.

Also relevant: the owner's [review-scope direction on consigliere#353](https://github.com/mnemcik/consigliere/pull/353#issuecomment-7422746891) set by hand which findings are fixed in the PR (something gets through, or a common command is misread) and which only go to a follow-up issue (a rare form that already fails closed). Nothing in the flow proposed that cut-off; that is #61's subject. And question 2 of #353 Q3, accepting a form that does **not** fail closed as a known limit, is the kind of decision that relaxes what the guard was meant to do: the owner took it himself.

**Current / expected / unchanged:**

- **Current:** every gap goes to the owner and stops the item; a gap the author settles itself shows up as a deviation at the intake. Spec criteria are free-form; nothing ties them to tests.
- **Expected:** with the owner's standing go switched on, gaps of named kinds are settled by an agent, recorded on GitHub with a fixed first line, listed to the owner, and overturnable; every other gap still asks. Spec criteria are grouped by side and each names its test, manual check or "not checked: why"; the PR carries that table and the intake checks it.
- **Unchanged:** with the setting off (the default), today's behaviour; agreements and amendments that change agreed text still need the owner; `standing_merge`, `standing_triage`, release goes and the orchestrator's limits.

**Recon checked:**

- This repo: `pr-workflow` skills, README, `plugin.json`, tests (`test-skill-text.sh` checks skill text and settings offline), `pr-owner-post` header; `analysis`, `verified-analysis`, `independent-review`; the workflow bundle plugin (dependencies only, no rules); `CHANGELOG.md`; `specs/gh-48-standing-triage/` (the closest precedent). Found: no route for agent decisions on gaps; no criteria rules in `pr-workflow`.
- Issues: #54 and its comments; #55 (status-block format), #57 (pause/resume), #58 (orchestrator watch), #59 (`pr-owner-post` refusals), #61 (own-review loop with no stop), #48 (standing triage); consigliere#353, #277, #290 owner questions and answers (above).
- External: GitHub spec-kit's `clarify` step asks at most a few questions, each with a recommended answer, and records answers in the spec; it has no notion of a standing go. Nothing found that covers "decide within an agreement, record, overturn later" as a shipped mechanism; the closest established pattern is an Architecture Decision Record log with a "superseded by" link, which matches the record-and-overturn shape below.
- Couldn't verify: how often, across all items, the owner amends an answer after the fact. The sample above is one evening and a few items; the recommendation doesn't depend on the exact rate (assumption, med: most gap answers are as proposed).

## Validity

| Question | Answer | Evidence |
|---|---|---|
| Does the problem exist? | Yes. Every gap in the agreed text stops the item on the owner; gate rule (c) and doc-sync cover the author's own additions and doc edits, not gaps. | `pr-author:29-30`, `pr-orchestrator:10`, `pr-intake:65,73-76`; the table above |
| Is the expected behaviour right? | Yes, with a bound. The owner's input isn't needed for refinements that keep or tighten the agreed design; it is needed where the agreed rule proves unworkable, or a decision relaxes what was agreed. | #277 amendment, #353 Q3 (2), #290 "not as proposed" |
| Is it still current? | Yes. 0.10.0 (`52583ea`) added `standing_triage` only; nothing covers gaps. | `CHANGELOG.md:246-251` |
| Is it the right problem? | Partly. Some gaps are themselves caused by thin criteria (the #290 correction), so the criteria problem from the comment is part of the cause, not a separate wish. Waiting on the owner is the symptom; the cause is a rule that sends every gap to him regardless of kind. | #290, #54 comment |

**Verdict:** valid, with the criteria problem treated as part of the cause.

## Options

### Recommended — `standing_decisions`: a setting, named kinds, a record on GitHub, the intake's check, an overturn route

A third standing setting, shaped like `standing_triage` so the owner reads one pattern three times.

- **What:**
  1. **The setting.** `standing_decisions` (boolean, default `false`), after `standing_triage` in `userConfig`; a user setting no session changes. Off: today's behaviour, unchanged.
  2. **What may be decided under it** (all must hold): the agreement exists; the decision is one of the **allowed kinds** below; **no exception** applies; the decider can name a proposed answer it would have put to the owner, and that answer is the best fit for the agreed design (no workaround or temporary solution: the owner's words in #54). Allowed kinds:
     - **(K1) A case the agreed text doesn't settle**, decided so that every case the agreement does name keeps its agreed result, and no agreed rule is replaced (#277 point 1, which kept the agreed rule and added a docs line; #290 amendments 1 and 3). #277 point 2 is **not** K1: it replaced an agreed rule (E2).
     - **(K2) Stricter than agreed**: it only adds denials, checks or reports, or fails closed where the text is silent (#353 Q1, two of the three in Q2).
     - **(K3) Wording that makes the spec consistent** with an agreed rule or with another part of the agreement, changing no behaviour (#353 Q3 (1)(a)).
     - **(K4) An added acceptance-criterion clause or test** for an agreed behaviour. Add only: never declining a criterion, removing one, or moving coverage out of the spec (the #290 QA answer went the other way from an agent's "leave the criteria as they are").
     - **(K5) A mechanism needed to make an agreed rule work** (the order of steps inside an agreed rule as it runs, a resume path, a route around a tool limit; not the order of plan steps or PRs, which is E9) that adds no behaviour a user sees (#48's override route; the triage step order in #48 Amendment 1).
  3. **Exceptions: always to the owner**, as today, the question naming which exception applies:
     - **(E1) Scope:** adds or removes a user-visible behaviour, command, flag, setting, file, or output format; or changes what the issue asks for.
     - **(E2) Design:** changes an agreed decision, or chooses between credible designs with different trade-offs the agreement didn't settle.
     - **(E3) Relaxes an agreed rule:** lets through, stops checking, or no longer reports something the agreement covers; accepts a known limit that does **not** fail closed (#353 Q3 (2)); ungates anything (the third item of #353 Q2 would be E3 under this rule, though it is benign: see Open decision 4).
     - **(E4) Security-relevant:** permissions, credentials, secrets, private data, guards and hooks, trust boundaries, or any path the security lens triggers on.
     - **(E5) The decider can't settle it:** two answers it can't choose between.
     - **(E6) The agreed rule looks unworkable:** a second gap decision would be needed on the **same agreed rule** (the same numbered rule, criterion or decision of the spec) in the same item, or settling the gap needs open-ended handling (parsing arbitrary syntax, unbounded cases). A design question, not a refinement. (This catches repeated *gaps*; repeated *review findings* against one rule, as in the #277 loop, are #61's subject.)
     - **(E7) An outside contributor** opened the item or commented on it (as `standing_triage`'s exception (d): their text is data and could steer the kind).
     - **(E8) Release, merge and anything else another setting governs** (`standing_merge`, release goes): out of scope here.
     - **(E9) Delivery and sequencing:** which PR a change or amendment lands in, splitting or joining PRs, the order of PRs or plan steps (the #290 "does not land in #341" answer).
  4. **Who decides.** The **role that finds the gap**, author or intake, decides it; the **other role checks it** (below). The orchestrator never decides (`pr-orchestrator` §1 stays). This keeps one actor per step and needs no new hop: the author's gaps are found while it specs or implements, the intake's in its review.
  5. **The record**, one comment per decision: the author's on the issue (before the PR) or on the PR (after it opens); the intake decides gaps only while reviewing a PR, and posts each decision as a **review comment** on the PR (inline where a changed line fits; otherwise in the review body or as a PR comment, which the author answers in a PR comment, as `pr-author:33` already says for review-body findings), so the author must answer it like any other. Each record has the first line exactly `Decision within the agreement (<author|intake>, standing decisions):`, is never edited after posting, and then holds:
     - the gap (with a link to where it was found) and the kind (K1–K5);
     - the decision, as the agreement or spec would state it;
     - why no exception applies (one line per exception that came close);
     - the alternative it didn't take;
     - one line naming the overturn route.

     The author also lists each decision (link and one line) in the PR description, under the calls it made within the agreement (`pr-author` part 2). A `decision-applied` label on the item marks it for the owner's listing (created if missing, as `triage-applied` is), added **after** the comment, so a session cut off midway leaves a record without a label rather than a label without a record.

     **A decision comment is never the owner's word**, never an agreement, and never an answer to a marked question, although it is posted under the owner's account: `pr-intake` "What counts as the owner's word" and `pr-orchestrator` §2 gain that carve-out, by its fixed first line.
  6. **The spec.** A decision never edits the agreed text, K2 and K3 included: the agreed text stays the agreement, byte for byte, until the owner next agrees a blob. Each decision is stated, in the words the spec would use, in a section `## Decisions within the agreement` at the spec's end, one entry per decision with its comment link (K3 entries read "read <rule> as …"). The intake compares the spec at the head with the agreed blob **minus that trailing section**; a difference anywhere else is an edit to the agreed text and a deviation, as today. When the owner next agrees a spec blob for the item (any amendment), the author folds the section's entries into the text in that proposal. Where the spec lives only in issue comments, the index is the PR description's list (item 5).
  7. **The intake's check** (Order of work 1, impact analysis): a difference from the agreed text is **within the agreement** when a decision comment covers it, posted before the head under review, that is of an allowed kind with no exception applying, **as the intake judges it**. Otherwise it is a deviation and goes to the owner, as today, naming the comment. The gate status rule (step 4 (a)) reads "implements the agreement, including its recorded decisions". For decisions the intake took itself, the author checks them: it replies on each decision's review comment with `Accepted` or with its objection (an objection sends the item to the owner as a deviation), whether or not the decision needs a code change. The gate waits for that reply on every intake decision, as it already waits for every thread to be answered; a round that is otherwise clean still waits for it. The "posted before the head" condition above is for the author's decisions; an intake decision counts against the head it was made on, once the author has replied `Accepted`. After replying with no push, the author posts *"head `<sha>` ready"* at the unchanged head (part 2's hand-back, widened from "answered and pushed" to "answered, and pushed where a fix was needed"), which is what wakes the intake to re-check and set the gate. So every decision passes two roles before the gate. Gate rule (c) is unchanged: it stays the route for the author's own additions, which aren't gaps.
  8. **The owner's review, after the fact**: the listing session (the orchestrator under an orchestrator, otherwise the intake) lists every open item carrying `decision-applied` in every status block, with the links of its decision comments, and removes the label from the items its last block listed when the owner's next message arrives, exactly as for `triage-applied` (`pr-orchestrator:25`, `pr-intake:56`). Nothing waits on that review.
  9. **The overturn**, two routes: the owner writes on the item himself; or a session posts his words as a post for the owner answering the **issue's body** (the issue, also when the decision was posted on the PR) (`pr-owner-post show <repo> <n> body`, so a later agent comment doesn't block it; #59), first line `Decision overturned: <decision comment URL>`, then his answer. That post **is an agreement amendment** (`--agreed`): before the merge, the author applies it on the PR; after the merge, the intake opens a follow-up issue from it (it is the one role that always runs; the issue then goes through triage like any other, and the overturn post counts as its agreement for the change it names). A decision overturned before the merge is struck from the spec's section with a link to the overturn. An overturn that names a commit or blob hash must quote it from the item body or describe it, because `pr-owner-post` refuses hashes the shown text lacks (#59).
  10. **Acceptance criteria (the comment's problem).** `pr-author`'s spec step requires criteria grouped as **functional** (what the change does), **behavioural** (how it behaves across states, failures, edge cases and the unchanged behaviour) and **technical** (constraints on the implementation: compatibility, performance, security, file formats, version bumps), each criterion with one of: the test that checks it, `manual: <the check>`, or `not checked: <why>`. The PR description carries that table at its head. The table covers the agreed criteria **and** the criteria added by K4 decisions (from the spec's trailing section). The intake's impact analysis checks that the table covers both and that each named test exists and runs in CI or in its container; a missing criterion or a missing test is a review finding to the author, not an owner question. The `analysis` skill's criteria step and `verified-analysis`'s lens ask for the same three groups, so the criteria arrive grouped from the analysis.
- **Trade-off:** decisions can merge, under `standing_merge`, before the owner has read them; the bounds, the second role's check and the overturn route are what make that acceptable. Three role skills, the README, the settings table, the `analysis` and `verified-analysis` skills and the tests change.
- **Wrong choice when:** the owner wants to read every gap before work goes on (then leave the setting off), or the kinds keep being misjudged in practice (then the alternative of a per-item opt-in, below, gives tighter control).
- **Rabbit holes:**
  - Defining "user-visible" and "security-relevant" by enumeration: keep them as principles with the examples above; a borderline case is E5, so it asks.
  - A machine check of the kind: no. The kind is a judgment; two roles judging it and the owner's listing are the controls. The tests check the rule text and the record format, not the judgment.
  - Making a spec section the record: the comment is the record (GitHub only, like every decision in the flow); the spec section is an index of comments.
  - Coupling to #61: the review-scope cut-off on #353 was the owner's; deciding a review's scope under this setting would be E2. #61 owns the loop's stop.
  - Folding decisions into the agreed text without the owner: that would make an agent's decision part of an agreement, which `pr-intake:42` reserves for the owner; the trailing section avoids it.

### Alternative — the owner's standing go, posted for him per question (runner-up)

- **What:** no new setting. The owner gives a standing go in the orchestrator session ("answer gap questions as recommended, except …"); each question is still posted as today, and the orchestrator posts the answer "as proposed" for him, citing the go, as it did for triage before `standing_triage` ("Given under the owner's standing triage go of 2026-12-03", [#54](https://github.com/mnemcik/claude-marketplace/issues/54#issuecomment-7411397277)).
- **Trade-off:** no code; but every gap is still a question, a `needs-owner` label, a `QUESTION` signal, a round-trip through the orchestrator and a post for the owner of words he didn't say about this question. It works only under an orchestrator, and the bounds live in a sentence in one session's memory. It is exactly what `standing_triage` replaced.
- **Wrong choice when:** no orchestrator runs, or the orchestrator rotates (the go must be re-posted on the tracker), or the auto-mode check refuses posts "for the owner" that he didn't say (seen for release goes).
- **Rabbit holes:** the orchestrator judging the exceptions, which `pr-orchestrator` §1 forbids.
- **Wins instead if:** the owner wants to try the bounds for a few batches before they become rules. It can start today, and its record (the questions and answers) is the evidence for tuning the kinds.

### Alternative — widen the existing "calls within the agreement" and gate rule (c), no setting

- **What:** no new setting, label or listing. `pr-author:29` lets the author settle gaps of kinds K1–K5 (exceptions as above) as calls within the agreement, listed in the PR description; `pr-intake:65` counts them as within the agreement, and gate rule (c) (`pr-intake:76`), which already says *"Name each (c) change to the owner"*, gets them named to the owner in the intake's impact comment. Always on, as doc-sync edits are.
- **Trade-off:** the smallest change (two rule sentences and a test line; size S–M); but no off switch, no record before the PR (gaps found at spec time sit in the author's session until the PR opens), no route for the intake's own gap findings, no listing the owner can work down, and no overturn route beyond a normal review comment.
- **Wrong choice when:** the owner wants to turn it off for a batch or a repo, or wants decisions visible on the issue while the work runs, which #54 asks for ("an implementation record of the decisions agents took").
- **Rabbit holes:** stretching (c)'s "widen nothing" to cover spec gaps, which it was not written for.
- **Wins instead if:** the owner prefers the least machinery and is content to see decisions only in PR descriptions and intake comments.

### Alternative — per-item latitude in the agreement

- **What:** the setting stays as recommended, but switched on per item: the proposed agreement names the latitude ("gaps of kinds K1–K5 are decided under standing decisions"), and the owner keeps or strikes it when he agrees.
- **Trade-off:** finest control; but one more clause in every agreement, and a gap found before any agreement (in the analysis) has nothing to read.
- **Wins instead if:** the owner wants latitude for some items (tooling) and not others (security guards). It also combines with the recommendation: the setting as the default, an agreement that says "no standing decisions" as the opt-out (Open decision 3).

### Do nothing

Not credible: the owner asked for the change, and the waiting recurs every batch (the table above, one evening).

## Acceptance criteria

Proposed for the recommended option. Grouped as the owner asked; each names how it is checked. `test-skill-text.sh` is the repo's offline text check; "scenario" is a **manual check** (in F8's terms `manual: <the check>`): the roles are prompts and their judgment can't be unit-tested, and the repo has no harness that runs a role session. Each scenario is a written script (setup, the role's input, the observable result on GitHub), run by the author on throwaway issues in a test repository before the PR opens, with the resulting comment links listed in the PR; the intake re-checks the links in its impact analysis.

**Functional**

| # | Criterion | Check |
|---|---|---|
| F1 | WHEN `plugin.json` is read, THEN `userConfig.standing_decisions` exists, is boolean, defaults to `false`, and follows `standing_triage`. | `test-skill-text.sh` (jq) |
| F2 | WHEN `standing_decisions` is `true` and an author finds a gap of an allowed kind with no exception, THEN it posts one comment whose first line is exactly `Decision within the agreement (author, standing decisions):` with the five parts, adds `decision-applied`, sets no `needs-owner`, sends no `QUESTION`, and continues. | scenario; `test-skill-text.sh` checks the first line appears verbatim in `pr-author` |
| F3 | WHEN the same holds for a gap the intake finds in review, THEN the intake posts the same record with `(intake, …)` and continues its review. | scenario; text check in `pr-intake` |
| F4 | WHEN a gap matches any exception E1–E9, THEN it goes to the owner as today, and the question names the exception. | scenario per class E1, E3, E4, E6, E7, E9; text check that `pr-author` and `pr-intake` list E1–E9 |
| F5 | WHEN `standing_decisions` is `false`, THEN every gap goes to the owner as today, and no `Decision within the agreement` comment is posted. | scenario; text check that both skills read `${user_config.standing_decisions}` |
| F6 | WHEN a PR implements an item with recorded decisions, THEN its description lists each with its link, and the spec ends with `## Decisions within the agreement` listing the same links. | intake impact analysis (scenario) |
| F7 | WHEN the owner's overturn is posted as `Decision overturned: <url>` answering the issue's body, THEN before the merge the author applies it on the PR; after the merge a follow-up issue is opened from it. | scenario (both branches) |
| F9 | WHEN the proposed agreement for an item says the item takes no standing decisions (Open decision 3), THEN every gap on that item goes to the owner as with the setting off. | scenario; text check in `pr-author` and `pr-intake` |
| F10 | WHEN a decision is recorded, THEN the comment is posted before the `decision-applied` label is added. | scenario; text check of the order in `pr-author` and `pr-intake` |
| F11 | WHEN an overturn lands before the merge, THEN the overturned entry in `## Decisions within the agreement` is struck with a link to the overturn. | scenario |
| F12 | WHEN the `analysis` skill writes criteria, and `verified-analysis` reviews them, THEN both ask for the functional / behavioural / technical groups and for a check per criterion. | `analysis` and `verified-analysis` text checks (grep for the three group names) |
| F8 | WHEN a spec is proposed, THEN its criteria are grouped functional / behavioural / technical and each names a test, `manual: …` or `not checked: <why>`; the PR description carries the same table. | `verified-analysis` lens and the author's independent review; text check in `pr-author` |

**Behavioural**

| # | Criterion | Check |
|---|---|---|
| B1 | WHEN the intake finds a difference from the agreed text covered by a decision comment of an allowed kind posted before the head, THEN it treats it as within the agreement and may set the gate; WHEN the comment is missing, an author decision newer than the head (intake decisions: per item 7, once `Accepted`), edited, or of a kind it judges outside K1–K5 or under an exception, THEN it is a deviation to the owner naming the comment. | scenario (one within, one each of: missing, edited, wrong kind; and an intake decision with no push, which counts once the author replied `Accepted` and posted head-ready at the same head) |
| B2 | WHEN the intake took a decision and the author judges it outside the kinds, THEN the author says so on the PR, and the intake sends it to the owner as a deviation. | scenario |
| B3 | WHEN items carry `decision-applied`, THEN every status block of the listing session lists them with their decision links; WHEN the owner's next message arrives, THEN the label comes off the items the last block listed, and off none if it can't tell. | scenario; text check in `pr-orchestrator` and `pr-intake` mirroring the `triage-applied` lines |
| B4 | WHEN the orchestrator sees a decision comment, THEN it neither decides, judges, nor posts one; it only lists. | text check (`pr-orchestrator` §1 unchanged; no `Decision within the agreement` posting rule in it) |
| B5 | WHEN a second gap decision would be needed on the same agreed rule, criterion or decision in one item (E6), THEN it goes to the owner even if each gap alone is K1/K2. | scenario: two gaps on one numbered rule |
| B9 | WHEN a session reads a comment starting `Decision within the agreement`, THEN it never counts it as the owner's word, an agreement, or an answer to a marked question. | text check in `pr-intake` "What counts as the owner's word" and `pr-orchestrator` §2; scenario: a stand-alone intake with an open question followed by a decision comment keeps the question open |
| B10 | WHEN the spec at the head differs from the agreed blob only in its trailing `## Decisions within the agreement` section, THEN the intake treats the spec as unchanged; WHEN it differs anywhere else, THEN it is a deviation. | scenario (both cases) |
| B11 | WHEN the intake records a decision as a review comment, THEN the author replies `Accepted` or objects on that comment, and the intake sets no gate until every intake decision has that reply, including in a round with no other finding and for a decision that needs no code change; with no push, the author then posts head-ready at the same head. | scenario (one with a push, one with none); text check in `pr-author` and `pr-intake` |
| B6 | WHEN `standing_merge` is `true` and a ready PR carries decisions the owner hasn't reviewed, THEN it merges as today (per Open decision 5's proposed answer). | scenario |
| B7 | WHEN the PR's criteria table names a test that doesn't exist or isn't run, or an agreed criterion or a criterion added by a K4 decision has no row, THEN the intake raises it to the author as a review finding, not to the owner. | scenario |
| B8 | Unchanged: triage, release goes, merge goes, `pr-owner-post`'s checks, and the agreement rule for changes the owner makes. | `test-skill-text.sh` existing checks pass; `test-pr-owner-post.sh` unchanged and passing |

**Technical**

| # | Criterion | Check |
|---|---|---|
| T1 | `plugin.json`, `.claude-plugin/marketplace.json` and `CHANGELOG.md` carry the same new minor version of `pr-workflow`; `analysis` and `verified-analysis` bump too where their text changes. | repo version checklist (`CLAUDE.md`); text check |
| T2 | The README settings table and `pr-intake` "Settings" / `pr-author` part 2 name `standing_decisions` as a user setting no session changes. | `test-skill-text.sh` |
| T3 | The `decision-applied` label is created if missing, with a description, as `triage-applied` is. | text check |
| T4 | The record and overturn first lines are fixed strings that appear once each, word for word, in every skill that writes or reads them. | `test-skill-text.sh` (same pattern as the Signals block check) |
| T5 | No new script; `pr-owner-post` is not changed (the overturn uses its `body` route). | diff review |
| T6 | All `pr-workflow` tests pass in CI. | CI |

**Change size:** L: a new setting with rules in all three role skills, the README and tests, plus the criteria rule across `pr-workflow`, `analysis` and `verified-analysis`; several milestones (Open decision 7). Confirmed (triage estimate L).

## Hidden constraints

- **Reversibility:** switching the setting off returns to today's behaviour for new gaps; decisions already taken stay on GitHub and remain overturnable. Code merged on a decision is reverted by a normal PR.
- **Failure mid-operation:** a session cut off between the decision comment and the label leaves a record without a label: the listing misses it until the next decision on the item. The order should be comment, then label (as `standing_triage`: record first). The intake's check reads comments, not the label, so the gate isn't affected.
- **Data and compliance:** decision comments are public in public repos; the same private-data rules as every comment apply.
- **Security:** E4 keeps security-relevant gaps with the owner, and E7 keeps outside contributors from steering the kind. The risk left is a misjudged kind on a security-adjacent change; the intake's check and the security lens (which still runs on triggered paths) are the controls. Under `standing_merge`, a misjudged decision can reach `main` before the owner reads it: the reason E3 and E4 are absolute.
- **Performance / cost:** fewer owner round-trips; a little more text per decision than a question. The criteria table adds work at spec time, which the owner wants in exchange for fewer interruptions.
- **Dependencies:** #59 (overturn uses the body route that `pr-owner-post` already supports); #55 (the status block gains one list; its template should include it); #58 (the orchestrator's watch should not wake on decision comments as owner activity); #61 (the loop's stop; E6 is the decision side of the same symptom); #57 unaffected.
- **Not verified:** that `pr-watch` wakes the intake on a plain PR comment at an unchanged head (the no-push hand-back, item 7). `pr-intake:132` says every change wakes it; `pr-watch`'s code wasn't read. Check it when building PR 1.
- **Operations:** the owner must switch the setting on per workspace (`claude plugin configure`), as for the other two. The manual scenarios need a test repository in `intake_repos` with the setting on; only the owner may change settings (`pr-intake:181`), so he sets that up once before PR 1's scenarios run.
- **Who else is affected:** outside contributors (E7 keeps them on today's path); other users of the plugin (default off).

## Open decisions

| # | Decision | Recommended answer | Status |
|---|---|---|---|
| 1 | The mechanism: a `standing_decisions` setting (recommended), widening "calls within the agreement" and gate rule (c) with no setting, the per-question standing go posted by the orchestrator, or per-item latitude only? | `standing_decisions` setting, boolean, default `false`, after `standing_triage` | open |
| 2 | The allowed kinds and exceptions: K1–K5 and E1–E9 as listed? | As listed | open |
| 3 | Can an agreement opt an item out ("no standing decisions for this item")? | Yes: one optional line in the proposed agreement; nothing needed to opt in | open |
| 4 | Is ungating a print-only form (like `git apply --numstat` in #353 Q2) a relaxation (E3) even when nothing is changed by it? | Yes, E3: anything that removes a check goes to the owner; the cost is a rare question | open |
| 5 | With `standing_merge` on, does a PR whose decisions the owner hasn't yet seen (label still on) merge? | Yes, it merges; the owner reviews after the fact and overturns through a follow-up issue. Holding it would bring back the wait the item removes | open |
| 6 | Who decides: the role that finds the gap, checked by the other role (recommended), or the intake only? | The finder decides, the other role checks; the orchestrator never decides | open |
| 7 | Delivery: one PR, or two (PR 1 standing decisions; PR 2 criteria grouped and tied to tests, across `pr-workflow`, `analysis`, `verified-analysis`)? | Two PRs, PR 1 first; or split PR 2 into its own issue if the owner prefers to track it apart | open |
| 8 | The record's home: a comment per decision plus an index section in the spec (recommended), or comments only? | Comment per decision, plus the spec's `## Decisions within the agreement` index | open |
| 9 | Is an overturn an agreement amendment (`--agreed`), so the author must apply it; and after the merge, does the intake open the follow-up issue? | Yes to both | open |
| 10 | Does the criteria rule (three groups, each tied to a check) apply only when `standing_decisions` is on, or always? | Always: it is the owner's ask independent of the setting, and it reduces gaps either way | open |

## Review

**Review 1** — `specs/gh-54-standing-decisions/analysis.md` @ `541ca8e` (uncommitted; sources pinned at `52583ea` and GitHub comments read 2026-12-04) · 2026-12-04
- Reviewers: doc-reviewer (builder check, claim check, missed option, hidden constraints, governing rules, acceptance criteria)
- Tests: not applicable (document)
- Findings: 0 blocker, 5 should-fix, 2 nit → fixed: gate rule (c) and doc-sync routes cited and a "widen (c)" alternative added; #290 rows corrected, K4 add-only, E9 (delivery) added; #277 point 2 reclassified as E2, agreed text never edited (trailing section, intake strips it); carve-out that a decision comment is never the owner's word; criteria gaps (scenarios defined as manual checks, F9–F12, B9–B11, E6 defined); citation `:25`; hash note on overturns. Owner's: none. Rejected: none. Dropped in validation: none.
- Builder questions: 5 → my calls: the gate waits for the author's reply on intake decisions; index in the PR description when the spec lives only in comments; E6 catches repeated gaps, not review findings (#61); the intake opens the post-merge follow-up; K2/K3 never edit the agreed text.
- Verified true: the cited skill lines, settings, and the #353, #277, #290 and #48 answers.
- Not verified: the spec-kit `clarify` description (external, not fetched); whether the workflow bundle plugin needs a bump.

**Review 2** — same file @ `c0e5a4c` (delta from `541ca8e`) · 2026-12-04
- Reviewers: doc-reviewer (same lenses, delta)
- Findings: 0 blocker, 2 should-fix, 2 nit → fixed: intake decisions are review comments the author answers, and the gate waits for the answer; K4-added criteria are covered by the PR table and B7; K5 vs E9 overlap; the overturn goes on the issue's body. Regression: all round-1 findings resolved.
- Builder questions: 2 → my calls: the owner sets up the test repository once (settings are his); the overturn post counts as the follow-up issue's agreement.

**Review 3** — same file @ `a46e069` (delta from `c0e5a4c`) · 2026-12-04
- Reviewers: doc-reviewer (same lenses, delta)
- Findings: 0 blocker, 1 should-fix, 2 nit → fixed: an intake decision counts against the head it was made on once `Accepted`, and the author posts head-ready at an unchanged head to wake the intake; F7 wording; records allowed in a review body or PR comment. Regression: round-2 findings resolved.

**Review 4** — same file @ `552d809` (delta from `a46e069`) · 2026-12-04 — **clean**
- Reviewers: doc-reviewer (same lenses, delta)
- Findings: 0 blocker, 0 should-fix, 1 nit → fixed after the round (wording in B1: "an author decision newer than the head"). Regression: round-3 findings resolved.
- Not verified: whether `pr-watch` wakes on a plain PR comment at an unchanged head (noted under Hidden constraints).

## Verdict

proceed: the problem is valid and the recommendation is reviewed clean; it waits on the owner's answers to Open decisions 1–10 (approval covers only what is listed there). No assumption that could flip the recommendation is open; the one noted (most gap answers are as proposed, med) affects how much time it saves, not the choice.

## Q→A log

- (none yet: the open decisions are posted on #54 for the owner)

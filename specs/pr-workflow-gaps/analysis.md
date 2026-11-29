---
title: "Analysis — five gaps in the pr-workflow plugin (#5, #18, #19, #20, #21)"
created: 2026-11-29
item: "https://github.com/mnemcik/claude-marketplace/issues/5, /18, /19, /20, /21"
size: full
verdict: decided
---

# Analysis — five gaps in the `pr-workflow` plugin

Line references are to `main` at `5770da8` (`pr-workflow` 0.3.0) unless marked otherwise. PR #25 (`pr-workflow`
0.4.0, the bot-PR rule) is open at `9df2622` and rewrites some of the same lines; § "Rebase on #25" lists what each
recommendation has to rebase on.

## Question

Five issues report gaps in the `pr-author` and `pr-intake` rules, all seen while running an orchestrated batch
(several author sessions, one long-running intake, one coordinating session; findings on #17):

- **#18** `pr-author` gives the author's independent review to an orchestrator, which never reviews. (*how*)
- **#21** doc edits that only keep other docs in sync with the agreed change go to the owner as spec gaps, although
  the owner has ruled they are within the agreement. (*how*)
- **#20** no rule for a rate-limited CodeRabbit review, so the intake waits or asks, although the owner has ruled it
  is never waited on. (*how*)
- **#19** nothing makes the intake check what a release PR is held for before it reports the PR ready or acts on a
  "merge it". (*how*)
- **#5** one long-running intake session does all PR and issue work in one context. (*whether and how*: structural,
  size L; this analysis recommends a direction and a first step, not a design.)

Who is affected: authors and the intake following the rules literally, and the owner, who gets questions the rules
should answer (#18, #20, #21) or has to remember release holds (#19).

## Current state (evidence)

### #18 — who starts the author's independent review

- **Current:** `plugins/pr-workflow/skills/pr-author/SKILL.md:30`: the review is "started by the session carrying
  the author role (with an orchestrator, the orchestrator; never the agent that wrote the code)" and "don't record
  it on the PR".
- **Owner's decision in force:** the author session starts its own independent review (the reviewer is a fresh
  agent) and tells the orchestrator when its PR is open and its review is clean. Source: #18's body, filed under the
  owner's account. The #17 findings
  (https://github.com/mnemcik/claude-marketplace/issues/17#issuecomment-7238065369) list the ready signal as a need,
  not as a decision.
- **Why the old wording existed** — assumption (med): it guarded against the code's writer reviewing its own work.
  The `independent-review` skill already guarantees that: the reviewer is a fresh agent that never saw the
  conversation (its description in this marketplace's README, "fresh-context review"). So "never the agent that
  wrote the code" is satisfied whoever *starts* the review.
- **The ready signal:** the only author → maintainer signal is the PR's *"head `<sha>` ready"* comment
  (`pr-author/SKILL.md:34`). There is no author → orchestrator signal, and the orchestrator role itself is #17 (not
  in scope).
- **Expected:** an orchestrated author starts its own review; nothing in the skill tells an orchestrator to review.
- **Unchanged:** the review loop (no round limit, one follow-up issue per PR), not recording it on the PR, the
  maintainer side's own review.

### #21 — doc edits that keep other docs in sync

- **Current:** `pr-author/SKILL.md:29`: "Gaps in the agreed spec or plan go to the owner … Any change to the agreed
  text needs the owner's explicit decision". `pr-intake/SKILL.md:52` asks the owner when a PR "differs from or goes
  beyond the agreement"; step 4 (`:55–60`) sets the gate without asking only for (a) the agreement or requested
  changes, (b) a clean update, or (c) unasked changes that add "no new files or areas". A README row elsewhere in
  the repo is a new file for the PR, so (c) doesn't cover it and it goes to the owner.
- **Owner's standing rule** (https://github.com/mnemcik/cg-extensions/issues/65#issuecomment-7237195685, posted for
  the owner, 2026-11-28): "keeping other documentation in sync with an agreed change, so that no doc contradicts what
  the PR does, is within the agreement. The author makes those edits, lists them in the PR description, and doesn't
  ask the owner; the maintainer side doesn't treat them as a deviation. Anything beyond restating the agreed
  behaviour still goes to the owner."
- **Expected:** both skills say this; the intake still checks each listed edit only restates the agreed behaviour.
- **Unchanged:** any edit that adds or changes behaviour beyond the agreement still goes to the owner.

### #20 — a rate-limited CodeRabbit review

- **Current:** `pr-intake/SKILL.md:54` (step 3) makes CodeRabbit reviews the intake's to request; `:69` makes "the
  required approval is in" a readiness condition; `:71` has the intake post `@coderabbitai approve`. Nothing covers a
  requested review that is rate-limited, nor a stale CHANGES_REQUESTED from an earlier head. With
  `request_changes_workflow` on, CodeRabbit won't approve over its own CHANGES_REQUESTED until it has reviewed the
  newer commits (observed on consigliere#318, below).
- **What happened:** on https://github.com/mnemcik/consigliere/pull/318 the intake retried hourly, then asked the
  owner (https://github.com/mnemcik/consigliere/pull/318#issuecomment-7225323516, 2026-11-27 18:16Z).
- **Owner's standing rule** (https://github.com/mnemcik/consigliere/pull/318#issuecomment-7226577943, posted for the
  owner, 19:29Z): "a rate-limited CodeRabbit review is not waited on. When the maintainer's correctness review is
  clean at the current head, the gate is set, CI is green and the author has marked the head ready, the maintainer
  side dismisses a stale CodeRabbit CHANGES_REQUESTED, approves and merges. Anything CodeRabbit raises later goes to
  a follow-up issue."
- **What the owner's answer covered:** the intake's question named both problems: rate limits (18:14Z "Review rate
  limited" in a reply comment, not only in an edited first comment) and "each incremental review on this PR has
  brought a new batch of findings" (18:16Z); at 19:28Z it called "the owner's decision on capping this loop" still
  open. The owner chose option 2 in answer to both. The posted standing rule's text names only the rate-limited case.
- **What was actually done** (same PR, comments, reviews and timeline read 2026-11-29): the 19:18Z review request was
  **not** rate-limited ("Review finished"); CodeRabbit requested changes on the **current** head `47fe04e` with five
  new findings. Four CodeRabbit reviews were dismissed 19:31:43–47Z with a reason linking the owner's rule, including
  that current-head review; the author answered each open CodeRabbit thread with "deferred to #319", and the intake
  **resolved** those threads (19:32:01Z: "the threads are resolved now that each has its #319 reply"); earlier on
  the same PR `@coderabbitai approve` had returned "Approval skipped: unresolved review threads". Then the intake posted `@coderabbitai approve` at 19:32:01Z; the review list shows CodeRabbit
  **APPROVED at 19:32:02Z** on `47fe04e`; merged 19:32:33Z. CodeRabbit's text reply at 19:32:53Z nevertheless says it
  "could not verify the target branch's author-approval configuration, so I did not … approve" — the evidence
  contradicts itself. On the release PR consigliere#312, `@coderabbitai approve` answered "Changes approved".
- **Not tested:** `@coderabbitai approve` while CodeRabbit is actually rate-limited. Whether it approves then is
  unverified.
- **Expected:** the rule is in `pr-intake`; the intake doesn't wait or ask.
- **Unchanged:** the maintainer's own correctness review is the review of record (`:53`); `standing_merge` still
  decides whether the intake merges without asking (`:72`); release PRs are never under the standing merge.

### #19 — release PR holds

- **Current:** `pr-intake/SKILL.md:75`: "propose a release when there is a reason … Only on the owner's explicit
  'merge it' … approve and merge it". #25 rewrites the same bullet (gate status after the bot-PR check) but adds no
  hold check. Nothing tells the intake to look for holds, before reporting ready or before acting on "merge it".
- **Where holds lived:** in one case a tracking issue with native "blocked by" links plus a checklist,
  https://github.com/mnemcik/consigliere/issues/320 (blocked by #212, #300, #301; checklist for two cross-repo PRs),
  linked from the release PR by a "Held — not ready to merge" comment
  (https://github.com/mnemcik/consigliere/pull/312#issuecomment-7215471621). The intake's merge comment did name
  every hold as cleared (https://github.com/mnemcik/consigliere/pull/312#issuecomment-7227791484) — so the check is
  possible and was done once, but by instruction, not by rule. **The checklist item was never ticked**: #320's one
  checklist hold ("reviewed and ready, not merged"; the PRs merge only *after* the release) is still `[ ]` on the
  closed issue. The intake judged its condition ("reviewed and ready") met from the item's text. A rule that requires
  "every box ticked" would have blocked the only real release. Native blocked-by links are readable through GraphQL
  (`issue.blockedBy`, checked 2026-11-29 on #320).
- **No convention:** consigliere `CONTRIBUTING.md` "Release process" (read 2026-11-29) says nothing about holds or a
  tracking issue. The release PR's body is regenerated by release-please, so holds can't live there.
- **Expected:** before reporting a release PR ready, and again before merging on "merge it", the intake reads the
  holds and reports any open one instead of "ready"; an open hold stops the merge and goes back to the owner.
- **Unchanged:** the owner's explicit "merge it" stays the only authorisation for a release merge.

### #5 — one context for all intake work

- **Current:** `pr-intake/SKILL.md:82`: "The intake runs as one long-running session that watches all intake repos";
  `:48`: the same session sweeps issues for triage on every wake. One watcher per repo set (`bin/pr-watch`, README
  line 30). Subagents: the `independent-review` reviewer, and (in at least one workspace, per #5's first comment) a
  per-PR analyst for the impact analysis; everything else (fact gathering, delta checks after pushes, comments,
  gate, approval, merge, triage) runs in the one context.
- **Measured once:** the intake context reached 91% after one day of about ten PRs; rotating it (wrap, fresh session
  rebuilding state from GitHub) worked (#17 findings, item 4). The watcher's handled snapshot lives in a state
  directory on disk (`bin/pr-watch:29`, `--state-dir` parsed at `:34`), not in the session, so rotation loses nothing
  **if** it happens at a wake boundary with every reported change acted on: a `--handled` after partial handling
  loses the rest (#3), and owner's words typed only in the old session (a release's "merge it", #24) don't carry over.
- **Where the context goes:** not measured. Assumption (med): no-op wakes (#22) and per-PR read-heavy steps
  (diffs, delta checks, review findings) dominate; this is load-bearing for which first step pays most.
- **Existing patterns:** this marketplace already ships subagent definitions (`independent-review` has `agents/`,
  repo `CLAUDE.md` "Plugin Layout"), so a plugin can ship a per-PR worker agent.

**Recon checked:** the plugin on `main` (`pr-author`, `pr-intake`, README, hooks, `pr-watch`); PR #25's diff;
issues #2, #3, #4, #5, #6, #17 (body and findings comment), #18–#22, #24; consigliere#318 (comments, reviews,
timeline), #312 and #320 (comments, blocked-by links), consigliere `CONTRIBUTING.md` (release and bot-PR sections);
cg-extensions#65's standing-rule comment; the repo's `CLAUDE.md` and README (versioning, no spec-folder convention).
External tools: none looked at — every gap is in this plugin's own rule text.

## Validity

| Issue | Exists? | Expected behaviour right? | Current? | Right problem? | Verdict |
|---|---|---|---|---|---|
| #18 | Yes, `pr-author:30` | Yes, the owner's decision (#18 body) | Yes on `main` and in #25 | Yes; the ready signal is part of #17's role and only touches here | **valid** |
| #21 | Yes, `pr-author:29`, `pr-intake:52`, `:55–60` | Yes, the owner's standing rule | Yes | Yes | **valid** |
| #20 | Yes, `pr-intake:54`, `:69`, `:71` silent | Yes, the owner's standing rule | Yes | Partly: the issue also names "keeps producing new findings"; the posted rule's text covers only rate limits; read as answering both, the owner's choice on #318 (an interpretation) | **valid** (scope question, decision 8) |
| #19 | Yes, `pr-intake:75` (and #25's version) | Yes | Yes | Partly: the rule needs a place where holds are recorded, which no repo defines | **partly valid** — real problem: no rule *and* no convention for where holds live |
| #5 | Yes, `pr-intake:82`, `:48` | Implied (bounded context, separable triage) | Yes; rotation is a working stopgap | Yes, with #22 and #3 as contributing causes | **valid** |

## Options

### #18 — recommended: the author starts its own review; it reports "PR open, review clean" in its session output

- **What:** replace `pr-author:30`'s "started by the session carrying the author role (with an orchestrator, the
  orchestrator; never the agent that wrote the code)" with: the author session starts it, also when an orchestrator
  coordinates; the reviewer is a fresh agent (`independent-review`), never the code's writer reviewing itself. Add
  one sentence: when someone other than the user started the session (an orchestrator), report "PR open, review clean
  at `<sha>`" to it in the session's own output, not on GitHub. The channel and format belong to the orchestrator
  role (#17).
- **Trade-off:** fixes the contradiction now without designing #17; leaves the signal's format to #17.
- **Wrong choice when:** #17 is decided first and puts the signal on GitHub (then #18 should just point to it).
- **Rabbit holes:** defining the orchestrator's channel here; recording the review on the PR (the 0.3.0 decision
  removed that).

**Alternative — fix the review sentence only.** Drop the orchestrator clause, add nothing about a signal.
Smallest thing that works. **Wins instead if** the owner wants every orchestrator-facing rule to land with #17.

### #21 — recommended: write the owner's standing rule into both skills

- **What:** `pr-author`, after `:29`: keeping other docs in sync with the agreed change (no doc contradicts what the
  PR does) is within the agreement; make the edit, list it in the PR description under the calls made within the
  agreement, don't ask; anything beyond restating the agreed behaviour still goes to the owner. `pr-intake`, step 1
  (`:52`) and step 4 (a): such listed doc-sync edits are within the agreement, not a deviation; the correctness review
  checks each only restates the agreed behaviour, and one that goes further is a deviation (owner).
- **Trade-off:** one clear criterion ("only restates the agreed behaviour"); the intake's check is a judgement.
- **Wrong choice when:** never really; the owner already decided it.
- **Rabbit holes:** listing which doc kinds count (README, CHANGELOG, help text, other specs): the criterion is the
  content, not the file.

No credible alternative: "do nothing" leaves the owner's rule only in a comment on another repo.

### #20 — recommended: write the owner's rule into `pr-intake`, covering both cases the owner answered on #318

- **What:** a bullet under "Ready, approval and merge": a CodeRabbit review is advisory and never waited on. When
  the maintainer's correctness review is clean at the current head, the gate is set, CI is green and the author has
  marked the head ready (having answered every CodeRabbit thread with a fix or "deferred to #NNN"), the intake
  resolves those answered threads (as on #318; an unresolved thread blocks both conversation resolution and
  CodeRabbit's approval) and doesn't request or wait for another CodeRabbit round — whether CodeRabbit is
  rate-limited (it says so in a reply comment or by editing its first comment) or keeps bringing new findings. It
  dismisses CodeRabbit's CHANGES_REQUESTED reviews on the PR with a reason linking the rule, posts
  `@coderabbitai approve`, and merges as `standing_merge` allows. Anything CodeRabbit raises later goes to a
  follow-up issue. Step 3 (`:54`) gets a pointer.
- **Differences from the posted rule, each a decision:** it also covers the findings loop (decision 8: what the owner
  answered on #318, wider than the rule's text); it dismisses current-head reviews whose threads are answered, not
  only earlier-head ones (decision 9: what was done on #318); it merges only as `standing_merge` allows, where the
  posted rule says "approves and merges" (decision 7); it applies in every configured intake repo, where the rule was
  posted on one repo (decision 17).
- **Trade-off:** ends both waits the issue describes; gives the intake the power to dismiss a bot's blocking review,
  bounded by the maintainer's clean review and the author's answers.
- **Wrong choice when:** the owner wants CodeRabbit's later rounds to keep running when not rate-limited (then
  decision 8 is "no" and only the rate-limited case is covered).
- **Rabbit holes:** detecting rate limits mechanically (CodeRabbit's wording can change); relying on
  `@coderabbitai approve` while rate-limited, which is untested (decision 10 covers it not arriving).

**Alternative — rate-limited case only (the posted rule's text).** Smallest; **wins instead if** the owner's answer
on #318 was meant for that PR only. The findings loop (17 rounds on one PR, #17 findings item 1) then stays open.

### #19 — recommended: a hold check with a tracking-issue convention, read before "ready" and before the merge

- **What:** in `pr-intake`'s release-PR bullet: a release's holds are recorded in **one tracking issue**, linked from
  the release PR by a comment, with native "blocked by" links for holds that clear when an issue closes and a
  checklist for the rest (the pattern of consigliere#320). Before reporting a release PR ready, and again before
  merging on "merge it", the intake reads that issue: every blocked-by issue closed, and every checklist item's
  **stated condition** met (each item says what clears it, e.g. "reviewed and ready"; the intake judges the
  condition from GitHub and ticks the box with a one-line note of the evidence, rather than waiting for someone else to
  tick it — #320's item was cleared and never ticked). An open hold means the report says "held for …", not "ready";
  on "merge it" with an open hold the intake doesn't merge and goes back to the owner naming the hold
  (`needs-owner`); a "merge it" that names the open hold overrides it, a plain repeat doesn't. With no tracking issue,
  the ready report says "no holds recorded" so the owner sees the absence. The tracker is closed after the release,
  not before (closing it isn't a way to clear holds). The repo's `CONTRIBUTING.md` may name the convention; the plugin
  states it generically.
- **Trade-off:** a convention the coordinating side (owner or orchestrator) must follow when it decides a hold; the
  intake reads it and ticks cleared items, but never adds or removes a hold.
- **Wrong choice when:** the owner prefers holds as a label or milestone on the issues (then the check reads that).
- **Rabbit holes:** the intake inferring holds from decision logs or issue text (they live outside GitHub or
  disagree, #17 findings); a native "blocked by" link from the tracker to an issue that closes only *after* the
  release deadlocks (#17 findings: "a release hold that would have deadlocked") — the checklist exists for those.

**Alternative — a GitHub milestone per release.** Issues in the milestone are the holds; the intake checks the
milestone has no open issue. **Wins instead if** cross-repo holds are rare (a milestone is per repo, so cross-repo
PRs can't be in it; that is why #320 needed a checklist).

**Alternative — smallest: "ask the owner what the release is held for" in the ready report.** No convention, but the
owner has to remember holds — the impact #19 describes.

### #5 — recommended direction: a dispatcher intake with read-only per-PR workers; first step: a rotation rule and a measurement

- **Direction:** the intake session keeps only the watcher, the state-changing acts (comments, gate, approval,
  merge, labels) and the owner conversation. The read-heavy steps per PR (fact gathering, impact analysis against the
  agreement, delta checks after a push, preparing review rounds) run in a read-only per-PR worker subagent that
  returns a short verdict. Issue triage becomes separable into its own session once it has its own wake source (#2).
- **First step:**
  1. a **rotation rule** in `pr-intake` "Watching": when the context grows large, rotate at a wake boundary, after
     every reported change is acted on and before `--handled` (#3); post on GitHub any owner's word given only in the
     session that the next session needs (#24); then wrap and start a fresh intake session that rebuilds state from
     GitHub and the watcher's handled snapshot (already on disk). It worked once (#17 findings, item 4) and costs one
     paragraph, so it can ride in PR A (`Refs #5`).
  2. a **measurement**: over one intake day, record which kinds of work fill the context (no-op wakes, per-PR reading,
     review rounds, triage). Not a plugin change.
- **Second step, gated on the measurement:** if per-PR reading dominates, a **read-only per-PR worker agent** shipped
  in the plugin (`agents/`, as `independent-review` does), briefed with a fixed scope (the PR, the repo's default
  branch, the issue's agreement and the maintainer's own decision record; never author-side files — #5's first
  comment names "the PR folder, the repo's main, the maintainer's own decision log"; the agreement is this analysis's
  addition), returning the impact-analysis verdict and the delta-check result as text. If no-op wakes dominate, #22
  comes first.
- **Trade-off:** keeps one actor for every state change (#6's concern) while moving bulk reading out; doesn't touch
  the watcher; spends nothing on the worker until the measurement says it pays.
- **Wrong choice when:** the owner already knows the per-PR reading dominates; then skip the measurement and build
  the worker now.
- **Rabbit holes:** workers that post comments or set the gate (two actors on one PR); one intake session per repo or
  per PR (breaks "one watcher", needs #24-style decision routing between them); designing triage separation before #2.

**Alternative — rotation only (smallest thing that works).** Codify rotation; do nothing else until #22 and #3 land.
**Wins instead if** the owner accepts a restart about daily and triage/PR blocking each other isn't felt in practice.

**Alternative — split triage first.** A separate triage session and skill section. Needs #2 (issue watch) first and
widens #24 (owner decisions typed in one session, needed in another). Wrong first step on its own.

### Grouping into PRs

Each PR bumps `pr-workflow` (repo `CLAUDE.md`, "Workflow" and "Version-bump checklist").

- **Recommended — by readiness, two PRs:**
  - **PR A: #18 + #20 + #21**, codifying decisions the owner already made, plus #5's rotation rule (`Refs #5`).
    Edits `pr-author:29–30` and `pr-intake` step 1, step 3, step 4, the readiness section and "Watching". Minor bump
    (behaviour added).
  - **PR B: #19**, a new rule with a new convention, after its decisions. Edits the release-PR bullet. Minor bump.
  - **#5's worker** as its own PR later, if the measurement calls for it (separate agreement).
  - A and B touch different lines but the same three version files; whichever merges second updates from `main` and
    takes the next version.
- **Alternative — by file, as the issues pair them:** #18 + #21 (author/agreement text), #19 + #20 (readiness). Ties
  #20, which is ready now, to #19's open convention. **Wins instead if** #19's decisions come back as fast as A's.
- **Alternative — one PR for #18–#21.** One bump, one intake review. Wins instead if the owner decides all four at
  once.

### Rebase on #25

#25 (open at `9df2622`) changes `pr-intake` lines 29, 33, 52, 55, 69, 75, 76 and adds the bot-PR check after 76. Once
it merges:

- **#21** edits step 1 (`:52`, which #25 extends with the bot-PR carve-out) and step 4 (`:55`, also extended):
  rebase on #25's wording.
- **#20** adds a bullet beside the readiness rule `:69`, which #25 rewrites ("for a bot PR, the bot-PR check passed
  at it"); nobody requests a CodeRabbit review on a release PR (on consigliere#312 CodeRabbit didn't
  auto-review, "Auto reviews are disabled on this repository", and `@coderabbitai approve` answered "Changes
  approved"), so #20 doesn't change #25's release path.
- **#19** edits the release-PR bullet `:75`, which #25 rewrote to "the 'merge it' also covers its gate status, which
  the intake sets after the bot-PR check". The hold check goes beside the bot-PR check, in the same bullet.
- **#18** is `pr-author` only; #25 doesn't touch it.
- Version: PR A becomes `0.5.0` after #25's `0.4.0`.

## Hidden constraints

- **Reversibility:** all are skill text; a bad rule is reverted by the next version.
- **Security:** #20 lets the intake dismiss a bot review: limit it to CodeRabbit's own CHANGES_REQUESTED, with a
  reason linking the rule, on a head the maintainer review is clean at. #21 widens what passes without the owner:
  bounded by "only restates the agreed behaviour" and the intake's check. #5's workers must be read-only so the "one
  actor per state" rule holds (#6).
- **Dependencies:** #18's signal touches #17; #5 touches #2, #3, #22, #24 and #6; #19's "merge it" path touches #24
  (a "merge it" relayed from another session); #20 touches #4 (`ci=SUCCESS` while a re-run is queued: the CI-green
  condition should read the checks, not only the watcher's rollup).
- **Operations:** #19 needs whoever decides a hold (owner or orchestrator) to record it in the tracker, each
  checklist item with the condition that clears it; the intake ticks cleared items but can't create or drop holds.
  #20: if `@coderabbitai approve` yields no approval (untested while rate-limited), the required approval is missing
  and the PR can't merge (decision 10).
- **Scope:** both standing rules were posted on one repo's PR or issue; the plugin applies them to every configured
  intake repo (decision 17).
- **Who else is affected:** every workspace that installs `pr-workflow` with these repos configured; the
  consigliere `CONTRIBUTING.md` may want a line naming the release tracker (a consigliere issue, not this plugin).

## Open decisions

| # | Issue | Decision | Recommended answer | Status |
|---|---|---|---|---|
| 1 | #5 | Direction | Dispatcher intake with read-only per-PR workers; triage separable after #2 | decided as recommended |
| 2 | #5 | First step | A rotation rule in `pr-intake` (at a wake boundary; owner's in-session words posted first), in PR A | decided as recommended |
| 3 | #5 | Measure before building the worker? | Yes: record where one intake day's context goes; worker if per-PR reading dominates, #22 first if wakes do | decided as recommended |
| 4 | #5 | Workers' scope | Read-only; never comment, label, gate, approve or merge; reads the PR, default branch, agreement and the maintainer's own record, never author-side files | decided as recommended |
| 5 | #18 | Who starts the author's review | The author session itself, also under an orchestrator | decided as recommended |
| 6 | #18 | The ready signal to an orchestrator | A sentence in `pr-author`: report "PR open, review clean at `<sha>`" in the session's own output; channel and format belong to #17 | decided as recommended |
| 7 | #20 | Merge after the dismissal | As `standing_merge` allows (the posted rule says "approves and merges"; with `standing_merge` off the owner is asked as for any merge) | decided as recommended |
| 8 | #20 | Also cover "keeps producing new findings" (not rate-limited)? | Yes, reading the owner's #318 choice (asked about both) as covering both — an interpretation, hence a decision; no further CodeRabbit round once the maintainer review is clean and the author has answered CodeRabbit's threads | decided: yes |
| 9 | #20 | Which CodeRabbit reviews the intake may dismiss | Its CHANGES_REQUESTED on earlier heads, and on the current head once the author answered every thread (fix or follow-up issue), as on #318; the intake only, with a reason linking the rule; the intake also resolves the answered threads (done on #318, but not in the posted rule's text: an addition) | decided as recommended |
| 10 | #20 | `@coderabbitai approve` yields no approval | First check the cause: unresolved threads (resolve answered ones) or a rate limit (retry once after the window); then `needs-owner` naming the missing approval | decided as recommended |
| 11 | #21 | Rule text | The owner's standing rule as posted on cg-extensions#65, in `pr-author` (after the gaps rule) and `pr-intake` steps 1 and 4 | decided as recommended |
| 12 | #21 | Intake's check | The correctness review checks each listed doc-sync edit only restates the agreed behaviour; anything more is a deviation | decided as recommended |
| 13 | #19 | Where holds live | One tracking issue per release, linked from the release PR, with native blocked-by links plus a checklist whose items each state what clears them | decided as recommended |
| 14 | #19 | When the intake checks, and who ticks | Before every "ready" report and again before merging on "merge it"; the intake judges each item's condition from GitHub and ticks it with the evidence (a new write by the intake on the tracker; it never adds or removes holds); the coordinating side closes the tracker after the release; an open hold stops the merge and goes to the owner with `needs-owner` | decided as recommended |
| 15 | #19 | An owner's "merge it" with an open hold | Overrides only when it names the hold; a plain repeat doesn't (this asks the owner for a specific form, close to `pr-intake:42`'s "never ask the owner to reconfirm"; the alternative is that any repeat after the hold is reported overrides) | decided as recommended |
| 16 | #19 | No tracker | The ready report says "no holds recorded"; not a blocker | decided as recommended |
| 17 | #20, #21 | Repo scope of the standing rules | Every configured intake / author repo (the rules were posted on one repo each) | decided as recommended |
| 18 | all | PR grouping | PR A = #18 + #20 + #21 + #5's rotation rule, after #25; PR B = #19 after its decisions; #5's worker later if measured | decided as recommended |

## Review

**Review 1** — `specs/pr-workflow-gaps/analysis.md` @ content hash `5b16f7f` (uncommitted) · 2026-11-29
- Reviewers: doc-reviewer (builder check, claim check, missed option, hidden constraints, governing rules)
- Tests: n/a (analysis)
- Findings: 0 blocker, 6 should-fix, 4 nit → fixed: #20 evidence restated (#318's dismissed reviews included a current-head, non-rate-limited one; contradictory approval reply; approve-while-rate-limited untested; decision 10 added), #20 findings-loop coverage and differences from the posted rule made decisions (7, 8, 9), #19 checklist semantics (#320's item was never ticked; decisions 14–15), #5 first step is rotation + measurement with the worker gated (decisions 2–3), repo scope of the standing rules (decision 17), release-PR CodeRabbit reason corrected; all 4 nits fixed; owner's: none; rejected: none; dropped in validation: none
- Builder questions: 6, all answered in the text by the fixes
- Verified true: every `pr-author` / `pr-intake` line citation on `main`; #25's changed lines; both standing rules quoted correctly; #318 timeline; #320 links and checklist; consigliere CONTRIBUTING silent on holds; no private content
- Not verified: the marketplace README's "fresh-context" wording and `independent-review`'s `agents/` folder (not in the snapshot set; the repo `CLAUDE.md` states the latter)

**Review 2** — @ `76e24dc` (delta from `5b16f7f`) · 2026-11-29
- Reviewers: doc-reviewer (same lenses, delta)
- Findings: 0 blocker, 1 should-fix, 3 nit → fixed: #20 thread resolution assigned to the intake (on #318 the intake resolved answered threads; an earlier approve was skipped for unresolved threads; decision 10 names the cause); nits: "covered both" labelled an interpretation, tracker ticks/closing in decision 14, decision 15's tension with `pr-intake:42` named
- Regression check: all 6 round-1 should-fixes and 4 nits resolved
- Not verified: the per-thread "deferred to #319" replies (only the summary comment was in the snapshot)

**Review 3** — @ `2ff60f7` (delta from `76e24dc`) · 2026-11-29 — **clean**
- Reviewers: doc-reviewer (same lenses, delta)
- Findings: 0 blocker, 0 should-fix, 1 nit → fixed (thread resolution marked as an addition in decision 9; wording only, not re-reviewed)
- Regression check: all round-2 findings resolved
- Not verified: that the threads on #318 were actually resolved (only the intake's own comment says so); whether branch protection requires conversation resolution in every configured repo

## Verdict

**needs clarification** — every recommendation rests on the owner's decisions 1–18; three of them go beyond what
the owner posted (decisions 8, 9 and 17), and #19 introduces a new convention (decisions 13–16). Nothing is
implemented until the owner decides.

## Q→A log

- 2026-11-29 — the owner decided all 18 (posted on #5, #18, #20 and #21): every decision as recommended, 8 = yes. PR A (#18, #20, #21, #5's rotation rule) is specified in [`spec-pr-a.md`](spec-pr-a.md); its Q2 answer replaced this analysis's time-based rotation trigger with one driven by context size. #19 follows in PR B.

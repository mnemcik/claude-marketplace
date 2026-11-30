---
title: "Spec — pr-workflow PR A (#18, #20, #21, #5's rotation rule)"
created: 2026-11-29
issues: "https://github.com/mnemcik/claude-marketplace/issues/18, /20, /21; refs /5"
analysis: "specs/pr-workflow-gaps/analysis.md (@ 8b560e6)"
base: "main @ 15803d7 (pr-workflow 0.4.0)"
version: "pr-workflow 0.5.0"
---

# Spec — `pr-workflow` PR A

Implements the owner's decisions on the [analysis](analysis.md) (@ `8b560e6`) for PR A, as posted on each issue:

| Issue | Decisions | Posted |
|---|---|---|
| #18 | 5, 6, 18 as proposed | https://github.com/mnemcik/claude-marketplace/issues/18#issuecomment-7256103016 |
| #20 | 7, 9, 10, 17, 18 as proposed; **8 = yes**; plus a note on what decision 9 needs from the environment | https://github.com/mnemcik/claude-marketplace/issues/20#issuecomment-7256104250 |
| #21 | 11, 12, 17, 18 as proposed | https://github.com/mnemcik/claude-marketplace/issues/21#issuecomment-7256107405 |
| #5 | 1–4, 18 as proposed; PR A carries only decision 2 (the rotation rule) | https://github.com/mnemcik/claude-marketplace/issues/5#issuecomment-7256102290 |

Not in PR A: #19 (PR B), #5's measurement (decision 3, not a plugin change) and its worker (decision 4, a later PR if
the measurement calls for it). #5 stays open (`Refs #5`).

## Base and line references

The analysis cites `main` at `5770da8` (0.3.0). Since then #25 merged (`15803d7`, 0.4.0, the bot-PR rule). Every
reference below is re-checked against `15803d7`:

| What | At `5770da8` (analysis) | At `15803d7` (this spec) | Changed by #25? |
|---|---|---|---|
| `pr-author` gaps rule | `:29` | `:29` | no |
| `pr-author` independent review | `:30` | `:30` | no |
| `pr-intake` step 1, impact analysis | `:52` | `:52` | yes: bot-PR carve-out in the "ask the owner only when" list |
| `pr-intake` step 2, correctness review | `:53` | `:53` | no |
| `pr-intake` step 3, CodeRabbit | `:54` | `:54` | no |
| `pr-intake` step 4, gate status | `:55–60` | `:55–60` | yes: "a bot PR follows the bot-PR rule below instead" |
| `pr-intake` readiness | `:69` | `:69` | yes: "for a bot PR, the bot-PR check passed at it" |
| `pr-intake` approval bullet | `:71` | `:71` | no |
| `pr-intake` release PRs | `:75` | `:75` | yes (PR B's concern) |
| `pr-intake` "Watching" | `:82` | `:84–98` | moved by #25's added bot-PR check (`:77–80`) |

Each change below is written against the `15803d7` wording, keeping #25's bot-PR clauses intact. Version: 0.5.0
(next free minor after 0.4.0; no other PR bumps `pr-workflow` at the time of writing).

## Changes

The quoted text is the target wording; the implementation may fix grammar and line wrapping, not meaning.

### C1 — `pr-author`: the author session starts its own review (#18, decision 5)

Replace `pr-author/SKILL.md:30`'s "started by the session carrying the author role (with an orchestrator, the
orchestrator; never the agent that wrote the code)" so the bullet reads:

> **Independent review before opening the PR, and after each substantive push**, with the `independent-review`
> plugin, started by this session, also when an orchestrator coordinates it. The reviewer is a fresh agent that never
> saw the conversation, so the code's writer never reviews its own work. Repeat until a round has no blocker and no
> should-fix: there is no round limit, because a fixed count can end on an unreviewed fix. Fix nits when cheap;
> otherwise capture the rest in **one follow-up issue per PR**. It is a habit, not a gate: don't record it on the PR;
> the maintainer side runs its own review.

Unchanged: no round limit, one follow-up issue per PR, not recorded on the PR, the maintainer side's own review.

### C2 — `pr-author`: the ready report to an orchestrator (#18, decision 6)

Append one sentence to the same bullet:

> When someone other than the user started this session (an orchestrator), report *"PR open, review clean at
> `<sha>`"* in the session's own output once the PR is open and your review is clean at its head; it doesn't go on
> GitHub, and its channel and format belong to the orchestrator role.

The PR's *"head `<sha>` ready"* comment to the maintainer side is unchanged.

### C3 — `pr-author`: doc-sync edits are within the agreement (#21, decision 11)

New bullet right after the gaps rule (`:29`), restating the owner's standing rule:

> **Keeping other documentation in sync with the agreed change is within the agreement**, so that no doc contradicts
> what the PR does: make those edits, list them in the PR description with the calls you made within the agreement,
> and don't ask the owner. Anything beyond
> restating the agreed behaviour still goes to the owner, as a gap (above).

### C4 — `pr-intake` steps 1, 2 and 4: doc-sync edits are not a deviation (#21, decisions 11, 12)

- **Step 1** (`:52`), after "does it match the agreement on its issue (…)": add
  > Edits the PR lists as keeping other docs in sync with the agreed change (so that no doc contradicts what it
  > does) are within the agreement, not a deviation; step 2 checks them.
- **Step 2** (`:53`), after its first sentence: add
  > It also checks that each doc-sync edit the PR lists only restates the agreed behaviour; an edit that goes further
  > is a deviation and goes to the owner (step 1).
- **Step 4 (a)** (`:56`): "implements the agreement (including the doc-sync edits it lists, step 1), or makes changes
  the intake or the owner requested".

The bot-PR carve-outs #25 added to steps 1 and 4 stay as they are.

### C5 — `pr-intake`: a CodeRabbit review is never waited on (#20, decisions 7–10, 17)

New bullet in "Ready, approval and merge", after the approval bullet (`:71`):

> **A CodeRabbit review is never waited on**: it is advisory, and the maintainer's correctness review (step 2) is the
> review of record. Once the maintainer's review is clean at the current head, the gate status is set (where
> configured), CI is green, and the author has marked that head ready having answered every CodeRabbit thread with a
> fix, a follow-up issue (*"Deferred to #NNN"*) or a reasoned *"Not fixed: <why>"* [Q6] [Q4: bot PRs], the intake requests no further CodeRabbit round and waits for none:
> whether CodeRabbit is rate-limited (it says so in a reply comment, or by editing its first comment) or keeps
> bringing new findings. The intake then:
> - judges every CodeRabbit finding deferred, rejected (*"Not fixed"*) or about to be deferred, by the author or by the
>   intake, before the intake defers, resolves or dismisses anything [Q5, Q6];
> - then answers any CodeRabbit thread opened on the head after the author marked it ready [Q3];
> - resolves the answered CodeRabbit threads (an open thread blocks conversation resolution and CodeRabbit's
>   approval);
> - dismisses CodeRabbit's CHANGES_REQUESTED reviews on the PR, on earlier heads and on the current head, with a
>   reason that links this rule; it never dismisses anyone else's review;
> - uses these commands for the two steps above [Q1, part 1];
> - posts `@coderabbitai approve` (above), and merges as `standing_merge` allows; otherwise it asks the owner, as for
>   any merge.
>
> If `@coderabbitai approve` brings no approval on the head, find the cause: an open thread (resolve the answered ones
> and approve again) or a rate limit (approve once more after the window CodeRabbit names). If the approval is still
> missing, set `needs-owner` with a comment naming the missing approval. If the environment refuses the resolution
> or the dismissal, [Q1, part 3]. Anything CodeRabbit raises once these conditions hold, during or after this, is
> judged as in the first bullet [Q5]; one that isn't a blocker or should-fix goes to the follow-up issue [Q3], not
> to another round.

The `[Q…]` markers stand for the answers to those questions, written in when agreed.

Step 3 (`:54`) gets a pointer at its end:

> The intake never waits for one (see *A CodeRabbit review is never waited on*, below).

Decision 17 needs no text of its own: the rules apply in every repo the plugin's settings configure, as all of
`pr-intake` does. Bot PRs (release PRs included) have no author to mark a head ready or answer threads: see Q4.

### C6 — `pr-intake` "Watching": rotating the intake session (#5, decision 2)

New paragraph at the end of "Watching" (after "On every wake, also check the silent-author clock", `:98`):

> **Rotating the session.** One long-running session's context fills up (in one measured case after about a day of
> PR work), and the intake can't reliably read its own context use. So the trigger normally comes from outside it
> [Q2]: whoever
> started the intake (the user, or a coordinating session that watches its context use; see #17) tells it to rotate
> when the context is large (for example about 60% of the window). The one trigger the intake notices itself is a
> compaction of its context. The intake rotates at the next wake boundary: after a wake (exit 0) once every change it reported is acted
> on and **before** `--handled`; after an exit 3 once the sweep is done; or, if the watcher is polling with nothing
> reported yet, right away, after stopping the watcher's background task (the last `--handled` already ran, so nothing
> is pending; a stopped `pr-watch` removes its lock, and a lock whose process is gone is taken over by the next
> start). No
> watcher is running then. First post on the issue or PR any owner's word given only in this session that the next
> session needs and that isn't on GitHub yet (for example a release's "merge it"), saying *"Posted for the owner;
> said in session."*. Then end the session without restarting the watcher; its last status block says that it is
> safe to restart, that no watcher runs, and asks whoever started the intake to start a fresh intake session now. The
> fresh session rebuilds its state from GitHub (open PRs, their intake comments and threads, `needs-owner` items) and
> starts the watcher as in step 1; the change the old session acted on but didn't mark handled is reported again,
> found already acted on, and marked handled.
>
> On any compaction, as soon as the intake notices it and before acting on anything else, it posts the owner's words
> from the summary that aren't on GitHub yet, as above, whether or not a rotation was already asked for.

Why before `--handled`: a `--handled` after partial handling loses the rest (#3); stopping before it means the next
session sees the last wake again, and nothing is lost.

### C7 — version 0.5.0 and changelog

Per the repo's `CLAUDE.md` version-bump checklist, in one commit:

1. `plugins/pr-workflow/.claude-plugin/plugin.json` → `0.5.0`
2. `.claude-plugin/marketplace.json` `plugins[pr-workflow].version` → `0.5.0`
3. `CHANGELOG.md`, `## pr-workflow`: `### 0.5.0 — <merge date> — <summary>`, one bullet per change (C1–C6, plus C8
   as agreed), naming #18, #20, #21 and #5.
4. The commit message starts with `pr-workflow 0.5.0 — <summary>`.

Minor bump: behaviour added (`CLAUDE.md`, "SemVer guidance for skills"). C1 changes who starts the author's review
(the orchestrator no longer does); no configuration, output or installed workflow breaks, so it isn't marked
"(breaking)". If another PR bumps `pr-workflow` first, PR A takes the next free minor.

### C8 — what decision 9 needs from the environment (Q1)

If the owner agrees Q1's proposed answer: C5 names the two commands (part 1) and gets the refusal sentence (part 3),
and the plugin README's "Settings" section gets the paragraph (part 2).

## Docs kept in sync

Within the agreement (#21's rule, applied to this PR): the implementation checks the plugin README, the repo README,
`pr-author` part 1 and the `pr-intake` flow table for anything that contradicts C1–C6 and restates the new behaviour
there; the PR description lists each such edit. Checked while writing this spec: none contradicts (README line 11
still holds; flow-table steps 9 and 13 still hold).

## Questions for the owner (gaps, each with a proposed answer)

- **Q1 — decision 9 and the environment** (your note on #20). The intake's dismissal of a CodeRabbit review was
  refused by an auto-mode permission check even under your rule. What the docs say (read 2026-11-29):
  - a plugin can't grant itself a permission: its manifest has no permission key
    (https://code.claude.com/docs/en/plugins/manifest-reference.md). A skill's `allowed-tools`, a command's
    `allowedTools` or a plugin hook that approves the call might get it through (whether they pass the auto-mode
    check isn't documented on the pages read), but each would be the plugin authorising itself, so they are rejected
    here;
  - the classifier treats the user's own messages and the CLAUDE.md content the session loads as intent; a skill's
    text is neither (https://code.claude.com/docs/en/permission-modes.md,
    https://code.claude.com/docs/en/auto-mode-config.md);
  - the user can state standing authorisations as prose in `autoMode.allow`, read only from `~/.claude/settings.json`,
    managed settings or `--settings` (https://code.claude.com/docs/en/auto-mode-config.md); a narrow
    `permissions.allow` rule resolves a matching command before the classifier, while broad wildcard rules are dropped
    in auto mode (https://code.claude.com/docs/en/permission-modes.md).

  So the rule can't authorise itself; the user's own settings or CLAUDE.md have to. *Proposed answer:*
  1. The C5 bullet names the commands the intake uses, so a rule can match them:
     - dismiss: `gh api --method PUT repos/<owner>/<repo>/pulls/<n>/reviews/<review_id>/dismissals -f message='<reason>' -f event=DISMISS`
       (REST "Dismiss a review for a pull request", https://docs.github.com/en/rest/pulls/reviews#dismiss-a-review-for-a-pull-request;
       on a protected branch the account must be allowed to dismiss reviews);
     - resolve: `gh api graphql -f query='mutation($id:ID!){resolveReviewThread(input:{threadId:$id}){thread{isResolved}}}' -f id=<thread_id>`
       (input fields `threadId`, `resolutionReason`, `clientMutationId`, checked against the live schema
       2026-11-29).
  2. The plugin README's "Settings" section gets a paragraph: in a permission mode that checks each action (auto
     mode), these two commands need the user's own authorisation; the plugin never adds it. It names the choices, from
     narrowest: a line in the intake workspace's CLAUDE.md stating the standing rule (project-scoped; whether the
     classifier accepts CLAUDE.md as enough for this action isn't documented, so it says to check), an
     `autoMode.allow` entry in the user's settings scoped to the intake repos and to CodeRabbit's reviews and threads,
     or a `permissions.allow` rule for the dismissal endpoint (matches any reviewer's review, so the widest).
  3. C5 gets one sentence: if the environment refuses the resolution or the dismissal, don't try another way; set
     `needs-owner` with a comment naming the review or thread and the refusal, and wait.

  Alternative: only part 3 (each workspace finds its own setting).
- **Q2 — when to rotate, and compaction.** Decision 2 says "when the context grows large" but names no trigger, and
  the session can't reliably read its own context use. Auto-compaction may come first and drop an owner's word given
  only in the session. **Owner's answer (in session, 2026-11-29):** driven by context size, not by time: whoever
  started the intake (an orchestrator) monitors its context use and, at a level it sets (for example about 60%), has
  it rotate; the intake rotates at the next wake boundary, when it is safe to restart. The level is set by whoever
  started the intake (the orchestrator), not fixed in the skill (60% is given as the example). Calls within the answer, listed in the PR
  description: the rotating session's last status block says it is safe to restart; a compaction is also a trigger;
  on any compaction the intake posts the owner's words not yet on GitHub at once; a request that arrives while the
  watcher polls with nothing reported rotates right away, after stopping the watcher. How the
  orchestrator reads another session's context use, and how the orchestrator itself is restarted, belong to the
  orchestrator role (#17), not to this PR.
- **Q3 — who answers CodeRabbit findings that arrive late, and where they go.** The posted rule says "anything
  CodeRabbit raises later goes to a follow-up issue"; `pr-author` makes the author file one follow-up issue per PR for
  its own review's leftovers, but a thread that arrives after the author marked the head ready (or after the merge)
  has nobody to answer it. *Proposed answer:* before the ready mark, the author answers as on any thread. After it,
  the intake answers, after Q5's check: a finding that isn't a blocker or should-fix for this PR goes to the author's
  follow-up issue for this PR if one exists, or else to one issue the intake opens for this PR's CodeRabbit leftovers
  (later ones are added to that same issue), and the thread gets *"Deferred to #NNN"*.
- **Q4 — bot PRs.** No author marks a bot PR's head ready or answers its threads, so as written C5 never applies to a
  bot PR that CodeRabbit reviewed (where it reviews bot PRs automatically), and the PR waits. *Proposed answer:* C5
  applies to bot PRs with the bot-PR check passing at the head in place of the author's ready mark, and the intake
  answering all of CodeRabbit's threads on the PR (not only late ones) as in Q3, after Q5's check. For a release PR this changes nothing about the merge: it still needs the
  owner's "merge it".
- **Q5 — does the intake judge deferrals?** Decision 9 bounds the dismissal by "the author answered every thread";
  without a check, a real defect CodeRabbit found could be deferred and then dismissed, and under Q3/Q4 the intake
  would be deferring and dismissing on its own. *Proposed answer:* yes, every deferred CodeRabbit finding, whoever
  deferred it (the author, or the intake under Q3/Q4), is judged before anything is resolved or dismissed. One the
  intake judges a blocker or should-fix for this PR isn't deferred or dismissed: on an author's PR it becomes the
  intake's own review comment (back into the step-2 loop); on a bot PR, where nobody pushes a fix, the intake doesn't
  merge and sets `needs-owner` naming it; after the merge, it goes to a new issue of its own with `needs-owner`
  (not to the leftovers issue).
- **Q6 — a CodeRabbit thread the author answers "Not fixed: <why>"** (found in the implementation review, asked on
  #18 after the agreement). `pr-author` allows a reasoned "Not fixed" reply; C5 counted only a fix or a deferral as an
  answer, and judged only deferred findings. **Owner's answer (2026-11-29, "Agreed: Q6 as proposed"):** a
  "Not fixed: <why>" reply counts as an answer in C5's precondition, and C5's judging step covers rejected findings as
  it covers deferred ones (a blocker or should-fix goes back to the author, or to `needs-owner` on a bot PR, as in Q5).

## Amendment 1 (2026-11-30, from the maintainer's correctness review of #26)

Proposed on #18 (A1–A4); the owner's answer
(https://github.com/mnemcik/claude-marketplace/issues/18#issuecomment-7272996667): A1–A3 as proposed; **A4 changed
and Q2 replaced.** Where this section and C5, C6 or Q2 above differ, this section wins.

- **A1 (C5):** the precondition and the judging step cover every CodeRabbit finding, in its threads and in its review
  bodies ("Outside diff range", nitpicks), before any dismissal; the author answers body findings in a PR comment the
  same way (fix, "Deferred to #NNN", "Not fixed: <why>"). `pr-author`'s "answer every review comment" bullet says so
  (doc sync).
- **A2 (C5):** before resolving or dismissing, the intake checks that each CodeRabbit finding answered as fixed is
  fixed at the head; one that isn't goes back as a blocker or should-fix does.
- **A3 (C6):** after a compaction, the intake reposts only owner's words the summary quotes verbatim, naming the item
  exactly; anything else goes back to the owner as a question with `needs-owner`.
- **A4 and Q2, replaced (C6):** rotation is driven by context size, read from the session's status bar by the
  coordinating side (the intake can't measure it itself). Below 50%: no rotation; a stopped watcher is restarted, not
  the session. At 50%: drain — start no new PR work (no new impact analysis or review), finish the step in progress,
  post any owner's words given only in the session to GitHub, then rotate at the next wake boundary. At 70%: rotate at
  the next wake boundary even mid-drain. State is rebuilt from GitHub, so in-flight PRs continue in the fresh session.
  This drops the earlier calls "a compaction is also a trigger", "for example about 60%" and the level being set by
  whoever started the intake.

## Amendment 2 (2026-11-30, from the maintainer's second correctness review of #26)

Proposed on #18 (https://github.com/mnemcik/claude-marketplace/issues/18#issuecomment-7273242062); agreed as proposed
(https://github.com/mnemcik/claude-marketplace/issues/18#issuecomment-7273780148):

- **A5:** at 50% or above with no watcher running (exit 4, or not started), the intake doesn't restart it: it rotates
  right away once every reported change is acted on; the fresh session starts the watcher.
- **A6:** during a drain, approving and merging a PR that is already reviewed, gated and green is finishing it, not new
  PR work; a new review, impact analysis or delta check is new work and waits for the next session.

## Calls within the agreement (listed again in the PR description)

- C1 states *why* the starter doesn't matter (fresh agent) instead of the removed "never the agent that wrote the
  code".
- C4 puts the "only restates" check in step 2 (decision 12 says "the correctness review checks") and the "not a
  deviation" in steps 1 and 4 (decision 11).
- C5's dismissal reason links the rule on `main` and names the `pr-workflow` version the intake runs, since the rule
  now lives in this plugin.
- C6 uses the existing *"Posted for the owner; …"* form with "said in session" (the owner's word was a statement, not
  an agreement), and has the ending session's status block ask for the fresh session (a session can't start its
  successor) and say it is safe to restart.
- C6 (as amended): on any compaction the intake posts the verbatim-quoted owner's words at once, before anything
  else; a wake boundary includes the watcher polling with nothing reported (rotate right away after stopping it); the
  "why before `--handled`" reason stays in the skill; #17 is linked by full URL.
- Amendment 1 (A1) on bot PRs: the intake answers CodeRabbit's review-body findings as well as its threads. A4's drain:
  a reported change that would start new PR work counts as acted on once it is left for the next session (it is
  reported again, since the rotation comes before `--handled`).
- From the maintainer's second review: the judging step reads every CodeRabbit review (an unfiltered listing; the
  CHANGES_REQUESTED filter stays for the dismissal); A3's "naming the item exactly" reads as "quotes verbatim and ties
  to one named item (repo and number)", posted on that item.
- C2's report comes once, when the PR is open and the review is clean; later heads go to the maintainer side through
  the PR's *"head `<sha>` ready"* line as before.

## Acceptance criteria

1. `pr-author` no longer gives the author's independent review to an orchestrator; it says this session starts it,
   also under an orchestrator, and why a fresh reviewer makes that safe (C1).
2. `pr-author` tells a session started by an orchestrator to report "PR open, review clean at `<sha>`" in its own
   output, not on GitHub, leaving channel and format to the orchestrator role (C2).
3. `pr-author` states the doc-sync rule right after the gaps rule (C3); `pr-intake` steps 1, 2 and 4 (a) treat listed
   doc-sync edits as within the agreement and check they only restate it (C4).
4. `pr-intake` has the "never waited on" bullet with: its preconditions, both the rate-limited and the
   new-findings case, the intake's handling of deferred, rejected, fixed (A2), body (A1) and late findings, thread resolution, dismissal limited to CodeRabbit's CHANGES_REQUESTED with a reason linking
   the rule, merge as `standing_merge` allows, the missing-approval path and the follow-up issue (C5); step 3 points
   to it.
5. `pr-intake` "Watching" has the rotation paragraph as amended (Amendment 1): below 50% / 50% drain / 70% rotate,
   read by the coordinating side; at a wake boundary, after every reported change is acted on, before `--handled`;
   in-session owner's words posted first; the next session rebuilds from GitHub; after a compaction only verbatim
   quotes are reposted (C6, A3, A4).
6. Answers to Q1–Q6 are in the text as agreed, and no `[Q…]` marker is left:
   - Q1 → C5's command bullet and refusal sentence, plus the README paragraph. If the owner picks Q1's alternative
     (part 3 only), the command bullet is dropped, not filled in, the refusal sentence stays, and the README gets no
     paragraph.
   - Q2 → replaced by Amendment 1 (A4): the three thresholds, the drain, and the restarted watcher.
   - Q3 → C5's late-thread bullet (where the leftovers issue is defined) and the closing sentence's `[Q3]` (a pointer
     to that issue).
   - Q4 → C5's precondition for bot PRs and the intake answering all threads on a bot PR.
   - Q5 → C5's judging bullet (the outcomes before the merge: back to step 2 on an author's PR, `needs-owner` on a bot
     PR) and the closing sentence (the outcome after the merge: its own issue with `needs-owner`). If Q5 is answered
     no, the judging bullet goes and the closing sentence reads "goes to the follow-up issue [Q3], not to another
     round".
   - Q6 → C5's precondition ("Not fixed" counts as an answer) and the judging bullet (rejected findings judged).
7. The text of #25's bot-PR clauses is unchanged (steps 1, 4 and the readiness rule keep them word for word; the
   bot-PR rule and check bullets are untouched).
8. Version `0.5.0` in all three places, CHANGELOG entry present (C7).
9. `bash plugins/pr-workflow/tests/test-hooks.sh` and `test-pr-watch.sh` pass (no script changes are expected; run
   to prove nothing broke).
10. No private content (workspace names, people, private decision numbers) in the diff, the commits or the PR.
11. The PR says `Fixes #18`, `Fixes #20`, `Fixes #21`, `Refs #5`.

## Out of scope

- #19's release holds (PR B); #5's measurement and worker; #17's orchestrator role; #4 (reading checks rather than
  the watcher's rollup for "CI green"); #22, #3, #24.
- Changing any user setting or shipping permission rules the user didn't add (Q1 proposes documentation only).

## Review

**Review 1** — `spec-pr-a.md` @ content hash `45a7665` (commit `e25e178`) · 2026-11-29
- Reviewers: doc-reviewer (builder check, claim check, missed option, hidden constraints, governing rules, decision
  fidelity)
- Findings: 0 blocker, 4 should-fix, 3 nit → fixed: bot PRs and release PRs under C5 (Q4), late CodeRabbit threads
  and the intake's check of deferrals (C5, Q3, Q5), Q1 (CLAUDE.md option, plugin `allowed-tools`/hooks considered,
  exact commands named and checked against GitHub's docs and schema), C6/Q2 (who starts the fresh session; an
  observable trigger; compaction); nits: commit-message prefix and "(breaking)" reasoning in C7, AC7 reworded, Q3's
  "it" made explicit; rejected: none; dropped in validation: none
- Builder questions: 6 → answered in the text: 4 (bot PRs, late threads, commands, successor session); my call: 2
  (C2 reported once; doc-sync edits listed with the calls within the agreement)
- Verified true: every line reference against `15803d7`; C1–C6 against decisions 2, 5–12; the decision comments; Q1's
  doc claims; versioning rules; no private content
- Not verified: whether a plugin hook's or `allowed-tools`' approval passes the auto-mode check; whether the model
  sees a context-low warning (Q2 no longer relies on it)

**Review 2** — @ `0011c47` (commit `8e31d6e`, delta from `45a7665`) · 2026-11-29
- Findings: 0 blocker, 2 should-fix, 1 nit → fixed: deferrals the intake makes itself (Q3, Q4) now pass Q5's check,
  bot-PR blockers go to `needs-owner`; answer markers for Q1, Q2 and Q4 and an AC6 map; nit: compaction check runs
  when the compaction is noticed
- Regression check: all round-1 findings resolved

**Review 3** — @ `d91e804` (commit `39d1b05`, delta) · 2026-11-29
- Findings: 0 blocker, 2 should-fix, 1 nit → fixed: C5's closing sentence and bullet order put judging before
  deferring; nit: the intake answers all threads on a bot PR; builder questions answered (after-merge blocker in Q5,
  Q1's alternative in AC6)
- Regression check: round-2 findings resolved

**Review 4** — @ `591e1c9` (commit `f808706`, delta) · 2026-11-29
- Findings: 0 blocker, 3 should-fix → fixed: the judging bullet covers the author's existing deferrals; late
  findings routed by Q5's outcome; the refusal sentence stands apart from the command bullet
- Regression check: round-3 findings resolved

**Review 5** — @ `51f67c1` (commit `380ddff`, delta) · 2026-11-29 — **clean**
- Findings: 0 blocker, 0 should-fix, 2 nit → fixed (AC6 says which marker carries which outcome, and what happens if
  Q5 is answered no; wording only, not re-reviewed)
- Regression check: round-4 findings resolved

**Review 6** — @ `4597f76` (commit `3a1c508`, delta: the owner's answer to Q2) · 2026-11-29
- Findings: 0 blocker, 2 should-fix, 1 nit → fixed: 60% kept as the owner's example, not a fixed rule; the
  compaction trigger listed as a call; the compaction post made unconditional and not repeated; builder questions
  answered (rotation while the watcher polls; `see #17` for how a coordinating session tells the intake)

**Review 7** — @ `d2eb2a3` (commit `2d76e6c`, delta) · 2026-11-29
- Findings: 0 blocker, 1 should-fix, 1 nit → fixed: "the watcher's setting" (read as a `pr-watch` option) now "set by
  whoever started the intake"; C6 says the trigger normally comes from outside, compaction being the one the intake
  notices itself; builder question answered: stopping the watcher is safe (`bin/pr-watch:82–110`: the lock is
  removed on exit, a lock whose process is gone is taken over). Wording only, not re-reviewed.

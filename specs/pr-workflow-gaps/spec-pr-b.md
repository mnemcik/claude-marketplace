---
title: "Spec — pr-workflow PR B (#19, release PR holds)"
created: 2026-11-30
issues: "https://github.com/mnemcik/claude-marketplace/issues/19"
analysis: "specs/pr-workflow-gaps/analysis.md (@ 8b560e6)"
base: "main @ 1dced74 (pr-workflow 0.5.0)"
version: "pr-workflow 0.6.0"
---

# Spec — `pr-workflow` PR B

Implements the owner's decisions on the [analysis](analysis.md) (@ `8b560e6`) for PR B, as posted on #19
(https://github.com/mnemcik/claude-marketplace/issues/19, the comment "Owner's decisions on the shared analysis"):

| Decision | What was decided |
|---|---|
| 13 | Where holds live: **one tracking issue per release**, linked from the release PR, with native "blocked by" links plus a checklist whose items each state what clears them |
| 14 | The intake checks **before every "ready" report and again before merging on "merge it"**; it judges each item from GitHub and ticks cleared items with the evidence; it **never adds or removes holds**; the coordinating side closes the tracker after the release; an open hold stops the merge and goes to the owner with `needs-owner` |
| 15 | A "merge it" **overrides an open hold only when it names the hold**; a plain repeat doesn't |
| 16 | **No tracker**: the ready report says "no holds recorded"; not a blocker |
| 18 | PR B on its own (after #25, which has merged) |

Not in PR B: anything from PR A (#18, #20, #21, #5's rotation rule; merged in #26, 0.5.0); a line in a repo's
`CONTRIBUTING.md` naming its release tracker (that repo's own change, see "Out of scope").

## Base and line references

The analysis cites `main` at `5770da8` (0.3.0). Since then #25 (`15803d7`, 0.4.0) rewrote the release-PR bullet and
#26 (`1dced74`, 0.5.0) added the "never waited on" bullet, which moved it. Every reference below is re-checked against
`1dced74`:

| What | At `5770da8` (analysis) | At `1dced74` (this spec) | Changed since? |
|---|---|---|---|
| `pr-intake` flow, row 15 (release PR) | `:36` | `:36` | no |
| `pr-intake` "What counts as the owner's word" | `:42` | `:42` | no |
| `pr-intake` readiness | `:69` | `:69` | yes (#25: bot-PR clause) |
| `pr-intake` "Before every merge" | `:74` | `:81` | moved by #26 |
| `pr-intake` release PRs | `:75` | `:83` | rewritten by #25 (gate status after the bot-PR check), moved by #26 |
| `pr-intake` bot-PR rule and check | — | `:84–88` | added by #25 |
| `pr-intake` "Rotating the session" (a release's "merge it" posted before ending) | — | `:115` | added by #26 |
| README roles paragraph | `:11` | `:11` | yes (#26) |
| README "Settings", auto mode | — | `:57`, `:62` | added by #26 |

The text of #25's bot-PR clauses and of #26's bullets stays as it is, except the pointers C2 adds to `:115` and `:117` (Q5). Version: **0.6.0** (next free minor after
0.5.0; no open PR bumps `pr-workflow` at the time of writing; if one bumps it first, the next free minor).

## Changes

The quoted text is the target wording; the implementation may fix grammar and line wrapping, not meaning. Text
marked `[Qn]` is that question's proposed answer, written out in full; if the owner picks the alternative, that text
becomes the alternative (except Q6, whose alternative means a rewritten spec, see Q6).

### C1 — `pr-intake`: the release-hold check (decisions 13–16)

In "Ready, approval and merge", keep the release-PR bullet (`:83`) as it is (apart from C2's edit) and add, right
after it, a new bullet. Every proposed answer is written out here; a `[Qn]` marker only labels the sentence that
carries Qn's answer.

> **A release's holds** are recorded in **one tracking issue per release** (the tracker): its native "blocked by"
> links are holds that clear when the linked issue closes, and its checklist holds the rest, each item stating what
> clears it (for example "reviewed and ready, not merged"). The coordinating side (the owner, or a session acting for
> them) creates the tracker, decides every hold, and closes the tracker after the release; closing it isn't a way to
> clear holds.
> - **The link** [Q1]: the tracker is linked by a comment on the release PR, posted under the owner's account, that
>   links an issue in an intake repo as the release's tracker (for example "what this release is held for is tracked
>   in #NNN"). Comments from other accounts don't count. If more than one tracker is linked that way, read all of
>   them; every hold in each must clear. The tracker's state (open or closed) doesn't change the check, and a later
>   comment doesn't withdraw a link: holds change in the tracker. The link is per PR: when release-please replaces the
>   release PR, the coordinating side links the tracker again.
> - **Comparing before "merge it"** [Q6]: before saying "merge it", the coordinating side compares the holds the
>   intake's latest report lists with the ones it decided; if one is missing (a body edit can be lost to a concurrent
>   one), it adds it again, then says "merge it" (the check sees the re-added hold) or asks the intake for a fresh
>   report.
> - **When the intake checks:** before every report that the release PR is ready (a release proposal or a status
>   block included; a status block may repeat the result of a check made in the same wake, with its time), and again
>   on the owner's "merge it", before approving and merging.
> - **The check:** list the tracker's "blocked by" links (they can point to other repos):
>
>   `gh api graphql -f query='query($o:String!,$r:String!,$n:Int!){repository(owner:$o,name:$r){issue(number:$n){blockedBy(first:100){pageInfo{hasNextPage} nodes{number state stateReason repository{nameWithOwner}}}}}}' -F o=<owner> -F r=<repo> -F n=<tracker>`
>
>   Every linked issue must be closed; if `hasNextPage` is true, the check hasn't passed. Any close clears its hold,
>   but the report names each one whose `stateReason` isn't `COMPLETED` (`NOT_PLANNED`, `DUPLICATE`) [Q3]. Every
>   checklist item's stated condition must be met: judge every item at every check, ticked or not; a tick is a
>   record, not a clearance, and a ticked item whose condition no longer holds is an open hold, reported with why
>   [Q2]. Judge from GitHub (the PRs, issues, statuses and releases an item names), never from session memory or
>   decision logs. If the tracker can't be read (an API error, a link that doesn't resolve), the check hasn't
>   passed: say so, as for an open hold.
> - **Ticking:** only in the check before a ready report: when an unticked item's condition is met, tick it in the
>   tracker's body and add a one-line note of the evidence on the item's own line (a link, a head SHA, a status).
>   Read the body right before the edit and change only that item's line. The check on "merge it", and its rerun
>   below, only read; they never edit the tracker [Q6]. If the environment refuses the edit (see the plugin README,
>   "Settings"), don't try another way: set `needs-owner` naming it; the check's result is the same either way. The
>   intake never adds, removes or rewrites a hold, never unticks an item, and never closes or reopens the tracker.
> - **The report:** when a tracker is linked, every report names it and lists each hold, cleared, overridden or open, as read
>   after the intake's own edits [Q6]; with every hold cleared, the ready report says "no open holds"; with no
>   tracker linked, it says "no holds recorded", which is not a blocker; with an open hold, it says "held for …"
>   naming each open hold, not "ready".
> - **"merge it" with an open hold:** don't approve or merge. Comment on the release PR naming each open hold, set
>   `needs-owner`, and wait. A "merge it" for that PR that **names an open hold** (the hold's issue, by number or
>   link; for a checklist item, the issue or PR the item names, or the item's words quoted) overrides that hold
>   only; a plain "merge it", repeated or not, overrides none. An overridden hold stays unticked, and reports name it as
>   overridden by the owner, not as open. An override belongs to its "merge it": it holds at the head that "merge
>   it" was given at, overrides from several "merge it"s at the same head add up, and a new head ends them. **The
>   hold check passes** when the tracker was read in full (above) and every hold is cleared or overridden this way;
>   any other open hold keeps the merge back.
> - **Rerun** [Q4]: while a release PR waits on a hold, run the check again on every wake and every exit-3 sweep
>   (`pr-watch` sees no tracker edit or closing issue). The stopped "merge it" stands once the check passes (every
>   hold cleared or overridden, holds added after the stop included), as long as the release PR's head is still the
>   one the "merge it" was given at; then merge as the release-PR bullet says and remove `needs-owner`. A new head
>   needs a new "merge it".
> - **A "merge it" posted for the owner** [Q5] (when a session rotates or after a compaction, "Watching") quotes the
>   owner's words verbatim, in quotation marks, and names the release PR's head when they were said, where it is
>   known. In such a post a hold counts as named only inside the quotation; the owner's own comments need no
>   quotation marks. A posted "merge it" with no head named authorises no release merge, now or on a rerun: ask for a
>   new one on the PR, with `needs-owner`.
> - **The merge comment** on a release PR names each hold overridden by the owner, and each checklist item that was
>   cleared but isn't ticked (it cleared after the last ready-report check), with its evidence [Q6].

### C2 — `pr-intake`: readiness, flow table and release bullet point to it (decisions 14, 16)

Consistency edits only, so the other rules don't read as if a release PR can be ready or merged without the check:

- **Readiness** (`:69`): after "the required approval is in." add
  > For a release PR, the hold check (below) passes at the last check (every hold cleared, or overridden by a
  > "merge it" that names it).
  The bot-PR clause #25 added stays word for word.
- **Flow table, row 15** (`:36`): "owner says "merge it"; intake checks the release's holds, approves and merges".
- **"Rotating the session"** (`:115`): after "(for example a release's "merge it")" add "(quoted as "Ready, approval
  and merge" says for release holds)". Nothing else in `:115` changes. [Q5]
- **Compaction** (`:117`): after "on that item, as above" add the same pointer.
  Nothing else in `:117` changes. [Q5]
- **Release-PR bullet** (`:83`): "Only on the owner's explicit **"merge it"** for that PR, **and once the hold check
  (below) passes** (every hold cleared, or overridden by a "merge it" that names it), approve and merge it pinned to the checked head; …". The rest of the bullet (the gate status after
  the bot-PR check, never under the standing merge) is unchanged.

### C3 — README: the owner's side of the convention (decision 13)

In the README roles paragraph (`:11`), extend "and says "merge it" for release PRs" to:

> and says "merge it" for release PRs, recording what a release is held for in one tracking issue linked from the
> release PR (the intake checks it before reporting the release ready and before merging and lists the holds it read; compare
> that list with the holds you decided before saying "merge it"; see `pr-intake`)

This restates C1 for the people who have to create the tracker; it adds no rule.

In the README's "Settings" paragraph on auto mode (`:57`), "two of the intake's steps" becomes three, adding:
editing a release tracker's body to tick a cleared hold (`gh issue edit <n> -R <owner/repo> --body-file <file>`, in
the intake repo the tracker is in). The `autoMode.allow` choice (`:59`) is scoped to the intake repos and to CodeRabbit's
reviews and threads **and the release trackers' bodies**; the `CLAUDE.md` choice (`:58`) names the tracker edit too.
The refusal sentence (`:62`) covers it unchanged.

### C4 — version 0.6.0 and changelog

- `plugins/pr-workflow/.claude-plugin/plugin.json` and `.claude-plugin/marketplace.json`: `0.5.0` → `0.6.0`.
- `CHANGELOG.md`, `pr-workflow` section: `### 0.6.0 — <merge date> — release PR holds`, with an **Added to
  `pr-intake`** bullet (the tracker convention, when the intake checks, ticking with evidence, "held for …" / "no open
  holds" / "no holds recorded", the hold list in every report, comparing it before "merge it", the read-only check on "merge it", the merge comment naming cleared
  unticked items, the named-hold override, the rerun
  after a stopped "merge it", a posted "merge it"
  quoted verbatim with its head) and a **Changed** bullet (readiness, flow row 15, the
  release-PR bullet, the rotation and compaction rules' pointers for a posted "merge it", the README's roles and "Settings") (#19).
- Minor bump: a new behaviour, nothing removed. Commit message starts with `pr-workflow 0.6.0 — `.

## Docs kept in sync

C2 and C3 are the doc-sync edits: each restates C1 where a reader would otherwise miss it. `pr-author` needs no
change (the author never handles release PRs). No other file in this repo describes release PRs.

## Questions for the owner (gaps, each with a proposed answer)

**Q1 — How the intake finds the tracker from the release PR.** The decision says "linked from the release PR"; it
doesn't say which link counts. release-please rewrites the PR's body, and GitHub's native "blocked by" links are
between issues, so a comment is the only stable link.
*Proposed:* a comment on the release PR, **posted under the owner's account** (the account every agent of the owner
posts under), that links an issue in the same repo or another intake repo as the release's tracker (the form of
consigliere#320's link on #312: "what this release is held for is tracked in #NNN"). Comments from other accounts
don't count. If more than one tracker is linked that way, the intake reads all of them, and every hold in each must
clear. The tracker's state (open or closed) doesn't change the check, and a link isn't withdrawn by a later comment: holds
change in the tracker, by the coordinating side. The link is per PR: if release-please replaces the release PR, the
coordinating side links the tracker again; until then the report says "no holds recorded", which isn't a blocker
(decision 16), so a replaced PR's holds go unchecked: an accepted risk of decision 16. It is C1's "The link" bullet.
*Alternative:* any issue that says "Blocks #<release PR>" in its body; text in a body is easier to get wrong than
one comment.

**Q2 — A ticked item whose condition no longer holds.** A tick can go stale (a "reviewed and ready" PR gets new
commits after the tick), and anyone who can edit the tracker's body can tick an item.
*Proposed:* the intake judges **every** item at every check, ticked or not; a tick is a record, not a clearance. A
ticked item whose condition no longer holds is an open hold (the report names why); the intake doesn't untick it.
It is in C1's "The check" bullet.
*Alternative:* a ticked item counts as cleared and isn't rechecked (fewer reads, but the second check then can't catch
drift on ticked items).

**Q3 — A "blocked by" issue closed as not planned.** GitHub treats any closed issue as no longer blocking; an issue
closed as "not planned" means the held-for change was dropped, not delivered.
*Proposed:* any closed "blocked by" issue clears its hold (closing it is the coordinating side's decision), but the
report names each one whose `stateReason` isn't `COMPLETED` (`NOT_PLANNED`, `DUPLICATE`). It is in C1's "The check"
bullet.
*Alternative:* a "not planned" close is an open hold until the owner names it.

**Q4 — What reruns the check after a stopped "merge it", and does that "merge it" still stand.** `pr-watch`
watches PRs only, so a blocked-by issue closing (often in another repo) or a tracker edit wakes nothing; and the
decisions don't say whether a "merge it" stopped by a hold authorises the merge once the hold clears.
*Proposed:* while a release PR waits on a hold (`needs-owner` for it), the intake runs the check again on every wake
and every exit-3 sweep. The stopped "merge it" **stands** once the check passes (every hold cleared or overridden,
including holds added after the stop), as long as the release PR's head is still the one the "merge it" was given at
(for a "merge it" posted for the owner, the head its comment names, Q5); the intake then merges as C2 says, names the
cleared holds in its merge comment (with their evidence, C1's merge-comment bullet) and removes `needs-owner`. A new head (release-please added commits) needs a new
"merge it". It is C1's "Rerun" bullet.
*Alternative:* the stopped "merge it" lapses; once the holds clear, the intake reports the PR ready and the owner says
"merge it" again.

**Q5 — A "merge it" posted for the owner by another session.** A rotating intake posts an owner's in-session "merge
it" (`:115`), but that rule doesn't require the owner's exact words, so a paraphrase could drop a hold's name (safe)
or add one (an override the owner never gave).
*Proposed:* the obligation is on the poster: a session that posts a release's "merge it" for the owner, when it
rotates (`:115`) or after a compaction (`:117`), quotes the owner's words verbatim, in quotation marks, and names the
release PR's head when they were said, where it is known. In such a post a hold counts as named only inside the
quotation; the owner's own comments need no quotation marks. A posted "merge it" with no head named authorises no
release merge (a new head needs a new "merge it", Q4, and an unknown head can't be checked); the intake asks for a new
one with `needs-owner`. All of this is C1's "posted for the owner" bullet; `:115` and `:117` get a pointer to it (C2).
It adds a duty for the posting session beyond decision 15, which is why it is a question.
*Alternative:* treat a posted "merge it" like any other owner's statement (`:42`).

**Q6 — A hold lost to a concurrent edit.** GitHub has no conditional write for an issue body, so an edit someone
makes in the seconds between the intake's read and its write is lost. The intake narrows the window (it reads right
before the edit and changes only the item's line) but can't close it by itself; an edit-history check was tried and dropped,
because the history GitHub returns doesn't reliably match `lastEditedAt` (checked on consigliere issues on
2026-11-30). A lost tick is harmless (every item is judged at every check, Q2); a **checklist hold added in that
window is lost, and the release can merge past it**, against decision 14's "an open hold stops the merge".
*Proposed:* close the window instead of accepting it. (1) The check on "merge it" only reads: it never edits the
tracker, so nothing can be lost between the last report and the merge. (2) The ready report lists every hold as read
**after** the intake's own edits, so a hold its edit overwrote is missing from the list. (3) C1's "Comparing before
"merge it"" bullet has the coordinating side compare that list with the holds it decided before saying "merge it", and on a
missing one add it again, then say "merge it" (the read-only check sees the re-added hold) or ask the intake for a
fresh report; C3's README sentence says so for the owner. Native "blocked
by" links (decision 13's holds that clear when an issue closes) aren't in the body and can't be lost this way. What
stays open: a coordinating side that says "merge it" without comparing. A narrowing of decision 14 to agree knowingly:
an item that clears after the last ready-report check (including while a hold stops a "merge it") isn't ticked, since
the check on "merge it" and its rerun only read; every release merge comment names such items with their evidence
instead (C1's merge-comment bullet).
*Alternative:* the intake never edits the body; it records cleared items with their evidence in a comment on the
tracker instead (no lost edits, but the decision's "ticks" become comments). It reaches C1, C3, C4, Q4 and the acceptance criteria, so
**if the owner picks it, this spec is rewritten for it and agreed again**; its text isn't swapped in place.

## Calls within the agreement (listed again in the PR description)

- An override belongs to its "merge it": it holds at that "merge it"'s head, overrides at the same head add up, and a
  new head ends them (as Q4 ties a stopped "merge it" to its head).

- A status block may repeat the result of a hold check made in the same wake, with its time, rather than run a new
  check for every message (decision 14 says "before every ready report"; checks within one wake read the same state).

- C1 goes in a new bullet after the release-PR bullet, not inside it, so #25's text stays untouched (the analysis
  placed it "beside the bot-PR check, in the same bullet"; a separate bullet keeps both readable).
- The evidence goes in the tracker's body, on the ticked item, rather than in a separate comment: the tick and its
  evidence are read together.
- A tracker that can't be read, or whose blocked-by list has another page, fails the check (as an open hold),
  rather than counting as "no tracker" (as the bot-PR check never reads missing output as a pass).
- An overridden hold stays unticked; the merge comment names it as overridden by the owner.
- A refused tracker edit goes to the owner (`needs-owner`); the check's result doesn't depend on the tick being
  written.

## Acceptance criteria

1. `pr-intake` has the release-holds bullet (C1) with: the tracker convention (native links plus a checklist whose
   items state what clears them), who creates, decides and closes it, when the intake checks (every ready report and
   on "merge it"), the check (blocked-by closed, items judged from GitHub per the agreed Q2, cleared items ticked with
   evidence on their line, only that line changed, read right before the edit, a refused edit to the owner), a
   "merge it" posted for the owner (per the agreed Q5),
   the intake never adding, removing or rewriting a hold, unticking an item or closing the tracker, the rerun and
   the standing "merge it" (per the agreed Q4), the hold list in each report (read after the intake's edits), the coordinating side comparing it before
   "merge it", the read-only check on "merge it" and the merge
   comment naming cleared unticked items with evidence (per the agreed Q6), the three reports ("no open holds",
   "no holds recorded", "held for …"), an unreadable tracker failing the check, and the named-hold override.
2. Answers to Q1–Q6 are in the text as agreed, and no `[Q…]` marker is left.
3. Readiness, flow row 15 and the release-PR bullet point to the hold check (C2); `:115` and `:117` get only C2's pointers
   (per the agreed Q5); otherwise #25's bot-PR clauses and #26's bullets are unchanged word for word.
4. The README roles paragraph names the tracker for the owner, and "Settings" lists the tracker edit (C3).
5. Version `0.6.0` in `plugin.json` and `marketplace.json`, and a `0.6.0` CHANGELOG heading (the repo's three places), CHANGELOG entry present (C4).
6. `bash plugins/pr-workflow/tests/test-hooks.sh` and `test-pr-watch.sh` pass (no script changes; run to prove
   nothing broke).
7. No private content (workspace names, people, private decision numbers) in the diff, the commits or the PR.
8. The PR says `Fixes #19`.

## Out of scope

- A line in consigliere's (or any repo's) `CONTRIBUTING.md` naming the release tracker: that repo's own change.
- A relayed "merge it" from another session (#24) and the orchestrator role (#17): the existing "What counts as the
  owner's word" rule covers a posted "merge it"; C1 adds only that it must name an open hold to override it and, per
  Q5, how a posted one quotes the owner.
- Holds as labels or milestones (the analysis's alternative, not chosen).

## Review

**Review 1** — `spec-pr-b.md` @ content hash `72ff797` (commit `be9885a`) · 2026-11-30
- Reviewers: doc-reviewer (builder check, claim check, missed option, hidden constraints, fidelity, governing rules)
- Findings: 0 blocker, 6 should-fix, 3 nit → fixed: nothing reran the check after a stopped "merge it" (Q4); ticks
  trusted without a recheck (Q2's answer reversed: every item judged every check); a refused tracker edit (C1, C3
  "Settings"); the body-edit race (re-read after the edit); a reposted "merge it" adding a hold's name (Q5);
  `DUPLICATE` closes (Q3); nits: `hasNextPage` fails the check, the overridden-hold and edit-race calls listed, a
  replaced release PR (Q1); rejected: none; dropped in validation: none
- Builder questions: 5 → answered in the text: 5 (status blocks reuse a check from the same wake; what "naming" a hold
  means; evidence on the item's line; a link isn't withdrawn by a later comment; the rerun trigger)
- Verified true: every line reference against `1dced74`; C1–C3 against decisions 13–16 and 18; #320's blocked-by
  links and unticked item; #312's link comment; versioning rules; no private content
- Not verified: whether GitHub keeps `Issue.stateReason` long term (returned on 2026-11-30)

**Review 2** — @ `e9cc9b1` (commit `8536b76`, delta from `72ff797`) · 2026-11-30
- Findings: 0 blocker, 4 should-fix, 3 nit → fixed: the race check reads `lastEditedAt` and `userContentEdits` (both
  checked on consigliere#320); README "Settings" choices scoped to the trackers; Q5 puts the verbatim quote on the
  poster and Out of scope says so; `[Qn]` text and AC1 follow the agreed answers; nits: Q4 "once the check passes",
  the posted head, Q1's replaced PR stated as an accepted risk of decision 16; rejected: none; dropped: none
- Builder questions: 1 → answered (Q4 removes `needs-owner` on the merge)
- Regression check: round-1 findings 1, 2, 5–8 resolved; 3, 4 and 9 completed in this round

**Review 3** — @ `7ef7dd5` (commit `e2cc298`, delta from `e9cc9b1`) · 2026-11-30
- Findings: 0 blocker, 2 should-fix, 1 nit → fixed: the edit-history check would fail on a first edit (creation entry;
  confirmed live) and `lastEditedAt` doesn't match the returned edits on three issues, so the check is dropped and the
  race stated as an accepted risk; Q5's `:115` pointer is now a C2 bullet with AC3 and C4 updated; nit: AC1 wording;
  rejected: none; dropped: none
- Builder questions: 1 (timestamp precision) → moot, the check is dropped
- Regression check: round-2 findings resolved; finding 1 replaced by the accepted-risk call

**Review 4** — @ `91a8c81` (commit `4df7049`, delta from `7ef7dd5`) · 2026-11-30
- Findings: 0 blocker, 2 should-fix, 1 nit → fixed: a "merge it" posted after a compaction covered too (pointer at
  `:117`; no head named → no standing "merge it"); the accepted race moved from the calls to Q6 for the owner; nit: C4
  lists the posted-"merge it" rule; rejected: none; dropped: none
- Builder questions: 2 → answered (quotation marks only in posted "merge it"s; compaction posts covered)
- Regression check: round-3 findings resolved

**Review 5** — @ `1399615` (commit `5ef7148`, delta from `91a8c81`) · 2026-11-30
- Findings: 0 blocker, 3 should-fix, 1 nit → fixed: Q6's read-back now happens before "merge it", against the hold
  list every report carries; Q6's alternative lists the text it changes; Q5's proposal matches C1; nit: `:117`
  pointer placement; rejected: none; dropped: none
- Builder questions: 1 → answered in Q5/C1 (a posted "merge it" with no head named authorises no release merge)
- Regression check: round-4 findings resolved

**Review 6** — @ `77e7e97` (commit `533306b`, delta from `1399615`) · 2026-11-30
- Findings: 0 blocker, 2 should-fix, 1 nit → fixed: Q6 now closes the window (the "merge it" check only reads; the
  report lists holds read after the intake's edits; on a mismatch the coordinating side re-adds and waits; README tells
  the owner); the extra native-link placement duty removed; nit: alternative says what stays, "when a tracker is
  linked", C4 and AC1 list the hold list; rejected: none; dropped: none
- Builder questions: 1 → answered (Q6's alternative keeps the hold list, drops the compare step)
- Regression check: round-5 findings resolved

**Review 7** — @ `013f472` (commit `77b51c6`, delta from `77e7e97`) · 2026-11-30
- Findings: 0 blocker, 1 should-fix, 1 nit → fixed: "wait for the next report" had no trigger (now: say "merge it",
  which the read-only check covers, or ask for a fresh report); nit: Q6 names the untickable items during a stopped
  wait as a narrowing of decision 14; rejected: none; dropped: none
- Regression check: round-6 findings resolved; the lost-hold window confirmed closed

**Review 8** — @ `58fb635` (commit `44c18cb`, delta from `013f472`) · 2026-11-30
- Findings: 0 blocker, 1 should-fix, 1 nit → fixed: the narrowing covers every item cleared after the last
  ready-report check, and every release merge comment names them with evidence (new C1 bullet); nit: Q4's merge
  comment carries the evidence; rejected: none; dropped: none
- Regression check: round-7 findings resolved

**Review 9** — @ `9105aa8` (commit `4dfde31`, delta from `58fb635`) · 2026-11-30
- Findings: 0 blocker, 1 should-fix, 2 nit → fixed: Q6's alternative says the merge-comment bullet is dropped; nits:
  "checklist item" scope, AC1 and C4 list the bullet; rejected: none; dropped: none
- Regression check: round-8 findings resolved

**Review 10** — @ `82e487f` (commit `1250ec6`, delta from `9105aa8`) · 2026-11-30
- Findings: 0 blocker, 1 should-fix → fixed: Q6's alternative now drops every reference to its dropped parts by one
  rule (Q4, AC1, C4 included) instead of a list; rejected: none; dropped: none
- Regression check: round-9 findings resolved

**Review 11** — @ `149729f` (commit `9f89e38`, delta from `82e487f`) · 2026-11-30
- Findings: 0 blocker, 1 should-fix, 1 nit → fixed: Q6's alternative reaches too much text for an in-place swap, so
  choosing it now means a rewritten spec and a new agreement (the enumerations are gone); the nit (Q4's clause under
  the alternative) is covered by the same rule; rejected: none; dropped: none
- Regression check: round-10 finding resolved

**Review 12** — full read @ `6d3c38c` (commit `86885ba`) · 2026-11-30
- Findings: 0 blocker, 2 should-fix, 3 nit → fixed: C1 rewritten with every proposed answer written out once and the
  markers only as labels (Q1 "The link", Q4 "Rerun", Q2/Q3 in "The check"); C2's release-PR bullet allows the named
  override; nits: the status-block reuse listed as a call, tracker edit scoped to intake repos, the query on its own
  line; rejected: none; dropped: none
- Builder questions: 3 → answered in C1 (placement; override; a stale tick reported as open with why)
- Verified true: every line ref against `1dced74`; decisions 13–16, 18; #320/#312 facts; no private content

**Review 13** — full read @ `33d7f14` (commit `9fb6695`) · 2026-11-30
- Findings: 0 blocker, 1 should-fix, 2 nit → fixed: "the hold check passes" defined once in C1 (every hold cleared or
  overridden by a "merge it" naming it), used by C2's readiness and release-PR edits, so a partial override doesn't
  merge; nits: AC1 and C4 list the compare step; AC5 names the three places; rejected: none; dropped: none
- Builder questions: 2 → answered by the definition
- Regression check: round-12 finding 1 resolved; finding 2's regression fixed here

**Review 14** — @ `114b3fd` (commit `eff331e`, delta from `33d7f14`) · 2026-11-30
- Findings: 0 blocker, 1 should-fix, 1 nit → fixed: a passing check needs the tracker read in full; an overridden
  hold is reported as overridden, not open; rejected: none; dropped: none
- Builder questions: 1 → my call within decision 15: an override is tied to its "merge it"'s head, overrides at the
  same head add up, a new head ends them
- Regression check: round-13 findings resolved

**Review 15** — @ `7b950c8` (commit `e004f75`, delta from `114b3fd`) · 2026-11-30 — **clean**
- Findings: 0 blocker, 0 should-fix, 1 nit → fixed ("cleared, overridden or open" in the report bullet; wording only,
  not re-reviewed)
- Regression check: round-14 findings resolved; the head-tied override is consistent with Rerun and decision 15

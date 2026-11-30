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
| 14 | The intake checks **before every "ready" report and again before merging on "merge it"**; it judges each item from GitHub and ticks cleared items with the evidence (amended by Q6, below); it **never adds or removes holds**; the coordinating side closes the tracker after the release; an open hold stops the merge and goes to the owner with `needs-owner` |
| 15 | A "merge it" **overrides an open hold only when it names the hold**; a plain repeat doesn't |
| 16 | **No tracker**: the ready report says "no holds recorded"; not a blocker |
| 18 | PR B on its own (after #25, which has merged) |
| Q6 (2026-11-30) | Decision 14 amended: the intake **records each cleared item's evidence in a comment on the tracker**, never ticking or editing its body; the checklist is edited only by the coordinating side |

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
| `pr-intake` compaction (owner's words quoted verbatim) | — | `:117` | added by #26 |
| README roles paragraph | `:11` | `:11` | yes (#26) |

The text of #25's bot-PR clauses and of #26's bullets stays as it is, except the pointers C2 adds to `:115` and
`:117` (Q5). Version: **0.6.0** (next free minor after
0.5.0; no open PR bumps `pr-workflow` at the time of writing; if one bumps it first, the next free minor).

## Changes

The quoted text is the target wording; the implementation may fix grammar and line wrapping, not meaning. The
owner answered Q1–Q6 on #19 (Q1–Q5 as proposed, Q6 the alternative); every answer is written out in C1–C3, and a
`[Qn]` marker only labels the sentence that carries Qn's answer (the markers don't go into the skill).

### C1 — `pr-intake`: the release-hold check (decisions 13–16)

In "Ready, approval and merge", keep the release-PR bullet (`:83`) as it is (apart from C2's edit) and add, right
after it, a new bullet:

> **A release's holds** are recorded in **one tracking issue per release** (the tracker): its native "blocked by"
> links are holds that clear when the linked issue closes, and its checklist holds the rest, each item stating what
> clears it (for example "reviewed and ready, not merged"). The coordinating side (the owner, or a session acting for
> them) creates the tracker, decides every hold, edits its checklist, and closes the tracker after the release;
> closing it isn't a way to clear holds.
> - **The link** [Q1]: the tracker is linked by a comment on the release PR, posted under the owner's account, that
>   links an issue in an intake repo as the release's tracker (for example "what this release is held for is tracked
>   in #NNN"). Comments from other accounts don't count. If more than one tracker is linked that way, read all of
>   them; every hold in each must clear. The tracker's state (open or closed) doesn't change the check, and a later
>   comment doesn't withdraw a link: holds change in the tracker. The link is per PR: when release-please replaces the
>   release PR, the coordinating side links the tracker again.
> - **When the intake checks:** before every report that the release PR is ready (a release proposal or a status
>   block included; a status block may repeat the result of a check made in the same wake, with its time), and again
>   on the owner's "merge it", before approving and merging.
> - **The check:** list the tracker's "blocked by" links (they can point to other repos):
>
>   `gh api graphql -f query='query($o:String!,$r:String!,$n:Int!){repository(owner:$o,name:$r){issue(number:$n){blockedBy(first:100){pageInfo{hasNextPage} nodes{number state stateReason repository{nameWithOwner}}}}}}' -F o=<owner> -F r=<repo> -F n=<tracker>`
>
>   Every linked issue must be closed; if `hasNextPage` is true, the check hasn't passed. Any close clears its hold,
>   but the report names each one whose `stateReason` isn't `COMPLETED` (`NOT_PLANNED`, `DUPLICATE`) [Q3]. Every
>   checklist item's stated condition must be met: judge every item at every check, ticked or not; a tick is the
>   coordinating side's record, not a clearance, and a ticked item whose condition no longer holds is an open hold,
>   reported with why [Q2]. Judge from GitHub (the PRs, issues, statuses and releases an item names), never from
>   session memory or decision logs. If the tracker can't be read (an API error, a link that doesn't resolve), the
>   check hasn't passed: say so, as for an open hold.
> - **Recording the evidence** [Q6]: the intake **never edits the tracker's body** (no ticks, no notes). When a
>   check finds checklist items cleared that aren't yet recorded as cleared, or items recorded as cleared that no
>   longer hold, it posts one comment on the tracker that starts with the line `Hold evidence (intake):` and lists
>   each of them, quoted, with its evidence (a link, a head SHA, a status) or why it no longer holds. An item's
>   recorded state is what the latest comment in that form that names it says; an item no such comment names (a
>   reworded item included) isn't recorded. Native "blocked by" links get no such
>   comment: their closed state is the evidence. These comments are records, not clearances: every check judges every
>   item again. The intake never adds, removes or rewrites a hold, and never closes or reopens the tracker.
> - **The report:** when a tracker is linked, every report names it and lists each hold, cleared, overridden or
>   open; with every hold cleared, the ready report says "no open holds"; with no tracker linked, it says "no holds
>   recorded", which is not a blocker; with an open hold, it says "held for …" naming each open hold, not "ready".
> - **"merge it" with an open hold:** don't approve or merge. Comment on the release PR naming each open hold, set
>   `needs-owner`, and wait. A "merge it" for that PR that **names an open hold** (the hold's issue, by number or
>   link; for a checklist item, the issue or PR the item names, or the item's words quoted) overrides that hold
>   only; a plain "merge it", repeated or not, overrides none. Reports name an overridden hold as overridden by the
>   owner, not as open. An override belongs to its "merge it": it holds at the head that "merge it" was given at,
>   overrides from several "merge it"s at the same head add up, and a new head ends them. **The hold check passes**
>   when the tracker was read in full (above) and every hold is cleared or overridden this way; any other open hold
>   keeps the merge back.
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
> - **The merge comment** on a release PR names each hold the owner overrode.

### C2 — `pr-intake`: readiness, flow table and release bullet point to it (decisions 14, 16)

Consistency edits only, so the other rules don't read as if a release PR can be ready or merged without the check:

- **Readiness** (`:69`): after "the required approval is in." add
  > For a release PR, the hold check (below) passes at the last check (every hold cleared, or overridden by a
  > "merge it" that names it).
  The bot-PR clause #25 added stays word for word.
- **Flow table, row 15** (`:36`): "owner says "merge it"; intake checks the release's holds, approves and merges".
- **"Rotating the session"** (`:115`): after "(for example a release's "merge it")" add "(quoted as "Ready, approval
  and merge" says for release holds)". Nothing else in `:115` changes. [Q5]
- **Compaction** (`:117`): after "on that item, as above" add the same pointer. Nothing else in `:117` changes. [Q5]
- **Release-PR bullet** (`:83`): "Only on the owner's explicit **"merge it"** for that PR, **and once the hold check
  (below) passes** (every hold cleared, or overridden by a "merge it" that names it), approve and merge it pinned to
  the checked head; …". The rest of the bullet (the gate status after the bot-PR check, never under the standing
  merge) is unchanged.

### C3 — README: the owner's side of the convention (decision 13)

In the README roles paragraph (`:11`), extend "and says "merge it" for release PRs" to:

> and says "merge it" for release PRs, recording what a release is held for in one tracking issue linked from the
> release PR (the intake checks it before reporting the release ready and before merging, and records cleared items
> in comments on it; see `pr-intake`)

This restates C1 for the people who create the tracker; it adds no rule. The README's "Settings" section needs no
change: the intake writes only comments on the tracker, as it does on any issue.

### C4 — version 0.6.0 and changelog

- `plugins/pr-workflow/.claude-plugin/plugin.json` and `.claude-plugin/marketplace.json`: `0.5.0` → `0.6.0`.
- `CHANGELOG.md`, `pr-workflow` section: `### 0.6.0 — <merge date> — release PR holds`, with an **Added to
  `pr-intake`** bullet (the tracker convention and its link, when the intake checks, every item judged at every
  check, evidence recorded in comments on the tracker (never body edits), "held for …" / "no open holds" / "no holds
  recorded" with the hold list, the named-hold override tied to its head, the rerun after a stopped "merge it", a
  posted "merge it" quoted verbatim with its head) and a **Changed** bullet (readiness, flow row 15, the release-PR
  bullet, the rotation and compaction rules' pointers, the README's roles paragraph) (#19).
- Minor bump: a new behaviour, nothing removed. Commit message starts with `pr-workflow 0.6.0 — `.

## Docs kept in sync

C2 and C3 are the doc-sync edits: each restates C1 where a reader would otherwise miss it. `pr-author` needs no
change (the author never handles release PRs). No other file in this repo describes release PRs.

## Owner's answers to the questions

Posted on #19 (https://github.com/mnemcik/claude-marketplace/issues/19#issuecomment-7275644175) on the proposal at
`b09b01f`: **Q1–Q5 as proposed; Q6 the alternative**, which changes decision 14's "ticks cleared items with the
evidence" to "records each cleared item's evidence in a comment on the tracker"; the checklist is edited only by the
coordinating side.

**Q1 — How the intake finds the tracker.** release-please rewrites the PR's body and native "blocked by" links are
between issues, so a comment is the only stable link. *Answer:* C1's "The link" bullet. A replaced release PR's holds
go unchecked until the tracker is linked again (its report says "no holds recorded", decision 16).

**Q2 — A tick that goes stale.** *Answer:* every item is judged at every check, ticked or not; a tick (now only the
coordinating side's) is a record, not a clearance (C1's "The check").

**Q3 — A "blocked by" issue closed as not planned or duplicate.** *Answer:* any close clears its hold; the report
names each close whose `stateReason` isn't `COMPLETED` (C1's "The check").

**Q4 — What reruns the check after a stopped "merge it", and does it still stand.** `pr-watch` watches PRs only.
*Answer:* C1's "Rerun" bullet.

**Q5 — A "merge it" posted for the owner.** *Answer:* C1's "posted for the owner" bullet, with pointers at `:115` and
`:117` (C2). It adds a duty for the posting session beyond decision 15.

**Q6 — A hold lost to a concurrent edit of the tracker's body.** GitHub has no conditional write for an issue body, so
an intake that edited the body could overwrite a hold added at the same moment. *Answer (the alternative):* the intake
never edits the body; evidence goes in comments on the tracker (C1's "Recording the evidence"). The race is gone, so
the earlier proposal's read-only "merge it" check, its compare step and its merge-comment list of unticked items are
not part of this spec.

## Calls within the agreement (listed again in the PR description)

- C1 goes in a new bullet after the release-PR bullet, not inside it, so #25's text stays untouched (the analysis
  placed it "beside the bot-PR check, in the same bullet"; a separate bullet keeps both readable).
- At most one evidence comment per check, listing only changes (items newly cleared, or recorded as cleared and no
  longer holding), rather than a comment per item or a full list every check: the tracker's history stays short.
- The comment's fixed first line `Hold evidence (intake):` marks it as the intake's record, so a fresh session can
  rebuild what is recorded from GitHub (every agent posts under the owner's account); native links get no evidence
  comment.
- An override belongs to its "merge it": it holds at that "merge it"'s head, overrides at the same head add up, and a
  new head ends them (as Q4 ties a stopped "merge it" to its head); the merge comment names the overridden holds.
- A status block may repeat the result of a hold check made in the same wake, with its time, rather than run a new
  check for every message (decision 14 says "before every ready report"; checks within one wake read the same state).
- A tracker that can't be read, or whose blocked-by list has another page, fails the check (as an open hold),
  rather than counting as "no tracker" (as the bot-PR check never reads missing output as a pass).

## Acceptance criteria

1. `pr-intake` has the release-holds bullet (C1) with: the tracker convention (native links plus a checklist whose
   items state what clears them), who creates, decides, edits and closes it; the link (Q1); when the intake checks
   (every ready report and on "merge it"); the check (blocked-by closed with non-`COMPLETED` closes named, every
   item judged from GitHub at every check, an unreadable tracker failing it); evidence recorded in comments on the
   tracker and never a body edit; the intake never adding, removing or rewriting a hold or closing the tracker; the
   three reports with the hold list; the named-hold override tied to its head and the definition of a passing
   check; the rerun and the standing "merge it" (Q4); a "merge it" posted for the owner (Q5); the merge comment naming
   overridden holds; and Amendment 1: any readable tracker counts, evidence comments only in the intake repos, an
   unreadable tracker a hold the owner can override by its link (A1); the `totalCount` / `null` / `hasNextPage`
   condition and the known limit (A2); the release "merge it" form, the in-session go and the `:42` pointer (A3);
   the head SHA in every hold report, posted on change, and a "merge it" tied to the latest report's head (A4); and
   Amendment 2: the line layout of a release "merge it" with `override:` lines and the block-quoted posted form (A5);
   how a hold is named in an `override:` line and what an issue line overrides (A6).
2. No `[Q…]` marker is in the skill or the README.
3. Readiness, flow row 15 and the release-PR bullet point to the hold check (C2); `:115` and `:117` get only C2's
   pointers; otherwise #25's bot-PR clauses and #26's bullets are unchanged word for word.
4. The README roles paragraph names the tracker for the owner (C3); "Settings" is unchanged.
5. Version `0.6.0` in `plugin.json` and `marketplace.json`, and a `0.6.0` CHANGELOG heading (the repo's three places)
   with its entry (C4).
6. `bash plugins/pr-workflow/tests/test-hooks.sh` and `test-pr-watch.sh` pass (no script changes; run to prove
   nothing broke).
7. No private content (workspace names, people, private decision numbers) in the diff, the commits or the PR.
8. The PR says `Fixes #19`.

## Out of scope

- A line in consigliere's (or any repo's) `CONTRIBUTING.md` naming the release tracker: that repo's own change.
- A relayed "merge it" from another session (#24) and the orchestrator role (#17): the existing "What counts as the
  owner's word" rule covers a posted "merge it"; C1 adds only that it must name an open hold to override it and, per
  Q5, how a posted one quotes the owner. Amendment 1's A3 narrows that rule for a release PR's "merge it" on GitHub
  (only the fixed form counts).
- Holds as labels or milestones (the analysis's alternative, not chosen).

## Amendment 1 (2026-11-30, from the maintainer's correctness review of #28; agreed on #19 at `8dff7d4`)

The maintainer's first correctness review of #28 (https://github.com/mnemcik/claude-marketplace/pull/28, head
`9e3ec69`) found three gaps in the agreed text and one wording gap. Each is a question for the owner with a proposed
answer. **What changes with the owner's agreement:** C1 ("The link", "The check", "Recording the evidence", "The
report", the "merge it" bullet with its pass definition), one new C2 pointer at `:42`, the
README roles paragraph (C3), the CHANGELOG entry (C4), AC1, and the second "Out of scope" bullet. Q1's agreed link
rule is unchanged except for A1's repo scope.

**A1 — A tracker outside the intake repos.** C1 counts only a link to "an issue in an intake repo", so a tracker in
another repo isn't linked at all, the report says "no holds recorded" (not a blocker), and a "merge it" merges past
its holds.
*Proposed:* in C1's "The link", "links an issue in an intake repo" becomes "links an issue"; the intake reads any
tracker it can read, wherever it is, and posts its `Hold evidence (intake):` comments only on a tracker in an intake
repo (elsewhere the report carries the evidence). A tracker it can't read fails the check (as C1 already says). Since
a link is never withdrawn, add: "an unreadable tracker is a hold of its own: the owner can override it by naming it
(its link) in a "merge it", like any other hold; this covers every way the check can't read it in full (an error, a
second page, a `null` node, a `totalCount` that doesn't match, A2)." With it, C1's "The check" says "If the tracker can't be read …, the check hasn't passed unless
the owner overrode it by name", and the pass definition becomes "when the tracker was read in full, or the owner
overrode it by name, and every hold is cleared or overridden this way".
*Alternative:* keep the intake-repo limit and have the report name any ignored link (no block).

**A2 — Blockers the check can't see.** If a "blocked by" issue sits where the token can't read it, GitHub may leave
it out of `nodes` without an error (not reproducible here). `blockedBy` has a `totalCount` (checked live on
2026-11-30: `totalCount: 3` with three nodes on consigliere#320).
*Proposed:* the query asks for `blockedBy(first:100){totalCount pageInfo{hasNextPage} nodes{…}}`, and in C1's "The
check" "if `hasNextPage` is true, the check hasn't passed" becomes "the check hasn't passed unless `hasNextPage` is
false, no node is `null`, and `totalCount` equals the number of nodes". Add: "If GitHub also leaves an unreadable
blocker out of `totalCount`, the check can't see it: a hold in a repo the intake can't read belongs in the
checklist."
*Alternative:* state only the known limit, without the comparison.

**A3 — An incidental comment read as the owner's "merge it".** Every session posts under the owner's account, so
"comments from other accounts don't count" doesn't separate a go from talk about one; the intake's own stop comment
names each open hold beside the words "merge it", and a fresh session rebuilding from GitHub could read it as a
"merge it" that names the hold. (A tracker link posted by any session can only add holds, so the link keeps Q1's free
form.)
*Proposed:* in C1, a new sentence in the "merge it" bullet: "For a release PR, a "merge it" read from GitHub counts
only in a comment
under the owner's account whose text starts with `merge it` (any case), or in the posted form (Q5) whose quotation
starts with `merge it`; the holds it names are named in that comment (in the posted form, inside the quotation). An
owner's comment that otherwise asks to merge gets a reply pointing to this form, with `needs-owner`. No session posts
a comment starting with `merge it` except in the posted form, and the intake's own comments on a release PR say
"waiting on the owner's go" rather than quoting or proposing a "merge it"." In C2, `:42` ("What counts as the owner's
word") gets a pointer: "(for a release PR's "merge it" on GitHub, only the form "Ready, approval and merge" gives)". A "merge it" the owner gives in
this session counts as before (`:42`), at the head the intake last reported to them in the session, and
likewise only while the PR's head is still that head (otherwise as in A4: a new report and `needs-owner`). A
posted copy of an in-session go (Q5) quotes the owner's words as they were; when they don't start with `merge it`,
the next session asks again (fails safe). Accepted
limit: the form tells a deliberate go from an incidental mention, not the owner from a session that breaks the rule.
*Alternative:* the reviewer's marker rule (any comment carrying an agent marker never counts), which needs every
agent comment to carry a marker first.

**A4 — Which head a "merge it" was given at.** The override and the rerun depend on it, and release-please pushes
release PRs; a pushed commit's push time isn't available (`PullRequestCommit.pushedDate` is empty, checked on
consigliere#312), so timeline order can't place an ordinary push.
*Proposed:* every hold report on a release PR (ready, "held for …", "no holds recorded") names the PR's head SHA,
and the intake posts one on the PR whenever the head or the hold result changes from its last posted report (or none has been posted yet) (a
status block or a rerun with the same result posts nothing). A "merge it" on GitHub is given at the head named in the intake's
latest such report posted before it (a posted "merge it" names its head, Q5); it counts only while the PR's head is
still that head. With no such report before it, or with a new head since (release-please pushed), the intake posts a
new hold report naming the current head, says that the "merge it" no longer counts, and sets `needs-owner`; that
report is the one the next "merge it" refers to. In C1, this goes in the "merge it" bullet and the report bullet.
*Alternative:* the owner names the head SHA in every release "merge it".

**Doc sync:** the README roles paragraph adds that a release go is a comment starting with `merge it`; the CHANGELOG
entry gains A1–A4; AC1 gains A1–A4; the second "Out of scope" bullet says that A3 narrows `:42` for a release
"merge it".

## Amendment 2 (2026-11-30, from the maintainer's second correctness review of #28; agreed on #19 at `2824d15`)

The maintainer's second correctness review of #28 (head `5abeedc`) found two more gaps in the agreed text. **What
changes with the owner's agreement:** C1's "Which "merge it" counts", "merge it with an open hold" and "A "merge it"
posted for the owner" bullets; the README roles paragraph (C3); the CHANGELOG entry; AC1.

**A5 — A conditional go overrides the hold it names.** A comment that starts with `merge it` and names an open hold
overrides it, so "merge it once #5 is closed" overrides #5 and the release merges before #5 closes; "merge it? not
yet" counts as a go.
*Proposed:* replace A3's "starts with `merge it`" with a fixed layout. A release "merge it" on GitHub is a comment
under the owner's account whose **first line** is `merge it` alone (any case, surrounding whitespace ignored,
optionally ending in `.` or `!`). Each hold it overrides goes on a **line of its own** below, as `override: <hold>`
(the hold named as A6 says; `override:` in any case). Blank lines, and whitespace around any line, are ignored;
nothing else may be in the comment (a signature or quoted email footer makes it no go, which fails safe); any other wording (a question, a condition, a
remark) counts as no go and gets the reply pointing to the form, with `needs-owner`. A posted "merge it" (Q5)
quotes the owner's comment as a Markdown block quote (each line prefixed `> `), and the same layout applies inside
it once the `> ` prefixes are removed (an empty `>` line is a blank line); the posted form's other lines (the head, *"Posted for the owner; said in session."*) stay outside the quote. So an
in-session go with overrides must also be given in this layout, or the next session asks again. An
`override:` line that matches no open hold overrides nothing; the go still stands.
*Alternative:* any wording counts as a go, but only an explicit `override:` line overrides a hold.

**A6 — A bare number is ambiguous across repos.** Since A1, trackers and blockers can be in any repo, so "#5" can mean
two issues.
*Proposed:* in an `override:` line, an issue (a native "blocked by" hold, an unreadable tracker, or the issue or PR a
checklist item names) in the release PR's own repo is named by `#N`, `owner/repo#N` or its URL; one anywhere else only
by `owner/repo#N` or its URL. A checklist item may also be named by its words, quoted in full; the quote runs to the
end of the line, so commas and "and" inside it don't matter. An issue line overrides the native "blocked by" hold on
that issue, an unreadable-tracker hold on that issue, and every checklist item that names only that issue; an item that names several issues is overridden only
by its quoted words.
*Alternative:* always require `owner/repo#N` or a URL.

**Doc sync:** the README roles paragraph says a release go is a comment whose first line is `merge it`, with one
`override:` line per overridden hold.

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

**Revision after the owner's answers** (2026-11-30, on `b09b01f`): Q1–Q5 as proposed, Q6 the alternative. C1
rewritten for evidence comments (no body edits: the ticking bullet, the compare step, the read-only rule and the
merge comment's unticked items are gone); C3's "Settings" addition dropped; C4, calls and acceptance criteria
rewritten; the questions section now records the answers.

**Review 16** — full read @ `b466ac1` (commit `5d42f52`) · 2026-11-30
- Findings: 0 blocker, 1 should-fix → fixed: a reversal alone triggers an evidence comment (C1 and the call agree);
  rejected: none; dropped: none
- Builder questions: 2 → my calls within the answer: a fixed first line marks the intake's evidence comments and
  "recorded" is the latest such comment's word on an item; native links get none
- Verified true: Q1–Q5 match the proposals the owner agreed; Q6's alternative implemented with nothing of the dropped
  proposal left; line refs; no private content

**Review 17** — @ `8e59af2` (commit `e27013b`, delta from `b466ac1`) · 2026-11-30
- Findings: 0 blocker, 1 should-fix, 1 nit → fixed: an item's recorded state is the latest evidence comment *that
  names it*; nit: a reworded item counts as not recorded; rejected: none; dropped: none
- Verified true: the lead line and native-link exemption are calls within the owner's Q6 answer

**Review 18** — @ `894e710` (commit `086a3d5`, delta from `8e59af2`) · 2026-11-30 — **clean**
- Findings: none
- Regression check: round-17 findings resolved

**Amendment 1 reviews** (2026-11-30): round 1 @ `ffc63ff` — 4 should-fix, 2 nits (fixed-form link failed open; an
unusable tracker blocked for good; A4 couldn't place a push; changes not listed; Q5's quotation; any agent can post a
go) → rewritten; round 2 @ `4229024` — 3 should-fix, 1 nit (in-session go dropped; A1 override couldn't pass; A4
needed posted reports; evidence bullet unlisted) → fixed; round 3 @ `abb8265` — 2 should-fix, 1 nit (in-session go
not tied to the head; a comment every hour; repost of an in-session go) → fixed; round 4 @ `5808791` — **clean** (1 nit: the first report; fixed, wording
only).

**Amendment 2 reviews** (2026-11-30): round 1 @ `5444d1a` — 5 should-fix, 1 nit (example broke the grammar; "merge it?"
a go; quoted items not tokenised; change list incomplete; a naming route dropped) → rewritten as a line layout; round
2 @ `845f2d5` — 1 should-fix, 1 nit (blank lines, whitespace, case; in-session overrides) → fixed; round 3 @
`04c7ea2` — 1 should-fix, 1 nit (an issue line and an unreadable tracker; the `> ` prefix) → fixed (one clause each,
not re-reviewed).

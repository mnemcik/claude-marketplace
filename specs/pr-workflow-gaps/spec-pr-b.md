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

The text of #25's bot-PR clauses and of #26's bullets stays as it is. Version: **0.6.0** (next free minor after
0.5.0; no open PR bumps `pr-workflow` at the time of writing; if one bumps it first, the next free minor).

## Changes

The quoted text is the target wording; the implementation may fix grammar and line wrapping, not meaning.

### C1 — `pr-intake`: the release-hold check (decisions 13–16)

In "Ready, approval and merge", keep the release-PR bullet (`:83`) as it is and add, right after it, a new bullet:

> **A release's holds** are recorded in **one tracking issue per release** (the tracker): its native "blocked by"
> links are holds that clear when the linked issue closes, and its checklist holds the rest, each item stating what
> clears it (for example "reviewed and ready, not merged"). The coordinating side (the owner, or a session acting for
> them) creates the tracker, links it from the release PR with a comment, decides every hold, and closes the tracker
> after the release; closing it isn't a way to clear holds. [Q1]
> - **When the intake checks:** before every report that the release PR is ready (a release proposal included), and
>   again on the owner's "merge it", before approving and merging.
> - **The check:** read the tracker [Q1]: every "blocked by" issue (`gh api graphql -f query='query($o:String!,$r:String!,$n:Int!){repository(owner:$o,name:$r){issue(number:$n){blockedBy(first:100){pageInfo{hasNextPage} nodes{number state stateReason repository{nameWithOwner}}}}}}' -F o=<owner> -F r=<repo> -F n=<tracker>`; the links can point to other repos) must be closed [Q3], and every
>   checklist item's stated condition must be met. Judge each unticked item's condition from GitHub (the PRs,
>   issues, statuses and releases it names), never from session memory or decision logs. When it is met, tick the item
>   in the tracker's body and add a one-line note of the evidence to that item (a link, a head SHA, a status), leaving
>   the rest of the body as it is (read the body again just before editing it). A ticked item counts as cleared [Q2].
>   The intake never adds, removes or rewrites a hold, and never closes or reopens the tracker. If the tracker can't
>   be read (an API error, a link that doesn't resolve), the check hasn't passed: say so, as for an open hold.
> - **The report:** with every hold cleared, the ready report names the tracker and says "no open holds"; with no
>   tracker linked, it says "no holds recorded", which is not a blocker; with an open hold, it says "held for …"
>   naming each open hold (issue or checklist item), not "ready".
> - **"merge it" with an open hold:** don't approve or merge. Comment on the release PR naming each open hold, set
>   `needs-owner`, and wait. A "merge it" for that PR that **names an open hold** (its issue, or its checklist item)
>   overrides that hold only; a plain "merge it", repeated or not, overrides none. Any hold still open and not named
>   keeps the merge back, as above. An overridden hold stays unticked; the merge comment names it as overridden by the
>   owner.

### C2 — `pr-intake`: readiness, flow table and release bullet point to it (decisions 14, 16)

Consistency edits only, so the other rules don't read as if a release PR can be ready or merged without the check:

- **Readiness** (`:69`): after "the required approval is in." add
  > For a release PR, the hold check (below) has passed at the last check, or the owner overrode every open hold.
  The bot-PR clause #25 added stays word for word.
- **Flow table, row 15** (`:36`): "owner says "merge it"; intake checks the release's holds, approves and merges".
- **Release-PR bullet** (`:83`): "Only on the owner's explicit **"merge it"** for that PR, **and once the hold check
  (below) passes**, approve and merge it pinned to the checked head; …". The rest of the bullet (the gate status after
  the bot-PR check, never under the standing merge) is unchanged.

### C3 — README: the owner's side of the convention (decision 13)

In the README roles paragraph (`:11`), extend "and says "merge it" for release PRs" to:

> and says "merge it" for release PRs, recording what a release is held for in one tracking issue linked from the
> release PR (the intake checks it before reporting the release ready and before merging; see `pr-intake`)

This restates C1 for the people who have to create the tracker; it adds no rule.

### C4 — version 0.6.0 and changelog

- `plugins/pr-workflow/.claude-plugin/plugin.json` and `.claude-plugin/marketplace.json`: `0.5.0` → `0.6.0`.
- `CHANGELOG.md`, `pr-workflow` section: `### 0.6.0 — <merge date> — release PR holds`, with an **Added to
  `pr-intake`** bullet (the tracker convention, when the intake checks, ticking with evidence, "held for …" / "no open
  holds" / "no holds recorded", the named-hold override) and a **Changed** bullet (readiness, flow row 15, the
  release-PR bullet, the README) (#19).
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
clear. The tracker's state (open or closed) doesn't change the check. In C1, `[Q1]` becomes this rule.
*Alternative:* any issue that says "Blocks #<release PR>" in its body; text in a body is easier to get wrong than
one comment.

**Q2 — A ticked item whose condition no longer holds.** A ticked item counts as cleared, but its condition can stop
holding later (for example a "reviewed and ready" PR gets new commits after the tick).
*Proposed:* the intake judges only unticked items and doesn't recheck ticked ones; it never unticks. If it happens
to see that a ticked item's condition no longer holds, it treats that item as open in the report and on "merge it"
(naming why) and goes to the owner, still without unticking it. In C1, `[Q2]` becomes this sentence.
*Alternative:* re-judge every item on every check, ticked or not.

**Q3 — A "blocked by" issue closed as not planned.** GitHub treats any closed issue as no longer blocking; an issue
closed as "not planned" means the held-for change was dropped, not delivered.
*Proposed:* any closed "blocked by" issue clears its hold (closing it is the coordinating side's decision), but the
report names each one closed as not planned (`stateReason: NOT_PLANNED`). In C1, `[Q3]` becomes this sentence.
*Alternative:* a "not planned" close is an open hold until the owner names it.

## Calls within the agreement (listed again in the PR description)

- C1 goes in a new bullet after the release-PR bullet, not inside it, so #25's text stays untouched (the analysis
  placed it "beside the bot-PR check, in the same bullet"; a separate bullet keeps both readable).
- The evidence goes in the tracker's body, on the ticked item, rather than in a separate comment: the tick and its
  evidence are read together.
- A tracker that can't be read fails the check (as an open hold), rather than counting as "no tracker".
- The exact GraphQL query for "blocked by" links (checked on consigliere#320 on 2026-11-30: `issue.blockedBy` returns
  the three closed issues).

## Acceptance criteria

1. `pr-intake` has the release-holds bullet (C1) with: the tracker convention (native links plus a checklist whose
   items state what clears them), who creates, decides and closes it, when the intake checks (every ready report and
   on "merge it"), the check (blocked-by closed, unticked items judged from GitHub, ticked with evidence in the body),
   the intake never adding, removing or rewriting a hold or closing the tracker, the three reports ("no open holds",
   "no holds recorded", "held for …"), an unreadable tracker failing the check, and the named-hold override.
2. Answers to Q1–Q3 are in the text as agreed, and no `[Q…]` marker is left.
3. Readiness, flow row 15 and the release-PR bullet point to the hold check (C2); #25's bot-PR clauses and #26's
   bullets are unchanged word for word.
4. The README roles paragraph names the tracker for the owner (C3).
5. Version `0.6.0` in all three places, CHANGELOG entry present (C4).
6. `bash plugins/pr-workflow/tests/test-hooks.sh` and `test-pr-watch.sh` pass (no script changes; run to prove
   nothing broke).
7. No private content (workspace names, people, private decision numbers) in the diff, the commits or the PR.
8. The PR says `Fixes #19`.

## Out of scope

- A line in consigliere's (or any repo's) `CONTRIBUTING.md` naming the release tracker: that repo's own change.
- A relayed "merge it" from another session (#24) and the orchestrator role (#17): the existing "What counts as the
  owner's word" rule covers a posted "merge it"; C1 only adds that it must name an open hold to override it.
- Holds as labels or milestones (the analysis's alternative, not chosen).

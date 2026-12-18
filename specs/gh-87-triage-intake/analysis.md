---
title: "Analysis — new issues never reach triage unless something adds needs-triage"
created: 2026-12-18
item: "https://github.com/mnemcik/claude-marketplace/issues/87"
depth: full
change_size: M
verdict: proceed
---

# Analysis — new issues never reach triage unless something adds needs-triage

## Question

The intake triages only the open issues that already carry `needs-triage`, and nothing in the flow puts that label on a
new issue. An issue filed with `gh issue create` (most issues here are filed by sessions), or in a repo without issue
templates, never enters triage, and looks the same as one that was assessed. It affects the owner, who picks work by
priority, and every role that files issues in the intake repos.

The owner's view on the issue
(https://github.com/mnemcik/claude-marketplace/issues/87#issuecomment-7681736840) widens it: **every new issue is
assessed, whatever labels it carries and however it was filed**, and five points make "not yet triaged" hard to read
from the issue itself: partly set fields, where the values live and who can read them, the backlog, outcomes other than
the three values, and sending an issue back.

A "how" item: the gap is real (below), the question is how the flow finds unassessed issues.

## Current state (evidence)

**How triage finds issues.** The sweep lists `needs-triage` only: "for each issue carrying `needs-triage` (not a batch
tracker)" (`plugins/pr-workflow/skills/pr-intake/SKILL.md:54`), and on every wake "list the open issues in the intake
repos that carry `needs-triage` or `needs-owner`" (`:69`). The hand-over of step 1 is "fields set, `needs-triage`
removed" (`:30`), and "An issue the intake has triaged (no `needs-triage` left) is never triaged again, except through
the override" (`:67`). So **the absence of `needs-triage` means two things at once**: "triaged" and "never entered
triage".

**Where the label comes from.** Checked 2026-12-18 on the default branches:

- `mnemcik/consigliere`: `.github/ISSUE_TEMPLATE/bug_report.md` and `feature_request.md` set `type: Bug` / `type:
  Feature` and `labels: needs-triage`; `config.yml` disables blank issues. Templates apply only to the web form; `gh
  issue create` without `--template` or `--web` doesn't use them (assumption, high: the issue reports it, and
  consigliere#397 got the label by hand 1.5 minutes after it was filed).
- `mnemcik/cg-extensions`: no `ISSUE_TEMPLATE` folder; its only workflow is `validate.yml`.
- `mnemcik/cg-extensions-registry` and `mnemcik/claude-marketplace`: no `.github` folder at all.
- All four have both `needs-triage` and `triage-applied` labels.
- pr-workflow: no rule in `pr-author`, `pr-intake` or `pr-orchestrator` adds `needs-triage` to a new issue; the only
  rule that adds it is the override (`pr-intake/SKILL.md:65`). The authors' "follow-up issue" rules
  (`pr-author/SKILL.md:39`, `:42`) say nothing about labels.

**It keeps happening.** After the 2026-12-11 batch (43 issues triaged on the owner's answer on this issue), a scan of
all 216 open issues in the four repos on 2026-12-18 found none carrying `needs-triage`, and 11 with neither a type nor
a Priority and no labels at all: consigliere#403, #417, #418; cg-extensions#115, #116, #117, #118, #119;
claude-marketplace#27; plus consigliere#200 (Renovate's Dependency Dashboard) and consigliere#423 (a batch tracker).
So 9 issues never entered triage: 8 filed after the batch, and claude-marketplace#27 (filed 2026-11-30), which the batch
missed. claude-marketplace#27 even has an agreed design
and is being worked on without ever having been triaged.

**Owner's point 1 (partly set fields).** The consigliere templates set the type, so the type alone doesn't show an
issue was assessed (see the template frontmatter above). In today's open issues no issue has a type without a Priority
or the reverse (scan 2026-12-18), but nothing prevents it. Fields can't be the record.

**Owner's point 2 (where the values live, who can read them).** Checked 2026-12-18 with the session token (scopes
`repo`, `read:org`, `read:user`, `gist`, `admin:public_key`):

- **Type** is GitHub's native issue type (repository issue types `Task`, `Bug`, `Feature`); readable as
  `issue.issueType` in GraphQL.
- **Priority** is a repository issue field (single select `Urgent`, `High`, `Medium`, `Low`); readable as
  `issue.issueFieldValues` in GraphQL. claude-marketplace also has an `Effort` field (`High`, `Medium`, `Low`) the flow
  doesn't use.
- **Size** lives only in the triage comment's table.
- Both GraphQL reads work with `repo`. A query that asks for `projectItems { project { title } }` fails with
  `INSUFFICIENT_SCOPES ... requires one of the following scopes: ['read:project']`. These issues aren't in any Project
  (`gh issue view 87 --json projectItems` → `[]`), so only Project data needs the missing scope. Labels and comments
  need only `repo`.

**Owner's point 4 (outcomes other than values).** A duplicate or not-valid issue is closed, so it leaves the open set.
An issue left open without a priority on purpose has no record today: the Renovate Dependency Dashboard (consigliere#200)
and the batch trackers are such issues, and the earlier sweep left #200 out by hand. No rule lets the intake close an issue: a duplicate or not-valid finding
has no route today.

**Owner's point 5 (triage again).** The override adds `needs-triage` back after posting the owner's values, and the
intake applies the newest `Triage override:` post newer than the last time `needs-triage` came off
(`pr-intake/SKILL.md:65`); the standing-triage resume rule reads the same timeline (`:57`).

**Other issues the intake would now meet.** Today only `needs-triage` issues are swept, so issues that never get the
label stay out without a rule. Two kinds exist: a release's hold tracker, created by the coordinating side
(`pr-intake/SKILL.md:110`), which isn't titled `PR flow batch:`; and the issue the intake opens for a PR's CodeRabbit
leftovers (`:100`), which `:54` already means to triage ("including issues the intake opened itself").

**Recon checked:**

- this repo: `pr-intake`, `pr-author`, `pr-orchestrator` skills, the `pr-guard.sh` hook (sees any direct `gh` call to
  a configured repo, including `gh issue create`, and only reminds; `hooks/pr-guard.sh:1-5`), the README settings,
  `tests/test-skill-text.sh` (checks `standing_triage` text only); the `triage` plugin (a list-processing skill, not
  GitHub issue triage): nothing that labels new issues;
- the four intake repos' `.github` folders, labels, open issues, types and fields (above);
- related issues: #75 (move issue handling out of the PR flow), #64 (the reminder hook on issue-only work),
  mnemcik/consigliere#292 (templates set the type only for people with triage access): none solves this one;
- external: GitHub issue templates and Actions `issues: opened` events can label at creation (GitHub docs, not
  re-fetched; assumption, high).

## Validity

| Question | Answer | Evidence |
|---|---|---|
| Does the problem exist? | Yes | The sweep lists `needs-triage` only (`pr-intake/SKILL.md:54`, `:69`); 9 issues opened or open since 2026-12-11 never entered triage (scan 2026-12-18) |
| Is the expected behaviour right? | Yes: the flow's step 1 is triage of every issue (`pr-intake/SKILL.md:30`); the owner states the expectation on the issue | Owner's view comment |
| Is it still current? | Yes | Scan 2026-12-18; no rule or workflow changed since the issue was filed (`main` at `115f040`) |
| Is it the right problem? | Partly: the missing label at creation is the symptom. The cause is that triage has **no positive record**: "triaged" is read from the absence of a label, so an issue that never got the label is indistinguishable from a triaged one | `pr-intake/SKILL.md:67` |

**Verdict:** valid. The real problem: the intake can't tell an assessed issue from one that never entered triage,
because the only marker is a label that has to be added at creation and is removed at the end.

## Options

### Recommended — a positive "triaged" record, and the sweep finds what lacks it

- **What:** triage ends by adding a persistent label (proposed name `triaged`) that stays on the issue. The intake's
  sweep lists the open issues in the intake repos that **lack `triaged` or carry `needs-triage`**, leaving out batch
  trackers as today (`gh issue list -R <repo> --state open --search "-label:triaged"` plus the existing
  `--label needs-triage` list, both with `--limit 1000`, as the `triage-applied` listing has at `:64`; the default
  is 30). Before acting on a listed issue, the intake re-reads its labels, since search results can lag a label just
  added. The standing-triage order becomes: triage comment, `triage-applied`, fields, `triaged`,
  then `needs-triage` removed last (so a session cut off midway still leaves the issue in the sweep). Owner-approved
  triage (setting off, and the exceptions) ends the same way. An issue the owner decides to keep open without a
  priority gets `triaged` with a comment that says so. `needs-triage` stays as the way to send an issue back (the
  override, unchanged) and keeps working from the consigliere templates. The intake creates `triaged` where it is
  missing, as it does for `triage-applied`. A one-time switch-over marks already-triaged open issues and brings the
  rest into one batch (decision 4).
- **How it answers the owner's points:** (1) fields are no longer the record, so a template-set type doesn't count;
  (2) the sweep reads labels only (`repo` scope), and setting the fields works with `repo` (assumption, high: the
  intake sets them today with the same token, but this analysis checked reads only); (3) the switch-over
  handles the backlog once, as one batch; (4) "kept open without a priority" gets the record too, and a duplicate or
  not-valid finding goes to the owner (decision 7); (5) sending back
  stays the override's `needs-triage`, which the sweep still reads.
- **Trade-off:** one more label per issue, set by the intake, and a one-time pass over ~200 open issues. Every
  creation route is covered without touching how issues are filed, because the sweep looks for what is missing.
- **Wrong choice when:** issues are triaged by someone who doesn't run the intake (the owner by hand in the web UI):
  his triage leaves no `triaged`, so the intake sweeps the issue again. His values aren't overwritten (decision 3:
  a different value is asked under (e)), but each such issue gets a triage comment or a question. If the owner often
  triages by hand, he would add `triaged` himself, or the alternative below fits better.
- **Text that changes:** besides the sweep (`:54`, `:69`) and the flow row (`:30`), three rules lean on "no
  `needs-triage`" meaning "triaged" and change with it: the resume rule (`:57`, which must add `triaged` before removing
  `needs-triage`), the override (`:65`: route (1)'s "the intake never sets triage fields on an issue without
  `needs-triage`" becomes "never sets triage fields on an issue that carries `triaged` and no `needs-triage`"; route
  (2) adds `triaged` if missing), and
  "never triaged again" (`:67`, now "carries `triaged` and no `needs-triage`").
  With decision 6 as recommended, `pr-orchestrator` (which creates batch and release trackers) and `pr-intake` `:110`
  also say the creator adds `triaged`.
- **Rabbit holes:** making the sweep infer triage from the fields or the comments (point 1 and point 2 again); folding
  #75's split into this change.

### Alternative — label every new issue at creation (an Actions workflow in each repo) (runner-up)

- **What:** a small workflow on `issues: opened` adds `needs-triage` in each intake repo; the rules stay as they are.
- **Trade-off:** covers every creation route at the source and keeps the "waiting" signal visible to people browsing.
  But it is four workflows to keep (two repos have no `.github` at all, claude-marketplace has no CI), it does nothing
  for the backlog, for "kept open without a priority" or for issues filed before it existed, and "no `needs-triage`"
  still means both "triaged" and "workflow didn't run" (a disabled or failed run is silent).
- **Wrong choice when:** the flow is used in repos the owner doesn't configure, or Actions are off.
- **Rabbit holes:** workflow permissions and tokens, keeping four copies in step.
- **Wins instead if:** the owner wants the "waiting for triage" state visible on the issue from its first minute, for
  readers who aren't sessions; it can also be added on top of the recommendation later.

### Alternative — smallest thing: every session that files an issue adds `needs-triage`

- **What:** one rule in each role (and a reminder in `pr-guard.sh` when it sees `gh issue create` without the label).
- **Trade-off:** a few lines, but it is the behaviour that already failed (#113 in cg-extensions was filed from a
  session without the label); the hook sees only direct `gh` calls, and #75 plans to take issue handling out of it.
  Covers none of points 1–5.
- **Wrong choice when:** almost always; listed because it is the obvious patch.

"Do nothing" isn't credible: 9 open issues never entered triage a week after a batch fixed the same thing by hand, 8 of them filed since.

## Acceptance criteria

- WHEN an open issue in an intake repo has neither `triaged` nor `needs-triage` (filed with `gh issue create`, in a
  repo without templates), THEN the intake's next sweep triages it as it triages a `needs-triage` issue today.
- WHEN an issue carries `needs-triage` (a template, the override), THEN the sweep handles it as today, whether or not it
  carries `triaged`.
- WHEN an issue has a type set by a template but no `triaged`, THEN the sweep still triages it.
- WHEN the standing triage applies a proposal, THEN the order is comment, `triage-applied`, fields, `triaged`, and
  `needs-triage` removed last; a session cut off at any point leaves the issue in the sweep.
- WHEN the owner approves a triage (setting off, or an exception), THEN the issue ends with its fields set, `triaged`
  added and `needs-triage` removed.
- WHEN the owner decides an issue stays open without a priority, THEN it gets `triaged` and a comment recording that
  outcome, and the sweep doesn't list it again.
- WHEN a `Triage override:` post is followed by `needs-triage` added back, THEN the intake applies it as today and the
  issue keeps `triaged`.
- WHEN an issue's title starts `PR flow batch:` and it was opened by the owner's account, THEN the sweep leaves it
  out, with or without `triaged`; one opened by another account with that title is swept.
- WHEN a standing-triage run is resumed from an existing triage comment (`:57`), THEN it adds `triaged` before removing
  `needs-triage`.
- WHEN an override is applied to an issue that lacks `triaged`, THEN the issue ends with `triaged`.
- WHEN more than 30 open issues lack `triaged`, THEN the sweep lists all of them (`--limit 1000`).
- WHEN a listed issue already carries `triaged` and no `needs-triage` on a fresh read, THEN the intake leaves it alone
  (no second triage comment).
- WHEN triage finds an issue a duplicate or not valid, or proposes keeping it open without a priority, THEN the intake
  asks the owner under exception (e) and closes or records nothing on its own.
- WHEN `pr-orchestrator`, or a session acting for the owner, creates a release hold tracker or a batch tracker, THEN it
  adds `triaged` at creation and the sweep never lists it. (A tracker the owner creates by hand is covered by decision
  6's residual, not by this criterion.)
- WHEN the sweep finds an issue whose Priority is already set (Medium) and the intake would propose another (Low), THEN
  it asks the owner under exception (e) and changes nothing until he answers.
- WHEN the sweep finds an issue without `triaged` whose type and Priority are already set (Priority High), THEN it
  triages it like any issue, and exception (a) asks the owner.
- WHEN `triaged` is missing in a repo, THEN the intake creates it before its first use there.
- WHEN the sweep runs with a token holding `repo` but not `read:project`, THEN it lists and triages without errors.
- **Current:** an issue without `needs-triage` is never swept, assessed or not.
- **Expected:** an issue is swept until it carries the triage record, and again when sent back.
- **Unchanged:** the standing-triage exceptions (a)–(d) (one is added: (e), decisions 3, 5 and 7), the triage comment's form, `triage-applied` and its listing,
  the override's forms (`Triage override:` posts, field edits), the owner-approval path, batch trackers left out, and
  the resume rule's trigger (an existing triage comment newer than the last `needs-triage` removal is applied without
  a new proposal). Their label steps change as listed under the recommendation.

**Change size:** M: one section of `pr-intake` (Issues, the flow table row, the wake listing, and the resume,
override and "never again" rules that read the label, and a new exception (e)), the README's flow text,
text tests, version and changelog, plus a one-time switch-over done on GitHub; confirmed (triage estimate M).

## Hidden constraints

- **Reversibility:** a label; removing the rule and the label returns to today.
- **Failure mid-operation:** the order puts `needs-triage` removal last and `triaged` before it; either missing leaves
  the issue in the sweep (criteria above).
- **Data and compliance:** issue text from other accounts stays data; exception (d) already covers it, and the sweep
  now reaches issues from outside accounts that never got a label (consigliere has one open issue by another account,
  already triaged). The batch-tracker exclusion is by title, so it also checks the author's account, or any outside
issue titled `PR flow batch:` would skip triage.
- **Security:** no new scope; the sweep reads labels with `repo`. A label anyone with triage access can set (`triaged`)
  could hide an issue from the sweep; in these repos only the owner's account has that access (assumption, high: solo
  maintainer).
- **Performance:** one extra `gh issue list` per repo per wake; the switch-over is ~200 label writes once.
- **Dependencies:** #75 may move issue handling out of `pr-workflow`; the record is a plain label, so it moves with it.
- **Operations:** the first sweep after release would otherwise find every open issue without `triaged` at once (point
  3): the switch-over (decision 4) must happen first or in the same go.
- **Who else is affected:** the orchestrator (its triage listing reads `triage-applied`, unchanged); authors (no
  change: they don't label issues); outside contributors (their issues are now swept without anyone labelling them).

## Open decisions

| # | Decision | Recommended answer | Status |
|---|---|---|---|
| 1 | What records that an issue was assessed | A persistent label added at the end of triage, named `triaged` (not the fields, which templates set; not the comment alone, which the sweep can't query) | open |
| 2 | Does `needs-triage` stay | Yes, as a second way in: the override's send-back and the consigliere templates keep working unchanged | open |
| 3 | An issue found without `triaged` whose type or Priority is already set | Triaged like any other issue, with the values found as the starting proposal and exceptions (a)–(e) as usual (a High found set is asked under (a)). The intake never replaces a value it finds set on its own: proposing a different one is asked under (e). Nothing records who set the fields (decision 1), so they can't count as the owner's triage, but they may be his | open |
| 4 | The switch-over for today's open issues (~216) | The intake, on the owner's go in one batch question (as on 2026-12-11): open issues with both a type and a Priority get `triaged`, though nothing records who set them (acceptable because the scan found no issue with only one of the two); open trackers (batch trackers by title; release hold trackers found from the release PRs' tracker links, `pr-intake/SKILL.md:111`, and listed in the go question) get `triaged` and no values; the rest (today 9, plus #200) are proposed in one triage batch; done before or with the release | open |
| 5 | "Kept open without a priority" as a triage outcome | Only on the owner's word: a new exception (e), "the intake proposes an outcome other than values (kept open without a priority, duplicate, not valid), or a value different from one already set on the issue", asked as the others are; the owner's answer may give values instead. Never applied under the standing triage on the intake's own judgement | open |
| 6 | Release hold trackers (and any later tracker the coordinating side creates) | The side that creates a tracker adds `triaged` when it creates it, and the switch-over (decision 4) marks today's. No automatic tracker test in the sweep (a link scan over release PRs would cost reads on every wake for little gain). A tracker that still lacks `triaged` is triaged like any issue: if the intake reads it as a tracker it proposes "kept open without a priority" and (e) asks; otherwise it may get a Priority and show up in the owner's work list until he overrides it | open |
| 7 | Duplicate or not-valid found at triage | A question to the owner under exception (e) (decision 5), naming the duplicate or the reason; the owner closes it, or answers "close it" and the intake closes it with a comment linking the answer. Never closed under the standing triage | open |

## Review

Independent review with the `independent-review` plugin's doc reviewer (a fresh agent with no session context), on
pinned snapshots of this file and its sources. Seven rounds, 2026-12-18:

- **Review 1** @ `56fa8b9` (content hash): 0 blocker, 5 should-fix, 4 nit, all fixed: unchanged-text claims for the
  resume, override and "never again" rules; release trackers and the leftovers issue newly swept; `--limit` and a
  fresh label read; duplicate / not-valid route; decision 3's record; a miscount, a timing claim, an unmarked
  assumption, the batch-title bypass.
- **Review 2** @ `578d6c6`: 1 blocker (override wording forbade the main path), 2 should-fix (exception (e) unnamed;
  hand-made tracker not recognisable), 2 nit, all fixed.
- **Review 3** @ `c3ce538`: 1 should-fix (preset values skipped exception (a)), 2 nit, fixed: decision 3 lost its
  special case.
- **Review 4** @ `ee7fecb`: 1 should-fix (could the intake replace a value it finds set), 2 nit, fixed: replacing one
  is asked under (e); the tracker heuristic dropped.
- **Review 5** @ `2cf1482`: 1 should-fix (the release-PR link scan couldn't be built or bounded), 4 nit, fixed: the
  sweep has no tracker test; the creator labels trackers, the residual is stated in decision 6.
- **Review 6** @ `421d682`: 1 should-fix (decisions 4 and 6 disagreed on today's trackers), 1 nit, fixed.
- **Review 7** @ `04907b2`: clean; 1 nit (how the switch-over finds today's hold trackers), fixed in the wording.

Rounds 3–6 kept finding edge cases in decisions 3 and 6. Each time the fix removed a special case (preset values,
automatic tracker recognition) rather than adding one, and what is left is stated as the owner's decision.

Verified at the source: the `pr-intake` line citations, the scan counts, the consigliere templates, exceptions
(a)–(d), the tracker link rule. Not verified by the reviewer: the live GraphQL scope checks and the repos' `.github`
folders (checked by the author with live calls on 2026-12-18), GitHub's template, Actions and search behaviour
(marked as assumptions).

## Verdict

proceed: the problem is real and current (9 open issues never entered triage), the recommendation answers the owner's
five points, and decisions 1–7 are left for the owner.

## Q→A log

- 2026-12-18 — the owner's view (issue comment 7681736840) taken as input: expectation and points 1–5.

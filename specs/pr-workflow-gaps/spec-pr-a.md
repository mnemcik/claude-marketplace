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
> what the PR does: make those edits, list them in the PR description, and don't ask the owner. Anything beyond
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
> fix or a follow-up issue (*"Deferred to #NNN"*), the intake requests no further CodeRabbit round and waits for none:
> whether CodeRabbit is rate-limited (it says so in a reply comment, or by editing its first comment) or keeps
> bringing new findings. The intake then:
> - resolves the CodeRabbit threads the author answered (an open thread blocks conversation resolution and
>   CodeRabbit's approval);
> - dismisses CodeRabbit's CHANGES_REQUESTED reviews on the PR, on earlier heads and on the current head, with a
>   reason that links this rule; it never dismisses anyone else's review;
> - posts `@coderabbitai approve` (above), and merges as `standing_merge` allows; otherwise it asks the owner, as for
>   any merge.
>
> If `@coderabbitai approve` brings no approval on the head, find the cause: an open thread (resolve the answered ones
> and approve again) or a rate limit (approve once more after the window CodeRabbit names). If the approval is still
> missing, set `needs-owner` with a comment naming the missing approval. Anything CodeRabbit raises after that goes to
> a follow-up issue.

Step 3 (`:54`) gets a pointer at its end:

> The intake never waits for one (see *A CodeRabbit review is never waited on*, below).

Decision 17 needs no text of its own: the rules apply in every repo the plugin's settings configure, as all of
`pr-intake` does. Release PRs are unaffected (nobody requests a CodeRabbit review on one; #25's release path stays).

### C6 — `pr-intake` "Watching": rotating the intake session (#5, decision 2)

New paragraph at the end of "Watching" (after "On every wake, also check the silent-author clock", `:98`):

> **Rotating the session.** One long-running session's context fills up (in one measured case after about a day of
> PR work). When it runs large (Q2), rotate at a wake boundary: after a wake (exit 0) once every change it reported is
> acted on and **before** `--handled`, or after an exit 3 once the sweep is done. No watcher is running then. First
> post on the issue or PR any owner's word given only in this session that the next session needs (for example a
> release's "merge it"), saying *"Posted for the owner; said in session."*. Then end the session without restarting
> the watcher, and start a fresh intake session. It rebuilds its state from GitHub (open PRs, their intake comments
> and threads, `needs-owner` items) and starts the watcher as in step 1; the change the old session acted on but
> didn't mark handled is reported again, found already acted on, and marked handled.

Why before `--handled`: a `--handled` after partial handling loses the rest (#3); stopping before it means the next
session sees the last wake again, and nothing is lost.

### C7 — version 0.5.0 and changelog

Per the repo's `CLAUDE.md` version-bump checklist, in one commit:

1. `plugins/pr-workflow/.claude-plugin/plugin.json` → `0.5.0`
2. `.claude-plugin/marketplace.json` `plugins[pr-workflow].version` → `0.5.0`
3. `CHANGELOG.md`, `## pr-workflow`: `### 0.5.0 — <merge date> — <summary>`, one bullet per change (C1–C6, plus C8
   if Q1 is answered yes), naming #18, #20, #21 and #5.

Minor bump: behaviour added, none removed (`CLAUDE.md`, "SemVer guidance for skills"). If another PR bumps
`pr-workflow` first, PR A takes the next free minor.

### C8 — what decision 9 needs from the environment (Q1)

See Q1. If the owner agrees the proposed answer, the plugin README's "Settings" section gets the paragraph it
names, and the C5 bullet gets the sentence it names.

## Docs kept in sync

Within the agreement (#21's rule, applied to this PR): the implementation checks the plugin README, the repo README,
`pr-author` part 1 and the `pr-intake` flow table for anything that contradicts C1–C6 and restates the new behaviour
there; the PR description lists each such edit. Checked while writing this spec: none contradicts (README line 11
still holds; flow-table steps 9 and 13 still hold).

## Questions for the owner (gaps, each with a proposed answer)

- **Q1 — decision 9 and the environment** (your note on #20). The intake's dismissal of a CodeRabbit review was
  refused by an auto-mode permission check even under your rule. What the docs say (read 2026-11-29): a plugin can't
  ship permission rules (the manifest has no permission key,
  https://code.claude.com/docs/en/plugins/manifest-reference.md); the auto-mode classifier counts the user's own
  messages and CLAUDE.md as intent, and a skill's text is neither
  (https://code.claude.com/docs/en/permission-modes.md); the user can state standing authorisations in
  `autoMode.allow` (prose, read only from `~/.claude/settings.json`, managed settings or `--settings`,
  https://code.claude.com/docs/en/auto-mode-config.md), and a narrow `permissions.allow` rule resolves a matching
  command without the classifier (broad wildcard rules are dropped in auto mode). So the rule can't authorise itself.
  *Proposed answer:*
  1. The plugin README's "Settings" section gets a paragraph: in a permission mode that checks each action (auto
     mode), the intake's thread resolution and dismissal of CodeRabbit reviews (C5) need the user's own authorisation
     in their settings; the plugin never adds it. It shows, as an example to adapt, an `autoMode.allow` entry scoped
     to the intake repos ("resolving answered CodeRabbit review threads and dismissing CodeRabbit's CHANGES_REQUESTED
     reviews with `gh` in <repos>, under the pr-workflow intake rule"), and notes that a `permissions.allow` rule for
     the dismissal endpoint also works but matches any reviewer's review, so the prose entry is the narrower choice.
     The exact command forms the skill uses are given there so a rule can match them.
  2. The C5 bullet gets one sentence: if the environment refuses the resolution or the dismissal, don't try another
     way: set `needs-owner` with a comment naming the review or thread and the refusal, and wait.
  Alternative: no README text, only the C5 fallback sentence (each workspace finds its own setting).
- **Q2 — when is the context "large"?** Decision 2 says "when the context grows large" but names no threshold, and a
  session can't reliably read its own context use. *Proposed answer:* rotate at the first wake boundary after the
  harness warns that the context is running low, or after about a day of work in one session, whichever comes first;
  the measurement (decision 3) may later replace this with a number.
- **Q3 — who files the follow-up issue for CodeRabbit findings after the dismissal?** The rule says they go to "a
  follow-up issue"; `pr-author` already makes the author file one follow-up issue per PR for its own review's
  leftovers, but after the merge the author may be gone. *Proposed answer:* before the merge, the author (its replies
  say *"Deferred to #NNN"*, as on any thread); after the merge, the intake files one issue per PR listing the
  comments, and adds to it rather than opening another.

## Calls within the agreement (listed again in the PR description)

- C1 states *why* the starter doesn't matter (fresh agent) instead of the removed "never the agent that wrote the
  code".
- C4 puts the "only restates" check in step 2 (decision 12 says "the correctness review checks") and the "not a
  deviation" in steps 1 and 4 (decision 11).
- C5's dismissal reason links the rule's text in this plugin (the `pr-intake` file at the released version), since
  the rule now lives there.
- C6 uses the existing *"Posted for the owner; …"* form with "said in session" (the owner's word was a statement, not
  an agreement).

## Acceptance criteria

1. `pr-author` no longer gives the author's independent review to an orchestrator; it says this session starts it,
   also under an orchestrator, and why a fresh reviewer makes that safe (C1).
2. `pr-author` tells a session started by an orchestrator to report "PR open, review clean at `<sha>`" in its own
   output, not on GitHub, leaving channel and format to the orchestrator role (C2).
3. `pr-author` states the doc-sync rule right after the gaps rule (C3); `pr-intake` steps 1, 2 and 4 (a) treat listed
   doc-sync edits as within the agreement and check they only restate it (C4).
4. `pr-intake` has the "never waited on" bullet with: its preconditions, both the rate-limited and the
   new-findings case, thread resolution, dismissal limited to CodeRabbit's CHANGES_REQUESTED with a reason linking
   the rule, merge as `standing_merge` allows, the missing-approval path and the follow-up issue (C5); step 3 points
   to it.
5. `pr-intake` "Watching" has the rotation paragraph: at a wake boundary, after every reported change is acted on,
   before `--handled`; in-session owner's words posted first; the next session rebuilds from GitHub (C6).
6. Answers to Q1–Q3 are in the text as agreed.
7. #25's bot-PR wording is unchanged (diff of `pr-intake` touches no bot-PR clause).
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

(filled in by the independent review rounds)

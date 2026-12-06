---
title: "Analysis — pr-owner-post refuses answers after a later agent comment, and agreements naming a hash only the proposal has (#59)"
created: 2026-12-06
item: "https://github.com/mnemcik/claude-marketplace/issues/59"
depth: full
change_size: M
verdict: needs clarification
---

# Analysis — `pr-owner-post`: later agent comments and hashes from the proposal

Line references are to `main` at `52583ea` (`pr-workflow` 0.10.0).

## Question

`pr-owner-post` is the only way an agent posts the owner's answer to a question on an issue or PR. It refuses two
kinds of post the flow needs often: (1) an answer to a question that has a later comment from the owner's account,
which is what every agent (author, intake, orchestrator) posts as; and (2) an agreement naming a commit or blob hash
that the question doesn't name but the proposal comment the question links to does. Each refusal costs a workaround
(answering the item body instead of the question, dropping the hash from the agreement, telling the intake by message
which question was answered), and in one case no route was left at all. It affects the owner, the orchestrator that
posts for the owner, and the intake that reads those posts.

This is a **how** item: the issue is triaged as a bug (Type Bug, Priority High, Size M, set on #59), and the checks'
purpose isn't in question; their reach is.

## Current state (evidence)

**What `show` prints.** The item's title, the shown text (body, comment, review or review comment) with its times,
for a review comment its own review, and the other inline comments of the same review; then a token
`OWNER/REPO#N:KIND[:ID]@TIME` with the show time (`plugins/pr-workflow/bin/pr-owner-post:128-158`). It prints **no
other comment** of the item, neither earlier nor later than the question, and nothing the question links to.

**What `post` refuses** (`pr-owner-post:159-250`):

- **Newer comments.** The cut-off is the shown comment's `created_at`; only for a shown body is it the token's time
  (`:194`). Every non-bot comment, review or review comment created at or after the cut-off counts as newer (`:203-206`),
  so a comment posted **between the question and the show** blocks the post, although `show` never printed it.
  Re-running `show` doesn't help: the cut-off stays the question's time, so the same comment blocks every later token.
- **`--ack`** lets a newer comment through only if it is itself a post for the owner (owner's account, last two lines
  `Answers: <url>` and the marker, never edited) (`:120-124`, `:215-225`). An agent's reply or review is never one.
- **Hashes.** Every 7–40-character hex word with a letter in the body must appear (by its first 7 characters) in the
  **shown text only** (`:241-245`). A hash given in a comment the question links to doesn't count.
- Edits of the item body, the shown text, or the shown review's sibling comments at or after the show (`:233-240`),
  and a body that already has the `Answers:` or marker line (`:189-192`), are also refused; this analysis doesn't
  change those.

**Reproduction** (the repo's offline harness, `plugins/pr-workflow/tests/test-pr-owner-post.sh:1-66`, with the gh
stub; question created 10:00, show at 11:00):

- A comment from the owner's account at 10:30 (an author reply): `show` doesn't print it; `post --said` exits 2,
  `newer comment by owner at 2026-11-30T10:30:00Z`.
- A comment at 09:50 naming `3b05667c` (a proposal), the question not naming it: `post --agreed` with a body naming
  `3b05667c` exits 2, `the body names 3b05667c, which the shown text doesn't`.

Both match the cause the code shows (`:194`, `:242-244`). Alternative ruled out: the refusals aren't caused by bot
comments (filtered by `type != "Bot"`, `:204`; test `ignores bot comments`) or by a wrong token (both posts pass with
the comment removed, the existing test `posts when nothing changed`).

**Instances on GitHub** (all listed on #59): an author's reply after the intake's question on
https://github.com/mnemcik/claude-marketplace/pull/53 (and earlier on mnemcik/consigliere#341 and
mnemcik/claude-marketplace#52); the author's thread replies during an open question on
https://github.com/mnemcik/consigliere/pull/353; the intake's own review comments landing a minute after its question
on the same PR, so the question was refused before the owner saw it; the intake's review round and the author's nit
replies two minutes after a question on https://github.com/mnemcik/cg-extensions-registry/pull/39, where re-posting
against the question was refused for the same posts and `--ack` couldn't accept them, so **no post could answer that
question**. Hash case: the question
https://github.com/mnemcik/consigliere/issues/290#issuecomment-7407024150 names its proposal comment
`…#issuecomment-7407023615` (same issue) and says "the text to post is quoted at the end of the linked comment"; that
text named a blob hash the question doesn't, so the agreement was posted without it (also on
mnemcik/claude-marketplace#48 and #49).

**What the rules expect.** The orchestrator shows the owner `show`'s output, and "when `post` refuses, show him what
changed and ask again; never work around it" (`plugins/pr-workflow/skills/pr-orchestrator/SKILL.md:17`). With today's
cut-off, asking again can't succeed for a comment created between question and show. The README states the contract
the same way (`plugins/pr-workflow/README.md:62-69`). The intake's answers in its own window use the same tool
(`plugins/pr-workflow/skills/pr-intake/SKILL.md:167`). A shown body already uses the show time as cut-off, and
"comments posted before the show don't block the post" (`pr-intake/SKILL.md:57`, test `shown body: comments before the
show don't count`).

**Advisory answers** follow the same checks by hand (`pr-orchestrator/SKILL.md:17`, `pr-intake/SKILL.md:71`): note the
newest comment at show time (so the cut-off there is already the show), and "never post a body that names a commit …
the question doesn't".

**Current / expected / unchanged:**

- **Current:** any non-bot comment after the question blocks, even one that existed (unprinted) at the show and even
  after the owner was shown it; hashes count only from the question's own text.
- **Expected:** everything that could change the owner's answer is printed by `show`; `post` refuses only what
  changed **after** the show; hashes given in what `show` printed count as shown.
- **Unchanged:** a comment, review or review comment created after the show still refuses; edits after the show still
  refuse; bot comments stay ignored; the two closing lines, the `--ack` rule, the shown-body behaviour (apart from the token format), the review /
  review-comment W4 rules and the "never touches labels" rule stay as they are.

**Recon checked:**

- This repo: `pr-owner-post` and its tests, the README, the `pr-orchestrator` and `pr-intake` skills (above).
- Open spec branches (diffs against `main`, 2026-12-06): #54's spec (`gh-54-standing-decisions`) leaves
  `pr-owner-post` unchanged and routes its overturn through the shown-**body** route, which this change keeps as it
  is; #55's analysis (`gh-55-status-format`) proposes moving the post-for-the-owner test (`is_owner_post`,
  `pr-owner-post:118-124`) into a shared file sourced by `pr-owner-post` and a new status script. That overlaps this
  change's file.
- The issue thread and the linked instances (above).
- The owner's other repos: the `consigliere` repo has no equivalent tool (nothing found).
- External tools: none applies; this is a check over GitHub's own comment and edit times.

## Validity

| Question | Answer | Evidence |
|---|---|---|
| Does the problem exist? | Yes, both parts reproduce | Reproduction above; `pr-owner-post:194`, `:242-244` |
| Is the expected behaviour right? | Yes: the check's documented purpose is "nothing changed since the owner was shown the question" (`pr-owner-post:2-3`); a comment that existed at the show isn't a change since the show, only something the owner wasn't shown | Script header; README `:69` |
| Is it still current? | Yes, `main` at `52583ea` unchanged in these lines; the latest instance is 2026-12-05 | #59 comments |
| Is it the right problem? | Partly. The issue frames it as "agent comments block the answer". The cause is that `show` prints less than `post` checks: the gap between what is shown and what is checked. Telling agent comments from the owner's (the issue's "root cause" hint) wouldn't fix it: an agent reply can change the answer, so the owner must see it, not have it skipped | `:128-158` vs `:203-206` |

**Verdict:** partly valid (real problem: `show` doesn't print what `post` later checks against, both for comments
newer than the question and for the proposal the question links to). Continue with that.

## Options

### Recommended — `show` prints what `post` checks; `post` refuses only changes after the show

- **What** (for a shown comment, review or review comment; a shown **body** keeps today's behaviour except the token
  format, step 6):
  1. **The show time first.** `show` takes the show time `t0` before it reads any list (today it is taken after
     reading the item and the shown text, `pr-owner-post:138`).
  2. **The later set.** `show` prints, with author, time and full text, every comment, review and review comment on
     the item from a non-bot account created at or after the shown thing's second and before `t0`
     (`created_at >= question` and `created_at < t0`, the same whole-second rules as today), except: the shown thing
     itself, the shown review's or review comment's siblings (already printed and exempt, `:148-156`, `:198-202`),
     and the shown review comment's own review (kept under W4, step 4).
  3. **The linked set.** `show` also prints every comment the **shown text** links to on the same item: a URL on the
     same repo and number (`/issues/N` and `/pull/N` are the same item, as `parse_shown` already treats them) with an
     `#issuecomment-`, `#pullrequestreview-` or `#discussion_r` anchor, or the review-comment form
     `/pull/N/files#r<id>`. Links inside the later or linked comments
     aren't followed.
  4. **`post`'s newer rule.** A non-bot comment, review or review comment counts as newer when created at or after
     `t0` (today: at or after the question's second, `:194`), with today's exemptions (siblings that existed at the
     show; the empty `COMMENTED` own review). **W4 is kept unchanged:** the shown review comment's own review counts
     as newer whenever it approves, requests changes or has a body, whatever its time (`:195-197`, `:205`; tests
     `:162`, `:185`) — decision 2.
  5. **The record.** The token lists the later and linked sets' ids, sorted, appended after the time:
     `OWNER/REPO#N:KIND[:ID]@TIME~LIST`, where `LIST` is comma-separated `c<id>`, `r<id>`, `rc<id>` (comment, review,
     review comment), empty when both sets are empty (the time never contains `~`; `post` splits on the last `~`
     before today's parsing at `:176`). A plain list needs no hashing tool (the script has none today and the README
     lists only `jq` and `realpath`, `README.md:80`) and lets `post` name each difference. Length: about 12
     characters per comment, so a few hundred for a busy PR; the token is copied, never typed. `post` recomputes both
     sets with the same filter and refuses, naming the comment, when one is missing from the list (GitHub's lists
     didn't yet return it at the show, or a link was edited in), when a listed one no longer exists (deleted), and
     when any member was edited at or after `t0` (as for the shown text today, `:236`). `LIST` is validated like
     the token's other fields (`:177-178`, `:89-91`): it must match `^((c|rc|r)[0-9]+(,(c|rc|r)[0-9]+)*)?$`, else "bad
     token" (exit 1). Both sets are computed from the three lists `post` already reads (`get_all`, `:109-117`); a
     linked comment is on the same item, so it is in those lists, and no comment is fetched by id. Deletion is found
     by comparing the token's list with the recomputed sets: a listed id that is gone is a refusal (exit 2, naming
     it). A link in the shown text whose id isn't in the lists at the show (deleted earlier, or a typo) is printed
     by `show` as `linked comment not found: <url>` and left out of the list, so its hashes don't count.
  6. **Old tokens.** A token without `~` is refused with "show again" (for every kind, the body included, so the
     parsing has one form).
  7. **Hashes.** A hash in the body is accepted when it appears in the shown text **or a linked comment**, not in
     the later set: a later "head ready at `B`" must not let an agreement name `B` when the question asked about
     another head — decision 3.
  8. **`--ack`** keeps its rule; it now applies only to posts made after the show.
  9. **Docs in sync:** the script header, the README `pr-owner-post` section, and the advisory by-hand checks in
     `pr-orchestrator` and `pr-intake` (decision 5).
- **Trade-off:** `show`'s output grows on busy PRs (every later non-bot comment, in full), and the orchestrator must
  show all of it. In return the "ask again" rule works as written, and an agreement can name the hashes its proposal
  gives.
- **Wrong choice when:** the owner wants an answer to be impossible once anything at all was said after the question
  (a stricter policy than "shown, then confirmed"). Nothing in the rules says so.
- **Rabbit holes:** GitHub list lag right at the show (handled by the id list, not by a time alone); long review
  threads (print all, no summarising); links to other items or repos (out of scope, decision 4); the tests: nine existing
  tests place their newer comment between the question (10:00) and the show (11:00) and must move it
  after the show to keep testing the same refusal — `:89`, `:137`, `:141`, `:177` (question's second), the five
  `--ack` tests `:119-131` (otherwise `--ack` fails with "names no newer comment"), and every token in the file gains
  the `~` list; `:162` and `:185` stay as they are under W4.

### Alternative — Wider `--ack` (runner-up)

- **What:** `--ack ID` accepts any newer comment the orchestrator names, not only posts for the owner; the hash check
  also accepts hashes in a comment passed with a new `--with ID` flag.
- **Trade-off:** smaller code change (no new output, no token change). But nothing proves the owner saw an acked
  comment: the check moves from the tool to the orchestrator's honesty, which is exactly what the tool exists to
  remove (`pr-orchestrator/SKILL.md:17`: "never work around it").
- **Wrong choice when:** posts for the owner must stay mechanically checked (the current design).
- **Rabbit holes:** an ack list that grows to "ack everything"; a `--with` comment edited after the show.
- **Wins instead if:** the owner prefers a minimal patch now and accepts that acked comments are the orchestrator's
  word.

### Alternative — Smallest thing: rules only, no code

- **What:** questions must restate every hash they ask agreement on; authors and the intake post nothing on an item
  while a question there is open.
- **Trade-off:** no code. But the intake's own review landing a minute after its question (#353) and the author's work
  during an open question are normal flow; a "don't post" rule stalls PRs and fails on the turn it's needed. Old
  questions without hashes stay unanswerable.
- **Wrong choice when:** almost always; listed because it's the smallest change.
- **Wins instead if:** the code change is postponed and a stopgap is needed for a short time.

"Do nothing" isn't credible: the registry#39 case left no route to answer a question at all.

## Acceptance criteria

Times below: question at second Q, show at second T (`t0`).

- WHEN a non-bot comment was created at or after Q and before T, THEN `show` prints it (author, time, text) and
  `post` with that token doesn't refuse for it.
- WHEN a non-bot comment is created in second Q (the question's own second), THEN it is in the later set (printed,
  not blocking).
- WHEN a non-bot comment, review or review comment is created in second T or later, THEN `post` refuses naming it, a
  new `show` prints it, and a `post` with the new token succeeds.
- WHEN a comment created before T is missing from `show`'s output (not returned at the show), THEN `post` refuses
  naming it.
- WHEN a comment of the later or linked set is deleted between `show` and `post`, THEN `post` refuses (exit 2)
  naming its id.
- WHEN the token's list is malformed (for example `~c10/../x`), THEN `post` exits 1 with "bad token" and calls no
  API with it (a test next to `tests:239`).
- WHEN a comment of the later or linked set is edited in second T or later, THEN `post` refuses naming it.
- WHEN the shown text links to a comment on the same item (`/issues/N` or `/pull/N`), THEN `show` prints it, and a
  body naming a hash that appears only in that comment is accepted.
- WHEN the body names a hash that appears only in a later (not linked) comment, or nowhere `show` printed, THEN `post`
  refuses.
- WHEN the shown text links to a comment on another item, THEN that comment isn't printed and its hashes don't count.
- WHEN a shown review comment's own review approves, requests changes or has a body, THEN `post` refuses, whether it
  was submitted before or after the show (W4, unchanged).
- WHEN `post` gets a token without the `~` list, THEN it refuses and says to show again.
- WHEN the shown thing is the body, THEN `show` prints no later or linked comments and `post` behaves as today
  (earlier comments neither printed nor blocking), apart from the token format.
- WHEN a bot comments after the question, THEN it is neither printed nor blocking.
- **Current:** a comment between question and show blocks every post to that question, also after a new `show`;
  hashes count only from the question's text.
- **Expected:** as the scenarios above.
- **Unchanged:** bot filtering, W4, the sibling rules, edits of the item body and the shown text, the closing lines,
  the `--ack` rule, no label changes; the existing tests keep their meaning, with the moves listed under the rabbit
  holes.

**Change size:** M: one script, nine moved tests plus new ones, the README and two skill passages; one
review covers it; confirmed (triage Size M).

## Hidden constraints

- **Reversibility:** a plugin version; reverting restores the stricter check. No data changes.
- **Failure mid-operation:** a post either lands or not, as today; a token issued before the upgrade is refused, never
  read with the new rules, so an upgrade between show and post can't let an unprinted comment pass; the cost is one
  more `show`.
- **Security / integrity:** the guarantee becomes "the owner was shown everything after the question, and nothing
  changed since"; it depends on the orchestrator showing `show`'s full output, which the rules already require. Linked
  comments are limited to the same item, so a question can't pull in text from elsewhere.
- **Performance:** `show` gains the three paginated lists `post` already reads (issue comments, reviews, review
  comments, as in `get_all`, `:109-117`) and one edit-time query; linked comments come from those lists, with no extra read.
- **Dependencies:** `gh` and `jq` only, as today (no hashing tool: the token carries a plain id list); bash, not zsh.
- **Operations:** long `show` output on busy PRs; the orchestrator must not summarise it.
- **Who else is affected:** the orchestrator and the intake (both call the tool); the advisory by-hand route (decision
  5); #55's planned move of `is_owner_post` into a shared file (same script; whichever lands second rebuilds on the
  other, the `--ack` rule itself unchanged by this change); #54's overturn route (shown body: unchanged apart from the token format, which callers copy as is); other
  branches editing `pr-orchestrator/SKILL.md:17` (one long line, so conflicts are likely).

## Open decisions

| # | Decision | Recommended answer | Status |
|---|---|---|---|
| 1 | Fix both parts (later comments, hashes from the proposal) in one PR, with the cut-off for newer comments at the show time and the token's id list against list lag? | Yes: both come from the same gap (what `show` prints vs what `post` checks) | open |
| 2 | Keep W4 as it is (the shown review comment's own review counts as newer when it approves, requests changes or has a body, even if submitted before the show)? | Yes: it is the owner's earlier decision and `show` changes nothing about it; relaxing it would be a separate change | open |
| 3 | Where may an agreement's hashes come from? | The shown text and the comments it links to on the same item; not the later comments | open |
| 4 | Which linked comments count: same item only, or any item in the same repo? | Same item only. The #290 question links its proposal on the same issue; for #48 and #49 the agreements sit on their own issues, but where their proposals were wasn't checked | open |
| 5 | Align the advisory by-hand checks in `pr-orchestrator` and `pr-intake` (later comments shown; a hash in a comment the question links to counts)? | Yes, so the two routes don't diverge | open |
| 6 | Version | `pr-workflow` 0.11.0, marked "(breaking)" in the changelog because tokens from an older `show` are refused; version in `plugin.json`, `marketplace.json` and `CHANGELOG.md` together | open |

## Review

Independent review: a fresh reviewer that never saw the drafting session, reading pinned snapshots of this file and
its sources (`main` at `52583ea`; the open #54 and #55 spec branches; the issue thread).

**Review 1** — analysis @ `418967f` · 2026-12-06
- Findings: 1 blocker, 4 should-fix, 2 nit → fixed: W4 kept explicitly (decision 2); later set, linked set, time
  bounds and token form defined; moved tests listed; hashes limited to the shown text and linked comments
  (decision 3); shown-body case settled; breaking-version note (decision 6); performance restated.
- Verified true: the cited script, test, README and skill lines; the instances on #59; the #290 question links its
  proposal on the same issue; #54 and #55 overlap as stated; no private context.
- Not verified: where the #48 and #49 proposals were (stated in decision 4).

**Review 2** — @ `34aeeae` (delta) · 2026-12-06
- Findings: 0 blocker, 1 should-fix, 1 nit → fixed: the digest needed a hashing tool the script lacks, replaced by a
  plain id list in the token; shown-body wording now says "apart from the token format"; deletion criterion added;
  `/pull/N/files#r<id>` link form added.

**Review 3** — @ `a5ea545` (delta) · 2026-12-06
- Findings: 0 blocker, 1 should-fix, 1 nit → fixed: validation rule for the token's list (and a test); exit 2 for a
  deleted linked comment.

**Review 4** — @ `e070104` (delta) · 2026-12-06
- Findings: 0 blocker, 1 should-fix, 1 nit → fixed: linked comments resolved from the lists `post` already reads (no
  per-id read, so no 404 handling); citation of `:89-91`; a link not found at the show is printed and left out.

**Review 5** — @ `d6ac32a` (delta) · 2026-12-06
- Findings: none. Clean.
- Not verified: GitHub's list lag itself (the design refuses either way); that GitHub serves the
  `/pull/N/files#r<id>` form.

## Verdict

needs clarification: the problem is real and the recommended fix is ready to specify, but decisions 1–6 are the
owner's (scope, keeping W4, where hashes may come from, cross-item links, the advisory route, the breaking version).

## Q→A log

- 2026-12-06 — draft written; five review rounds, the last clean.

---
title: "Analysis — pr-author: \"head ready\" can be posted while a review bot's review is unanswered (#92)"
created: 2026-12-18
item: "https://github.com/mnemcik/claude-marketplace/issues/92"
depth: standard
change_size: S
verdict: valid
---

# Analysis — a "head ready" line posted over an unanswered review

Line references are to `main` at `115f040` (`pr-workflow` 0.15.0).

## Question

An author posted *"head `06ce4c6` ready"* on https://github.com/mnemcik/consigliere/pull/405 while CodeRabbit's review
with five inline findings had no answer. The rule already says the line comes only "once every thread from a round is
answered and pushed" (`skills/pr-author/SKILL.md:43`), and "Everything you have to say goes on the PR" (`:41`) counts a
review bot's findings. So the question is not what the rule should be, but why nothing stopped the line, and what the
plugin can change so the line can't go out over an unanswered review.

## Current state (evidence)

**1. What happened on #405** (read from the PR's reviews, threads and comments with `gh api graphql`, 2026-12-18):

| Time (UTC, 2026-12-13) | Event |
|---|---|
| 20:07 | Maintainer review 1 at `2bcc677`: a review body and five inline threads |
| 20:14 | CodeRabbit review (`CHANGES_REQUESTED`, later dismissed) at `2bcc677`: body "5 actionable comments inline", five inline threads |
| 20:18 | The author replies on the maintainer's five threads (each reply is its own empty-bodied `COMMENTED` review) |
| 21:57 | **"head `06ce4c6` ready"** posted. At that moment each of CodeRabbit's five threads had one comment, CodeRabbit's own: no reply |
| 22:02 | Intake review 2 of `06ce4c6` (GitHub attached it to `5c88e50`); its body lists the CodeRabbit threads as still needing answers |
| 22:06 | The author replies on CodeRabbit's five threads |
| 22:07 | "head `52825f9` ready: replaces my `06ce4c6` line, which I posted before answering CodeRabbit's review" |

So the failing state is mechanically visible: unresolved threads whose only comment is a bot's, and a review with a
body, both newer than the PR's previous hand-over (there was none before 21:57, so: since the PR opened).

**2. Nothing checks before the line goes out.**
- The "head ready" line is a plain `gh pr comment` the author writes by hand (`pr-author:43`); the skill names no
  check to run first and no command to post it with.
- The plugin's tools serve other roles: `pr-watch` wakes the intake on changes (`bin/pr-watch:1-3`) and prints counts,
  not which reviews or threads are open; `pr-owner-post` guards owner answers. The #405 author ran its own watcher
  that compared review and comment counts (issue body, step 2): a count rose, and the author read the review it
  expected (the maintainer's), not the other one.
- The intake catches it later, not at the hand-over: a PR is ready only when "no review thread is open" and the
  author marked the head ready having answered every CodeRabbit finding (`pr-intake:95`, `:98`). By then the intake has
  spent a review round on the head (issue, "Impact").

**3. Constraints that shape a check.**
- Every agent posts as the same account (`pr-author:45`, "Why"), so authorship can't tell the author's reply from the
  maintainer's comment. A bot is still distinguishable (`author.__typename == "Bot"` in GraphQL, `user.type == "Bot"`
  in REST).
- The author's own thread replies are empty-bodied `COMMENTED` reviews (table above), so "every review needing
  an answer" must skip empty-bodied reviews or it would list the author's own replies.
- A review body can carry findings that have no thread: CodeRabbit's "Outside diff range" and nitpick sections, which
  the rules answer "in a PR comment" (`pr-author:41`, `pr-intake:98`). Whether such a body was answered can't be read
  reliably from GitHub; only the author can say.
- The intake reads the hand-over by the line's form, *"head `<sha>` ready"* (`pr-intake:74`), so the form must stay.

## Options

**A. Recommended: a `pr-head-ready` command the author posts the line with, plus the skill text.** A new `bin/`
script beside `pr-owner-post`, in the same style (bash, `gh api`, offline tests with a stubbed `gh`):

```text
pr-head-ready check OWNER/REPO NUMBER                       # list what is still open; exit 2 if anything is
pr-head-ready post OWNER/REPO NUMBER [--ack REVIEW_ID]... [--dry-run] BODY_FILE
```

- **Which reviews need an answer:** every submitted review on the PR (pending ones have no `submittedAt` and are
  skipped; dismissed ones count) whose body isn't blank, from any account, that no earlier hand-over has acked. A
  hand-over records what it acked in the marker `post` adds to the line, a trailing
  `<!-- pr-head-ready acked: <id>,<id>… -->` line; only marked comments **by the authenticated account** (`gh api
  user`, as `pr-owner-post` does) count. No clock is involved: a review that lands at any moment, during a check or
  between a check and its line, is simply not in any marker yet, so the next `post` or `check` shows it. A
  hand-written line acks nothing, so it can't hide a review (as the 21:57 line on #405 did); nor can a line in the
  same form posted by another account on a public PR. **Parsing:** a marker counts only as the last line of a comment
  whose first line starts ``head `<hex>` ready``, holding only comma-separated numeric ids; `post` refuses (exit 1,
  "BODY_FILE contains the pr-head-ready marker") a BODY_FILE containing `<!-- pr-head-ready`, so one comment never
  carries two and a partial copy is caught too.
- **Threads:** every unresolved review thread on the PR (any age) must have a comment after its first one from a
  non-bot account (a deleted account counts as non-bot); otherwise it is open. A bot's later reply doesn't reopen a
  thread: CodeRabbit confirms fixes that way, and treating each confirmation as open would block every hand-over
  until the intake resolves the thread.
- **Acking:** each such review is named with `--ack <id>`, the review's REST id (as in its `#pullrequestreview-<id>`
  URL): the author states it has read that review and answered its body's findings on the PR. An `--ack` that names
  no submitted, non-blank review of the PR is refused (exit 2, "no such review"), so a typo doesn't pass silently; one
  naming a review an earlier marker already acked is accepted with a note ("already acked in <url>") and listed
  again, which is how an author re-acks a review whose body was edited. Refusals print each review's URL, so the id to pass is visible.
- **Reading GitHub:** reviews, threads and each thread's comments are paged in full; any failed call ends with exit 1
  and posts nothing (exit 2 is kept for "open items", 0 for posted or clean).
- **Post:** the command reads the PR's current head and posts *"head `<sha7>` ready: <body>"* plus the marker line
  (the ids acked),
  so the sha in the line is always the pushed head (it trusts the PR's head; pushing first stays the skill's rule). It refuses (exit 2, naming each open thread's URL and each un-acked review's URL)
  instead of posting. It checks at post time, so a review that lands between `check` and `post` is caught.
- **Skill text:** `pr-author` "Hand each head back" says to post the line only with `pr-head-ready post`, never with
  `gh pr comment`, and never to write the marker by hand, and that a refusal is answered on the PR before trying again. The continuing author's "head ready"
  (`:66`) and the update-from-default-branch line (`:44`) point to the same command. README: a `### pr-head-ready`
  section and the test command.
- **Why this one:** the failure was an author not seeing a review it hadn't expected; a command that lists every
  review no hand-over has acked and won't post until each is named makes the author see it, which a sentence in
  the skill can't guarantee (the sentence already existed).
- **Limits:** it can't tell whether a maintainer added a follow-up after the author's reply in a non-bot thread (same
  account); a bot's later reply that disputes the fix (rather than confirming it) leaves the thread counted as
  answered; the `--ack` is the author's word for review bodies; a review body edited after it was acked (new findings
  added) stays acked; a marker written by hand into a `gh pr comment` is trusted, because it is the same account (the
  skill text forbids writing one); a `gh pr comment` written by hand without one still goes through (option D
  catches it on the intake side; option C would block it).

**B. Skill text only.** Add to "Hand each head back": before posting, list every review since the previous line and
every unresolved thread (a `gh api graphql` query given in the skill) and answer each. Smallest change (no script,
no tests), but it is the kind of rule that already failed once: the rule existed, and the author's own watcher saw
the change.

**C. A or B plus a hook** that denies a `gh pr comment` whose body starts ``head `…` ready`` (pointing to
`pr-head-ready post`). It closes the hand-written path, but the body can come from `--body-file`, a heredoc or a
variable, so the hook would have to read files and parse shells, as `cache-read-guard.sh` did for `sed` (#73), which
was most of that change's size. Not recommended now: A's skill text plus the refusal message cover the case that
happened; if a hand-written line recurs, a hook can follow.

**D. A check on the intake side, with A.** The cost the issue names is the intake's review round, which starts on the
line (`pr-intake:74`, step 2). Before that round, on any "head ready" line by the authenticated account (marked or
not), the intake runs `pr-head-ready check` on the PR once, before its round: if it exits 2, the
intake replies on the PR *"not ready: <urls>"* and starts no round. For a line `post` wrote, the check adds open
threads and any review that landed after `post` read GitHub; for a hand-written line, every review it didn't ack
shows. `check` takes no `--ack`, so the intake answers "not ready" to a hand-written line whenever a non-blank review
is un-acked (the intake's own reviews included), even when the author did answer it: intended, it sends the author to
`post`. It also catches authors
that aren't plugin sessions, but an outside contributor never posts a marked line, so for them every review would
show; for lines from other accounts the intake keeps today's judgement (step 2's "an author who doesn't use that
line"). Cost: one sentence
in `pr-intake` and the command A builds anyway.

## Recommendation

Options A and D, `pr-workflow` 0.16.0 (a new command and a changed author step, nothing removed: minor).

Acceptance criteria:
1. `pr-head-ready post` refuses (exit 2), naming the thread URLs, when an unresolved thread has no non-bot comment after its
   first comment; it posts once each has one, or the thread is resolved.
2. It refuses, naming the review URL, when a submitted review with a non-blank body is neither named with `--ack`
   nor listed in the marker of an earlier comment by the authenticated account; empty-bodied reviews (the author's own
   replies) never need one.
3. An `--ack` naming no submitted, non-blank review of the PR is refused; one naming an already-acked review is
   accepted with a note.
4. The posted line starts ``head `<current head sha7>` ready: `` followed by the body file's text and ends with the
   marker line; `--dry-run` checks and prints without posting.
4a. Only markers on comments by the authenticated account count; a marker by another account and an unmarked "head
   ready" comment ack nothing.
4b. A failed GitHub call exits 1 and posts nothing.
4c. The marker lists the ids acked: a review submitted after a `post` read GitHub isn't in it, so the next `check`
   exits 2 on it.
5. `check` prints the same findings and exits 2 when any is open, 0 when none.
6. With no marked hand-over on the PR, every non-blank review counts.
7. Offline tests (stubbed `gh`) cover 1–6, a replay of #405's 21:57 state (refused: five CodeRabbit threads open, two
   reviews un-acked) and its 22:07 state (posted with `--ack` for the three non-blank reviews then submitted,
   intake review 2 included), with fixtures built from #405's state at those times (threads unresolved, later
   replies and reviews left out).
8. `pr-author` "Hand each head back" and its two other "head ready" mentions name the command; `pr-intake` step 2
   runs `pr-head-ready check` before a round on any "head ready" line by the authenticated account, marked or not, and
   keeps today's judgement for other accounts' lines (D); README documents it; version 0.16.0 in the three
   version files.

## Decisions for the owner

| # | Decision | Recommended answer |
|---|---|---|
| 1 | Which option | A and D: the `pr-head-ready` command, the author's skill text, the intake's check before a round, the README; no hook (C) now |
| 2 | When a thread counts as answered | Resolved, or a non-bot comment after its first one; a bot's later reply doesn't reopen it (a disputing bot reply is a known limit) |
| 3 | Review bodies | Every non-blank submitted review, any reviewer, named once with `--ack <REST id>`; the line's marker records the acked ids, and only markers by the authenticated account count; unknown ids refused |
| 4 | Version | `pr-workflow` 0.16.0, not breaking |

Out of scope: PR-level comments by a bot (CodeRabbit's summary, rate-limit notices), which carry no findings to
answer.

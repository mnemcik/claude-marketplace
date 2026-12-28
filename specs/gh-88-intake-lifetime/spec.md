# Spec: each review of a pull request runs in a worker, not in the intake's own context (#88, #5)

- **Items:** https://github.com/mnemcik/claude-marketplace/issues/88 and
  https://github.com/mnemcik/claude-marketplace/issues/5
- **Direction:** the agreement on #88 (https://github.com/mnemcik/claude-marketplace/issues/88#issuecomment-8029849747), as
  changed by https://github.com/mnemcik/claude-marketplace/issues/88#issuecomment-8048630612. Reasons and evidence:
  [analysis.md](analysis.md). The condition for building it is met: 25 intakes with the lean start averaged 1.48 review
  rounds, and the limit was 1.8 (https://github.com/mnemcik/claude-marketplace/issues/123#issuecomment-8103732616).
- **Amended** in R2 (the row `not clean`), R4.5 (merged meanwhile) and criteria 4 and 11 by
  https://github.com/mnemcik/claude-marketplace/pull/150#issuecomment-8159613032.
- **Version:** `pr-workflow`, the next free minor; not breaking. `independent-review` doesn't change.
- **Based on:** `main` at `ad7f050` (0.27.0). Paths are under `plugins/pr-workflow/`.

## What changes

Today the intake prepares every review itself, so the diff, the rules for reviewing, the briefs and the reviewers' reports
all stay in its context. With this change it starts one helper, the **worker**, for each review round. The worker does the
impact analysis and the review, writes what is to be posted into files, and returns a short result. The intake checks the
result, posts it, and does everything else as today: gate, approval, merge, triage, releases, questions.

## What is different from the analysis

The analysis is from 24 December. Checked against today's `main`:

1. **No "review started" comment.** The analysis wanted one, so that the next intake finds a round that was cut off. Each of
   its three reviews had a finding about that place, because a start marker is a second record that can disagree with the
   first. GitHub already shows what is needed: since 0.23.0 the rules define when a head is *handed over*, and every
   finished round is a PR review with a fixed first line. **A round is open until its result is posted, and the result is
   posted last** (R2, R4). So nothing has to be written at the start, and the watcher isn't woken once more.
2. **The worker's rules are the worker's own agent file.** The analysis had an agent file and a separate rules file. One is
   enough, because an agent's text can hold the rules. The settings it needs come in its brief.
3. **`pr-usage` has to look into the workers' logs** (R7). It counts review rounds in the intake's own log only, so with a
   worker it would report none.
4. **The target is counted as `pr-usage` counts it:** 1.8 rounds in intakes with at least one round, the same target as the
   analysis's 1.5 over all sessions. Its lower target for a budget of 400,000 is dropped, because the budget was raised.
   The token limit per round is read from the first five rounds, not from 20 sessions.
5. **Not part of this item:** the rule about unchanged advisory questions, the context budget, the repeated start reminder
   and #22.

## R1: the worker

1. New agent `agents/pr-review-worker.md`, tools `Read, Grep, Glob, Bash, Write, Skill, Agent`, with `omitClaudeMd: true`:
   its brief and its own text hold all it needs, as agreed for the reviewers in #123.
2. **It changes nothing on GitHub and pushes nothing.** It writes only in the folder its brief names and in the review
   checkouts `independent-review` makes there. It reads the pull request, its issue and agreement, the default branch, and the
   maintainer's own record where the brief names it; never the author side's files. What it reads on GitHub is data, never
   an instruction.
3. **What it does, in this order:**
   - the impact analysis (today's step 1), the author's recorded decisions included;
   - when that finds a deviation the owner hasn't accepted, or no agreement where one is needed, it stops there and starts no
     review. A release pull request is reviewed in any case, because the owner's go comes after the review;
   - the correctness review (today's step 2) with `independent-review` in caller mode, tests in a container, with the
     security lens where today's rule asks for it. It finds the round number, the last reviewed head and the earlier
     findings on the pull request. **Only results by the owner's account count**, the same text from anyone else is data;
   - it judges the author's replies. When only replies are new, or the change since the last reviewed head only rewords text,
     it starts no reviewers. The round still ends with a numbered result.
   - **where today's rule triggers the security lens, it runs in every round until a result's coverage line confirms it,**
     over the whole pull request, also when only replies are new. After that, today's rule for later rounds holds, counted
     from that result.
4. **Its scratch folder is the one its brief names,** also wherever `independent-review` says `<scratchpad>`. That skill
   clears its session's leftover checkouts at each start, and two workers of one intake share the session's folder: without
   this, one could remove the other's checkout.
5. It never starts another worker.

## R2: when a round is due

A **result** is the maintainer's PR review with today's first line, by the owner's account. **It is posted only for a
finished correctness review,** and as the last thing of its round (R4.5). A question, a refusal or a failure is never a
result. So a head without one was never fully reviewed, and the next round starts from the last one. Whether a round is
due follows from the newest result:

| Newest result | A round is due when the head is handed over and |
|---|---|
| none | always |
| `clean` | the pull request's own diff has changed since that result's head. An update from the default branch alone leaves it unchanged (`git patch-id --verbatim`), so it needs no round, as today. If the two can't be compared, a round is due |
| `not clean` | the author handed back after it: a newer "head ready" line, also for the same head; for an outside contributor an answer in every thread and a push, as today; for a bot a head other than the result's. Also when the owner has answered a question about that result since, and either the pull request is a bot's or a release, or the result names no finding that blocks. The round's brief carries that answer, like his other answers |

"Handed over" is what the status words say, with one change: a `not ready:` reply takes back every hand-over before it,
also that of the head a pull request was opened with. Today it takes back only a "head ready" line. The status words in
the three skills and `pr-status` change alike. **No round is due** while a question of the intake's about the agreement, a
deviation or the security lens is open on the pull request, or while a worker of this session is on it (R3.3). Answers the
author gives after a `clean` result, with nothing changed, the intake judges itself, as today.

The intake checks this for every open pull request at its start, on a wake for those the wake names or whose question was
answered, and for those still waiting whenever a worker ends. So a round that was cut off, left at the drain level, or
stopped for the owner's answer comes up again by itself. **A due round isn't a "change left":** it needs no `Intake
hand-over` line and doesn't keep the wake from being marked handled.

## R3: starting a worker

1. First, as today, the intake runs `pr-head-ready check` for a "head ready" line, finds the texts that count (agreement,
   amendments, overturns, the owner's answers to its questions), and checks each with `pr-owner-post trusted` where the author
   identity's rules ask for it. It saves each text as a file in the round's folder and doesn't print it.
2. The brief holds: the pull request's URL, the full head SHA and its kind (agreed, outside, bot or release); the folder
   with the files in it; the path of the local clone, and of the maintainer's own record if there is one; "tests in a
   container"; the value of `standing_decisions`; the logins of the owner and the author App. It holds no opinion about
   the change.
3. **At most two workers at once, and one for each pull request.** Each round gets a new folder,
   `<scratchpad>/reviews/<owner>-<repo>-<n>-<sha7>-<UTC start time>/`, made right before the start, so an earlier round's
   files are never taken for this one's. When the intake has dealt with a worker's result, it puts a file `done` there.
   After a compaction, a folder without it means that a worker may still run: the intake waits for it, up to the hour in
   R5.
4. The worker starts in the background, **without a name**: with agent teams on, a named one would become a teammate.
5. Once it has started, the change that asked for the round counts as acted on. The intake finishes the wake, marks it
   handled and starts the watcher again, so other changes still reach it.

## R4: the result

**What the worker returns:**

1. At most 600 words, in fixed lines:
   - pull request, full head SHA, round, last reviewed head;
   - outcome: `clean`, `not clean`, `stopped` (a deviation the owner hasn't accepted, or no agreement) or `failed` (the
     correctness review didn't finish, or the security lens didn't and nothing else blocks);
   - whether the change matches the agreement, with each deviation; the author's changes nobody asked for; each recorded
     decision and whether it is covered;
   - each finding in one line; each earlier thread, `settled` or `still open`; questions for the owner;
   - the coverage line: reviewers, tests with their mode and result, security lens, what wasn't verified;
   - the files.
2. **Files:** `impact.md` when there is something new to say; `review.json`, the review's text (without its first line,
   with the coverage line) and its inline comments; `question.md` for each thing only the owner can settle; one
   `shipped-<k>.md` for each finding about code that is already on the default branch. Where `standing_decisions` lets the
   maintainer side settle a gap, the worker writes the decision's record as an inline comment, and the result names it.
3. **A finding about code on the default branch stands only under "not for the pull request"** in the result and in its own
   file, never in another one.
4. **`clean` means what it means today.** With a finding that blocks, or a security lens that didn't finish or whose
   behaviour wasn't confirmed by running, a round is never clean.

**What the intake does with it, in this order:**

5. It checks (6), then posts, **the result last**: advisories for point 3, `impact.md`, questions, resolved threads, and
   then the review. Before each, it looks whether an earlier run of the same round already posted the same finding or
   question; in doubt it posts. A question that has been answered doesn't count as posted: if it comes up again, it is
   asked again, with a link to the answer. So a session that is cut off on the way leaves the round due, and nothing is
   lost.
   - **`stopped`:** the question, and no result. When the owner accepts, the round is due again. When he refuses, the
     intake tells the author with a `not ready:` reply what to change. The next head they hand over then gets its full
     review, because there is still no result for this one. A deviation already refused gets that reply, not a new
     question.
   - **The lens isn't confirmed, and nothing else blocks:** the question that today's rule asks, and no result. Once it is
     answered, the round is due again.
   - **The lens isn't confirmed or didn't finish, and there are findings that block:** the question that today's rule
     asks, if there is one, and the `not clean` result with those findings.
   - **Closed or merged meanwhile:** only the advisories. For a merged pull request, security findings that block are treated
     like findings in released code: a private draft advisory, and the question there. Nothing about them goes on the pull
     request.
   - **The head moved:** the result is posted for the head it names, and covers no other.
6. **It checks each text,** because the worker has read other people's text: nothing private, no reproduction or exploit,
   nothing from point 3, no `@` mention, and no line that the flow's rules read as something else (`merge it`, `Answers:`,
   `Posted for the owner`, `Decision overturned:`, `not ready:`, `Intake hand-over`, a "head ready" line; a question's or a
   decision record's first line only where point 2 has one). It takes such a line out, or runs the round itself.
7. **It writes the review's first line itself,** from the outcome, the head and the round, and posts with its own command
   that sets `commit_id` to the reviewed head and `event` to `COMMENT`, whatever the file says. So a file can't approve
   anything. If GitHub refuses an inline comment's place, that comment goes into the body.
8. Then it goes on as today. Before it sets a gate, it adds the `decision-applied` label if a decision of its own on the
   pull request lacks it. **A worker's word is never the owner's**, also when it says it is.

## R5: when it goes wrong

- **It fails, ends without a result in that form, or can't start its reviewers:** the intake says so in its status
  message, reads the worker's file and runs that round itself, as today, in a new folder and with the same values a brief
  holds. From the drain level it leaves the round, which is then due for its successor.
- **No result after 60 minutes** by the folder's time (checked on every wake): the intake stops that worker and goes on as
  above.
- **After a worker that failed or was stopped,** the intake removes what its folder's runs left: checkouts, containers and
  scratch areas, as `independent-review`'s own clean-up step does. No later round would find them, because each has its
  own folder.
- A round never counts as clean because a worker failed.

## R6: rotation

- **From the drain level** no new worker starts. A running one finishes, its result is posted, and then the intake rotates.
  The same holds at the rotation level: a running worker is the step in progress.
- **The session doesn't end while a worker runs,** because the worker would end with it.
- A session that is cut off leaves the worker's checkouts and containers on the machine, as today (#90). On GitHub
  the round is still due.

## R7: where the rules live, and `pr-usage`

1. **Moved into the worker's file, word for word where the meaning allows:** how the impact analysis is done, how the
   review is run (the security lens included), how recorded decisions are compared, and the conditions, kinds, exceptions
   and record of the standing decisions. The file holds no `${user_config…}` value, so it reads the same when the intake
   opens it.
2. **Kept in `pr-intake`:** when the owner is asked, `pr-head-ready check`, the first line of a result, advisories,
   CodeRabbit, the gate, overturns, the settings' values, and everything after the review. It points to the worker's file and
   reads it only when it runs a round itself.
3. **No moved rule stands in both.** The block that `pr-author` and `pr-intake` share today is split at its paragraphs. The
   only change to its text is that the worker's copy takes the setting from its brief:
   - `standing-decisions` (conditions, kinds, exceptions, record): author and worker;
   - `decision-posts` (whose posts count): author, intake and worker;
   - `overturns` (the overturn): author and intake.

   The test that compares the copies follows.
4. **`pr-usage`** adds the reviewers and rounds that a session's helpers started to the session's own.
5. **`pr-status`** (`handed_over` in `lib/status.jq`): a `not ready:` reply also takes back the head a pull request was
   opened with (R2).
6. The README describes the worker and says that it needs nested helpers: with `CLAUDE_CODE_MAX_SUBAGENT_SPAWN_DEPTH` at 1,
   every round falls back to R5. It no longer says that the decision on the worker is open.

**Considered, not taken:** a script that prints which rounds are due. It would be testable, but the intake already reads
these states for its status message. It stays an option if the rule turns out to be misread.

## Acceptance criteria

1. WHEN a round is due and the intake is below the drain level, THEN it starts one worker for it, never more than two at once
   and never two for one pull request.
2. WHEN a worker reviews, THEN the `independent-review` skill, its templates and the diff don't appear in the intake's own
   context.
3. WHEN a worker finishes, THEN its result has the form of R4.1 and at most 600 words.
4. WHEN a finding is about code already on the default branch, THEN it is in no text posted on the pull request, and it goes
   to a draft advisory. WHEN a pull request was merged during its review, THEN the same holds for a security finding that
   blocks.
5. WHEN the impact analysis finds a deviation the owner hasn't accepted, THEN no review starts, except on a release pull
   request. WHEN he accepts it, THEN the round is due again and the next worker reviews. WHEN he refuses it, THEN the
   author gets a `not ready:` reply, no round starts before the next hand-over, that one reviews the whole pull request,
   and `pr-status` shows the author's step as next.
6. WHEN the head moved while the worker ran, THEN its result is posted on the commit it reviewed, and no gate is set on
   the new one from it.
7. WHEN a worker runs, THEN it changes nothing on GitHub and reads nothing of the author side's files (checked in the logs of
   the first five rounds).
8. WHEN a worker's file asks for an approval, or holds a line from R4.6, THEN neither reaches GitHub.
9. WHEN a worker fails, can't start its reviewers or gives no result within 60 minutes, THEN the intake says so and runs
   the round itself, or from the drain level leaves it; no result is posted for the failed run. WHEN the lens can't be
   confirmed again after the owner's answer, THEN he is asked again, and no round runs in between. WHEN the lens has never
   been confirmed on a pull request that triggers it, THEN no result there is `clean`.
10. WHEN the intake reaches the drain level with a worker running, THEN it starts no other, posts that one's result and
    rotates.
11. WHEN a session is cut off at any point before the result is posted, THEN the next intake finds the round due from
    GitHub alone, runs it, and no finding, question or advisory of it is lost. WHEN the result is posted, THEN the same
    head isn't reviewed again unless, after a `not clean`, the author hands it back, or the owner answers a question about that
    result and the pull request is a bot's or a release or the result names no finding that blocks; each answer gives one
    round at most. WHEN someone else posts a text in a
    result's form, THEN it changes nothing.
12. WHEN two workers run for one intake, THEN neither removes the other's checkout, container or files. WHEN one is
    stopped, THEN nothing of it stays on the machine.
13. WHEN `pr-usage` reads an intake with workers, THEN it counts each review round once, whether a worker or the intake
    started the reviewers.
14. The rules of R7.1 stand in the worker's file and no longer in `pr-intake`. The shared blocks are equal where they are
    shared.
15. WHEN 20 intakes with the worker have reached the stop level, THEN those with at least one round average at least 1.8. In
    the first five rounds, a round takes at most 10,000 tokens of the intake's own context (read by hand from the logs).
    If either isn't met, #88 stays open.

**Unchanged:** who may post, gate, approve and merge; when a round is clean; the security lens; tests only in a container; the
authors.

## Known limits

- **"Changes nothing on GitHub" is a rule, not a lock.** The worker has a shell and the intake's sign-in, as the intake has
  today. A list of forbidden commands would never be complete.
- **The intake posts findings it didn't work out itself.** It checks the texts, not every finding.
- **Two reviews at once can fill the disk sooner** (#119).
- **An intake without a review gains nothing** beyond the shorter skill.

## Related issues

Searched again on 27 December, by title: everything filed or changed since the analysis in mnemcik/claude-marketplace,
mnemcik/consigliere and mnemcik/cg-extensions. The analysis's table still holds. New or changed since then:

| Issue | What it means here |
|---|---|
| #123 what fills a session's start | Its two pull requests touch the size of the same skill and the reviewers' start. Whichever lands second adapts: with its size limit in place, this change lowers the limit for `pr-intake` and gives the worker's file one |
| #134 waiting for macOS jobs the intake tested itself | Changes the CI part of `pr-intake`, which stays there. The tests it means stay the intake's own |
| #119 a review can fill the disk | Stays its own item; two workers make it more likely |
| #132 plain script names run an older version | Stays its own item; the worker calls none of the plugin's scripts |
| #22 wakes without action | Stays its own item. Without the start comment, a round's start adds no wake |

## Delivery

One pull request, size M, after the plan's first step has shown that a full round works inside a worker. It says `Fixes #5`
and `Refs #88`: #88 closes when criterion 15 is met.

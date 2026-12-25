# Spec — the message layout, and `pr-status` that prints its facts (#55, PR 2)

- **Item:** https://github.com/mnemcik/claude-marketplace/issues/55
- **Analysis:** [analysis.md](analysis.md) (options, evidence, criteria)
- **Decided so far:** decisions 1–9 (https://github.com/mnemcik/claude-marketplace/issues/55#issuecomment-7458219098);
  the full block only on a change, and what waits on the owner first
  (https://github.com/mnemcik/claude-marketplace/issues/55#issuecomment-7966983374); the layout of the orchestrator's
  messages (https://github.com/mnemcik/claude-marketplace/issues/55#issuecomment-7969654277), called **the layout** below.
- **Agreed:** https://github.com/mnemcik/claude-marketplace/issues/55#issuecomment-8048086563, at `9d6badf`, with one change,
  worked in: a decision message names the new and edited comments instead of holding `pr-owner-post show`'s whole output.
  Amended by https://github.com/mnemcik/claude-marketplace/issues/55#issuecomment-8060669629, worked in: when a question on
  a closed item counts (section 4), and a third fixed first line (sections 6 and 9).
- **Size:** L (decision 9)

Line and section references are to `main` at `6403e81` (`pr-workflow` 0.22.0).

## 1. What changes

Today the orchestrator fills in its status block by hand, from memory and its own reads. After this PR:

- a script, `pr-status`, reads tmux and GitHub and prints **the whole frame of the message**: headings, counts, links,
  the sessions table, the legend, the bullets;
- the session fills in only the marked slots, which need judgement: what just happened, the explanation of a decision,
  and the closing question;
- the session copies everything else as printed.

The intake and the authors get the same layout as a template they fill in by hand (section 6).

## 2. The orchestrator's message

`pr-status --record …` prints this. A slot is a line starting `<<` and ending `>>`; the session replaces it and leaves no
slot in the message. Text in the slots is Markdown.

````markdown
<<what just happened: one or two sentences, the outcome first>>

## 👉 Needs you: one decision (1 of 3)

<<the question, as one full sentence in bold>>
https://github.com/<owner>/<repo>/issues/<n>#issuecomment-<id>
<<what the item is about and why it matters, for someone who hasn't opened it>>
<<the options, each with its catch>>
<<My recommendation: the choice and its reason>>
New or edited since the question was asked:
- https://github.com/<owner>/<repo>/issues/<n>#issuecomment-<id> (by <login>, new, 1 h ago)

Also waiting, in this order:
- https://github.com/<owner>/<repo>/issues/<n>#issuecomment-<id> (asked 3 h ago)
- https://github.com/<owner>/<repo>/pull/<n> (labelled `needs-owner`, no marked question)

## Sessions (14:10 UTC)

| | Window | Item | State |
|---|---|---|---|
| 🔴 | a-x12 * | https://github.com/<owner>/<repo>/issues/<n> | spec: waits for your answer |
| 🔵 | a-x15 | https://github.com/<owner>/<repo>/pull/<n> | pull request: working |
| 🟡 | a-x17 | https://github.com/<owner>/<repo>/pull/<n> | pull request: waits for the intake |
| 🟡 | intake | – | idle, watching |

🔵 working · 🟡 waiting, not on you · 🔴 waiting on you · 🟢 finished · ⚠️ problem · * changed

- Triage applied, to check: https://github.com/<owner>/<repo>/issues/<n> (Bug, Low)
- Decision applied, to check: https://github.com/<owner>/<repo>/issues/<n>#issuecomment-<id>
- Couldn't read: <what> (<why>)
<<a short bullet only the session knows, such as free author slots; or nothing>>

<<the question again, in bold, answerable in a word>>
````

**Needs you.**

- The heading is one of:
  - `## 👉 Needs you: one decision (1 of <M>)`, where M is everything that waits on the owner, steps included;
  - `## 👉 Needs you: one step (1 of <M>)`, for something only he can do, such as a prompt in a window;
  - `## ✅ Needs you: nothing`, only when every read behind it worked;
  - `## ⚠️ Needs you: unknown`, when one failed and nothing is known to wait. When one failed and something does wait, the
    count reads `(1 of <M>, more may be hidden)`.
- **One thing at a time.** One entry is shown in full, the rest as one line each. The script picks it: steps first, then
  questions on items with an open session, then the others, each oldest first. `--now <url>` picks another one, when the
  owner asks for it or puts one off; the record keeps that choice until the picked one is answered.
- **An entry this session has explained before, and unchanged since,** gets one line instead of its slots:
  `Still open: <url> (asked <age>, explained at <HH:MM> UTC)`. `--explain` prints the slots again, when he asks. "Changed"
  means the question was edited, or somebody other than a bot commented on its item after it was explained.
- **New and edited comments.** Below the explanation, the script names each comment, review and review comment by an account
  that isn't a bot that is new or edited since the question was asked, or since it was last explained: its URL, the
  account, `new` or `edited`, and its age. With none, the part isn't printed.
- **`pr-owner-post show` stays out of the message.** The session runs it and reads all of it, before it explains a question
  and again right before it posts the answer. When something changed in between, it tells the owner first and asks again.
  Section 2 of the skill is changed to say this, for a question on a draft advisory too (read there by hand, as today).
- **A step** is printed as `<<the step, in full>>` with the window or URL. A sequence of steps (a browser checklist) is
  given one step per message; the session waits for his word, checks the result where it can, then gives the next one.
  The session passes `--now step` on every run while the sequence goes on: it keeps the heading on the step, counts it as one
  entry, and explains no question meanwhile. The record doesn't keep it, so it ends with the first run without the option.
- With nothing waiting, the closing question slot isn't printed.

**Sessions.** One row for every open session of the run except the orchestrator's own (section 3), the intake last. The
table is always whole: when nothing in it changed, one line stands for it,
`Sessions: unchanged since <HH:MM> UTC (<n> open).`, and never a table with only the changed rows.

**Bullets.** Printed only when they hold something. Besides the three above:

- `Left the table: <window> (<why>)`, once, for a window that is gone since the last recorded message;
- `Not part of this run, as far as the script can tell: <windows>`, for windows in the same tmux session that
  `pr-session` didn't start.

**When.** The script decides, from its record (section 5):

- **Full message:** the first run with `--version`, `--full` (the last message, after a compaction, or when the owner
  asks), and any run where something shown changed. A time or an age is no change; a read that newly fails is one. Both
  options, and `--redo` (section 5), include `--explain` and print the whole table, so a successor's first message never
  points back into a closed window. The names under "Not part of this run" don't count as a change.
- **Otherwise one line:** `Nothing new since <HH:MM> UTC. <the "Needs you" heading's words>.` The session sends that line
  alone, with an answer above it when the owner asked something. The time is that of the last full message; every time
printed has its date in front when it isn't from today.

`--version <v>` adds the line `pr-workflow <v>` under the table's legend (section 11 of the skill: the first message names
the loaded version).

**Links** are full URLs, never Markdown link text, in the slots too: the owner's tmux can't open link text. A table row
shows one URL, the PR when there is one, otherwise the issue. No titles and no comment text come from the script.

## 3. Which sessions, and their state

**Windows.** Every window of the tmux session the script runs in, except the caller's pane, whose newest `pr-session` start
folder (`…/sessions/prompts/<window>.XXXXXX/prompt.md`, with a `window:` line of that exact name) says `role: author` or
`role: intake`, and has the same `profile:` as the caller's `PR_WORKFLOW_PROFILE` (or neither has one). A session's start is
that file's time. Only the `key: value` lines after the "Load the … skill" line are read. The batch tracker's checklist is
**not** read: it is edited by hand, and one item can have several entries with the same stop.

**When a session's work is finished:**

- `analysis` or `spec`: its proposal is posted on the item after the session started. To tell it from any other question,
  `pr-author` gives the proposal a fixed first line: `Question for the owner: proposed analysis` or
  `Question for the owner: proposed agreement` (as the queue's `proposed queue` already has).
- `implementation` or `spec-implementation`: its newest PR merged after it started, none of its PRs is open, and no
  `Author status` came after that merge (an author posts one when another PR follows).
- Any stop: the item is closed.

**An open window** gets 🟢 only when its work is finished **and** the session has `ended`. Until then it keeps its normal row.

**A window that is gone** is known from the record: it was in the last recorded message and isn't open now. With its work
finished it gets a "Left the table" bullet, once. Otherwise it keeps its row, ⚠️ `<stage>: closed before its work was
finished`, until its item has another open session or its work counts as finished.

**What tmux shows**, from the pane's visible text, the first that holds. The patterns stand in one place in `lib/`:

| Session | Rule |
|---|---|
| `dialog` | a choice list is on screen (`❯ 1.`) with `Esc to cancel`, or one of the trust prompts `pr-session` already knows |
| `working` | `esc to interrupt` is in the last five lines that aren't blank |
| `ended` | the pane's process is a shell or gone, or the session's last printed line is `DONE <window>` |
| `at prompt` | the input box is on screen, and below it the footer Claude Code shows when idle |
| `unknown` | anything else, or no tmux |

A pane showing a refused push (`Permission denied (publickey)`, `agent refused operation`), in a session that isn't
working and has commits its upstream lacks, adds the step "unlock the SSH agent".

**What GitHub shows.** The branch is the one checked out in the session's `checkout:` folder, or its `branch:` line without
one. Its PR is an open one with that head, or else the newest; only PRs by the owner's account from the repo itself count,
not from a fork. Until a stand-in's own PR exists, it is the `take-over:` one. With neither folder nor branch, the state
`couldn't be read`.

| Stage | Rule |
|---|---|
| `pull request` | an open PR, or a merged one whose item is closed |
| `analysis` / `spec` | the stop says so; for `spec-implementation`, `spec` until a post for the owner ending `agreed in session.` answers a `proposed agreement` posted after the session started (with `continue: yes`, at any time) |
| `implementation` | anything else |

An open PR is **handed over** when it isn't a draft, and the newest "head `<sha>` ready" line by the owner's account names
its head, or no such line exists and its last commit is older than the PR. A `not ready:` reply by the owner's account
after that line takes it back (this is #107's first case, the draft its second).

**Whose step is next**, the first that applies:

1. `owner`: anything under "Needs you" that belongs to this row (section 4).
2. `author`: no open PR; not handed over; `mergeStateStatus` `DIRTY` or `BEHIND`; a failed check; or a maintainer review
   `not clean` after the hand-over.
3. `CI`: a maintainer review `clean` at this head, and checks still running or cancelled.
4. `intake`: anything else.

While GitHub still computes the merge state (`UNKNOWN`), the script reads it once more after three seconds, then goes on
without it. The newest run of every check counts, except the gate status (`--gate`). A check is failed on `failure`, `error`,
`timed_out` or `startup_failure`; one that is queued or waits for approval counts as running. A cancelled one is neither
passed nor failed: the row says `waits for CI, a check was cancelled`, since somebody has to start it again.

To read a review's result, its first line gets a fixed start in `pr-intake`:
``Review <n> (maintainer side) at `<sha7>`: clean`` or `…: not clean`. Only reviews by the owner's account with that start
count. Any other review is ignored, so one written before the update reads as `waits for the intake`.

**The row's mark**, the first that applies: 🔴 the owner is next · 🟢 finished and ended (above) · ⚠️ closed, or ended with
its work unfinished, or something couldn't be read · 🔵 `working` · 🟡 anything else.

**The state text** is `<stage>: <words>`, from this list only:

| Words | When |
|---|---|
| `waits for your answer` | an open question |
| `waits for you, no marked question` | `needs-owner` without one |
| `waits for you at a prompt in its window` / `waits for you to unlock the SSH agent` | a step |
| `finished, its window is still open` | 🟢 |
| `merged, the session is closing` / `item closed, the session is closing` | the item is closed, with or without a merged PR of the session, and the session hasn't ended (🔵 or 🟡); goes before the words below |
| `closed before its work was finished` / `ended before its work was finished` | ⚠️ |
| `couldn't be read` | ⚠️ |
| `working` | 🔵 |
| `waits for the intake` / `waits for CI` / `waits for CI, a check was cancelled` | 🟡 |
| `at its prompt, its own step is next` | 🟡, the author is next and isn't working |

`, <n> commits not pushed` follows when the session isn't working and its checkout has commits the upstream lacks (or
`, branch not pushed` with no upstream). The intake's row has `–` as its item and `working`, `idle, watching`,
`waits for you at a prompt in its window`, `ended`, or `not running` (⚠️, with no intake window).

## 4. What waits on the owner

**Questions** are found by the skill's own rules (`pr-orchestrator` section 2), on:

- every issue and PR with `needs-owner` in the intake repos and the tracker's repo, closed ones included;
- the item and PR of every session in the table;
- the draft security advisories of the intake repos.

An open issue or PR never counts as closed. On a closed issue, only a switch-over question counts, or one posted after it was
closed, wherever it was found. For a merged or closed PR, the issue it implements decides: while that issue is open, every
question on the PR counts. That issue is known from the PR's closing links and from the session whose branch the PR came
from. With no issue known, the question counts.

A question is open until an unedited post for the owner names it, and open again when it was edited after that answer. A
triage question is closed too once `triaged` was added, or the owner's account reopened the issue, after it; a switch-over
question isn't. A `needs-owner` item without an open question is listed as such.

**Steps** are each `dialog` and each refused push. A step only the session knows of is given with `--now step`.

**Applied, to check:** the open issues with `triage-applied` (type and Priority as they are now, and Size where the repo
has that field) and `decision-applied` (each decision comment by the owner's account on the issue and its PRs).

The post-for-the-owner test moves from `pr-owner-post` to `lib/`, and both scripts use it. `pr-owner-post` behaves as before.

## 5. The script

```text
pr-status [--record [--version V] [--full] [--now URL|step] [--explain] [--redo]] [--json]
          --repos OWNER/REPO[,…] [--tracker URL] [--gate NAME] [--state-dir DIR]
pr-status --listed --repos … [--tracker URL]
```

- **Without `--record`** it prints the full message and stores nothing, for the session's own checks. `--json` prints the
  same data as JSON, for #58's watch (decision 6).
- **The record** is one file per tracker (or per repo set with no tracker) in
  `${XDG_STATE_HOME:-~/.local/state}/pr-workflow/status/`, mode 0600, replaced in one step. It holds the rows, each
  session's repo, branches and start time, the questions with when each was last explained, the applied issues and
  decisions listed, and the time. A successor uses the same record. A damaged record counts as none, and "Couldn't read"
  says so.
- **A message that wasn't sent** (the owner interrupted it, or the session was cut off) must not count as shown. The record
  keeps the one before it, and `--redo` starts from that one and prints the full message, also when it is run twice. The skill says: after an
  interrupted message, run `--redo` first, and take no label off.
- **`--state-dir`** is the plugin's state folder (default as below), which also holds `pr-session`'s start folders. The first
  run with a tracker takes over the record kept for the same repos without one.
- **`--listed`** prints the applied issues and decisions the last recorded full message listed. Section 2 of the skill takes
  the labels off exactly those when the owner's next message arrives, also after a compaction and as a successor
  (decision 5). The check that every decision was listed stays.
- **A failed read** names itself under "Couldn't read" and never reads as "nothing". Exit 0 with a message; exit 1 only
  when none could be built.
- **Calls:** for each repo, one list per label and one of draft advisories; for each item, PR and advisory, one query and
  its further pages. The number is stated in the script's header, and a test counts it.
- **Untrusted text:** titles and comment text are never printed. Every printed value is a URL built from checked parts, a
  number, a fixed word, an account name of `[A-Za-z0-9-]`, or a window name, with every character outside `[A-Za-z0-9._-]` printed as `?`.
- **Without tmux** (manual mode) the rows come from the start folders of the last 7 days whose work isn't finished, with
  the session `unknown`, which is no problem mark there.
- Bash 3.2, `gh`, `jq`, `git`, `tmux`, on macOS and Linux, like the other scripts.

**When it can't run**, the session writes the same layout by hand, with the heading
`## Sessions (by hand: pr-status failed: <why>)` (decision 8).

## 6. The skills

- **`pr-orchestrator` section 12** becomes: run `pr-status --record …`, fill the slots, copy the rest; the rules for slots
  and steps (section 2 above); the by-hand fallback with the template. Section 2 no longer says to show `pr-owner-post show`'s
  whole output (section 2 above). Sections 2 and 9–11 name the record and the script
  where they mean "the last status block".
- **`pr-intake`** keeps filling in its message by hand, in the same layout: outcome; `Needs you`; a **Pull requests** table
  (mark, full URL, state, the intake's next step); bullets for release holds, applied triage and decisions, and what
  couldn't be read; the closing question. Its **End** section stays as it is, "safe to restart" included. Under an
  orchestrator its `Needs you` lists the entries by URL without explaining them, since the owner decides in the
  orchestrator's window. Each triage question's first line starts `Question for the owner (intake): triage`; the
  switch-over question keeps its own, `Question for the owner (intake): triage switch-over`.
- **`pr-author`**: outcome; `Needs you`; one line `<mark> <full URL>: <state>. Next: <step>.`; the closing question. Under
  an orchestrator, `Needs you` only links the question.
- **What stays in all three:** `DONE` is the very last line of the last message, below the closing question, because the
  `DONE` gate reads only that line; a signal line goes below the message; a session its profile check stopped writes only
  which values differ; facts come from reads made in this wake; an item is never named by a session's own number.
- **The shared rules block** in the three skills is rewritten to the marks, words, "When" and link rules above. The five
  marks replace 0.19.0's `🔴 owner`, `✅ done`, `⚠️ problem`, `🟢 working`, `⏳ waiting`.
- **#107 is solved here:** its first two cases by section 3, in the shared block too. Its third: a release hold that fits
  none of the words (a date, another repo's release) waits on the `owner`. Its fourth: the checksums cover each role's
  whole message section, its first sentence included.
- **README:** a `pr-status` section, and the test file in "Tests".

## 7. Related issues

**Searched:** the titles of all open issues, and of those closed since 2026-09-25, in claude-marketplace, consigliere,
cg-extensions and cg-extensions-registry; the text of all their issues for "status block", "pr-status" and "legend emoji";
the issues linked with #55. No other tracker was searched.

| Issue | In common | What happens |
|---|---|---|
| https://github.com/mnemcik/claude-marketplace/issues/107 | gaps in the words of this block | solved here (section 6) |
| https://github.com/mnemcik/claude-marketplace/issues/58 | needs the same state per session | stays its own; reads `pr-status --json` (decision 6). Noticing a stalled session stays there |
| https://github.com/mnemcik/claude-marketplace/issues/117 | which sessions belong to a run | stays its own; here a window belongs by its `pr-session` start folder, and others are named in a bullet. #117 can replace that rule |
| https://github.com/mnemcik/claude-marketplace/issues/89 | output repeated on every wake | stays its own; the one-line message and the "Still open" line take away the repeats of this block |
| https://github.com/mnemcik/claude-marketplace/issues/57 | usage limits near the status | stays its own (decision 7) |
| https://github.com/mnemcik/claude-marketplace/issues/77 | the hand-kept tracker | stays its own; the script doesn't read the checklist, so nothing here depends on it |
| https://github.com/mnemcik/claude-marketplace/issues/54 | the `decision-applied` list | stays its own; the list is kept and gets the record |
| https://github.com/mnemcik/claude-marketplace/issues/13 | explaining an item before its decisions | stays its own (the `analysis` skill); same principle |
| https://github.com/mnemcik/claude-marketplace/issues/4, https://github.com/mnemcik/claude-marketplace/issues/116 | reading CI too early as green | stay their own (`pr-watch`); `pr-status` counts queued checks, and workflows waiting for approval, as running |
| https://github.com/mnemcik/consigliere/issues/205 | the state of a session at a glance, in its last message | stays its own; it covers every session, this only the PR flow |
| https://github.com/mnemcik/cg-extensions/issues/35 | links that can't be clicked in tmux | stays its own; full URLs work with or without it |
| https://github.com/mnemcik/cg-extensions/issues/45, https://github.com/mnemcik/cg-extensions/issues/102 | mechanical steps as code; the flow as an extension | stay their own; the script moves there with the rest |

## 8. Acceptance criteria

Each is a scripted run against fake `gh` and `tmux` in `tests/test-pr-status.sh`, unless it says otherwise. They replace the
PR 2 criteria of the analysis; what differs from those is in section 9.

1. The message has the parts of section 2 in that order; with nothing waiting and nothing to list, only the outcome slot,
   `✅ Needs you: nothing` and the table.
2. One entry is in full, the others one line each, in the stated order; `--now` changes which one.
3. A question explained before gets "Still open"; after an edit, a new comment on its item, or `--explain`, its slots; each new or edited comment is named, a bot's isn't.
4. Questions of each kind (comment, review, review comment, body, advisory) open, close and reopen as section 4 says; a
   triage question closes on `triaged`; a switch-over question doesn't. A question on an open PR counts whatever its linked
   issues' state, and so does one on an earlier merged PR of an open issue, or on a merged PR with no issue known.
5. Every window `pr-session` started in this tmux session has a row, after an orchestrator rotation too; the caller has
   none; a reused window name takes its newest start; another window shows in the bullet; another profile's has no row.
6. The 2026-12-04 case: the PR merged and the pane's last line is still `READY`; the row says `merged`.
7. A window gone with its work finished leaves with one bullet, once; with its work unfinished it keeps a ⚠️ row, also when
   an older start of the same item and stop finished, and when only an earlier question was answered. An open session
   between two PRs, or after its proposal, isn't 🟢 before it has ended.
8. Each row of the tables in section 3 gives its mark and words, from captured panes and PR states: draft, refused line,
   conflict, `UNKNOWN`, failed, cancelled and queued checks, clean and not clean review, a review in another form or by
   another account, a fork's PR with the same branch name; a busy screen with an unusual footer isn't `at prompt`.
9. An unchanged state prints one line with `--record`; a changed row prints the whole table with `*` on that row; a changed
   question with an unchanged table prints the "unchanged" line for the table.
10. A run without `--record` changes neither the marks nor `--listed`; after `--redo` both are as if the unsent message
    hadn't been recorded; a first run of a successor explains the open question and prints the whole
    table, with nothing changed; a run after `--now step` without it goes back to the questions.
11. Each failed read (`gh`, `tmux`, a start folder, advisories, a damaged record) shows under "Couldn't read", and "Needs
    you" doesn't say "nothing".
12. A title or comment with Markdown, control characters or instructions leaves no trace in the output.
13. The number of `gh` calls stays within the stated number.
14. `--json` holds the same rows, questions and lists as the message.
15. `test-pr-owner-post.sh` passes unchanged.
16. `test-skill-text.sh`: the shared block, each role's template and rules, and the review's first line are compared whole, and the rules that stay
    (section 6) are present.
17. By hand, before the PR opens: a read-only run without `--record` in the owner's running tmux session, compared with
    GitHub row by row.

## 9. Confirmed by the owner

The first three are wishes of the owner's that weren't on this issue before. The rest are choices this spec makes, or
changes to what was agreed. All are confirmed in the agreement.

1. **Full URLs instead of link text**, everywhere in these messages.
2. **The sessions table always has a row for every open session**; when nothing in it changed, one line stands for the
   whole table.
3. **Steps he does himself come one at a time.** The spec does the same for decisions: one explained per message, the
   others as one line each.
4. **Four columns** (mark, window, item, state) replace the seven agreed before; *Stop*, *Item state*, *Waits on* and
   *Unpushed* become words in *State*. Unpushed commits show only when the session isn't working.
5. **The rows come from the open windows and the last message, not from the tracker's checklist** (the analysis read the
   checklist).
6. **Three fixed first lines**, so the script can read them: the intake's review (`clean` or `not clean`), an author's
   proposal (`proposed analysis`, `proposed agreement`), and the intake's triage question (`triage`).
7. **The intake and the authors take over the layout, the marks and the full URLs**, still filled in by hand.
8. **#107 is solved in this PR.**
9. **Smaller changes to decisions 1–9** that follow from the layout: the session copies all but the slots (decision 1 said the
   whole block); the sections and words of decisions 2 and 3 are replaced by those above; the by-hand heading reads
   `## Sessions (by hand: …)` (decision 8); the tracker's URL is no longer in the message.

**Limits.** What a session is doing is read from the text on its screen, which can change with a Claude Code version; the
script then says `couldn't be read` instead of guessing. The explanations are still written by the session. A session that
starts and ends between two messages is never in the table. A session that merges one PR of several and then closes counts
as finished if it posted no `Author status`. A commit made before the PR was opened and pushed after it reads as handed over.
An author that started before the update posts its proposal without the fixed first line, so its row can stay ⚠️ after its
window closes, until its item closes or gets another session.

## 10. Version

`pr-workflow` 0.23.0, or the next free minor, marked "(breaking)" as `CLAUDE.md` asks below 1.0.0: the marks and the block's
shape change. Sessions on the older version keep their block until they restart.

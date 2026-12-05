---
title: "Analysis — a fixed status-block format for the PR flow"
created: 2026-12-05
item: "https://github.com/mnemcik/claude-marketplace/issues/55"
depth: full
change_size: L
verdict: proceed
---

# Analysis — a fixed status-block format for the PR flow

## Question

`pr-orchestrator` section 12 lists what the orchestrator's status block must contain, but not its layout, field
names, wording or order, and the block is written by hand from the session's memory on every message. So the
owner, who reads one after every message, gets a block that differs in shape from message to message and from one
orchestrator session to the next, can't see at a glance what changed, and is sometimes shown a state that is no
longer true. The intake's and authors' blocks have the same open shape.

This is a **"how"** item: the owner asked for a defined format (a template); the open questions are what the block
carries, in what order and shape, who shares it, and whether a script builds it.

## Current state (evidence)

**The rules today** (all at `52583ea`, pr-workflow 0.10.0):

- Orchestrator: *"End every message to the owner with a status block: each window, its item and its state; what
  waits on whom; the `needs-owner` items of the batch with their open marked questions; the open `triage-applied`
  issues (section 2); what the owner must do."* (`plugins/pr-workflow/skills/pr-orchestrator/SKILL.md:100`). No
  layout, no field names, no state vocabulary, no order. Section 11 adds the loaded version to the first block
  (`:96`). Section 2 makes the block the trigger for removing `triage-applied` (`:25`): the label comes off the
  issues *the last block listed*, and nothing is removed "if you can't tell which issues that block listed (after a
  compaction, or as a successor …)".
- Intake: *"per PR, its state, what the intake does next, what it waits for and from whom, and the `needs-owner`
  items (without an orchestrator, also the open `triage-applied` issues)"* (`skills/pr-intake/SKILL.md:123`; the
  listing rule `:56`; `needs-owner` `:83`).
- Author: *"the PR's state, what you do next, what you wait for and from whom, and any action the user must take"*
  (`skills/pr-author/SKILL.md:39`).
- No script builds any block. The plugin ships `pr-session` (starts role windows, writes each window's first
  message, with its `item:`, `stop:` and `checkout:` lines, to `$XDG_STATE_HOME/pr-workflow/sessions/prompts/<window>.md`,
  `bin/pr-session:150-162`), `pr-watch` (the intake's PR watcher, `bin/pr-watch`) and `pr-owner-post` (which already
  recognises a post for the owner: last two lines `Answers: <url>` and the marker, `bin/pr-owner-post:123`). The
  orchestrator has no shipped watch (#58).
- `test-skill-text.sh` has no check on any status block's shape.

**What happens in practice** (the problem's evidence):

- **Stale state from memory**, public: on 2026-12-04, consigliere#348 merged at 09:36:40Z and #53 at 09:57:57Z,
  while the orchestrator's blocks until ~10:05Z still listed both as "ready, waiting on the intake"; the blocks were
  written from the last signals, not read from GitHub and tmux
  (https://github.com/mnemcik/claude-marketplace/issues/55#issuecomment-7408427962,
  https://github.com/mnemcik/claude-marketplace/issues/58#issuecomment-7408407951). #58's later comments show more
  of the same root: ended windows left open and still listed, a question missed because only the newest comment
  was read (https://github.com/mnemcik/claude-marketplace/issues/58#issuecomment-7425067046,
  https://github.com/mnemcik/claude-marketplace/issues/58#issuecomment-7435643446).
- **Shape drift**, counted in one orchestrator session's transcript of 2026-12-03..05 (not public; only counts are
  quoted): 242 status blocks; 60 used a `Window | Item | State` table and 179 a bullet list headed "Tabs"; five
  heading variants (`Status`, `Status (pr-workflow 0.8.0)`, three `… loaded; … released` forms); more than 30
  distinct field labels, among them five names for the same owner-actions field ("What you must do", "You", "You
  need to", "What you must do when back", "Waiting on you") and four for the waiting field ("Waiting", "Waiting on
  others", "Waiting on someone else", "Waiting on a free author slot"); fields that came and went ("Usage", "Queued
  next", "Done this run", "Keep-awake", "Watching", "Merged since the last report"); the same state written "waits
  on the intake" (70), "waiting on the intake" (49) and "with the intake" (15). Open questions were often named by
  the session's own running number ("item 45 is open") rather than by their GitHub URL, so a successor or the
  owner can't open them from the block.
- **Authors' blocks** drift the same way (author transcripts, counts only): the owner-action field appears as "For
  you", "Owner action" and "Your action"; the block heading as `Status` and `Status:`.
- **Cost:** a block of 10–25 lines is written as output on every message to the owner, and rebuilding it means
  reading tmux screens and GitHub by hand each time (the issue body; consistent with the transcript sizes above).
  Its exact share of output tokens isn't measured; cg-extensions#97 is the issue for measuring it. A block the
  session copies into its message is generated output whoever built it; only a block the owner reads somewhere
  else (a pane, below) avoids that cost.

**Related items** (they bear on the answer):

- **#58** (orchestrator watch, per-tab state): asks for exactly the per-window state model a generated block needs
  (working / waiting on the intake / waiting on the owner / done), and says *"a status block built from tmux and
  GitHub could share the same state"* (issue body). Its comments add: notice ended windows, idle windows with a
  hung background job, and every comment since the last look, not only the newest.
- **#54** (standing decisions), decided 2026-12-05 (https://github.com/mnemcik/claude-marketplace/issues/54#issuecomment-7434740706,
  analysis on branch `gh-54-standing-decisions` @ `75f39ba`): adds a `decision-applied` label that *"every status
  block of the listing session lists"* with its decision links, removed on the owner's next message exactly as
  `triage-applied` (its analysis B3 and "Dependencies": *"#55 (the status block gains one list; its template should
  include it)"*). Its criteria rule (decision 10) asks every spec to group criteria as functional, behavioural and
  technical, each naming its check: followed below.
- **#57** (pause/resume): asks that the orchestrator warn the owner *before* the 5-hour and 7-day usage limits.
  The usage numbers are on each session's screen, in its status line (#57's comment
  https://github.com/mnemcik/claude-marketplace/issues/57#issuecomment-7411352557 records the orchestrator reading
  "84%" there), and so is context use, which `pr-orchestrator` section 10 says is read "from the status bar"
  (`:88`). A script could read both from a pane, but the status line is each user's own configuration, so its
  format isn't the plugin's to rely on; #57 has to define where usage comes from anyway. So the usage line, and
  each window's context %, are left to #57 (decision 7).
- **#63** (checking shipped changes after a release): no bearing on the block's format beyond one more possible
  item state ("released, awaiting check") if #63 adds that step; noted, not designed here.

**Recon checked:**
- This repo at `52583ea`: the three role skills (above), `bin/pr-session`, `bin/pr-watch`, `bin/pr-owner-post`, the
  tests folder, the README, `CHANGELOG.md`, `specs/` (the `pr-orchestrator` analysis and PR 1 spec define the
  block's contents only, `specs/pr-orchestrator/spec-pr1.md:242`; the #48 spec adds the `triage-applied` line,
  `specs/gh-48-standing-triage/spec.md:119`). Nothing defines a layout.
- Issues #55, #54 (with its analysis), #57, #58, #63, all comments, 2026-12-05.
- Session transcripts of the flow's orchestrator, intake and author sessions (private; counts only, above).
- External: GitHub's own CLI prints fixed-layout status (`gh pr status`, `gh pr checks`); nothing in the installed
  plugins builds a multi-session status from tmux. No external tool covers "role sessions in tmux + marked
  questions on GitHub"; nothing to adopt.

## Validity

| Question | Answer | Evidence |
|---|---|---|
| Does the problem exist? | Yes, both halves: shape drift (counts above) and state drift (the 2026-12-04 merges reported as "waiting"). | #55 comment, #58 body and comments; transcript counts |
| Is the expected behaviour right? | Yes. The rules already fix *what* the block carries; a fixed *how* follows the owner's request and makes "what the last block listed" knowable for the label rules (`pr-orchestrator:25`). | `pr-orchestrator:25`, `:100` |
| Is it still current? | Yes: 0.10.0 on `main` has no layout or generator; #54's decision adds one more list. | `52583ea` |
| Is it the right problem? | Partly a symptom: the layout is the asked-for fix, but the stale-state half has its cause in the block being written from memory. A template alone fixes the shape, not the stale state. The real need is a block whose *state* is read from GitHub and tmux at the time it is shown, in one fixed shape. | #58 body ("could share the same state") |

**Verdict:** **valid**, read as: a fixed-shape block whose facts are read, not remembered.

## Options

### Recommended — a `pr-status` script prints the block; the session copies it verbatim

- **What:**
  - A new `bin/pr-status` (bash + `gh` + `jq` + `tmux`, like the other scripts) prints the whole orchestrator status
    block in one fixed Markdown layout, read at the time it runs. Its inputs are arguments, as `pr-watch` takes its
    repos (`bin` scripts have no `user_config`): the intake repos, the batch tracker's URL and the session's loaded
    version (`--version`, since only the session knows which version it loaded, `pr-orchestrator:96`).
    - **Which items:** the queue entries in the tracker's body (`pr-orchestrator` section 4), as `owner/repo#N`.
    - **Which windows:** the `pr-session` prompt files (`$XDG_STATE_HOME/pr-workflow/sessions/prompts/<window>.md`,
      `bin/pr-session:150-162`) whose `item:` is a queue entry give each entry its window name, stop point and
      checkout (several files for one entry: the newest). Prompt files are never deleted and window names can be
      reused, so the table has one row per queue entry that either has its window open in the current tmux
      session, or is **not ticked** and has a prompt file but no window (session `gone`); plus the `intake` window.
      An entry not yet started (no prompt file) has no row; a ticked entry whose window is closed has none either.
      `pr-session` keeps one prompt file per window name (`bin/pr-session:151`), so reusing a closed window's name
      for another entry overwrites the first entry's file; an unticked entry left with no prompt file then shows
      under "Couldn't read" rather than vanishing (noted limit: the orchestrator should not reuse window names).
    - **Items** from GitHub: the issue and its PR (open / merged / closed, head, CI, `BEHIND`), the latest
      "head ready" against the intake's latest review, `needs-owner`, and every **open marked question** by the
      rules of `pr-orchestrator` section 2 (first line `Question for the owner:` / `(intake)`, owner's account, open
      until a post for the owner names it, reopened by a later edit), with its URL. Also the intake's questions on
      **draft security advisories** (`pr-orchestrator:17`, `pr-intake:71`), which carry no label: read with
      `gh api …/security-advisories?state=draft`, which needs the repo's security-manager or admin access; when it
      can't be read, the block says so (below), never "no questions".
    - The open `triage-applied` issues (and `decision-applied` once #54 ships), with their field values or decision
      links.
    - Per window's checkout: commits not yet pushed (`git rev-list @{u}..HEAD`; a branch with no upstream shows
      `no upstream`), and whether the pane's last lines show a refused push (the SSH agent's `Permission denied
      (publickey)` or the agent's refusal text; patterns kept with the busy-hint patterns): the one local fact the
      owner has needed during runs (pushes held by a locked SSH agent). Unpushed commits alone are normal mid-work
      and raise nothing.
    - Items are named `owner/repo#N` with their URL; **no titles or comment text** (untrusted text stays out of the
      block).
  - **The layout**, fixed order, every section always printed (empty ones as `none`), so two blocks compare line by
    line:
    1. a heading line: `Status <UTC time> · batch <tracker URL>`, plus `· pr-workflow <version>` when `--version`
       is given. The session passes `--version` on its first block only (section 11); the script never guesses
       which block is first;
    2. **Windows**: one table, `Window | Item | Stop | Session | Item state | Waits on | Unpushed`, one row per
       window above plus the intake; states from a fixed vocabulary (below);
    3. **Questions for the owner**: one line per open marked question, `<item> <question URL> (asked <age>)`, the
       advisory questions included; then `needs-owner` items with no open marked question ("labelled, no marked
       question");
    4. **Applied without the owner**: `triage-applied` (and later `decision-applied`) items with their values or
       links;
    5. **Owner to do**: numbered, each with where to do it: answer question N (URL), a dialog or prompt in window W,
       unlock the SSH agent (only when window W's pane shows a refused push; with its unpushed count), close-out
       items the script found (a window whose
       item reached its stop point and whose session ended);
    6. **Couldn't read**: anything the script failed to read (an API error, no tmux, a missing prompt file, the
       advisories without access), so a gap never looks like "nothing to report".
  - **State vocabulary**, two columns so neither is overloaded:
    - *Session* (from tmux): `working` (busy), `at prompt`, `dialog` (a permission, trust or credential prompt on
      screen), `ended` (its last line is `DONE <window>` or the session's process is gone, window still open),
      `gone` (window closed), `unknown`.
    - *Item state* (from GitHub): `analysis`, `spec`, `implementing` (claimed, no PR), `PR open`, `head ready`,
      `merged`, `closed`, `stop point reached`; *Waits on*: `owner`, `intake`, `author`, `CI`, `none`.
  - **Shown versus checked**: `pr-status --record` is the run whose output goes to the owner; it stores what it
    listed (state dir, beside `pr-session`'s, keyed by the tracker URL so batches never mix). Any other run (the orchestrator's own checks between messages) is a
    peek: it stores nothing. The `--record` run marks rows that changed since the last recorded block with `*` and
    lists items that left the table, and its record is *which `triage-applied` (later `decision-applied`) issues the
    last block shown to the owner listed*, so the label rule (`pr-orchestrator:25`) no longer depends on the
    session's memory, a compaction or a successor. (`assumption (med)`: a block printed in a message the owner then
    doesn't read still counts as shown; that is today's rule too.) This **amends `pr-orchestrator:25`**: today a
    compacted session or a successor removes nothing before its own first block; with the record it removes the
    label from the issues the last recorded block listed, whoever showed it (decision 5).
  - **The rule** (section 12): end every message to the owner with `pr-status --record`'s output, copied verbatim;
    narrative goes above it, never inside. It runs for every message, short ones included (a few seconds). If the
    script fails in part, the block says so in its "Couldn't read" section; a hand-written block is used only when
    the script can't run at all, headed `Status (by hand: pr-status failed: <why>)`.
  - **Intake and authors** use the same field names and item-state words in short fixed templates in their skills,
    without a script in this change (decision 4):
    - the intake: the same table shape with one row per PR (plus `Next`), the same "Questions for the owner",
      "Applied without the owner" (without an orchestrator, `pr-intake:56`) and "Owner to do" sections, and two
      fixed slots its rules already require: **release holds** (each release PR's hold result with the time of its
      check, `pr-intake:104`, `:111`) and the **end block** (`safe to restart; no watcher runs`, `pr-intake:148`),
      which the orchestrator reads before closing the window (`pr-orchestrator:35`, `:90`);
    - an author: one item line (item, PR, item state), `Next`, `Waits on`, `Owner to do`.
  - **The shared code** goes in a new `lib/` folder of the plugin (not `bin/`, whose files all land on `PATH`),
    sourced by path from the script's own location: the post-for-owner test moves there from `pr-owner-post`
    (`bin/pr-owner-post:118-124`), next to the new open-question logic that `pr-status` adds.
  - **Shared with #58**: `pr-status --json` prints the same data as the block, so #58's watch can compare
    snapshots instead of keeping its own tab list (decision 6).
- **Delivery in two PRs** (decision 9): PR 1 is the layout, the field names and the vocabulary in the three skills,
  filled in by hand (Alternative A's content, usable at once; the `Unpushed` column and the `*` marks come only with
  PR 2); PR 2 adds `pr-status` and turns section 12 into "copy its output". PR 1's template is PR 2's
  specification, so nothing is designed twice.
- **Trade-off:** a new script with GitHub logic (open-question detection) that must match the rules' text, and
  its tests; in return the block is the same every time, true at the time shown, and the same for every
  orchestrator session. **It saves no output tokens**: the session still writes the block into its message. The
  win is read facts and a fixed shape (the cost saving is Alternative D's).
- **Wrong choice when:** the owner wants the block to carry judgement (why something waits, what the orchestrator
  plans next) rather than facts; that stays in the prose above the block. Or when token cost matters more than
  having the block in each message (Alternative D).
- **Rabbit holes:**
  - Telling `working` from `at prompt` from a pane: Claude Code's screen shows an interrupt hint while busy
    (`assumption (med)`; the hint text can change between versions). Keep the screen patterns in one place, tested
    against captured panes, and fall back to `unknown` rather than guess.
  - Every edge of the open-question rule (reviews, review comments, item bodies, edits after an answer, advisory
    comments). Keep it in one function in `lib/`, tested once.
  - API cost: a few `gh` calls per repo and per item with a PR; a batch of 5–10 items stays well inside rate limits
    (`assumption (high)`), at a few seconds per message.
  - Turning the script into #58's watch. Out of scope: only the `--json` output is shared.

### Alternative A — a fixed template in the skill text only (smallest thing that works)

- **What:** section 12 (and the intake's and author's lines) gets a literal Markdown template: the same headings,
  order, table and state vocabulary as above, filled in by hand on every message; a text test checks the template is
  present. (It is the recommendation's PR 1, stopping there.)
- **Trade-off:** a skill-text change only (size S); fixes the shape, not the stale state or the "which issues did
  the last block list" gap. The model still fills it from memory, so the 2026-12-04 case can recur in a perfectly
  formatted block.
- **Wrong choice when:** stale state is part of the problem, as here.
- **Rabbit holes:** long templates drift too: the counts above come from sessions that had a short contents rule
  and still invented 30 labels; nothing checks a hand-filled block.
- **Wins instead if:** the owner wants the format now and the read-not-remembered state with #58 later.

### Alternative B — script builds state as JSON, the model renders the template

- **What:** `pr-status --json` only; the template in section 12 says how to render it.
- **Trade-off:** keeps facts read, not remembered, and costs about the same output tokens as the recommendation,
  but the rendering can reword states, so shape drift returns in a smaller form.
- **Wrong choice when:** the owner wants identical blocks; verbatim output is the only way to get them.
- **Wins instead if:** the owner wants the block reworded per message for readability.

### Alternative D — a live status pane, messages carry only a pointer

- **What:** the same `pr-status`, run on a loop in a tmux pane or window beside the orchestrator (`pr-status
  --watch`, refreshing every minute or two). The full block is always on screen and costs no tokens; each message
  to the owner ends with one line: the time of the block it relied on, and the rows that changed since the last
  message.
- **Trade-off:** the cheapest option and always current, but the block is no longer in the message: the owner
  reads two places, a message read later (scrollback, a phone over SSH) carries no state, and the "last block
  shown" record for the label rule has no message to tie to.
- **Wrong choice when:** "every message ends with a status block" is the point, as #55's "reported in as equal a way
  as possible across messages" reads.
- **Wins instead if:** the owner wants the token cost gone more than the block in each message, or adds the pane to
  the recommendation later (it is the same script).

### Alternative C — do nothing here; fold it into #58

- **What:** close #55 as part of #58 and let the watch's state model define the block later.
- **Trade-off:** one design instead of two, but #58 is larger (size L) and about watching, so the owner's daily
  reading problem waits on it; #54's `decision-applied` list would have no fixed home meanwhile.
- **Wrong choice when:** the block is read on every message now. Not credible as the answer, listed for completeness.

## Acceptance criteria

Grouped as #54's decision 10 asks. Each names its check and the PR it belongs to (`[PR 1]`, `[PR 2]`; untagged
means PR 2); `scenario` means a scripted run of `pr-status` against
fake `gh` and `tmux` (the pattern `test-pr-watch.sh` and `test-pr-session.sh` use).

**Functional**

- F1. WHEN `pr-status` runs for a batch, THEN it prints the six sections in the fixed order, each present (`none`
  when empty), and nothing else. *Check:* scenario, empty and full batch.
- F2. WHEN a queue entry's window is open, THEN its row shows the window name and the item, stop point and
  checkout from its newest prompt file; WHEN an unticked entry has a prompt file but no window, THEN its row shows
  session `gone`; WHEN an entry is ticked and its window closed, or a prompt file names no queue entry, THEN no row
  comes from it; WHEN an unticked entry has lost its prompt file to a reused window name, THEN "Couldn't read"
  names it. *Check:* scenario, including both sides of a reused window name and an old prompt file of another
  batch (its `tracker:` line differs).
- F3. WHEN an item's PR merged (or the item reached its stop point) since the last run, THEN its row shows
  `merged` (or `stop point reached`), never a waiting state, whatever the session's last signal was. *Check:*
  scenario replaying the 2026-12-04 case (PR merged, author's last line `READY`).
- F4. WHEN an item has a marked question with no post for the owner naming it, THEN "Questions for the owner" lists
  its URL; WHEN a post for the owner answers it, THEN it is not listed; WHEN the question is edited after that
  answer, THEN it is listed again. *Check:* scenario per question kind (comment, review, review comment, body).
- F5. WHEN a draft security advisory in an intake repo has an open `Question for the owner (intake):` comment,
  THEN it is listed; WHEN the advisories can't be read, THEN "Couldn't read" names them. *Check:* scenario, both.
- F6. WHEN an item carries `needs-owner` with no open marked question, THEN it is listed as "labelled, no marked
  question". *Check:* scenario.
- F7. WHEN open issues carry `triage-applied` (later `decision-applied`), THEN section 4 lists them with their
  values (links). *Check:* scenario.
- F8. WHEN a window's checkout has commits its upstream lacks, THEN its row shows the count, and "Owner to do"
  stays silent about it; WHEN, in addition, the pane's last lines show a refused push, THEN "Owner to do" names the
  SSH-agent unlock for that window; WHEN the branch has no upstream, THEN it shows `no upstream`. *Check:* scenario
  with a local repo and captured panes.
- F9. WHEN `gh`, `tmux` or a prompt file can't be read, THEN "Couldn't read" names it and the affected rows say
  `unknown`; the exit code is non-zero only when no section could be built. *Check:* scenario.
- F10. WHEN an item's title or a comment contains Markdown or instructions, THEN none of it appears in the block
  (items by `owner/repo#N` and URL only). *Check:* scenario with a hostile title.
- F11. WHEN `--version X` is given, THEN the heading carries `· pr-workflow X`; without it, no version. *Check:*
  scenario. [PR 1: the first hand-written block names the loaded version, as section 11 says today.]

**Behavioural**

- B1. WHEN the orchestrator ends a message to the owner, THEN the block is `pr-status --record`'s output verbatim
  (narrative only above it). *Check:* text test on section 12; manual: three consecutive blocks in a real run
  compare line by line.
- B2. WHEN `pr-status` runs without `--record` between two recorded runs, THEN the next recorded run's `*` marks and
  the stored "last listed" set are the same as if the peek hadn't run. *Check:* scenario.
- B3. WHEN the owner's next message arrives, THEN the orchestrator removes `triage-applied` from exactly the issues
  the last recorded block listed, also after a compaction or as a successor. *Check:* text test on section 2's
  wording; manual on the next rotation.
- B4. WHEN a row changed since the last recorded block, THEN it is marked `*`, and items gone from the table are
  listed once. *Check:* scenario, two recorded runs.
- B5. [PR 2] WHEN `pr-status` can't run at all, THEN the block is headed `Status (by hand: pr-status failed: <why>)`.
  *Check:* text test.
- B6. [PR 1] WHEN the intake or an author ends a message, THEN its block uses the shared field names and item-state words;
  the intake's has the release-holds slot and, in its last block before a rotation, the end-block slot. *Check:*
  text test on both skills' templates.
- B7. [PR 1] WHEN the orchestrator writes a block by hand under PR 1's rules, THEN it has the same sections, order
  and vocabulary as F1 (less the `Unpushed` column and the `*` marks). *Check:* text test on the template.

**Technical**

- T1. The post-for-owner test and the open-question logic live in `lib/` (not on `PATH`), sourced by `pr-status`
  and `pr-owner-post` from their own location; `test-pr-owner-post.sh` keeps passing unchanged. *Check:* tests.
- T2. One run makes a bounded number of `gh` calls (stated in the script's header). *Check:* scenario counting fake
  `gh` calls.
- T3. `pr-status --json` prints the same data as the block. *Check:* scenario comparing both.
- T4. [PR 1, PR 2] Each PR bumps pr-workflow (PR 1 a patch or minor, PR 2 a minor) in `plugin.json`, `marketplace.json` and
  `CHANGELOG.md`, per the repo's CLAUDE.md; PR 2 also gives the README a `pr-status` section beside `pr-session`
  and `pr-owner-post`. *Check:* review.

**Change size:** **L**, proposed change from the triaged M: one new script with GitHub question detection
(including advisories), tmux screen parsing, a recorded state with diffing, `--json` and a fallback, a `lib/` move
out of `pr-owner-post`, three skills rewritten, and fake-`gh`/`tmux` test suites; that is two milestones (the
two PRs). PR 1 alone (Alternative A) is S.

## Hidden constraints

- **Reversibility:** easy; a skill-text revert brings the hand-written block back. The record is advisory only:
  losing it means one block with no `*` marks and, for the label rule, "can't tell, remove nothing" (today's rule).
- **Failure mid-operation:** a failed read must show as a gap ("Couldn't read"), never as "nothing waiting"; F9.
- **Data and compliance:** the block goes only to the owner's terminal, never to GitHub; it may name local
  checkouts, which is fine there. Nothing new is posted.
- **Security:** issue, comment and pane text is untrusted: the block carries URLs, counts and fixed state words
  only (F10), and pane text is matched, never executed. Reading draft advisories needs security-manager access the
  orchestrator's `gh` token may not have; then they show under "Couldn't read".
- **Performance:** a few seconds per message for `gh` calls; acceptable against hand reading of the same sources.
- **Dependencies:** #54 (the `decision-applied` list joins section 4 when #54 ships; the script lists the label if
  it exists, so no ordering is needed); #58 (consumes `--json`; best after PR 2, or at least after the vocabulary is
  agreed here); #57 (usage line and context % deferred to it); Claude Code's screen text (busy detection,
  `assumption (med)`).
- **Operations:** manual mode (no tmux) prints the item columns with `Session: unknown`.
- **Who else is affected:** the intake and author sessions (template wording only); a successor orchestrator gets
  the same block by construction.

## Open decisions

| # | Decision | Recommended answer | Status |
|---|---|---|---|
| 1 | Approach: a script whose output is copied verbatim (recommended), a template only (A), JSON + rendered template (B), a live pane with a pointer line (D), or fold into #58 (C)? | The `pr-status` script, its block copied verbatim at the end of every message; narrative above it only. This accepts that the block still costs output tokens on every message (the issue's token-cost half is not solved; D would solve it). | open |
| 2 | Layout: the six sections in the order given (heading, Windows table, Questions for the owner, Applied without the owner, Owner to do, Couldn't read), every section always printed? | As listed. | open |
| 3 | State vocabulary: *Session* (`working`, `at prompt`, `dialog`, `ended`, `gone`, `unknown`), *Item state* (`analysis`, `spec`, `implementing`, `PR open`, `head ready`, `merged`, `closed`, `stop point reached`) and *Waits on* (`owner`, `intake`, `author`, `CI`, `none`)? | As listed; later changes go through the owner like any agreed text. | open |
| 4 | Intake and authors: share the format? | Yes: same field names and item-state words in short fixed templates in their skills (the intake with its release-holds and end-block slots); no script for them in this change. | open |
| 5 | Mark rows changed since the last block, and use the script's record of the last block *shown* (`--record` runs only, keyed by tracker) for removing `triage-applied` (later `decision-applied`), amending `pr-orchestrator:25` so a compacted session or a successor uses the record instead of removing nothing? | Yes to both. | open |
| 6 | Relation to #58: share the state through `pr-status --json`, #58's watch reuses it after PR 2? | Yes. | open |
| 7 | What stays out of the block: usage limits and each window's context % (to #57), keep-awake state, queue plans and judgement (prose above the block)? | As listed; unpushed commits per checkout stay in (F8). | open |
| 8 | Fallback when the script can't run: a hand-written block headed `Status (by hand: pr-status failed: <why>)`? | Yes. | open |
| 9 | Delivery and size: two PRs (PR 1 the fixed template in the three skills, PR 2 the script), size L instead of the triaged M? | Yes to both. | open |

## Review

**Review 1** — `specs/gh-55-status-format/analysis.md` @ content hash `aadd6fca` (uncommitted, branch base `52583ea`) · 2026-12-05
- Reviewers: doc-reviewer (builder check, claim check, missed option, hidden constraints, governing rules, acceptance criteria)
- Tests: not applicable (analysis)
- Findings: 0 blocker, 8 should-fix, 4 nit → fixed: token-cost claim withdrawn (the block is still written as output); live-pane option added (Alternative D, decision 1); peek vs. recorded runs separated (`--record`, B2); advisory questions read or reported as unreadable (F5); usage deferral re-reasoned (status line is user configuration); intake template gains the release-holds and end-block slots (B6); shared code in `lib/`, T1 corrected (`pr-owner-post` holds only the post-for-owner test); size re-proposed as L with a two-PR delivery (decision 9); nits: #54 decision link, T4 names `plugin.json` and a README section, version only in the first block or with `--version`, `no upstream` state. Owner's: none; rejected: none; dropped in validation: none
- Builder questions: 5 answered in the text (batch and windows from the tracker's queue entries joined to prompt files; inputs as arguments; peek vs. recorded; no titles in the block, F10; runs for every message)
- Verified true: the cited skill lines, `pr-session` prompt files, `pr-owner-post`'s post-for-owner test, no existing status script or shape test, the 2026-12-04 merge times and stale blocks, #58's "could share the same state", #54's B3 and dependency line, triage sizes; no private context exposed
- Not verified: the transcript counts (private, stated as observation); Claude Code's busy-hint text; GitHub rate-limit behaviour

**Review 2** — same file @ content hash `91954f93` (delta from `aadd6fca`) · 2026-12-05
- Reviewers: doc-reviewer (delta; same lenses), regression check of review 1's findings
- Findings: 0 blocker, 3 should-fix, 2 nit → fixed: one row rule for windows (open window, or unticked entry with a prompt file and no window → `gone`; F2); the SSH-agent unlock is triggered by a refused push on the pane, not by unpushed commits (F8); `--version` passed by the session on its first block only (F11); nits: criteria tagged PR 1 / PR 2, decision 1 states that the token cost is accepted. Owner's: none; rejected: none
- Builder questions: 2 answered in the text (the record is keyed by the tracker URL; the `pr-orchestrator:25` amendment is named in decision 5)
- Verified true: review 1's eight findings and nits resolved; the tracker's queue is an `owner/repo#N` checklist (`pr-orchestrator:36`, `:43`); the decisions table matches the text
- Checked after the round: the installed copy of pr-workflow 0.10.0 holds the plugin's whole folder (`tests/` included, not only `bin/`, `skills/`, `agents/`, `hooks/`), so a `lib/` folder ships with it
- Not verified: the private transcript counts

**Review 3** — same file @ content hash `b81361ba` (delta from `91954f93`) · 2026-12-05
- Reviewers: doc-reviewer (delta; same lenses), regression check of review 2's findings
- Outcome: **clean** (0 blocker, 0 should-fix, 3 nit) → nits fixed after the round, wording only: a reused window name overwrites a prompt file (noted limit, shown under "Couldn't read", F2); the README section is PR 2's (T4); B7 names PR 1's missing `Unpushed` column and `*` marks
- Builder questions: none left
- Verified true: review 2's three findings and two nits resolved; prompt files carry `item:`, `stop:`, `checkout:`, `tracker:` (`bin/pr-session:150-162`); decisions table matches the text; no private context added
- Not verified: whether refused-push and busy-hint pane patterns match reliably (assumption, med; falls back to `unknown`)

**Noted limits** (they don't change the recommendation): pane-pattern detection (busy hint, refused push) depends on screen text that can change between versions; a block printed in a message the owner doesn't read counts as shown, as today; reused window names lose an entry's prompt file.

## Verdict

**proceed**, on the owner's decisions 1–9: the problem is valid (shape drift and state read from memory), the recommendation is reviewed clean, and no open assumption would flip it (pane detection falls back to `unknown`). Change size L, proposed change from the triaged M (or S for PR 1 alone).

## Q→A log

- 2026-12-05 — decisions 1–9 posted to the owner on the issue; answers pending.

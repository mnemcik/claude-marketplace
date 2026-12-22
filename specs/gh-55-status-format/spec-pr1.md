# Spec — fixed status-block templates in the three role skills (#55, PR 1)

- **Item:** https://github.com/mnemcik/claude-marketplace/issues/55
- **Analysis:** [analysis.md](analysis.md) (options, evidence, criteria F/B/T; this PR is its Alternative A)
- **Decided:** decisions 1–9, https://github.com/mnemcik/claude-marketplace/issues/55#issuecomment-7458219098
- **Scope:** PR 1 only: skill text, a text test, the version. PR 2 (`pr-status`, `--record`, the `*` marks, the
  `Unpushed` column, the by-hand fallback heading, label removal from the record) gets its own spec.
- **Size:** S

Line references are to `main` at `303c842` (`pr-workflow` 0.18.0).

## 1. The shared words

One block, word for word the same in `pr-orchestrator`, `pr-intake` and `pr-author` (as the Signals block is, and like
it unindented, also where it follows a list bullet; the templates too), between `<!-- status-words -->` and `<!-- /status-words -->`:

```markdown
<!-- status-words -->
**Status words.** *Item state* and *Waits on* take these words and no others:
- *Item state*, from what GitHub shows, never from a signal alone: `analysis`, `spec` (being written, or waiting for the owner's decision), `implementing` (no PR yet), `PR open` (its current head isn't handed over), `head ready` (it is: the head the PR was opened with, one a "head ready" line names, an outside contributor's hand-back, or any head of a bot PR, which has no author to hand it over), `merged`, `closed` (without a merge), `stop point reached` (an `analysis` or `spec` stop whose decisions or agreement are posted). With several PRs in one queue entry, the state is that of the one being worked on, `implementing` between two of them (the last merged one stays the PR shown), and `merged` only after the last; another entry's PRs don't count.
- *Waits on*, whose step is next: `owner`, `author`, `intake`, `CI` (only running checks hold it), the first of these that applies; `none` once the item state is `merged`, `closed` or `stop point reached`. A held release PR waits on whoever clears its first open hold, and on the `intake` while its holds weren't checked in this wake.
- `unknown` where it couldn't be read, `–` where a column doesn't apply.

**Every block follows its template**: the same headings and fields in the same order, none added.
- The session's first block ends its heading line with ` · pr-workflow <version>`.
- The time is UTC, from `date -u`, when the block is written. Facts come from reads made in this wake; read again whatever a signal or your own step changed since.
- An empty section or field holds `none`. Where a read failed, it holds what was read plus `unknown`, never `none`, and "Couldn't read" says why (an author says it in the message above).
- An item is `[owner/repo#N](<its URL>)`, a draft advisory its GHSA ID, a question its own URL, never a number of this session's. No titles and no comment text.
- Several actions in one field are separated by `; `. Anything else (plans, reasons, usage) goes in the message above the block; a signal line goes below it.
- A session its profile check stopped writes no block, only which values differ.
<!-- /status-words -->
```

## 2. The orchestrator's block (`pr-orchestrator` section 12, `:120`)

Section 12 becomes: *"End every message to the owner with this status block:"*, the template, the rules below, the
shared words (section 1), and today's `DONE`-last-line sentence unchanged.

```markdown
**Status** <YYYY-MM-DD HH:MM> UTC · batch <tracker URL, or "none yet">

**Windows**
| Window | Item | Stop | Session | Item state | Waits on |
|---|---|---|---|---|---|
| <window> | <item>, PR <PR> | <stop> | <session> | <item state> | <waits on> |

**Questions for the owner**
- <item> <question URL> (asked <age>)
- <item> labelled, no marked question

**Applied without the owner**
- <item>: <type>, <priority>, <size>

**Owner to do**
1. <what> (<where: a URL or a window>)

**Couldn't read**
- <what>: <why>
```

- **Windows:** one row per open author window of the batch, per queue entry that isn't ticked and whose window is
  gone, and one for the intake (`–` in its *Item*, *Stop*, *Item state* and *Waits on*). An entry not started has no
  row. `, PR <PR>` appears once this entry has a PR. In manual mode, one row per started entry that isn't ticked, and the
  intake.
- ***Session***, from tmux: `working`, `at prompt`, `dialog` (a permission, trust or credential prompt), `ended` (its
  `DONE` is its last line, or its process is gone, with the window still open), `gone` (no window; for the intake,
  none runs), `unknown` (also in manual mode, and for an intake that runs outside this tmux session).
- **Questions for the owner:** every open marked question (section 2) of the batch, and every other open one the
  sweep found or a `QUESTION` named (on a draft advisory; a switch-over question whose issue is closed); then each
  `needs-owner` item without one.
- **Applied without the owner:** the open `triage-applied` issues (section 2).
- **Owner to do:** each open question to answer, each `dialog`, and anything else only the owner can do.

Section 2's label rule (`:33`) is unchanged in this PR.

## 3. The intake's block (`pr-intake` `:155`)

The bullet keeps its first words and its version sentence, and gives this template, the rules below and the shared
words:

```markdown
**Status** <YYYY-MM-DD HH:MM> UTC · intake

**PRs**
| Item | Item state | Waits on | Next |
|---|---|---|---|
| <PR> | <item state> | <waits on> | <the intake's next step> |

**Questions for the owner**
- <item> <question URL> (asked <age>)
- <item> labelled, no marked question

**Applied without the owner**
- <item>: <type>, <priority>, <size>

**Release holds**
- <release PR> @ <sha7>: <the hold report's result> (checked <HH:MM> UTC)

**Owner to do**
1. <what> (<where: a URL or a window>)

**Couldn't read**
- <what>: <why>
```

- **PRs:** one row per open PR in the intake repos, and per PR merged or closed since the last block.
- **Questions for the owner:** every open question in the intake repos, whoever asked it: a marked one, or one this
  intake asked without the mark, by the URL of the comment that asks it, the switch-over question and those on draft
  advisories included; then each `needs-owner` item with no such question.
- **Applied without the owner:** as "Issues" says without an orchestrator; under one, the single line `listed by the
  orchestrator`.
- **Release holds:** each open release PR, with `no holds recorded`, `no open holds`, or `held for` and the
  open holds as links (a checklist hold: `<count> checklist items` and the hold report's URL); `not checked this wake`
  instead of a result and time when no check ran in this wake.
- **The last block before the session ends** (a rotation included) adds one section at its end:

```markdown
**End**
- safe to restart; no watcher runs
- hand-overs: <PRs that got an `Intake hand-over`>
- start a fresh intake session now
```

"Rotating" (`:189`: what the last status block says) and "The hand-over" (`:183`: the block lists the PRs that got
one) point to this section instead of describing it. `pr-orchestrator` `:43` and `:110` look for "safe to restart",
which stays the wording. If the session ends without a rotation (nobody should start another), the last line is left
out.

## 4. The author's block (`pr-author` `:70`)

The bullet keeps its first words, its version sentence and the `DONE`-last-line sentence, and gives this template and
the shared words:

```markdown
**Status** <YYYY-MM-DD HH:MM> UTC · <item> · PR <PR, or "none">
- **Item state:** <item state>
- **Next:** <the author's next step>
- **Waits on:** <waits on>
- **Owner to do:** <what> (<where: a URL or a window>)
```

## 5. Tests — `tests/test-skill-text.sh`

1. The `status-words` block exists in `pr-orchestrator` and is identical in the other two; it holds every word of
   decision 3's *Item state* and *Waits on* lists.
2. `pr-orchestrator` section 12 holds the headings in the agreed order (`Windows`, `Questions for the owner`, `Applied
   without the owner`, `Owner to do`, `Couldn't read`), the exact table header, and every *Session* word (B7, F1's
   shape).
3. `pr-intake` holds its headings in order (`PRs`, `Questions for the owner`, `Applied without the owner`, `Release
   holds`, `Owner to do`, `Couldn't read`, `End`), its table header, and `safe to restart; no watcher runs` (B6).
4. `pr-author` holds its heading line and four fields in order (B6).
5. The version rule is in the shared block, and the version sentence stays in all three (F11 for PR 1).

The order checks fail on a swapped or missing heading; each is tried once against a broken copy before the PR opens.
Nothing here can test that a session fills the template in correctly: that is PR 2's reason.

## 6. Version

`pr-workflow` 0.19.0 in `plugin.json`, `marketplace.json` and `CHANGELOG.md` (minor: new behaviour, nothing removed).
The marketplace's top-level version is unchanged. No README change: it doesn't describe the blocks, and the
`pr-status` section comes with PR 2 (T4).

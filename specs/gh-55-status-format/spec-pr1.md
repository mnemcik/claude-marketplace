# Spec — fixed status-block templates in the three role skills (#55, PR 1)

- **Item:** https://github.com/mnemcik/claude-marketplace/issues/55
- **Analysis:** [analysis.md](analysis.md) (options, evidence, criteria F/B/T; this PR is its Alternative A)
- **Decided:** decisions 1–9, https://github.com/mnemcik/claude-marketplace/issues/55#issuecomment-7458219098
- **Scope:** PR 1 only: skill text, a text test, the version. PR 2 (`pr-status`, `--record`, the `*` marks, the
  `Unpushed` column, the by-hand fallback heading, label removal from the record) gets its own spec.
- **Agreed:** https://github.com/mnemcik/claude-marketplace/issues/55#issuecomment-7966983374, at `79b55bf`, with two
  changes, worked in below: (1) the full block only in the first and last message and on a change, one line otherwise;
  (2) what waits on the owner is clear at first sight. The layout for (2) was left open; the author's calls are: "Owner
  to do" first with a 🔴 or ✅ and a count, the owner's questions next, and a *Now* column (a mark and its word) at the
  start of each row.
- **Size:** S

Line references are to `main` at `303c842` (`pr-workflow` 0.18.0).

## 1. The shared rules

One block, word for word the same in `pr-orchestrator`, `pr-intake` and `pr-author` (as the Signals block is, and like
it unindented, also where it follows a list bullet; the templates too):

````markdown
<!-- status-words -->
**When.** The full status block goes in the session's first and last message, and in every message where something it shows changed since the last full block (a time or an age alone is no change; a read that newly fails is one). Any other message ends with one line instead, once this wake's reads show no change: `Status unchanged since <YYYY-MM-DD HH:MM> UTC · <the "Owner to do" heading of that block>`. That line is not a status block: a rule about the last status block means the last full one. If you can't tell what the last full block showed (after a compaction), write the full block.

**Status words.** *Now*, *Item state* and *Waits on* take these words and no others:
- *Now*, the mark and its word together, the first that applies: `🔴 owner` (*Waits on* is `owner`, the item is listed under "Owner to do", or the session is at a `dialog`), `✅ done` (*Waits on* is `none`; a queue entry or an author's block at `closed` only when its issue is closed too, or the owner dropped it), `⚠️ problem` (`closed` otherwise; the session is `ended` or `gone`, or sent its `DONE`, before its item is done, for an intake always; or a state couldn't be read), `🟢 working` (the row's session is `working`; in a PR row or an author's block, the next step is this session's own), `⏳ waiting` (anything else).
- *Item state*, from what GitHub shows, never from a signal alone: `analysis`, `spec` (being written, or waiting for the owner's decision), `implementing` (no PR yet), `PR open` (its current head isn't handed over), `head ready` (it is: the head the PR was opened with, one a "head ready" line names, an outside contributor's hand-back, or any head of a bot PR, which has no author to hand it over), `merged`, `closed` (without a merge), `stop point reached` (an `analysis` or `spec` stop whose decisions or agreement are posted). With several PRs in one queue entry, the state is that of the one being worked on, `implementing` between two of them (the last merged one stays the PR shown), and `merged` only after the last; another entry's PRs don't count.
- *Waits on*, whose step is next: `owner`, `author`, `intake`, `CI` (only running checks hold it), the first of these that applies; `none` once the item state is `merged`, `closed` or `stop point reached`.
- `unknown` where it couldn't be read, `–` where a column doesn't apply.

**Every block follows its template**: the same headings and fields in the same order, none added.
- The session's first block ends its heading line with ` · pr-workflow <version>`.
- The time is UTC, from `date -u`, when the block is written. Facts come from reads made in this wake; read again whatever a signal or your own step changed since.
- **Owner to do** comes first and names each thing only the owner can do, every entry under "Questions for the owner" included, the labelled ones too, one line per item even when several of these apply. With nothing to do, its heading is `**✅ Owner to do: none**` and no lines follow, but only when every read behind it worked. When one failed, the heading is `**🔴 Owner to do: <count> + unknown**`, or `**⚠️ Owner to do: unknown**` with nothing known.
- Any other empty section or field holds `none`. Where a read failed, it holds what was read plus `unknown`, never `none`, and "Couldn't read" says why (an author says it in the message above).
- An item is `[owner/repo#N](<its URL>)`, a draft advisory its GHSA ID, a question its own URL, never a number of this session's. No titles and no comment text.
- Anything else (plans, reasons, usage) goes in the message above the block; a signal line goes below it.
- A session its profile check stopped writes no block, only which values differ.
<!-- /status-words -->
````

## 2. The orchestrator's block (`pr-orchestrator` section 12, `:120`)

Section 12 becomes: *"End every message to the owner with this status block, or with the one line "When" (below)
gives:"*, the template, its rules, the shared block (section 1), and today's `DONE`-last-line sentence unchanged.

```markdown
**Status** <YYYY-MM-DD HH:MM> UTC · batch <tracker URL, or "none yet">

**🔴 Owner to do: <count>**
1. <what> (<where: a URL or a window>)

**Questions for the owner**
- <item> <question URL> (asked <age>)
- <item> labelled, no marked question

**Windows**
| Now | Window | Item | Stop | Session | Item state | Waits on |
|---|---|---|---|---|---|---|
| <now> | <window> | <item>, PR <PR> | <stop> | <session> | <item state> | <waits on> |

**Applied without the owner**
- <item>: <type>, <priority>, <size>

**Couldn't read**
- <what>: <why>
```

- **Owner to do:** each entry of the next section, each `dialog`, and anything else only the owner can do.
- **Questions for the owner:** every open marked question (section 2) of the batch, and every other open one the sweep found or a `QUESTION` named (on a draft advisory; a switch-over question whose issue is closed); then each `needs-owner` item without one.
- **Windows:** one row per open author window of the batch, one per queue entry that isn't ticked and whose window is gone, in queue order, then one for the intake (`–` in its *Item*, *Stop*, *Item state* and *Waits on*). An entry not started has no row. `, PR <PR>` appears once this entry has a PR. In manual mode, one row per started entry that isn't ticked, and the intake.
- ***Session***, from tmux: `working`, `at prompt`, `dialog` (a permission, trust or credential prompt), `ended` (its `DONE` is its last line, or its process is gone, with the window still open), `gone` (no window; for the intake, none runs), `unknown` (also in manual mode, and for an intake that runs outside this tmux session; in those two cases it doesn't make *Now* a `⚠️ problem`).
- **Applied without the owner:** the open `triage-applied` issues (section 2).

Section 2's label rule (`:33`) is unchanged in this PR.

## 3. The intake's block (`pr-intake` `:155`)

The bullet keeps its first words and its version sentence, and gives this template, its rules and the shared block:

```markdown
**Status** <YYYY-MM-DD HH:MM> UTC · intake

**🔴 Owner to do: <count>**
1. <what> (<where: a URL or a window>)

**Questions for the owner**
- <item> <question URL> (asked <age>)
- <item> labelled, no marked question

**PRs**
| Now | Item | Item state | Waits on | Next |
|---|---|---|---|---|
| <now> | <PR> | <item state> | <waits on> | <the intake's next step> |

**Release holds**
- <release PR> @ <sha7>: <result> (checked <HH:MM> UTC)

**Applied without the owner**
- <item>: <type>, <priority>, <size>

**Couldn't read**
- <what>: <why>
```

- **Owner to do:** each entry of the next section, a release PR that waits on the `owner`, a merge that needs the owner's yes, and anything else only the owner can do.
- **Questions for the owner:** every open question in the intake repos, whoever asked it: a marked one, or one this intake asked without the mark, by the URL of the comment that asks it, the switch-over question and those on draft advisories included; then each `needs-owner` item with no such question.
- **PRs:** one row per open PR in the intake repos, and per PR merged or closed since the last full block.
- **Release holds:** each open release PR, with `no holds recorded`, `no open holds`, or `held for` and the open holds as links (a checklist hold: `<count> checklist items` and the hold report's URL); `not checked this wake` instead of a result and time when no check ran. A release PR ready but for its holds and the owner's go waits on whoever clears its first open hold: the `owner` (a decision, or a hold only an override clears, such as an unreadable tracker), the `intake` (a review or a merge it does), `CI` (a check), or the `author` (any other work, in any repo, started or not); with none open, on the `owner` for the go. To know that, run the hold check ("When the intake checks") before every full block that lists such a PR, and before the one line while such a PR waits on the `owner`. Only where the check can't run (from the drain level) does it wait on the `intake`. A check not repeated since the last full block is no change by itself, so the one line may follow.
- **Applied without the owner:** as "Issues" says without an orchestrator; under one, the single line `listed by the orchestrator`.
- **The last block before the session ends** (a rotation included) adds this section at its end, without its last line when no fresh session should start:

```markdown
**End**
- safe to restart; no watcher runs
- hand-overs: <PRs that got an `Intake hand-over`>
- start a fresh intake session now
```

"Rotating" (`:189`: what the last status block says) and "The hand-over" (`:183`: the block lists the PRs that got
one) name this section instead of describing it. `pr-orchestrator` `:43` and `:110` look for "safe to restart",
which stays the wording.

## 4. The author's block (`pr-author` `:70`)

The bullet keeps its first words, its version sentence and the `DONE`-last-line sentence, and gives this template and
the shared block:

```markdown
**Status** <YYYY-MM-DD HH:MM> UTC · <item> · PR <PR, or "none">

**🔴 Owner to do: <count>**
1. <what> (<where: a URL or a window>)

- **Now:** <now>
- **Item state:** <item state>
- **Next:** <the author's next step>
- **Waits on:** <waits on>
```

## 5. Tests — `tests/test-skill-text.sh`

1. The shared block exists in `pr-orchestrator` and is identical in the other two; it holds every *Now* mark with its
   word, every word of decision 3's *Item state* and *Waits on* lists, the "When" rule and its one line, the
   forms of the "Owner to do" heading, and the version rule. A checksum of the block, and of each role's own rules, fails
   on any other edit, also one made in all three skills at once.
2. Each role's template is compared whole with the expected one, so a swapped, missing or added heading, column or
   field fails (B6, B7, F1's shape). `pr-orchestrator` also holds every *Session* word, `pr-intake` the whole
   End section.
3. The version sentence stays in all three (F11 for PR 1).

Each check is tried once against a broken copy before the PR opens. Nothing here can test that a session fills the
template in correctly: that is PR 2's reason.

## 6. Version

`pr-workflow` 0.19.0 in `plugin.json`, `marketplace.json` and `CHANGELOG.md` (minor: new behaviour, nothing removed).
The marketplace's top-level version is unchanged. No README change: it doesn't describe the blocks, and the
`pr-status` section comes with PR 2 (T4).

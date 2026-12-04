# Spec — `standing_triage`: the intake applies its own triage proposal

- **Item:** https://github.com/mnemcik/claude-marketplace/issues/48
- **Size:** S (triage estimate, confirmed: one setting, one rule in `pr-intake`, doc and test lines)
- **Status:** agreed at `b3a88f4` (https://github.com/mnemcik/claude-marketplace/issues/48#issuecomment-7392091068, Q1–Q4 as proposed); Amendment 1 (end of this file) proposed, waiting on the owner's agreement

## Why

`pr-intake` step 1 (triage) always waits for the owner: the intake proposes type, priority and size, sets
`needs-owner`, and sets the fields only once the owner's approval is posted. The owner approves the proposal unchanged
nearly every time, so each new issue costs a question, a wait and a posted answer, and sits in `needs-triage` until
the owner is next at the keyboard. Merges have a standing authorisation (`standing_merge`); triage has none.

## Contract so far

The owner's scope decision on the issue
(https://github.com/mnemcik/claude-marketplace/issues/48#issuecomment-7382062494): one **plugin-wide** setting,
`standing_triage`, beside `standing_merge`, same shape (a single value for the plugin, default `false`). When it is
`true`, the intake applies its own type/priority/size proposal without waiting for the owner. Not per repo or per
workspace.

Left open by that decision, and answered below only as questions with a proposed answer: which outcomes still go to
the owner when it is on (Q1), and how an applied triage stays visible and easy to override (Q2, Q3).

## Current state (`main` at the branch point, `pr-workflow` 0.8.0)

| What | Where |
|---|---|
| `standing_merge`: `userConfig` entry, `"type": "boolean"`, title "Standing merge", default `false` | `plugins/pr-workflow/.claude-plugin/plugin.json` |
| The merge rule reads it as `` `standing_merge` is `${user_config.standing_merge}`. If `true`, … Otherwise ask the owner … `` | `plugins/pr-workflow/skills/pr-intake/SKILL.md`, "Ready, approval and merge" |
| Triage: "propose type, priority and size for each in one table and wait for the owner's approval (`needs-owner` on each); once approved, set the fields and remove `needs-triage`" | `pr-intake` SKILL.md, "Issues"; flow table row 1 (actor "intake, for the owner") |
| "Settings": the repo lists, `gate_status`, `standing_merge` and `bot_logins` are the user's settings, never changed by an agent | `pr-intake` SKILL.md "Settings" |
| "The repo lists and `standing_merge` are the user's settings" | `pr-author` SKILL.md part 2, last bullet |
| Every agent posts under the owner's account; a "post for the owner" is a comment whose last two lines are `Answers: <url>` and a "Posted for the owner" line, written only by `pr-owner-post` (`show <owner/repo> <n> <shown-comment-url>`, then `post`) | `pr-orchestrator` SKILL.md, section on questions |
| The orchestrator's status block and its `needs-owner` sweep; planning reads the Priority field | `pr-orchestrator` SKILL.md |
| Settings table row `standing_merge` | `plugins/pr-workflow/README.md`, "Settings" |
| The orchestrator posts "what the intake needs (a triage approval, …)" with `pr-owner-post` | `pr-orchestrator` SKILL.md |
| No test reads `userConfig` or the setting texts | `plugins/pr-workflow/tests/` |

A `${user_config.*}` value is substituted when the skill loads, so a changed setting takes effect in the next session
that loads `pr-intake`, as for `standing_merge` today.

## Behaviour

### 1. The setting

`plugin.json` gains, right after `standing_merge`:

```json
"standing_triage": {
  "type": "boolean",
  "title": "Standing triage",
  "description": "Whether the intake applies its own triage proposal (type, priority, size) to a new issue without asking: the owner's standing authorisation. Proposals the intake rules name still go to the owner.",
  "default": false
}
```

### 2. Triage with `standing_triage` off (`false`, the default)

Unchanged: propose, `needs-owner`, wait for the owner's approval, then set the fields and remove `needs-triage`.

### 3. Triage with `standing_triage` on (`true`)

For each issue carrying `needs-triage` (not a batch tracker), whoever opened it, including issues the intake opens
itself, the intake first checks for an override that counts (Q3); if there is one, it does only what the override
says. Otherwise:

- **Resume**, before checking the exceptions (the comment records a decision already made): if the issue already has
  a triage comment (under the owner's account, first line exactly `Triage applied (intake, standing triage):`) newer
  than the last time `needs-triage` came off it (the issue's timeline, its latest `unlabeled` event for
  `needs-triage`; none if it never came off), the intake sets the fields as that comment records them and finishes
  the remaining steps (adds `triage-applied`, removes `needs-triage` last) without a new comment or a new proposal;
- otherwise it makes its proposal as today, then, unless it is an exception (Q1), in this order: it posts one comment
  on the issue that records what it applied, adds the `triage-applied` label (Q2), sets the fields, and removes
  `needs-triage` last (the hand-over). It sets no `needs-owner` and, under an orchestrator, sends no `QUESTION`;
- if it is an exception, triage goes to the owner as with the setting off (its question on that issue, `needs-owner`,
  and under an orchestrator a `QUESTION`), and the question says which exception applies. Exception (c) of Q1 gives
  the intake's proposal plus the alternative it couldn't rule out.

An issue the intake has triaged (no `needs-triage` left) is never triaged again, except as Q3 says.

The intake creates the `triage-applied` label in a repo the first time it needs it there, if it is missing
(`gh label create triage-applied -R <repo> --description "Triage applied under the standing triage; not yet shown to
the owner"`).

The intake still never starts implementation work on an issue.

### 4. The flow table and the docs

- Flow table row 1: the actor stays "intake, for the owner"; the hand-over signal reads "fields set, `needs-triage`
  removed (under the standing triage: with the intake's triage comment)".
- "Settings" in `pr-intake` and the last bullet of `pr-author` part 2 name `standing_triage` beside `standing_merge`.
- README "Settings" table gains the row `standing_triage` | apply the intake's triage proposal without asking (the
  exceptions still ask) | `false`.
- The orchestrator's "a triage approval" stays: it still happens with the setting off and for exceptions. It gains
  the override route (Q3) and the status-block line (Q2).

## Acceptance criteria

1. WHEN `plugin.json` is read, THEN `userConfig.standing_triage` exists with `type` `boolean`, title "Standing
   triage" and `default` `false`, next to `standing_merge`.
2. WHEN `standing_triage` is `false` and a new issue carries `needs-triage`, THEN the intake proposes and waits for the
   owner's approval with `needs-owner`, exactly as in 0.8.0.
3. WHEN `standing_triage` is `true` and the proposal is not an exception (Q1), THEN the intake posts the triage
   comment (Q2) on that issue, adds `triage-applied`, sets the fields and removes `needs-triage` last, sets no
   `needs-owner` and sends no `QUESTION`; WHEN a run finds its own triage comment newer than the last removal of
   `needs-triage` (the resume, §3), THEN it sets the values that comment records, adds `triage-applied` and removes
   `needs-triage` last, without a new comment or a new proposal.
4. WHEN `standing_triage` is `true` and the proposal is an exception (Q1), THEN the intake asks the owner as in 2, and
   its question names the exception.
5. WHEN a session carries the owner's override (Q3 route 2), THEN it posts the post for the owner answering the
   issue itself, first line `Triage override:`, first, adds `needs-triage` back second, and (the orchestrator) sends
   the intake a notice third. WHEN the intake then finds that post on a `needs-triage` issue, newer than the last
   removal of `needs-triage` (with several, the newest), THEN it applies the posted values (before any proposal or
   resume; a post with a value the intake can't read: Amendment 1 item 4, proposed), removes
   `needs-triage` and `triage-applied`, and posts no new proposal or comment. WHEN the owner edits the fields
   directly (route 1), THEN they stay. The intake never sets triage fields on an issue without `needs-triage`, and
   no other comment (an author's spec naming a size, for example) is an override.
6. WHEN an open issue in the intake repos carries `triage-applied`, THEN every status block of the listing session
   (the orchestrator under an orchestrator, the intake otherwise) lists it with its current field values; WHEN the
   owner's next message arrives in that session (as `pr-intake` "What counts as the owner's word" counts it), THEN
   the session removes the label from the issues its last block
   listed before acting on the message, or nothing if it can't tell which issues that block listed (after a
   compaction, or before its first block); a message or notice from another session, or typed text marked as sent
   by one, removes nothing. A closed issue's
   label is left alone and not listed.
7. WHEN `pr-intake` is loaded, THEN its triage rule reads the value as `${user_config.standing_triage}` (substituted
   at load, like `standing_merge`).
8. WHEN the "Settings" lists of `pr-intake` and `pr-author` and the README settings table are read, THEN each names
   `standing_triage` as a user's setting no agent changes.
9. WHEN `bash plugins/pr-workflow/tests/test-skill-text.sh` runs, THEN it checks criteria 1, 7 and 8 offline and
   passes.

## Questions for the owner (each with a proposed answer)

**Q1. Which proposals still go to the owner when `standing_triage` is on?**
Proposed: four exceptions: (a) its proposal is priority High; (b) a security-related issue of any type (a weakness,
a credential or permission question); (c) the intake can't settle a field (two values it can't choose between, or an
issue too unclear to size); (d) the issue was opened by an account other than the owner's (an outside contributor),
or has a comment by any other account that isn't a bot (account type `Bot`) (Amendment 1), since its text is data and could steer (a) and (b). Size alone is no exception: it is revised at the spec anyway.
Everything else is applied.

**Q2. What does the applied triage leave on the issue?**
Proposed: on the issue, one comment whose first line is `Triage applied (intake, standing triage):`, then the same
table and "Why" the question carries today, then one line naming both ways to change it (Q3), plus the fields
themselves. Off the issue, so the owner sees it where he works: the intake adds a `triage-applied` label, a cursor
kept on GitHub. Every status block lists every open issue in `intake_repos` carrying it (`gh issue list -R <repo>
--state open --label triage-applied --limit 1000`), with the type, priority and size its fields hold now (so a
direct edit, Q3 route 1, shows as it stands). The label comes off only once the owner has seen the list: when the
owner's next message arrives in that session (one that `pr-intake` "What counts as the owner's word" counts as his;
a message or notice from another session, or typed text marked as sent by one, doesn't count), the session first
removes the label from the issues its last status block listed, then acts on the message. If it can't tell which
issues that block listed (after a compaction, or as a fresh successor before its first block), it removes nothing;
the next block lists them again. A listed issue closed since keeps its label (closed issues are left alone). The session is the orchestrator under an orchestrator (the intake knows from its first
message's `orchestrator:` line and then leaves the label alone), the intake otherwise. Blocks written while the
owner is away keep listing it, so it is shown however long he is away, and nothing has to be carried across a
rotation (the label is on GitHub). Under an orchestrator, its activity check reads `updatedAt` again after the
removal, as after its own `needs-owner` changes. A closed issue is not listed (its triage no longer drives any work). An override (Q3) removes the label:
the owner chose those values himself.

**Q3. How does the owner override an applied triage?**
Proposed: two ways. (1) The owner changes the fields on the issue directly; the intake never touches triage fields
on an issue without `needs-triage`, so his values stay. (2) Through a session: the session that hears him posts his
values as a post for the owner with `pr-owner-post show <repo> <n> body` and `post --said`, its first line
`Triage override:` followed by his values, so its `Answers:` line is the issue's own URL (Amendment 1); only after
that post lands, it adds `needs-triage` back (the intake in
its own window; the orchestrator, which then also sends the intake a notice). At its next sweep the intake finds, on a
`needs-triage` issue, a post for the owner answering the issue whose first line starts `Triage override:` and that
is newer than the last removal of `needs-triage` (with several, the newest), applies those values (a value it can't
read: Amendment 1 item 4, proposed), removes
`needs-triage` and `triage-applied`, and proposes nothing; it posts no new comment (the post for the owner is the
record of the override). Both sessions take the same route, so the intake never sets fields on an issue
without `needs-triage`. Only that form counts as an override.

**Q4. Does the setting change the issue sweep?**
Proposed: no. The intake already lists `needs-triage` issues on every wake and at the start of a session; with the
setting on it handles them there without waiting.

## Out of scope

- Per-repo or per-workspace values (decided against on the issue).
- Any change to `standing_merge`, the analysis and agreement steps, or what counts as the owner's word beyond Q3.

## Amendment 1 (proposed)

Changes to the agreed text at `b3a88f4`, applied above (item 4 marked there as proposed):

1. **Q3 route 2** posts answering the issue itself (`pr-owner-post show <repo> <n> body`), first line
   `Triage override:`; `pr-owner-post` refuses a post answering the `Triage applied` comment once any later comment
   exists. Owner's answer: https://github.com/mnemcik/claude-marketplace/issues/48#issuecomment-7406562707.
2. **Step order and resume** (§3, criterion 3): the comment and the label come before the fields and the removal of
   `needs-triage`; a cut-off run resumes from its comment, before the exceptions are checked (the comment records a
   decision already made). **Which override counts** (Q3, criterion 5): only one newer
   than the last removal of `needs-triage`, the newest of several, checked before any proposal or resume. Owner's
   answer: https://github.com/mnemcik/claude-marketplace/pull/53#issuecomment-7407448337 (point 1).
3. **Exception (d)** also covers an issue with a comment by any other account that isn't a bot (account type `Bot`). Owner's answer: the same
   comment (point 2).
4. **Proposed, not yet answered:** override values. A value in a `Triage override:` post that the intake can't read
   (not a type, priority or size the repo uses) means none of the post is applied: the intake asks the owner as
   exception (c), in one question naming the post (`needs-owner`, never asked again for the same post), and applies
   his answer's values, read like the post's, as an override (fields set, `needs-triage` and `triage-applied`
   removed); an answer without readable values leaves the question open. A field a readable post
   doesn't name keeps its current value.

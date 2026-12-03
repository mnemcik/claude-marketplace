# Spec — `standing_triage`: the intake applies its own triage proposal

- **Item:** https://github.com/mnemcik/claude-marketplace/issues/48
- **Size:** S (triage estimate, confirmed: one setting, one rule in `pr-intake`, doc and test lines)
- **Status:** proposed, waiting on the owner's agreement (questions at the end)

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
| "Settings": the repo lists, `gate_status`, `standing_merge` and `bot_logins` are the user's settings, never changed by an agent | `pr-intake` SKILL.md "Settings"; `pr-author` SKILL.md part 2, last bullet |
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

For each new issue (carrying `needs-triage`, not a batch tracker), the intake makes its proposal as today, then:

- unless it is an exception (Q1), it sets the fields, removes `needs-triage`, and posts one comment on the issue that
  records what it applied (Q2). It sets no `needs-owner` and, under an orchestrator, sends no `QUESTION`;
- if it is an exception, triage goes to the owner as with the setting off, and the question says which exception
  applies.

The intake still never starts implementation work on an issue.

### 4. The flow table and the docs

- Flow table row 1: the actor stays "intake, for the owner"; the hand-over signal reads "fields set, `needs-triage`
  removed (under the standing triage: with the intake's triage comment)".
- "Settings" in `pr-intake` and the last bullet of `pr-author` part 2 name `standing_triage` beside `standing_merge`.
- README "Settings" table gains the row `standing_triage` | apply the intake's triage proposal without asking (the
  exceptions still ask) | `false`.
- The orchestrator's "a triage approval" stays: it still happens with the setting off and for exceptions.

## Acceptance criteria

1. WHEN `plugin.json` is read, THEN `userConfig.standing_triage` exists with `type` `boolean`, title "Standing
   triage" and `default` `false`, next to `standing_merge`.
2. WHEN `standing_triage` is `false` and a new issue carries `needs-triage`, THEN the intake proposes and waits for the
   owner's approval with `needs-owner`, exactly as in 0.8.0.
3. WHEN `standing_triage` is `true` and the proposal is not an exception (Q1), THEN the intake sets the fields,
   removes `needs-triage`, posts the triage comment (Q2) on that issue, sets no `needs-owner` and sends no `QUESTION`.
4. WHEN `standing_triage` is `true` and the proposal is an exception (Q1), THEN the intake asks the owner as in 2, and
   its question names the exception.
5. WHEN the owner overrides an applied triage in the way Q3 settles, THEN the owner's values stand and the intake
   doesn't reapply its own.
6. WHEN `pr-intake` is loaded, THEN its triage rule reads the value as `${user_config.standing_triage}` (substituted
   at load, like `standing_merge`).
7. WHEN the "Settings" lists of `pr-intake` and `pr-author` and the README settings table are read, THEN each names
   `standing_triage` as a user's setting no agent changes.
8. WHEN `bash plugins/pr-workflow/tests/test-skill-text.sh` runs, THEN it checks criteria 1, 6 and 7 offline and
   passes.

## Questions for the owner (each with a proposed answer)

**Q1. Which proposals still go to the owner when `standing_triage` is on?**
Proposed: three exceptions, all judged from the intake's own proposal: (a) priority High; (b) a security-related
issue of any type (a weakness, a credential or permission question); (c) the intake can't settle a field (it would
offer two values, or the issue is too unclear to size). Size alone is no exception: it is revised at the spec
anyway. Everything else is applied.

**Q2. What does the applied triage leave on the issue?**
Proposed: one comment whose first line is `Triage applied (intake, standing triage):`, then the same table and "Why"
the question carries today, then one line on how to change it (Q3). Plus the fields themselves. No label of its own.

**Q3. How does the owner override an applied triage?**
Proposed: the owner changes the fields on the issue directly (an owner's edit is the owner's word, and the intake
never sets triage fields again on an issue without `needs-triage`). For an override through a session (under an
orchestrator, or in the intake's window), the owner's values are posted on the issue as an owner's statement and
`needs-triage` is added back; the intake, at its next sweep, finds an owner's statement with values posted after its
own triage comment and applies those values instead of proposing again.

**Q4. Does the setting change the issue sweep?**
Proposed: no. The intake already lists `needs-triage` issues on every wake and at the start of a session; with the
setting on it handles them there without waiting.

## Out of scope

- Per-repo or per-workspace values (decided against on the issue).
- Any change to `standing_merge`, the analysis and agreement steps, or what counts as the owner's word beyond Q3.

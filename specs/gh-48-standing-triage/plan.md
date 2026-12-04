# Plan — `standing_triage`

Implements [spec.md](spec.md) for https://github.com/mnemcik/claude-marketplace/issues/48. Starts only after the
owner's agreement on the issue (spec and plan at an agreed commit); answers to the spec's questions that differ from
the proposed ones are applied to the spec first, under a new agreement.

## One pull request

| File | Change |
|---|---|
| `plugins/pr-workflow/.claude-plugin/plugin.json` | `userConfig.standing_triage` after `standing_merge` (spec §1); version bump (below) |
| `plugins/pr-workflow/skills/pr-intake/SKILL.md` | "Issues": the triage rule with `` `standing_triage` is `${user_config.standing_triage}` ``, the on/off branches, the exceptions (Q1), the triage comment (Q2) and the override (Q3); the `triage-applied` label, its creation, and without an orchestrator the status-block listing and its removal on the owner's next message (Q2); flow table row 1 hand-over signal; "Settings" names `standing_triage` |
| `plugins/pr-workflow/skills/pr-author/SKILL.md` | part 2, last bullet: "The repo lists, `standing_merge` and `standing_triage` are the user's settings" |
| `plugins/pr-workflow/README.md` | "Settings" table row after `standing_merge` |
| `plugins/pr-workflow/tests/test-skill-text.sh` | checks for acceptance criteria 1, 7, 8 (below) |
| `.claude-plugin/marketplace.json` | `pr-workflow` entry version; top-level version unchanged (no shape change) |
| `CHANGELOG.md` | `### X.Y.0 — YYYY-MM-DD — standing triage` under `## pr-workflow`: "Added: `standing_triage` (default `false`) …" (#48) |
| `plugins/pr-workflow/skills/pr-orchestrator/SKILL.md` | the override route of Q3 (post answering the issue itself, first line `Triage override:`, `needs-triage` added back, notice to the intake) and the status-block listing of `triage-applied` issues, removing the label on the owner's next message and re-reading `updatedAt` after it (Q2) |

No other doc names the triage step's wait; the implementing session greps the plugin for `triage` and `standing_merge`
and fixes any text that contradicts the spec, listing each such edit in the PR description as doc sync.

## Version

A new setting with the old behaviour as default is a **minor** bump. Another `pr-workflow` change (#49, spec agreed,
implementation queued) also bumps the version and plans `0.9.0`. This implementation takes **the next free minor
version when it starts** (read `plugin.json` on `main` then: `0.9.0` if #49 hasn't merged or claimed it in an open
PR, otherwise the one after). If both start before either PR opens and pick the same version, whichever PR merges second
updates from `main`, rebuilds its `CHANGELOG.md` and `marketplace.json` entries and bumps above the other.

## Tests (`test-skill-text.sh`, offline, same `ok`/`no` helpers)

- Criterion 1: `jq` on `plugin.json`: `.userConfig.standing_triage.type == "boolean"`, `.default == false`, `.title ==
  "Standing triage"`.
- Criterion 7: `pr-intake/SKILL.md` contains `${user_config.standing_triage}`.
- Criterion 8: `standing_triage` appears in the "Settings" section of `pr-intake`, in `pr-author`'s settings bullet,
  and in a row of the README "Settings" table.

Criteria 2–6 are rule text an agent follows; they are checked by reading, in the independent review of the PR, not by
a test. The PR description says so.

## Shipping rules (repo `CLAUDE.md`)

- Version in the three places (`plugin.json`, `marketplace.json`, `CHANGELOG.md`) in the same commit; commit message
  starts `pr-workflow X.Y.0 — …`.
- `jq` check that the three versions agree; `claude plugin validate plugins/pr-workflow`.
- All plugin tests pass: `for t in plugins/pr-workflow/tests/test-*.sh; do bash "$t"; done`.

## Review

Independent review (the `independent-review` plugin, code template) before the PR is opened and after each
substantive push, until a round is clean.

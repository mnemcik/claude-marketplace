# Plan — every open issue without `triaged` is waiting for triage

Implements [spec.md](spec.md) for https://github.com/mnemcik/claude-marketplace/issues/87.

## PR A — `mnemcik/claude-marketplace`, branch `gh-87-triage-intake` (this item's author)

| File | Change |
|---|---|
| `plugins/pr-workflow/skills/pr-intake/SKILL.md` | Spec 1.1–1.5 |
| `plugins/pr-workflow/skills/pr-orchestrator/SKILL.md` | Spec 1.2 (override), 1.5 |
| `plugins/pr-workflow/README.md`, `plugins/pr-workflow/tests/test-skill-text.sh` | Spec 1.6 |
| `plugins/pr-workflow/.claude-plugin/plugin.json`, `.claude-plugin/marketplace.json`, `CHANGELOG.md` | 0.18.0 |

Order: skills, text tests, README, version files; the whole offline suite; one read-only live run of the sweep command
per intake repo; own review until clean; the PR, with `Part of #87` and no closing keyword.

## PR B — `mnemcik/consigliere` (a separate author, not this item's)

Spec section 2, in that author's own checkout and branch. Its contract is the agreement comment on #87. It merges after
PR A is merged and the intake runs 0.18.0, and says `Fixes mnemcik/claude-marketplace#87`.

## After PR A is installed (intake and owner)

The switch-over (spec 1.4), on the owner's answer to the batch question.

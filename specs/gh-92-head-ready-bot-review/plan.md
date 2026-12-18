# Plan — "head ready" only when every thread and review is answered

Implements [spec.md](spec.md) for https://github.com/mnemcik/claude-marketplace/issues/92, agreed in
https://github.com/mnemcik/claude-marketplace/issues/92#issuecomment-7843099895.

## Pull request

One PR on branch `gh-92-head-ready-bot-review`, `pr-workflow` 0.16.0.

| File | Change |
|---|---|
| `plugins/pr-workflow/bin/pr-head-ready` (new) | Spec section 1 |
| `plugins/pr-workflow/tests/test-pr-head-ready.sh` (new) | Spec section 3 |
| `plugins/pr-workflow/skills/pr-author/SKILL.md` | Spec section 2 (`:43`, `:44`, `:66`) |
| `plugins/pr-workflow/skills/pr-intake/SKILL.md` | Spec section 2 (step 2) |
| `plugins/pr-workflow/README.md` | Spec section 2 |
| `plugins/pr-workflow/tests/test-skill-text.sh` | Spec section 3, last paragraph |
| `plugins/pr-workflow/.claude-plugin/plugin.json`, `.claude-plugin/marketplace.json`, `CHANGELOG.md` | 0.16.0 |
| commit message | `pr-workflow 0.16.0 — "head ready" is posted only when every thread and review is answered (#92)` |

## Order

1. The command and its tests; 2. skills, README and the text checks; 3. version files; 4. own review until clean,
tests in a container; 5. the PR. The GraphQL shapes are checked once live, read-only (`check` on a merged PR of
this repo), before the PR opens; the tests stay offline.

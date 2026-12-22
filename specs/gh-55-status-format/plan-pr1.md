# Plan — fixed status-block templates (PR 1)

Implements [spec-pr1.md](spec-pr1.md) for https://github.com/mnemcik/claude-marketplace/issues/55.

One PR on branch `gh-55-status-format`, `pr-workflow` 0.19.0. Its body links the issue without a closing keyword:
#55 stays open for PR 2.

| File | Change |
|---|---|
| `plugins/pr-workflow/skills/pr-orchestrator/SKILL.md` | Spec sections 1, 2 |
| `plugins/pr-workflow/skills/pr-intake/SKILL.md` | Spec sections 1, 3 |
| `plugins/pr-workflow/skills/pr-author/SKILL.md` | Spec sections 1, 4 |
| `plugins/pr-workflow/tests/test-skill-text.sh` | Spec section 5 |
| `plugins/pr-workflow/.claude-plugin/plugin.json`, `.claude-plugin/marketplace.json`, `CHANGELOG.md` | 0.19.0 |
| commit message | `pr-workflow 0.19.0 — the status blocks have a fixed template (#55)` |

Order: 1. the text test; 2. the three skills; 3. version files; 4. all plugin tests in a container; 5. own review
until clean; 6. the PR.

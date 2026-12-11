# Plan — the intake and the orchestrator rotate on a context threshold

Implements [spec.md](spec.md) for https://github.com/mnemcik/claude-marketplace/issues/81. Agreed in
https://github.com/mnemcik/claude-marketplace/issues/81#issuecomment-7616931641 (R1 changed to fixed levels set by one
plugin setting).

## Pull request

One PR on branch `gh-81-role-rotation`, `pr-workflow` 0.14.0 (spec section 7).

| File | Change |
|---|---|
| `plugins/pr-workflow/hooks/context-level.sh` (new) | Spec section 1: role check from the input, transcript tail read, levels against `context_budget_tokens`, `.told`/`.noread` in `$CLAUDE_PLUGIN_DATA/context/` |
| `plugins/pr-workflow/hooks/hooks.json` | `PostToolBatch` entry, no matcher, `context-level.sh` |
| `plugins/pr-workflow/skills/pr-intake/SKILL.md` | Spec section 3 |
| `plugins/pr-workflow/skills/pr-orchestrator/SKILL.md` | Spec section 4 (section 10, section 3 step 3) |
| `plugins/pr-workflow/README.md` | Spec section 6 |
| `plugins/pr-workflow/bin/pr-session`, `tests/test-pr-session.sh` | Spec section 2 (agreed in 7618540797): `context_budget_tokens` optional in a profile file, always passed in a profiled run (the profile's value or 400,000) |
| `plugins/pr-workflow/tests/test-hooks.sh` | Criteria 1, with fixture transcripts |
| `plugins/pr-workflow/tests/test-skill-text.sh` | Criteria 2 |
| `plugins/pr-workflow/.claude-plugin/plugin.json`, `.claude-plugin/marketplace.json`, `CHANGELOG.md` | 0.14.0, "(breaking)"; `plugin.json` also gains `context_budget_tokens` (spec section 2); top-level marketplace version unchanged |
| commit message | `pr-workflow 0.14.0 — the intake and the orchestrator rotate on a context threshold, told by a hook (#81)` |

## Order

1. The hook and its tests (fixture transcripts shaped as seen on 2.1.319–2.1.341: main-thread and sidechain
assistant entries, a `compact_boundary`, unparsable lines); 2. skills and README with the text checks; 3. version
files; 4. own review until clean; 5. the PR. The spec's "not verified" items are checked on the first real run after
the release (a real session needs the real Claude config, which tests don't touch); a reading that fails shows as the
can't-read line.

Tests run in a container where possible; none touches the real tmux server, Claude config folder or plugin data
folder (temp `CLAUDE_PLUGIN_DATA` and fixture paths).

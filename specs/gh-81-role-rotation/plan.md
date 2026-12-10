# Plan — the intake and the orchestrator rotate on a context threshold

Implements [spec.md](spec.md) for https://github.com/mnemcik/claude-marketplace/issues/81. Starts only after the
owner's agreement on the issue (spec and plan at an agreed commit).

## Pull request

One PR on branch `gh-81-role-rotation`, `pr-workflow` 0.14.0 (spec section 8).

| File | Change |
|---|---|
| `plugins/pr-workflow/bin/pr-context-record` (new) | Spec section 1: read stdin JSON, write the record atomically, prune old records, run the user's `statusLine` command or print the default line; exit 0 always |
| `plugins/pr-workflow/hooks/context-level.sh` (new) | Spec section 3 |
| `plugins/pr-workflow/hooks/hooks.json` | `PostToolBatch` entry, no matcher, `context-level.sh` |
| `plugins/pr-workflow/bin/pr-session` | `statusLine` in the settings JSON (every role); usage header |
| `plugins/pr-workflow/skills/pr-intake/SKILL.md` | Spec section 4 |
| `plugins/pr-workflow/skills/pr-orchestrator/SKILL.md` | Spec section 5 (section 10, section 3 step 3); section 3 step 2: Claude Code 2.1.336 |
| `plugins/pr-workflow/README.md` | Spec section 7 |
| `plugins/pr-workflow/tests/test-pr-context-record.sh` (new) | Spec acceptance criteria 1 |
| `plugins/pr-workflow/tests/test-hooks.sh` | Criteria 2 |
| `plugins/pr-workflow/tests/test-pr-session.sh` | Criteria 3 |
| `plugins/pr-workflow/tests/test-skill-text.sh` | Criteria 4 |
| `plugins/pr-workflow/.claude-plugin/plugin.json`, `.claude-plugin/marketplace.json`, `CHANGELOG.md` | 0.14.0, "(breaking)"; top-level marketplace version unchanged |
| commit message | `pr-workflow 0.14.0 — the intake and the orchestrator rotate on a context threshold, told by a hook (#81)` |

## Order

1. Recorder and its test; 2. the hook and its tests; 3. `pr-session` and its test; 4. skills and README with the
text checks; 5. version files; 6. own review until clean; 7. the PR. The spec's "not verified" items are checked on
the first real run after the release (a real session needs the real Claude config, which tests don't touch); if the
status line doesn't run there, the hook's "isn't recorded" line shows it at once.

Tests run in a container where possible; none touches the real tmux server, Claude config folder or state folder
(temp `XDG_STATE_HOME`, `CLAUDE_CONFIG_DIR`, `PR_SESSION_CLAUDE`).

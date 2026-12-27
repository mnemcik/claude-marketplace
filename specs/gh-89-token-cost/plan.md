# Plan — a lean start for role sessions, and `pr-usage` (#89)

Implements [spec.md](spec.md) after the owner's agreement. One pull request on branch `gh-89-token-cost`; its description
closes #89.

| File | Change |
|---|---|
| `plugins/pr-workflow/bin/pr-session` | the lean set, `--no-chrome`, `--full-start`, the `start:` line, the header text |
| `plugins/pr-workflow/bin/pr-usage` | new: arguments, choice of logs, the two tables |
| `plugins/pr-workflow/lib/usage.jq` | new: one log to one record; records to the tables |
| `plugins/pr-workflow/skills/pr-orchestrator/SKILL.md` | the start command (section 3), `--full-start` (section 8), the "item started" comment (section 4) |
| `plugins/pr-workflow/skills/pr-author/SKILL.md` | part 3: a step that needs a full start; "Long items": the third case of ending early |
| `plugins/pr-workflow/agents/pr-orchestrator.md` | its description names the new start command |
| `plugins/pr-workflow/README.md` | the start command, "Role agents", `pr-session`, a `pr-usage` section, "Tests" |
| `plugins/pr-workflow/tests/test-pr-session.sh` | criteria 1 and 2 |
| `plugins/pr-workflow/tests/test-pr-usage.sh` | new: criteria 7 to 9, on made-up logs |
| `plugins/pr-workflow/tests/test-skill-text.sh` | criterion 6 |
| `plugin.json`, `marketplace.json`, `CHANGELOG.md` | version, in one commit |

Order, each step pushed when its tests pass:

1. `pr-session` with its tests (1, 2).
2. One lean session per role, started for real in a scratch workspace: the size of the first request, and the tools, skills
   and subagents (3, 4, 5).
3. `pr-usage` with its tests (7 to 9), then the comparison with the analysis (10).
4. The skills, the README and the text tests (6).
5. All plugin tests on macOS and in a Linux container.
6. Version files; own review; the pull request.

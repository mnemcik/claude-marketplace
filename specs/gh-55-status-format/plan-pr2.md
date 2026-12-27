# Plan — the message layout and `pr-status` (PR 2)

Implements [spec-pr2.md](spec-pr2.md) for https://github.com/mnemcik/claude-marketplace/issues/55, after the owner's
agreement. One PR on branch `gh-55-pr-status`. Its description closes #55 and #107.

| File | Change |
|---|---|
| `plugins/pr-workflow/lib/owner-questions.sh` | new: the post-for-the-owner test (moved from `pr-owner-post`), the open-question rules, advisories |
| `plugins/pr-workflow/lib/session-state.sh` | new: start folders, pane patterns, PR state, whose step is next |
| `plugins/pr-workflow/bin/pr-status` | new: arguments, record, message, `--json`, `--listed` |
| `plugins/pr-workflow/bin/pr-owner-post` | sources `lib/owner-questions.sh`; no change in behaviour |
| `plugins/pr-workflow/skills/pr-orchestrator/SKILL.md` | section 12 rewritten; sections 2 and 9–11 name the record and the script |
| `plugins/pr-workflow/skills/pr-intake/SKILL.md` | message template, shared block, the review's first line, the hold words |
| `plugins/pr-workflow/skills/pr-author/SKILL.md` | message template, shared block, the proposal's first line |
| `plugins/pr-workflow/tests/test-pr-status.sh`, `tests/fixtures/panes/` | new: criteria 1–14; captured panes with invented names |
| `plugins/pr-workflow/tests/test-skill-text.sh` | criterion 16 |
| `plugins/pr-workflow/README.md` | `pr-status` section, "Tests" |
| `plugin.json`, `marketplace.json`, `CHANGELOG.md` | version, in one commit |

Order, each step pushed when its tests pass:

1. `lib/owner-questions.sh`, with `pr-owner-post` using it; its tests unchanged (15).
2. Questions, steps and applied lists, with their tests (4, 11–13).
3. Sessions and their state, with captured panes (5–8).
4. The message, the record, `--listed` and `--json` (1–3, 9, 10, 14).
5. The three skills, README and text tests (16).
6. All plugin tests on macOS and in a Linux container; the read-only run in the real session (17).
7. Version files; own review until clean; the PR.

If `main` gets another `pr-workflow` version first, step 7 takes the next free one.

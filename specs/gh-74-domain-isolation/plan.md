# Plan — pr-workflow: per-run profiles for separate domains

Implements [spec.md](spec.md) for https://github.com/mnemcik/claude-marketplace/issues/74. Starts only after the
owner's agreement on the issue (analysis decisions 1–6 and S1–S7, spec and plan at an agreed commit).

## Pull request

One PR on branch `gh-74-domain-isolation`, `pr-workflow` 0.13.0. It closes #74 and #33.

| File | Change |
|---|---|
| `plugins/pr-workflow/bin/pr-session` | `--profile`, `--plugin-id`; profile reading and validation (spec 2.2); plugin id (2.3); `pluginConfigs` and deny rules in the settings (2.4, 6); name prefix (2.5); `PR_WORKFLOW_PROFILE` in the launcher and the manual command (2.6); `profile:` line (2.7); tracker rule (2.8); inherited-profile and overlap guards (3); per-start folder after every check (4); usage header |
| `plugins/pr-workflow/.claude-plugin/plugin.json` | `profile` option (spec 1), last; version `0.13.0` (with `marketplace.json` and `CHANGELOG.md`, in the same commit) |
| `plugins/pr-workflow/skills/pr-author/SKILL.md` | Profile check block (spec 5); settings bullet (`:63`, spec 6) |
| `plugins/pr-workflow/skills/pr-intake/SKILL.md` | Profile check block; `:147` `DONE intake`; `:162` window name; Settings (`:180`) |
| `plugins/pr-workflow/skills/pr-orchestrator/SKILL.md` | Profile check block; section 1 settings sentence (`:10`); section 3 first start and step 1 name, step 3 intake window (`:31-35`); section 7 `DONE` name (`:72`); section 8 `--profile` and qualified names (`:78-80`); section 10 successor and intake starts and `DONE` names (`:92-94`) (spec 7) |
| `plugins/pr-workflow/README.md` | Spec 8 |
| `plugins/pr-workflow/tests/test-pr-session.sh` | Tests below; existing reads of `prompts/<window>.md` / `.sh` move to the per-start folder, taken from the start's own output (the printed command in manual mode, the launcher path in the tmux stub's log in full mode), never by a glob or mtime; the tests that check nothing was written (`:83`, `:86`, `:200`) check that no `<state>/prompts/<window>.*` exists |
| `plugins/pr-workflow/tests/test-hooks.sh` | Spec criterion 15 (added cases; existing ones unchanged) |
| `plugins/pr-workflow/tests/test-skill-text.sh` | Checks below |
| `.claude-plugin/marketplace.json` | `pr-workflow` entry `0.13.0`; top-level version unchanged |
| `CHANGELOG.md` | `### 0.13.0 — <date>` under `pr-workflow` |
| commit message | `pr-workflow 0.13.0 — per-run profiles for separate domains (#74, #33)` |

## Tests

**`test-pr-session.sh`** (stub `tmux` and `claude` as today; `XDG_CONFIG_HOME`, `CLAUDE_CONFIG_DIR` in the temp
folder; `PR_SESSION_CLAUDE` stub records its arguments): spec criteria 1–11 and 14, each as one or more `check` lines; the
derived id (criterion 9) by copying `pr-session` into `<tmp>/cache/mk/pr-workflow/0.13.0/bin/`. Settings read with `jq`
from the recorded `--settings` argument (full mode) or the printed command (manual mode).

**`test-skill-text.sh`**: criterion 12 (the Profile check block via `<!-- profile-check -->` markers, like the
Signals block; the option in `plugin.json`; the orchestrator phrases; the settings bullets).

**`test-hooks.sh`**: criterion 15 added; its existing cases unchanged.

**Unchanged:** `test-pr-watch.sh`, `test-pr-owner-post.sh`.

All five suites run in a container (`docker run --rm -v "$PWD":/w -w /w` a bash image with `jq`, `git`,
`realpath`), never touching the real tmux server or Claude config. Also run on macOS's bash 3.2 and BSD tools
(`mktemp -d`, `find -perm`, `realpath`), in a temp folder.

**Manual check** (criterion 13) on a scratch tmux server (`tmux -L <scratch>`), never the real one, with two test
profiles naming scratch repos only, recorded in the PR description.

## Order

1. `pr-session` and its tests; hook tests. 2. `plugin.json` option and skill texts with `test-skill-text.sh`. 3. README;
the version in `plugin.json`, `marketplace.json` and `CHANGELOG.md` in one commit. 4. Grep for contradicting text (`intake` window, `orchestrator` name, `prompts/`). 5. Own
independent review until clean (security lens: the profile file is a permission store). 6. Manual check. 7. Open the
PR; comment on #8 (S6).

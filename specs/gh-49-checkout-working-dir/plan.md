# Plan — the author's folders are working directories from the start

Implements [spec.md](spec.md) for https://github.com/mnemcik/claude-marketplace/issues/49. Starts only after the
owner's agreement on the issue (spec and plan at an agreed commit); answers to the spec's questions that differ from
the proposals are applied to the spec first, under a new agreement.

## Pull request

One PR, `pr-workflow` 0.9.0.

| File | Change |
|---|---|
| `plugins/pr-workflow/bin/pr-session` | `--add-dir DIR` (repeatable, collected in an array); `--checkout` and every `--add-dir` must start with `/` and pass `[ -d ]` (exit 1 naming the value); the control-character check covers the new values; route A: when there are folders, `settings` is built with `jq -nc … --args` (checkout first, then the others in order) as today's object plus `permissions.additionalDirectories`, and stays today's literal string when there are none; route B instead: `--add-dir DIR` pairs appended to `args`, which ends before the `--` the launcher adds; the printed command and the launcher both carry them; the watch loop also matches the added-folder prompt and prints the two lines of spec §2; usage header and exit-code text updated |
| `plugins/pr-workflow/tests/test-pr-session.sh` | cases below |
| `plugins/pr-workflow/skills/pr-orchestrator/SKILL.md` | §8: the "every folder exists and is passed at start" rule, `[--add-dir <dir>]` in the author command, exit 5 covers both prompts (route B: and the owner trusts the repo once) |
| `plugins/pr-workflow/README.md` | `pr-session` usage line and exit-code sentence; new "Trust" paragraph (spec §4, for the chosen route) |
| `plugins/pr-workflow/.claude-plugin/plugin.json` | `0.9.0` |
| `.claude-plugin/marketplace.json` | `pr-workflow` entry `0.9.0`; top-level version unchanged (no shape change) |
| `CHANGELOG.md` | `### 0.9.0 — <date>` under `pr-workflow`, marked "(breaking)": `--checkout` must be an absolute path to an existing folder and becomes a working directory; new `--add-dir`; the added-folder trust prompt is exit 5 |

No other doc names the checkout's handling; the implementing session greps the plugin for `checkout` and
`trust prompt` and fixes any text that contradicts the spec (listed in the PR description).

## Tests (`test-pr-session.sh`, same stub `tmux` and `check` helper)

Each acceptance criterion with a test (route A wording; under route B the same tests look for `--add-dir` pairs
before `--` instead of the JSON key):

| Criterion | Test |
|---|---|
| 1 | full mode with `--checkout "$tmp/co"` (created) and `PR_SESSION_CLAUDE` set to a stub that writes its arguments one per line to a file; the test then runs the written launcher (`bash "$st/prompts/<window>.sh"`, since the stub `tmux` runs nothing), so there is no shell-escaped text to undo: the `--settings` value, parsed with `jq`, has `.permissions.additionalDirectories == ["$tmp/co"]` and still `.crossSessionInbound` and the deny list; prompt file still has `checkout: $tmp/co` |
| 2 | `--checkout "$tmp/missing"`, `--checkout co` (relative), `--add-dir "$tmp/missing"` and a file instead of a directory: each exit 1, the message names the value |
| 3 | the row-1 stub and launcher run, `--checkout C --add-dir A --add-dir B`: the list is `[C, A, B]`; prompt file has no line with `A` or `B` |
| 4 | `--add-dir` with a newline in it → exit 1 |
| 5 | the same stub, a created folder named with a `"`, a `\` and a space: the JSON parses and holds the path unchanged |
| 6 | full mode with `FAKE_PANE` set to the added-folder prompt text of run A → exit 5 and the exact added-folder line |
| 7 | the existing "trust prompt exits 5" case, now checking the exact start-prompt line |
| 8 | an intake and a successor start through the row-1 stub and launcher run: the `--settings` value equals today's literal |
| 9 | the skill-command loop gains a second pass that keeps the bracket groups and fills their placeholders (`<dir>` with an existing absolute folder, `<comment-url>`, `<pr-url>`, `<name>`, `<comment-url>` and `<pr-url>` with `https://github.com/o/r/…` URLs, and `<stop>` with `implementation`, which `--take-over` requires); the existing pass (groups stripped) stays |
| full mode | the launcher file carries the same settings as manual mode |

Criterion 10 is the manual check below; criterion 11 is read in review.

## Manual check

Claude Code ≥ 2.1.326 (the added-folder prompt exists from that version; the README's minimum stays 2.1.281, below
which `--add-dir` simply has no prompt). On a private tmux socket with a temporary `CLAUDE_CONFIG_DIR`, as in the
spec's scratch runs:

- logged in, with `permissions.blockReadsOutsideWorkingDirectories: true` in that config folder's user settings:
  `pr-session` (with `PR_SESSION_CLAUDE` unset, `--checkout` a linked worktree of a repo whose main clone isn't
  trusted, a first message asking it to read a file there with the Read tool) comes up with no prompt and reads the
  file with no dialog; `/permissions` → Workspace lists the checkout (route B: the start exits 5 with the
  added-folder line; after the one-time trust the same start passes);
- in a temporary config folder logged in for the check, never a real config folder of this machine; the owner may run it instead.

The PR description says what was run, on which Claude Code version, and what wasn't.

## Shipping rules (repo `CLAUDE.md`)

- Version in the three places (`plugin.json`, `marketplace.json`, `CHANGELOG.md`) in the same commit; commit message
  starts `pr-workflow 0.9.0 — …`.
- Below 1.0.0 a breaking change bumps the minor; the changelog marks it "(breaking)".
- `jq` check that the three versions agree; `claude plugin validate plugins/pr-workflow`.
- All plugin tests pass: `for t in plugins/pr-workflow/tests/test-*.sh; do bash "$t"; done`.

## In flight

No open PR touches `pr-workflow` at the time of writing. If one opens first, this PR updates from `main` after it
merges, rebuilds the `CHANGELOG.md` and `marketplace.json` entries, and bumps above it.

## Review

Independent review (the `independent-review` plugin, code template) before the PR is opened and after each
substantive push, until a round is clean.

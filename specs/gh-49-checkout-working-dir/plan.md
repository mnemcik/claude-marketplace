# Plan — the author's folders are working directories from the start

Implements [spec.md](spec.md) for https://github.com/mnemcik/claude-marketplace/issues/49. Starts only after the
owner's agreement on the issue (spec and plan at an agreed commit); answers to the spec's questions that differ from
the proposals are applied to the spec first, under a new agreement.

## Pull request

One PR, `pr-workflow` 0.9.0.

| File | Change |
|---|---|
| `plugins/pr-workflow/bin/pr-session` | `--add-dir DIR` (repeatable, collected in an array); `--checkout` and every `--add-dir` checked with `[ -d ]` (exit 1 naming the value); control-character check covers the new values; `--add-dir` arguments added to `args` (checkout first, then the others in order), so the printed command and the launcher both carry them; the watch loop also matches the added-folder prompt and prints which prompt it saw; usage header and exit-code text updated |
| `plugins/pr-workflow/tests/test-pr-session.sh` | cases below |
| `plugins/pr-workflow/skills/pr-orchestrator/SKILL.md` | §8: the "every folder exists and is passed at start" rule, `[--add-dir <dir>]` in the author command, exit 5 covers both prompts and names the one-time trust |
| `plugins/pr-workflow/README.md` | `pr-session` usage line and exit-code sentence; new "One-time trust" paragraph |
| `plugins/pr-workflow/.claude-plugin/plugin.json` | `0.9.0` |
| `.claude-plugin/marketplace.json` | `pr-workflow` entry `0.9.0`; top-level version unchanged (no shape change) |
| `CHANGELOG.md` | `### 0.9.0 — <date>` under `pr-workflow`, marked "(breaking)": `--checkout` must exist and becomes a working directory; new `--add-dir`; the added-folder trust prompt is exit 5; one-time trust documented |

No other doc names the checkout's handling; the implementing session greps the plugin for `checkout` and
`trust prompt` and fixes any text that contradicts the spec (listed in the PR description).

## Tests (`test-pr-session.sh`, same stub `tmux` and `check` helper)

Each acceptance criterion with a test:

| Criterion | Test |
|---|---|
| 1 | manual mode with `--checkout "$tmp/co"` (created): output contains `--add-dir $tmp/co`; prompt file still has `checkout: $tmp/co` |
| 2 | `--checkout "$tmp/missing"` → exit 1, message names it; `--add-dir "$tmp/missing"` → exit 1; a file instead of a directory → exit 1 |
| 3 | `--checkout C --add-dir A --add-dir B`: the three `--add-dir` appear in the order C, A, B; prompt file has no line with `A` or `B` |
| 4 | full mode with `FAKE_PANE` set to the added-folder prompt text (from run A) → exit 5, output starts `TRUST PROMPT in window` and names the one-time trust |
| 5 | existing "trust prompt exits 5" case kept unchanged |
| 6 | existing intake and successor starts: output has no `--add-dir` |
| 7 | existing skill-command loop: the new `[--add-dir <dir>]` is stripped as optional; a placeholder `<dir>` filled with an existing folder for the `--checkout` case |
| full mode | the launcher file carries the same `--add-dir` arguments as manual mode |

Criterion 8 is a manual check (below); criterion 9 is read in review.

## Manual check

Claude Code ≥ 2.1.326 (the added-folder prompt exists from that version; the README's minimum stays 2.1.281, below
which `--add-dir` simply has no prompt). On a private tmux socket with a temporary `CLAUDE_CONFIG_DIR`, as in the
spec's scratch runs:

- a repo with a linked worktree, main clone untrusted: `pr-session` (with `PR_SESSION_CLAUDE` unset, `--checkout`
  the worktree) exits 5 naming the added-folder prompt;
- main clone trusted once: the same start comes up with no prompt, and `/permissions` → Workspace lists the
  checkout.

The PR description says what was run and on which version, and that no logged-in read was made in scratch (the
owner's run on the issue covers it).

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

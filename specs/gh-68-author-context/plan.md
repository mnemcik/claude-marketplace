# Plan — long sessions: compaction first, rotation as the fallback

Implements [spec.md](spec.md) for https://github.com/mnemcik/claude-marketplace/issues/68. Starts only after the
owner's agreement on the issue (spec and plan at an agreed commit).

## Pull request

One PR on branch `gh-68-author-context`, `pr-workflow` 0.12.0 (spec section 6). If S5 is answered no, the
`pr-intake` row and the section-10 part of the `pr-orchestrator` row drop out.

| File | Change |
|---|---|
| `plugins/pr-workflow/hooks/session-reset.sh` | Read `.source` from the input; on `compact`, print the spec section 1 line (before the reset, so a missing data folder or session id doesn't skip it); header comment updated |
| `plugins/pr-workflow/bin/pr-session` | `--continue` (flag); refusal unless `--role author` and `--branch`; `continue: yes` written after the other data lines; usage header and help text |
| `plugins/pr-workflow/skills/pr-author/SKILL.md` | Part 2: "Start from the issue" claim names its branch; new bullet "Long items: compaction, not rotation" (spec section 2). New part 2 bullet: the continuing author (spec section 3); part 3: the `continue: yes` line means it |
| `plugins/pr-workflow/skills/pr-orchestrator/SKILL.md` | Section 2 rule 4 and section 4: early end → fallback continuation, the branch source; section 8: `[--continue]` in the command, its meaning; section 9: the author-can't-recover notice; section 10 (S5): compaction first, the rebuild and re-arm list, fallback rotation, the "can't read your own context" sentence removed; section 3 step 3 (`:35`, S5): "rotate as at the 70% level" reworded |
| `plugins/pr-workflow/skills/pr-intake/SKILL.md` | (S5) "Rotating the session" → "Long sessions: compaction first" (spec section 4); `:137` and `:146` clauses removed; `:42` and `:115` gain "or at a wake boundary"; `:163` unchanged |
| `plugins/pr-workflow/README.md` | Spec section 5: hook paragraph, roles paragraph, the `pr-session` usage block gains `[--continue]` |
| `plugins/pr-workflow/tests/test-hooks.sh` | Tests below |
| `plugins/pr-workflow/tests/test-pr-session.sh` | Tests below |
| `plugins/pr-workflow/tests/test-skill-text.sh` | Checks below |
| `plugins/pr-workflow/.claude-plugin/plugin.json` | `0.12.0` |
| `.claude-plugin/marketplace.json` | `pr-workflow` entry `0.12.0`; top-level version unchanged |
| `CHANGELOG.md` | `### 0.12.0 — <date>` under `pr-workflow`, marked "(breaking)" if S5 is agreed |
| commit message | `pr-workflow 0.12.0 — long sessions: compaction first, rotation as the fallback (#68)` |

## Tests

**`test-hooks.sh`** (stdout of `session-reset.sh`):
- `source` `compact`: prints the line (grep `this session was just compacted`); the existing "reminded again after
  reset" test stays;
- a compacted session id with characters outside `[A-Za-z0-9_-]`: still prints the line;
- `source` `clear`: prints nothing; a following guard call is reminded again (reset still runs);
- `source` `compact` with `CLAUDE_PLUGIN_DATA=''`: prints the line, exit 0;
- `source` `startup`, no `source`, not JSON: print nothing, exit 0.

**`test-pr-session.sh`** (manual mode, the prompt file):
- `--continue` with `--role author --branch b --stop implementation`: exit 2, the prompt's last line is
  `continue: yes`, and `branch: b` precedes it;
- with `--take-over` too: `continue: yes` and `take-over:` both present;
- `--continue` without `--branch`: exit 1, message names `--continue`, no prompt file written;
- `--continue` with `--role intake`: exit 1;
- without `--continue`: no `continue:` line (an existing author test gains the negative grep).

**`test-skill-text.sh`**: the phrases in the spec's acceptance criteria (`Long items: compaction, not rotation`,
`Author status`, `continue: yes`, the claim naming its branch, `--continue` in `pr-orchestrator` section 8), and with
S5 no `50%`/`70%` in `pr-intake` and `pr-orchestrator`.

All three suites, plus the other two (`test-pr-watch.sh`, `test-pr-owner-post.sh`, unchanged), run in a container
(`docker run --rm -v "$PWD":/w -w /w` a bash image with `jq`, `git`, `realpath`), never touching the real tmux server
or Claude config.

## Order

1. Hook and its tests. 2. `pr-session` and its tests. 3. Skill texts and `test-skill-text.sh`. 4. README, version
files, changelog. 5. Grep for contradicting text (spec section 5). 6. Own independent review until clean; CI has
nothing to run on this repo's branches, so the container test run is the check. 7. Open the PR.

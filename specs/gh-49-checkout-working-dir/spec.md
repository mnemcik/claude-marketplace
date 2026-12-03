# Spec — the author's folders are working directories from the start

- **Item:** https://github.com/mnemcik/claude-marketplace/issues/49
- **Size:** M (triage estimate, confirmed: one script, its tests, two docs and a skill paragraph; one new option and
  one new stop case, no new role behaviour)
- **Status:** proposed, waiting on the owner's agreement (questions at the end)

## Why

An author session started by `pr-session` works in folders other than the one it was started in: the repo checkout
(`--checkout DIR`) and, in some workspaces, a folder of its own that the workspace creates per session (for example a
worktree of the workspace). None of them is a working directory of the session. When the user's settings set
`permissions.blockReadsOutsideWorkingDirectories`, the first file-tool read there stops at Claude Code's "Read
outside the working directories" dialog, and the unattended author waits until the owner answers in its window.

The issue's comments add three findings, all reproduced below:

1. Passing the checkout with `--add-dir` moves the stop: Claude Code asks at start-up whether to trust the added
   folder ("Adding a new directory"), with "No, start without it" as the default.
2. A trust accepted once by starting Claude Code in the repo's main clone, with the same config folder, removes
   that prompt for every linked worktree of the repo. Answering "Yes, add it" at the `--add-dir` prompt lasts only
   for that session.
3. A folder the author creates after it starts can't be named at start, so it has the same gap; creating it before
   the start and passing it with `--add-dir` worked in two starts.

`pr-session` today watches the new window only for the start trust prompt (`Quick safety check`), so a session
stopped at the `--add-dir` prompt would be reported as started.

## Current state

| What | Where |
|---|---|
| `pr-session` 0.8.0: `--checkout DIR` is written into the first message as `checkout: DIR`; nothing else uses it; no check that it exists | `plugins/pr-workflow/bin/pr-session` |
| The start watch matches only `Quick safety check` (exit 5) | same, last loop |
| The orchestrator's start command and the exit-5 rule | `plugins/pr-workflow/skills/pr-orchestrator/SKILL.md` §8 |
| `pr-session` usage and exit codes | `plugins/pr-workflow/README.md` "pr-session" |
| Offline tests with a stub `tmux` and the check that every command in the orchestrator skill is accepted | `plugins/pr-workflow/tests/test-pr-session.sh` |

## What Claude Code does

### Documentation (read 2026-12-03)

- `--add-dir`: "Add additional working directories for Claude to read and edit files. Grants file access; Claude Code
  doesn't discover most .claude/ configuration from these directories. Validates that each path exists as a
  directory." Example `claude --add-dir ../apps ../lib`. "To persist these directories across sessions, set
  permissions.additionalDirectories in settings." (https://code.claude.com/docs/en/cli-reference)
- `permissions.blockReadsOutsideWorkingDirectories`: "true from any scope … Requires Claude Code v2.1.257 or later";
  the file tools refuse reads outside the working directories (https://code.claude.com/docs/en/settings,
  https://code.claude.com/docs/en/permissions).
- Trust: "In an interactive session, Claude Code shows the workspace trust dialog when you start it in a folder you
  haven't trusted" (https://code.claude.com/docs/en/security). In a git repository, trust covers the whole
  repository; "If you use claude --add-dir or /add-dir in an interactive terminal session to add a folder your
  workspace trust doesn't cover, Claude Code asks you to trust it first" (v2.1.326 or later;
  https://code.claude.com/docs/en/permissions). Trust decisions are per-project state in `~/.claude.json`
  (https://code.claude.com/docs/en/settings); `CLAUDE_CONFIG_DIR` moves the home-directory files elsewhere.
- Not documented: whether `--add-dir` may be repeated; whether `permissions.additionalDirectories` given through
  `--settings` needs trust; the name of the key that records trust.

### Scratch runs (Claude Code 2.1.336, 2026-12-03)

Private tmux socket, a fresh temporary config folder per run (`CLAUDE_CONFIG_DIR`), started in a git repo `ws`
(trusted in every run) that has a linked worktree `wsw`; a second repo `main` with a linked worktree `wt`. A trust
was seeded the way Claude Code records an accepted one in the config folder's `.claude.json`. The working
directories were read from `/permissions` → Workspace. Runs were not logged in, so no model read was made; the read
dialog's absence after a trusted `--add-dir` rests on the owner's run on the issue.

| Run | Trusted | Started with | Result |
|---|---|---|---|
| A | `ws` | `--add-dir wt` | Stops at "Adding a new directory: …/wt. This directory is part of the repository at …/main. Trusting it trusts that whole repository, including its other worktrees and subdirectories … Your answer holds for this session. Starting Claude Code in this directory and trusting it there lasts …" (default "No, start without it") |
| B | `ws`, `main` | `--add-dir wt` | No prompt; `wt` is a working directory |
| C | `ws`, `wt` | `--add-dir wt` | No prompt (a trust on the worktree's own path also counts) |
| D | `ws` | `--settings '{"permissions":{"additionalDirectories":["…/wt"]}}'` | No prompt, and `wt` **is** a working directory although `main` is untrusted |
| E | `ws` | `--add-dir wsw` | No prompt: a linked worktree of the start repo is covered by the start trust |
| H, I | `ws` | `--add-dir` / `additionalDirectories` naming a folder that doesn't exist | Starts; the folder is not a working directory |
| J | `ws`, `main` | `--add-dir wt --add-dir wsw` | No prompt; both are working directories (the flag can be repeated) |

`.claude.json` was written inside `CLAUDE_CONFIG_DIR`, so the one-time trust is per config folder.

## Scope

In scope:

1. `pr-session` makes the checkout a working directory, and takes other folders to add.
2. `pr-session` reports a session stopped at the `--add-dir` trust prompt instead of calling it started.
3. The orchestrator skill passes the author's per-session folder at start.
4. The one-time trust per repo, documented.

Out of scope: changing what an author does (the author skill keeps its text); writing trust into a config file;
any change to the intake's or the orchestrator's own start; folders an author needs that neither the orchestrator
nor the workspace's preamble can name before the start.

## Behaviour

### 1. Folders become working directories

- `--checkout DIR` must be an existing directory, and is passed to `claude` as `--add-dir DIR`; `checkout: DIR` stays
  in the first message.
- New option `--add-dir DIR`, repeatable: each must be an existing directory and is passed as `--add-dir DIR`, in
  the order given, after the checkout. It isn't written into the first message.
- A value with a control character is refused, as for every other value.
- The command printed in manual mode and the launcher in full mode carry the same `--add-dir` arguments.

### 2. The added-folder trust prompt is a stop

- The start watch treats the `--add-dir` trust prompt like the start trust prompt: exit 5. It matches
  `Adding a new directory` or `Is this a directory you created or one you trust`.
- The exit-5 line still starts `TRUST PROMPT in window NAME (ID)`, so existing readers keep working, and says which
  prompt it is: for an added folder, that a one-time trust in the repository's main clone (README "One-time trust")
  removes it for later starts.
- `pr-session` never answers either prompt.

### 3. The orchestrator passes the author's folders

`pr-orchestrator` §8 gains, in its own words: every folder the author will work in must exist at the start and be
passed: the checkout with `--checkout`, and any other folder the workspace's preamble gives the author (create it
first, the way the preamble says) with `--add-dir`. A session can't add a working directory after it starts. The
start command in §8 shows `[--add-dir <dir>]`. Exit 5 covers both prompts; the rule stays "tell the owner and never
answer it", and for the added-folder prompt the orchestrator tells the owner which repo needs the one-time trust.

### 4. One-time trust (README)

A short "One-time trust" paragraph in the `pr-session` section: for each repo whose checkouts authors work in,
start `claude` once in that repo's main clone with the config folder the sessions use, accept the trust prompt, and
quit. One trust covers every worktree of the repo. The start folder (`--dir`) needs its own trust, as today.

## Acceptance criteria

1. WHEN `pr-session --role author … --checkout D` runs with `D` an existing directory, THEN the started (or printed)
   `claude` command contains `--add-dir D` and the first message still has `checkout: D`.
2. WHEN `--checkout` or any `--add-dir` names something that isn't a directory, THEN `pr-session` exits 1 with a
   message naming it, and starts nothing.
3. WHEN `--add-dir A --add-dir B` is given with a checkout `C`, THEN the command carries `--add-dir C --add-dir A
   --add-dir B` in that order, and the first message has no line for `A` or `B`.
4. WHEN the new window shows the `--add-dir` trust prompt within the watch time, THEN `pr-session` exits 5 with a line
   starting `TRUST PROMPT in window NAME` that names the added-folder prompt and the one-time trust.
5. WHEN the new window shows the start trust prompt, THEN the behaviour is today's (exit 5, `TRUST PROMPT`).
6. WHEN no `--checkout` and no `--add-dir` is given, THEN the command has no `--add-dir` (intake and orchestrator
   starts are unchanged).
7. WHEN the orchestrator skill's `pr-session` commands are filled in, THEN `pr-session` accepts every one (the
   existing skill-command test), including the new `[--add-dir <dir>]`.
8. WHEN a repo's main clone was trusted once on the config folder and an author starts with `--checkout` on a linked
   worktree of it, THEN the session comes up with no prompt and the checkout is a working directory (manual check,
   as in run B).
9. The README's `pr-session` usage, exit codes and the "One-time trust" paragraph, and `pr-orchestrator` §8, describe
   the behaviour above; no other doc of the plugin contradicts it.

## Questions for the owner

Each has a proposed answer; none is decided until the owner agrees on the issue.

1. **What `pr-session` passes for the checkout.** Proposed: `--add-dir <checkout>`, plus a repeatable `--add-dir`
   for other folders. Not `permissions.additionalDirectories` in the settings JSON: run D shows it adds an untrusted
   repo's folder with no prompt at all, which the docs don't describe and which skips the trust check the docs say
   applies to added folders; relying on it would build the flow on behaviour that may be closed.
2. **How the author's own per-session folder is covered.** Proposed: the orchestrator creates it before the start,
   as the workspace's preamble describes, and passes it with `--add-dir` (Behaviour §3). The plugin names no
   particular workspace layout. When that folder is a worktree of the start folder's repo, the start trust already
   covers it (run E).
3. **What happens when the main clone isn't trusted yet.** Proposed: `pr-session` detects the added-folder prompt and
   exits 5 (Behaviour §2); the orchestrator tells the owner, who answers in that window and does the one-time trust
   for next time (README). No pre-check reading the config file, because the key that records trust isn't
   documented; no automatic answer.
4. **Which skills change.** Proposed: `pr-orchestrator` §8 only (and the README). `pr-author` is unchanged: the author
   can't add a working directory itself, so it has nothing new to do.
5. **A checkout that doesn't exist yet.** Proposed: refuse (exit 1), since `--add-dir` on a missing folder starts the
   session without it (runs H, I) and the stop would come back unseen. Behaviour §3 makes "the folder exists at
   the start" the orchestrator's rule.
6. **Version.** Proposed: `pr-workflow` 0.9.0, marked "(breaking)": a `--checkout` that names no directory is now
   refused.

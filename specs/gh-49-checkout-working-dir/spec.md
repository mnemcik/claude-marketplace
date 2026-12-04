# Spec — the author's folders are working directories from the start

- **Item:** https://github.com/mnemcik/claude-marketplace/issues/49
- **Size:** M (triage estimate, confirmed: one script, its tests, the README and a skill paragraph; one new option
  and one new stop case, no new role behaviour)
- **Status:** proposed, waiting on the owner's agreement (questions at the end)

## Why

An author session started by `pr-session` works in folders other than the one it was started in: the repo checkout
(`--checkout DIR`) and, in some workspaces, a folder of its own that the workspace creates per session (for example a
worktree of the workspace). None of them is a working directory of the session. When the user's settings set
`permissions.blockReadsOutsideWorkingDirectories`, the first file-tool read there stops at Claude Code's "Read
outside the working directories" dialog, and the unattended author waits until the owner answers in its window.

The issue's comments add three findings, all reproduced below:

1. Passing the checkout with `--add-dir` moves the stop: Claude Code asks at start-up whether to trust the added
   folder ("Adding a new directory"). The issue quotes its default as "No, exit"; on 2.1.336 (run A below) the
   default is "No, start without it", and Esc exits.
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
- What an added folder loads (https://code.claude.com/docs/en/permissions, "Additional directories grant file
  access, not configuration"): folders added with `--add-dir` or `/add-dir` load the folder's `.claude/skills/`,
  `.claude/commands/`, `.claude/agents/` and the `enabledPlugins` / `extraKnownMarketplaces` keys of its settings;
  "Directories listed in `permissions.additionalDirectories` in a settings file grant file access only and don't
  load any of the configuration below." The run-A prompt says the same: "Its skills, commands, and agents load and
  can run commands".
- `permissions.additionalDirectories` in a project's `.claude/settings.json` applies only after the workspace trust
  dialog; `.claude/settings.local.json` applies without it (same page).
- The trust record: `projects["<path>"].hasTrustDialogAccepted` in `~/.claude.json`, `<path>` the repository root
  (same page, "What runs before you trust a folder"); in a worktree the trust is keyed on the main checkout's root.
- Not documented: whether `--add-dir` may be repeated; whether `permissions.additionalDirectories` given through
  `--settings` needs trust.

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
| G | `ws`, `main` | the same `--settings` | No prompt; `wt` is a working directory |
| E | `ws` | `--add-dir wsw` | No prompt: a linked worktree of the start repo is covered by the start trust |
| H, I | `ws` | `--add-dir` / `additionalDirectories` naming a folder that doesn't exist | Starts; the folder is not a working directory |
| J | `ws`, `main` | `--add-dir wt --add-dir wsw` | No prompt; both are working directories (the flag can be repeated) |

`.claude.json` was written inside `CLAUDE_CONFIG_DIR`, so the one-time trust is per config folder.

## Scope

In scope:

1. `pr-session` makes the checkout a working directory, and takes other folders to add.
2. `pr-session` reports a session stopped at an added-folder trust prompt instead of calling it started.
3. The orchestrator skill makes sure the author's folders exist and passes them at start.
4. The README says how the folders are added and what that needs.

Out of scope: changing what an author does (the author skill keeps its text); writing trust into a config file;
any change to the intake's or the orchestrator's own start; folders an author needs that neither the orchestrator
nor the workspace's preamble can name before the start.

## How the folders are added: two routes

The behaviour below is written for the proposed route (question 1); the other route changes only the lines marked
"(route B)".

| | A (proposed): `permissions.additionalDirectories` in `pr-session`'s `--settings` JSON | B: `--add-dir` on the `claude` command |
|---|---|---|
| Prompt at start | none, even for an untrusted repo (runs D, G) | the added-folder trust prompt unless the repo was trusted once (runs A, B) |
| What the checkout loads | nothing: file access only (docs) | its `.claude/skills/`, `commands/`, `agents/` and `enabledPlugins` / `extraKnownMarketplaces` (docs). For a `--take-over` of someone else's PR, that is the PR branch's own skills and agents in the author session |
| One-time setup | none beyond trusting `--dir`, as today | trust each repo once per config folder |
| Documented? | the key is; whether flag settings need trust is not, so a later Claude Code could add a prompt (caught by §2) or ignore the entries (caught only by the manual check) | yes, prompt included (v2.1.326+) |
| Owner's run | not yet run logged in with the read block | verified on the issue (no prompt, no read dialog after the one-time trust) |

## Behaviour

### 1. Folders become working directories

- `--checkout DIR` must be an absolute path (starting `/`) to an existing directory; a relative path is refused,
  because the check would run in the caller's folder and `claude` in `--dir`. `checkout: DIR` stays in the first
  message.
- New option `--add-dir DIR`, repeatable, with the same checks. It isn't written into the first message.
- A value with a control character is refused, as for every other value.
- The folders, the checkout first and then the `--add-dir` values in the order given, become
  `permissions.additionalDirectories` in the settings JSON `pr-session` already passes (built with `jq`, which the
  plugin already requires, so a path needs no escaping). With no folder, the JSON is today's, byte for byte.
  (Route B: each becomes `--add-dir DIR` on the `claude` command, before the `--` that precedes the first message.)
- The command printed in manual mode and the launcher in full mode carry the same settings.

### 2. The added-folder trust prompt is a stop

Kept under both routes: under route A it catches a later Claude Code that starts asking.

- The start watch treats the added-folder trust prompt like the start trust prompt: exit 5. It matches
  `Adding a new directory` or `Is this a directory you created or one you trust`.
- The exit-5 lines, literally (`NAME` and `ID` filled in):
  - start prompt (today's line, with a tail): `TRUST PROMPT in window NAME (ID): the owner must answer it there (an
    added-folder prompt can follow)`
  - added folder: `TRUST PROMPT in window NAME (ID): an added folder isn't trusted; the owner must answer it there
    (README "Trust")`
  Both start `TRUST PROMPT in window NAME (ID)`, so existing readers keep working.
- `pr-session` never answers either prompt, and doesn't read the config file to predict one (question 3).

### 3. The orchestrator passes the author's folders

`pr-orchestrator` §8 gains, in its own words: every folder the author will work in must exist before the start and
be passed as an absolute path: the checkout with `--checkout`, and any other folder the workspace's preamble gives
the author with `--add-dir`. The orchestrator creates them first, the way the workspace's preamble says (the plugin
names no layout). A session can't add a working directory after it starts. The start command in §8 shows
`[--add-dir <dir>]`. Exit 5 covers both prompts; the rule stays "tell the owner and never answer it".

### 4. README

The `pr-session` section's usage line and exit codes gain the new option and the added-folder case, and a short
"Trust" paragraph says: the folders are added as file access only (no skills or agents load from them); the start
folder (`--dir`) needs its trust, as today; if an added-folder prompt appears anyway, the owner answers it.
(Route B: the paragraph instead says the checkout's skills, commands and agents load, and that each repo is trusted
once per config folder by starting `claude` in any of its checkouts and accepting the prompt; the trust is keyed on
the main checkout's root, so it covers every worktree.)

## Acceptance criteria

1. WHEN `pr-session --role author … --checkout D` runs with `D` an absolute path to a directory, THEN the started (or
   printed) command's settings JSON has `permissions.additionalDirectories` `["D"]` next to today's keys, and the
   first message still has `checkout: D`. (Route B: the command contains `--add-dir D` before `--`.)
2. WHEN `--checkout` or any `--add-dir` is relative, or names something that isn't a directory, THEN `pr-session`
   exits 1 with a message naming it, and starts nothing.
3. WHEN `--add-dir A --add-dir B` is given with a checkout `C`, THEN the folders are `C, A, B` in that order, and the
   first message has no line for `A` or `B`.
4. WHEN an `--add-dir` value or the checkout contains a control character, THEN `pr-session` exits 1.
5. WHEN a folder's path contains a `"`, a `\` or a space, THEN the settings JSON still parses and holds the path
   unchanged.
6. WHEN the new window shows the added-folder trust prompt within the watch time, THEN `pr-session` exits 5 with the
   added-folder line of Behaviour §2.
7. WHEN the new window shows the start trust prompt, THEN `pr-session` exits 5 with the start-prompt line of §2.
8. WHEN no `--checkout` and no `--add-dir` is given, THEN the settings JSON is today's (intake and orchestrator starts
   are unchanged).
9. WHEN the orchestrator skill's `pr-session` commands are filled in, both with their optional groups left out and
   with every optional group filled in, THEN `pr-session` accepts every one.
10. WHEN an author starts on a linked worktree of a repo whose main clone isn't trusted, with the user's settings
    blocking reads outside the working directories, THEN it comes up with no prompt and reads a file in the checkout
    with no dialog (manual, logged-in check). (Route B: with the main clone trusted once.)
11. The README's `pr-session` usage, exit codes and the "Trust" paragraph, and `pr-orchestrator` §8, describe the
    behaviour above; no other doc of the plugin contradicts it.

## Questions for the owner

Each has a proposed answer; none is decided until the owner agrees on the issue.

1. **How the folders are added.** Proposed: route A, `permissions.additionalDirectories` in the settings JSON
   `pr-session` already passes, plus a repeatable `--add-dir` option for other folders (see "two routes"). It loads
   no skills or agents from a PR branch, needs no setup per repo, and needs no new prompt handling. The trade-off:
   the docs don't say whether flag settings need trust, so a later Claude Code may change it; §2 catches a prompt,
   and the manual check (criterion 10) runs before each release of this plugin that touches `pr-session`. Route B
   (`--add-dir`) is the documented, owner-verified path, at the cost of loading the checkout's skills and agents and
   a one-time trust per repo. Either way the route is fixed by the owner's answer before implementation.
2. **How the author's own per-session folder is covered.** Proposed: the orchestrator creates it before the start,
   as the workspace's preamble describes, and passes it with `--add-dir` (Behaviour §3). The plugin names no
   particular workspace layout. When that folder is a worktree of the start folder's repo, the start trust already
   covers it (run E).
3. **An added-folder prompt.** Proposed: detect it on the screen and exit 5 (Behaviour §2); the orchestrator tells
   the owner, who answers in that window; no automatic answer. Under route A no prompt is expected. Not proposed: a
   pre-check that reads the trust record (`projects["<repo root>"].hasTrustDialogAccepted`, documented) before
   opening the window. It would save a window that only waits, but it ties `pr-session` to the format of
   `.claude.json` and to finding the right config folder (`CLAUDE_CONFIG_DIR` or `~/.claude.json`), and it is only
   useful under route B. If route B is chosen, the owner may want it: say so with the answer.
4. **Which skills change.** Proposed: `pr-orchestrator` §8 only (and the README). `pr-author` is unchanged: the author
   can't add a working directory itself, so it has nothing new to do.
5. **A checkout that doesn't exist yet, or a relative path.** Proposed: refuse (exit 1), since a missing folder starts the
   session without it (runs H, I) and the stop would come back unseen. Behaviour §3 makes "the folder exists at
   the start" the orchestrator's rule.
6. **Version.** Proposed: `pr-workflow` 0.9.0, marked "(breaking)": a `--checkout` that is relative or names no
   directory is now refused.

## Amendment 1 — granted folders are resolved once and contained (proposed 2026-12-03)

Why: in the maintainer's review of the PR, `--checkout` and `--add-dir` are permission grants for an unattended
session, but each folder was only checked as absolute and existing and then granted as given: a link or `..` could
make the folder checked differ from the folder granted, and nothing limited how wide a grant could be. The owner
decided to fix it in this change, under an amendment agreed here.

Changes to Behaviour §1 (everything else in §1–§4 stands):

- Each folder, after the checks of §1 (absolute, existing, no control character), is **resolved once**: links
  and `..` segments are resolved to the physical path, as `cd -P` and `pwd -P` give it. A folder that can't be
  resolved (for example, no permission to enter it) is refused, exit 1.
- The resolved path is what is granted (`permissions.additionalDirectories`), and for the checkout also what the
  first message's `checkout:` line carries, so the author works in the path it was granted.
- The resolved path gets the same value checks as the given one: no control character, valid UTF-8 (a link can
  point to a name the given path didn't have).
- **Too wide** is refused, exit 1, naming the folder, before anything is written: a resolved folder that is `/`,
  the home folder (`$HOME`, resolved; skipped when `HOME` is unset or empty), an ancestor of the home folder, or an
  ancestor of `--dir` (resolved). `--dir` itself and folders inside it or beside it are allowed.
- What stays as before: the check happens once, at start; Claude Code looks the granted path up again later, so a
  folder changed after the start (a link swapped in its parent) isn't covered. Path rules the plugin doesn't know
  (a configured root) are not added.

New acceptance criteria:

12. WHEN `--checkout` or an `--add-dir` names a link to a folder, or a path with `..` segments, THEN the settings
    hold the resolved physical path, and for the checkout the first message's `checkout:` line holds it too.
13. WHEN a folder resolves to `/`, the home folder, an ancestor of the home folder, or an ancestor of the resolved
    `--dir`, THEN `pr-session` exits 1 with a message naming it, and writes nothing.
14. WHEN a folder's resolved path has a control character or isn't valid UTF-8, THEN `pr-session` exits 1.

Plan: `bin/pr-session` gains the resolve-and-contain step after the existing folder checks; the tests compare
against resolved paths (the test's temporary folder is resolved too, since on macOS it sits behind a link) and add
one case per new criterion; the README's `pr-session` paragraph and the "Trust" paragraph say the resolved path is
granted and which folders are too wide; the CHANGELOG 0.9.0 entry says so. Version stays 0.9.0 (unreleased).

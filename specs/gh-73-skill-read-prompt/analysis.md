---
title: "Analysis — pr-workflow: a role session reading its own skill file in the plugin cache can stop at a permission prompt (#73)"
created: 2026-12-09
item: "https://github.com/mnemcik/claude-marketplace/issues/73"
depth: full
change_size: S
verdict: valid
---

# Analysis — a role session stopped by a permission prompt on a read of the plugin's own files

Line references are to `main` at `8da6abf` (`pr-workflow` 0.13.0). Claude Code 2.1.340.

## Question

A role session (here the intake) ran `sed -n '/^## A/,/^## B/p' <config dir>/plugins/cache/mnemcik/pr-workflow/<version>/skills/pr-intake/SKILL.md`. In that set-up the config folder's `plugins` folder is a symlink into another config folder. Claude Code showed a permission dialog that called the read an edit of a "sensitive file", and the session waited at it for about nine hours. A dialog in a role window stops every PR waiting on that session until the owner happens to look at the window.

The issue states this as a fact. So the questions are: which reads stop at a dialog, why, whether the plugin makes sessions do such reads, and what the plugin can change so they don't stop.

## Current state (evidence)

**1. The plugin's role skills send sessions to plugin files they can't load as a skill.**
- One role per session: the orchestrator never loads `pr-intake` or `pr-author` (`skills/pr-orchestrator/SKILL.md:14`; `pr-session`'s settings deny the role agents as subagents, `bin/pr-session:391`).
- Yet `pr-orchestrator` points to sections of the other role skills by name, eight times: `pr-intake` step 2 "Code already on the default branch" (`:21`), "A 'merge it' posted for the owner" (`:28`), "Issues" (`:29`), "Long sessions: compaction first" (`:39`, `:96`), "A silent author" (`:64`), and `pr-author` "Under an orchestrator" (`:60`) and "Long items" (`:92`). It also points to the README for the start command (`:37`).
- `pr-author` points to `pr-intake` "A silent author" (`skills/pr-author/SKILL.md:85`), and `pr-intake` to the README's "Settings" (`skills/pr-intake/SKILL.md:101`).
- A session can read those only from the plugin's folder on disk, which is the plugin cache, outside every working directory `pr-session` grants (the checkout and the `--add-dir` folders, `bin/pr-session:23-24`).
- Nothing tells a session to read its *own* skill file. The version that the status blocks name comes from the "Base directory for this skill" line already in context (`pr-author:66`, `pr-intake:127`, `pr-orchestrator:104`). A long session still re-reads its own rules after a compaction or before a rare step, as the intake in #73 did. The plugin says nothing about how to read any of these files.

**2. What stops at a prompt: probes.** Headless runs (`claude -p`, Haiku, 2026-12-09), started in an empty working folder. A temporary tree held `<cfgB>/plugins → <cfgA>/plugins` (no `.claude` in the name), and `<home>/.claude-B/plugins → <home>/.claude/plugins` (the #73 shape), each with a `…/plugins/cache/m/p/1/skills/s/SKILL.md`, plus a plain file outside. In `-p` an "ask" is reported as a denial, with the same text the dialog shows.

| Call | `default` mode | `auto` mode (the owner's `defaultMode`) |
|---|---|---|
| Read tool, plain file outside | denied ("…requested permissions to read…") | allowed |
| `sed -n` range, plain file outside | denied (outside the working directories) | allowed |
| Read tool / `sed -n`, through `<cfgB>` link (no `.claude`) | both denied | both allowed |
| **`sed -n` range, through `.claude-B` → `.claude` link** | denied: "requested permissions to **edit** …/.claude/…/SKILL.md which is a **sensitive file**. … resolves through a symlink to …, which is outside the allowed working directories" | **denied, same text** (the #73 dialog) |
| Read tool, through the same link | denied | allowed |
| `cat`, `head -3`, `grep -n`, `awk` range, `sed -n … < file`, through the same link | `cat` denied | all allowed |
| `sed -n`, the `.claude` path itself (no link) | denied as an edit of a sensitive file | allowed |
| Read tool / `sed` / `head` on a real installed plugin's `SKILL.md` (`~/.claude/plugins/cache/…`), before and after loading that skill with the Skill tool | all denied; loading the skill grants nothing | (not run) |
| Skill tool, loading that skill | allowed | (not run) |

Two more runs in `auto` mode tried to make the `sed` read through the link pass, and neither did:
- `--add-dir` with the link's target folder, or with the link itself: `sed` still denied as a sensitive-file edit; the Read tool and `cat` were allowed.
- in `default` mode, `--settings` with `Read(//<home>/.claude/plugins/**)`: the Read tool on the real path and `cat` through the link were allowed; the Read tool through the link (the allow rule must match both paths) and `sed` were still denied.

A `PreToolUse` hook given in `--settings` that returns `permissionDecision: "deny"` for that `sed` command made the call fail with the hook's own reason and no sensitive-file check. The next call, the Read tool on the same path, was allowed (`auto` mode).

**3. What the docs say** (read 2026-12-09):
- Reads outside the working and additional directories need approval: "Read-only | File reads, Grep | No, within the [working directory and additional directories]" (https://code.claude.com/docs/en/permissions.md#permission-system).
- `sed` isn't in the read-only Bash set ("`ls`, `cat`, `echo`, `pwd`, `head`, `tail`, `grep`, `find`, `wc`, `which`, `diff`, `stat`, `du`, `cd`, and read-only forms of `git`", "The set is not configurable", https://code.claude.com/docs/en/permissions.md#read-only-commands). `acceptEdits` lists `sed` among the filesystem commands it treats as edits (https://code.claude.com/docs/en/permission-modes.md#auto-approve-file-edits-with-acceptedits-mode). So Claude Code treats `sed` on a path as a possible write.
- `.claude` is a protected directory; writes to it prompt in `default` and go to the classifier in `auto`, and "`permissions.allow` rules in settings files do not pre-approve protected-path writes" (https://code.claude.com/docs/en/permission-modes.md#protected-paths).
- Through a symlink, "the permission check covers two paths: the one Claude requested and the file it resolves to"; an allow rule must match both (https://code.claude.com/docs/en/permissions.md#symlinks).
- No documented allowance lets a session read a loaded skill's base directory, `${CLAUDE_PLUGIN_ROOT}` or the plugin cache (https://code.claude.com/docs/en/skills.md). The probes agree.
- Not documented: why a possible write through a link into `.claude` outside the working directories prompts even in `auto` mode, while the same `sed` on the unlinked path goes to the classifier. The probes show it does, on 2.1.340.

**4. The hook mechanism the plugin already has.** `hooks/hooks.json` runs `pr-guard.sh` as a `PreToolUse` hook on `Bash(gh *)`. It denies once with a reason and never returns "allow" (`hooks/pr-guard.sh:1-4`). A second `PreToolUse` entry for Bash can deny a command before the permission check, as the probe shows.

## Validity

| Check | Answer | Evidence |
|---|---|---|
| Does the problem exist? | Yes. In `auto` mode a read-only `sed` of a plugin file through a config-folder link into `.claude` stops at a dialog that calls it an edit. Adding working directories or allow rules doesn't help. | Current state 2 |
| Do the skills cause such reads? | Partly. They send the orchestrator and the author to other role skills' sections and to the README, which are files only, and they give no way to read them. Re-reading one's own skill isn't asked for, but long sessions do it. | Current state 1 |
| Is it the right problem? | Yes, but narrower than the title. Reading the plugin's files isn't the problem: in `auto` mode the Read tool and `cat`/`head`/`grep`/`awk` pass, even through the link. The trigger is a write-capable command (`sed`) on a path that resolves through a link into a `.claude` folder. In `default` mode every read outside the working directories asks, the Read tool's included. That is Claude Code's normal behaviour, not this plugin's. | Current state 2, 3 |
| Is the dialog's wording ours to fix? | No. "edit of a sensitive file" for `sed -n` is Claude Code's text. | Current state 3 |

## Options

### Recommended — a hook that turns shell reads of the plugin's own files into the Read tool, plus one line per skill and a README note

- **Hook (the structural part):** a second `PreToolUse` entry on Bash in `hooks/hooks.json`, a new script. It denies a Bash command that names a path inside a pr-workflow plugin cache folder (`…/plugins/cache/<marketplace>/pr-workflow/<version>/…`, any version, through the link or not), unless the command only runs one of the plugin's `bin/` commands (`pr-session`, `pr-watch`, `pr-owner-post`). Its reason names the Read tool and the file to read with it. Like `pr-guard.sh`, it never returns "allow" and fails open on any error. A deny goes back to the session as a tool error, so it costs one call and never waits for anyone.
- **Skill text:** one sentence in each role skill, next to the cross-references: read the plugin's files (the other role skills, the README, your own skill) with the Read tool at the base directory's path, never through a shell command. In `default` mode that Read asks too; the sentence doesn't promise otherwise.
- **README:** one note in "Separate domains" (which already sends readers to a second config folder): a plugin cache linked between config folders makes a shell read of the plugin's files stop at a dialog; install the plugin in each config folder, or keep to the Read tool.
- **Why:** the incident was a habit (a `sed` range). A rule in the skill alone fails on the turn it is needed; the hook catches it before the dialog in every role session and subagent that loads the plugin.
- **Cost:** about 40 lines of shell, one `hooks.json` entry, three skill sentences, one README note, tests in `tests/test-hooks.sh` for the hook (deny on `sed`/`cat`/`awk` of a skill path, through a link and not; pass for `bin/pr-session …`, for paths outside the cache, for other plugins' caches). Size S.
- **Version:** 0.14.0. A hook that denies is new behaviour, not a doc fix.
- **Rabbit holes:** parsing shell (redirects, `$(…)`, variables): match the path text only, as `pr-guard.sh` does; a command that hides the path gets past it, and then Claude Code's own check still applies, so nothing is worse than today. Don't try to allow anything.

### Alternative — skill text and README only (runner-up)

The same sentence and note, no hook. Smallest change (S−), no new code. It relies on each session remembering the rule at the moment it reaches for `sed`. #73 is that moment: the session knew the path and chose a shell range read.

### Alternative — `pr-session` grants the plugin folder (allow rule or working directory)

`pr-session` adds the plugin root, resolved, as an additional directory or a `Read(//…/**)` allow rule. The probes show neither clears the `sed` dialog through the link (Current state 2). It would also only cover sessions `pr-session` starts, and an additional directory opens the plugin's files to edits in `auto` mode. Rejected on the evidence.

### Alternative — document "don't link plugin caches" only

It removes the link, so `sed` on the unlinked `.claude` path goes to the classifier in `auto` mode and passes. It does nothing for an owner who keeps the link, and in `default` mode `sed` there is still called a sensitive-file edit. Fine as part of the recommendation, not enough alone.

### Do nothing

The owner keeps answering dialogs when he sees them, and each workspace keeps its own reminder to use the Read tool. The plugin's own cross-references keep sending other users' sessions to the same files.

## Acceptance criteria

1. WHEN a role session runs a Bash command that names a file inside a pr-workflow plugin cache folder (skills, agents, README, hooks, tests), through a linked config folder or not, THEN the hook denies it with a reason that names the Read tool and the path, and no permission dialog appears.
2. WHEN the Bash command only runs one of the plugin's `bin/` commands from the cache, THEN the hook lets it through.
3. WHEN the command names no pr-workflow cache path (another plugin's cache, a repo, the checkout), THEN the hook lets it through.
4. WHEN the hook script fails (no `jq`, bad input), THEN it lets the call through.
5. Each role skill has one sentence on reading the plugin's files with the Read tool; the README's "Separate domains" has the note on linked plugin caches.
6. `pr-workflow` 0.14.0 in the three version places, with a CHANGELOG entry; tests for 1–4 pass in `tests/`.

## Hidden constraints

- The probes ran headless, where an "ask" becomes a denial. That interactive sessions show a dialog for the same call is inferred from the identical message text in #73, not reproduced here.
- The `auto`-mode result through the link is undocumented Claude Code behaviour on 2.1.340. A later release may change it either way; the hook stays harmless if it does.
- A `PreToolUse` deny runs before the permission check (probe, Current state 2). The plugin relies on this already for `pr-guard.sh`.
- Running `bin/` commands from the cache isn't affected: executing a file isn't checked as a write. All of today's role sessions do this.
- Nothing here changes the owner's settings, and the hook adds no "allow".

## Open decisions

| # | Decision | Recommended answer | Status |
|---|---|---|---|
| 1 | Which option | The hook that denies shell reads of pr-workflow's cache files with a Read-tool reason, plus one sentence per role skill and the README note | open |
| 2 | Hook scope: which commands it denies | Any Bash command naming a pr-workflow cache path other than one that runs a `bin/` command (not only `sed`), so one plain rule: plugin files are read with the Read tool | open |
| 3 | Version | `pr-workflow` 0.14.0 (new hook behaviour), not breaking | open |
| 4 | Whether to report the wording upstream (a read-only `sed -n` called an "edit of a sensitive file", and the `auto`-mode prompt through a link) | Yes, as Claude Code feedback by the owner; not part of this change | open |

## Review

(pending)

## Verdict

valid: a read-only `sed` of the plugin's files through a linked config folder stops at a dialog in `auto` mode, which no working directory or allow rule clears. The skills send sessions to those files without saying how to read them. Recommended: a deny hook steering such reads to the Read tool, plus text. Size S.

## Q→A log

(none yet)

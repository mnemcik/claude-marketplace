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

**2. What stops at a prompt: probes.** Nine headless runs (`claude -p`, Haiku, 2026-12-09), started in an empty working folder. A temporary tree held `<cfgB>/plugins → <cfgA>/plugins` (no `.claude` in the name), and `<home>/.claude-B/plugins → <home>/.claude/plugins` (the #73 shape), each with a `…/plugins/cache/m/p/1/skills/s/SKILL.md`, plus a plain file outside. In `-p` an "ask" is reported as a denial, with the same text the dialog shows. Every row but the last two used the temporary tree; the last two used a real installed plugin under `~/.claude` (no link).

| Call | `default` mode | `auto` mode (the owner's `defaultMode`) |
|---|---|---|
| Read tool, plain file outside | denied ("…requested permissions to read…") | allowed |
| `sed -n` range, plain file outside | denied (outside the working directories) | allowed |
| Read tool / `sed -n`, through `<cfgB>` link (no `.claude`) | both denied | both allowed |
| **`sed -n` range, through `.claude-B` → `.claude` link** | denied: "requested permissions to **edit** …/.claude/…/SKILL.md which is a **sensitive file**. … resolves through a symlink to …, which is outside the allowed working directories" | **denied, same text** (the #73 dialog) |
| Read tool, through the same link | denied | allowed |
| `cat`, `head -3`, `grep -n`, `awk` range, `sed -n … < file`, through the same link | `cat` denied | all allowed |
| `sed -n`, the `.claude` path itself (no link) | denied as an edit of a sensitive file | allowed |
| Read tool / `sed` / `head` on a real installed plugin's `SKILL.md` (`~/.claude/plugins/cache/…`), before and after loading that skill with the Skill tool | all denied (`sed` as "may only edit files in the allowed working directories", no sensitive-file text); loading the skill grants nothing | (not run) |
| Skill tool, loading that skill | allowed | (not run) |

Three more runs tried to make the `sed` read through the link pass, and none did:
- two in `auto` mode, `--add-dir` with the link's target folder, or with the link itself: `sed` still denied as a sensitive-file edit; the Read tool and `cat` were allowed.
- one in `default` mode, `--settings` with `Read(//<home>/.claude/plugins/**)`: the Read tool on the real path and `cat` through the link were allowed; the Read tool through the link (the allow rule must match both paths) and `sed` were still denied.

No `Bash(sed …)` allow rule was tried, and no allow rule in `auto` mode; the docs below settle those cases.

A ninth run (`auto`) gave the same hook an `if: "Bash(sed *)"` filter: `cd <work> && sed -n … <link path>` and `X=1 sed -n … <link path>` both reached it and were denied with its reason.

A `PreToolUse` hook given in `--settings` that returns `permissionDecision: "deny"` for that `sed` command made the call fail with the hook's own reason and no sensitive-file check. The next call, the Read tool on the same path, was allowed (`auto` mode).

**3. What the docs say** (read 2026-12-09):
- Reads outside the working and additional directories need approval: "Read-only | File reads, Grep | No, within the [working directory and additional directories]" (https://code.claude.com/docs/en/permissions.md#permission-system).
- `sed` isn't in the read-only Bash set ("`ls`, `cat`, `echo`, `pwd`, `head`, `tail`, `grep`, `find`, `wc`, `which`, `diff`, `stat`, `du`, `cd`, and read-only forms of `git`", "The set is not configurable", https://code.claude.com/docs/en/permissions.md#read-only-commands). `acceptEdits` lists `sed` among the filesystem commands it treats as edits (https://code.claude.com/docs/en/permission-modes.md#auto-approve-file-edits-with-acceptedits-mode). So Claude Code treats `sed` on a path as a possible write.
- `.claude` is a protected directory; writes to it prompt in `default` and go to the classifier in `auto`, and "`permissions.allow` rules in settings files do not pre-approve protected-path writes" (https://code.claude.com/docs/en/permission-modes.md#protected-paths).
- Through a symlink, "the permission check covers two paths: the one Claude requested and the file it resolves to"; an allow rule must match both (https://code.claude.com/docs/en/permissions.md#symlinks).
- No documented allowance lets a session read a loaded skill's base directory, `${CLAUDE_PLUGIN_ROOT}` or the plugin cache (https://code.claude.com/docs/en/skills.md). The probes agree.
- The `auto`-mode dialog through the link is documented: "Writes to protected paths route to the classifier even when an allow rule matches", and "A write that the symlink check resolves to a protected path prompts you when the path Claude requested isn't itself protected" (https://code.claude.com/docs/en/permission-modes.md, "How the classifier evaluates actions", step 1). `<config B>/plugins/…` isn't a protected path; the `.claude/…` file it resolves to is. So no allow rule or working directory can clear it, and the unlinked path goes to the classifier, as the probes show.
- Skills get `${CLAUDE_SKILL_DIR}` substituted in their markdown: "The directory containing the skill's `SKILL.md` file. For plugin skills, this is the skill's subdirectory within the plugin" (https://code.claude.com/docs/en/skills.md, "Available string substitutions"). A skill can therefore name another role skill's file by exact path. An `allowed-tools` grant is no way round the `default`-mode prompt: "in the main conversation, the grant clears when you send a message after the turn that invokes the skill ends" (same page, "Pre-approve tools for a skill").
- Not documented: the dialog's wording, which calls a read-only `sed -n` an "edit".

**4. The hook mechanism the plugin already has.** `hooks/hooks.json` runs `pr-guard.sh` as a `PreToolUse` hook on `Bash(gh *)`. It denies once with a reason and never returns "allow" (`hooks/pr-guard.sh:1-4`). A second `PreToolUse` entry for Bash can deny a command before the permission check, as the probe shows.

## Validity

| Check | Answer | Evidence |
|---|---|---|
| Does the problem exist? | Yes. In `auto` mode a read-only `sed` of a plugin file through a config-folder link into `.claude` stops at a dialog that calls it an edit. By the documented protected-path rule, no working directory or allow rule clears it; the probes agree for the cases they tried. | Current state 2, 3 |
| Do the skills cause such reads? | Partly. They send the orchestrator and the author to other role skills' sections and to the README, which are files only, and they give no way to read them. Re-reading one's own skill isn't asked for, but long sessions do it. | Current state 1 |
| Is it the right problem? | Yes, but narrower than the title. Reading the plugin's files isn't the problem: in `auto` mode the Read tool and `cat`/`head`/`grep`/`awk` pass, even through the link. The trigger is a write-capable command (`sed`) on a path that resolves through a link into a `.claude` folder. In `default` mode every read outside the working directories asks, the Read tool's included. That is Claude Code's normal behaviour, not this plugin's. | Current state 2, 3 |
| Is the dialog's wording ours to fix? | No. "edit of a sensitive file" for `sed -n` is Claude Code's text. | Current state 3 |

## Options

### Recommended — a hook that turns `sed` reads of the plugin's own files into the Read tool, exact paths in the skills, and a README note

- **Hook (the structural part):** a second `PreToolUse` entry on Bash in `hooks/hooks.json` with `if: "Bash(sed *)"`, and a new script.
  - **What it denies:** a subcommand whose first word is `sed` (optionally after `VAR=value` prefixes) and one of whose file arguments names a path containing `/plugins/cache/<any>/pr-workflow/` (any version, through a link or not). The script first removes heredoc bodies (`<<`, `<<-`, quoted or bare delimiter), then splits the rest into shell words: quotes are taken off a word, not deleted, so a quoted path (`"$HOME/…/SKILL.md"`) is still one argument, and only unquoted `;`, `&`, `|`, newlines, `(`, `$(` and backticks end a subcommand. A `$(…)` or backtick inside double quotes stays quoted text (bash would run it; the hook doesn't look there, and Claude Code's own check still applies). So it doesn't rely on the `if` filter: the hooks docs call `if` best-effort and run the hook anyway when Claude Code can't split the command. A **file argument** is a non-option word of that `sed` other than its script: the script is the first non-option word when there is no `-e` or `-f`, and every `-e` value (`--expression=` and an attached `-e…` alike). A `-f <file>` (`--file=`) value is a file argument (`sed` reads it). Option values such as `-l 80` and the rest of the option syntax are the spec's. A path given only as input redirection (`sed … < path`) isn't one; that form passed in the probes. An output redirection target (`> path`) is treated as an argument, so `sed … > <cache path>` is denied; a write into the plugin cache is never intended.
  - **Why `sed` only:** it is the one read command Claude Code checks as a write (Current state 3). `cat`, `head`, `grep` and `awk` passed through the link in `auto` mode, so denying them would only add a failed call.
  - **What passes:** everything else. `sed` inside a message body (a `gh … --body` text that quotes a `sed` command in backticks, a `git commit` heredoc) is part of a quoted word of a `gh` or `git` subcommand, or a removed heredoc body, so never a `sed` subcommand. A `sed` on a repo file followed by `cat <cache path>` passes too: the path isn't that `sed`'s argument. `ls`/`diff` of the cache and running `bin/` commands (`pr-watch`, `pr-session`, `pr-owner-post`, or by full cache path) aren't `sed`.
  - **Every time, not once:** unlike `pr-guard.sh`'s reminder, a retry of the same `sed` would stop at the same dialog, so the hook denies each one. Its reason says to use the Read tool on the same path. It never returns "allow" and fails open on any error. A deny reaches the session as a tool error at once, so the cost is one call; nobody waits.
  - **Where it runs:** every session with the plugin enabled, role sessions, subagents and the owner's own sessions included. In each, the denied call would otherwise have asked.
- **Skill text:** the cross-references (Current state 1) name the file by exact path for the Read tool, `${CLAUDE_SKILL_DIR}/../pr-intake/SKILL.md` and so on, plus one sentence in each role skill: read the plugin's files (the other role skills, the README, your own skill) with the Read tool, never through a shell command. In `default` mode that Read still asks, as every read outside the working directories does (Current state 2); the sentence promises nothing more.
- **README:** one note in "Separate domains" (which already sends readers to a second config folder): with a plugin cache linked between config folders, a `sed` of the plugin's files stops at a dialog in every mode; install the plugin in each config folder, or use the Read tool.
- **Why:** the incident was a habit (a `sed` range). A rule in the skill alone fails on the turn it is needed. The hook catches it before the dialog.
- **Cost:** about 60–80 lines of shell, one `hooks.json` entry, the path edits and three sentences in the skills, one README note, tests in `tests/test-hooks.sh`. Size S.
- **Version:** 0.14.0. A hook that denies is new behaviour, not a doc fix.
- **Rabbit holes:** parsing shell beyond the splitting above (variable expansion, redirects other than `<`, the inside of `$(…)` in quotes). Heredoc removal runs before quotes are read, so a `<<` inside quotes or a `<<<` here-string can be taken as a heredoc start and the rest dropped; the spec may skip those. Mostly this fails open; in rare cases (a quoted heredoc example whose dropped lines hold an odd number of quotes) it wrongly denies, at the cost of one call. A command that hides the path (a variable holding it, `eval`) gets past the hook; Claude Code's own check then applies, so nothing is worse than today. Don't try to allow anything, and don't widen the match to other commands without evidence that they ask.

### Alternative — skill text and README only (runner-up)

The same sentence and note, no hook. Smallest change (S−), no new code. It relies on each session remembering the rule at the moment it reaches for `sed`. #73 is that moment: the session knew the path and chose a shell range read.

### Alternative — the cross-referenced sections in a shared skill loaded with the Skill tool

Move the sections other roles point to (`pr-intake` "A silent author", "Long sessions", "Issues" and the rest) into a non-role skill that any role loads with the Skill tool. The Skill tool passed in `default` mode where every file read asked (Current state 2, run with a real plugin). It would remove most reads in `default` mode too. But it splits the role skills, loads text a session may not need, and still leaves the README and a session's own re-reads. Size M. Worth it only if `default`-mode role sessions are in scope (decision 2).

### Alternative — `pr-session` grants the plugin folder (allow rule, working directory, or `allowed-tools`)

`pr-session` adds the plugin root, resolved, as an additional directory or a `Read(//…/**)` allow rule. The documented protected-path rule says neither clears the `sed` dialog through the link, and the probes agree (Current state 2, 3). An `allowed-tools` grant in the skill clears at the next user message (Current state 3). It would also only cover sessions `pr-session` starts, and an additional directory opens the plugin's files to edits in `auto` mode. Rejected on the evidence.

### Alternative — document "don't link plugin caches" only

It removes the link, so `sed` on the unlinked `.claude` path goes to the classifier in `auto` mode and passes. It does nothing for an owner who keeps the link, and in `default` mode `sed` there is still called a sensitive-file edit. Fine as part of the recommendation, not enough alone.

### Do nothing

The owner keeps answering dialogs when he sees them, and each workspace keeps its own reminder to use the Read tool. The plugin's own cross-references keep sending other users' sessions to the same files.

## Acceptance criteria

1. WHEN a session with the plugin enabled runs a Bash command with a `sed` subcommand (as defined above, also after `cd … &&` or a `VAR=` prefix) whose file argument names a path containing `/plugins/cache/<any>/pr-workflow/`, unquoted, single-quoted or double-quoted, through a linked config folder or not, THEN the hook denies it, every time, with a reason that names the Read tool and the path, and no permission dialog appears.
2. WHEN the command runs one of the plugin's `bin/` commands, or `cat`/`ls`/`diff` on a cache path, THEN the hook lets it through.
3. WHEN `sed` or a cache path appears only inside a quoted word of a non-`sed` subcommand or a heredoc body (a `gh issue comment --body` text that quotes a `sed -n` of a cache path in backticks, a `git commit -F -` heredoc body), or the path belongs to another subcommand (`sed -n 1p README.md; cat <cache path>`), or is only `sed`'s input redirection, THEN the hook lets it through. The tests feed the script directly, without the `if` filter.
4. WHEN `sed`'s file arguments name no pr-workflow cache path (a repo file, another plugin's cache), including when only its script mentions one (`sed -n 's|/plugins/cache/x/pr-workflow/|…|p' README.md`, or the same as an `-e` value), THEN the hook lets it through.
5. WHEN the hook script fails (no `jq`, bad input), THEN it lets the call through.
6. The role skills' cross-references give the Read tool's exact path through `${CLAUDE_SKILL_DIR}`, each role skill has the sentence on reading plugin files with the Read tool, and the README's "Separate domains" has the note on linked plugin caches.
7. `pr-workflow` 0.14.0 in its three version places (plugin manifest, marketplace manifest, CHANGELOG entry); tests for 1–5 pass in `tests/test-hooks.sh`.

## Hidden constraints

- The probes ran headless, where an "ask" becomes a denial. That interactive sessions show a dialog for the same call is inferred from the identical message text in #73, not reproduced here.
- The `auto`-mode dialog through the link is documented behaviour (Current state 3). Which Bash commands Claude Code checks as writes isn't listed beyond `acceptEdits`' list; if a later release adds one that reads, the hook won't catch it.
- A `PreToolUse` deny runs before the permission check (probe, Current state 2). The plugin relies on this already for `pr-guard.sh`.
- Running `bin/` commands from the cache is inferred to be unaffected (executing a file isn't a write), not probed through a link. Most calls are bare `pr-watch` and so on, on `PATH` (README, "pr-watch"); the hook doesn't touch them either way.
- Nothing here changes the owner's settings, and the hook adds no "allow".

## Open decisions

| # | Decision | Recommended answer | Status |
|---|---|---|---|
| 1 | Which option | The hook that denies `sed` on pr-workflow's cache files with a Read-tool reason, plus exact `${CLAUDE_SKILL_DIR}` paths and one sentence per role skill, and the README note | open |
| 2 | Hook scope, and whether `default`-mode role sessions are in scope | a `sed` subcommand with a pr-workflow cache path as a file argument, denied every time; `default` mode out of scope (every read outside the working directories asks there, by design), so no shared-skill restructure | open |
| 3 | Version | `pr-workflow` 0.14.0 (new hook behaviour), not breaking | open |
| 4 | Whether to report the dialog's wording upstream (a read-only `sed -n` called an "edit of a sensitive file") | Yes, as Claude Code feedback by the owner; not part of this change | open |

## Review

**Review 1** — this analysis @ `9141639` · 2026-12-09
- Reviewers: doc-reviewer (builder, claims, missed option, hidden constraints, rules)
- Findings: 0 blocker, 4 should-fix, 3 nit → fixed: the `auto`-mode dialog is documented (quote added, decision 4 narrowed to the wording); the hook's match defined (`sed` at command position on a cache path, denied every time, message bodies pass) with criteria for false positives; `${CLAUDE_SKILL_DIR}` exact paths adopted, a shared skill and `allowed-tools` considered; probe counts and modes corrected, allow-rule coverage attributed to the docs; nits (temporary-tree rows marked, `bin/` claim marked inferred, criterion 7 no longer double-counts). Dropped in validation: none.
- Builder questions: 5, answered in the text (deny every time; match definition; message bodies pass; `/plugins/cache/<any>/pr-workflow/` pattern, plugin data out of scope; `default` mode as decision 2).
- Verified true: probe table against the run outputs; the cited lines; hooks docs on `deny`; 0.14.0 per the repo's SemVer guidance; no private details.
- Not verified: interactive mode (headless probes only).

**Review 2** — this analysis @ `2e7ec41` (delta from `9141639`) · 2026-12-09
- Reviewers: doc-reviewer (delta, regression check)
- Findings: 0 blocker, 1 should-fix, 2 nit → fixed: the match ignores quoted text and heredoc bodies and needs the path as that `sed`'s file argument, criterion 3 tested on the script without the `if` filter (backtick and heredoc bodies); nits: input redirection and another subcommand's path pass; decision 1 aligned. A ninth probe showed `if: "Bash(sed *)"` reaching `cd … && sed` and `VAR= sed`. Dropped in validation: none.
- Builder questions: 2, answered in the text (outside quotes and heredocs; the path must be that `sed`'s argument).
- Verified true: regressions 1–5 resolved; docs quotes match.
- Not verified: whether `${CLAUDE_SKILL_DIR}` is substituted in a plugin skill's body text in practice (documented, not run).

**Review 3** — this analysis @ `1675fbb` (delta from `2e7ec41`) · 2026-12-09
- Reviewers: doc-reviewer (delta, regression check)
- Findings: 0 blocker, 2 should-fix, 3 nit → fixed: quotes taken off words instead of deleting quoted text (a quoted path stays an argument; criterion 1 covers quoted paths); the rabbit-holes bullet no longer points to `pr-guard.sh`'s quote-blind match; nits: heredocs removed before quotes, decision 2 wording, cost 60–80 lines. Dropped in validation: none.
- Builder questions: 2, answered in the text (a quoted file argument counts; `$(…)`/backticks inside double quotes stay quoted text, an accepted false negative).
- Verified true: regressions 1–3 of round 2 resolved; run i reading; no private details.

**Review 4** — this analysis @ `cfafd6c` (delta from `1675fbb`) · 2026-12-09
- Reviewers: doc-reviewer (delta, regression check)
- Findings: 0 blocker, 2 should-fix, 1 nit → fixed: criterion 3 limited to quoted words of non-`sed` subcommands; "file argument" defined (the script and `-e` values aren't, `-f` values are; criterion 4 tests a script that mentions a cache path); nit: the quote-blind heredoc removal named under rabbit holes. Dropped in validation: none.
- Builder questions: 2, answered in the text (the script isn't a file argument; `> path` counts, harmless).
- Verified true: round 3 regressions resolved; no private details.

**Review 5** — this analysis @ `e0f5ce9` (delta from `cfafd6c`) · 2026-12-09
- Reviewers: doc-reviewer (delta, regression check)
- Findings: 0 blocker, 0 should-fix, 3 nit → fixed (text only, not re-reviewed): option words aren't file arguments, `--expression=`/`--file=` as `-e`/`-f`; output-redirect wording; the heredoc case can wrongly deny in rare cases. **Clean.**
- Builder questions: none left.
- Verified true: round 4 regressions resolved; consistency of criteria, definition and decisions; no private details.
- Not verified: interactive mode (headless probes only); `${CLAUDE_SKILL_DIR}` in a plugin skill's body in practice.

## Verdict

valid (five review rounds, the last clean): a read-only `sed` of the plugin's files through a linked config folder stops at a dialog in `auto` mode. Claude Code documents this for writes resolving to a protected path, so no working directory or allow rule clears it. The skills send sessions to those files without saying how to read them. Recommended: a hook that denies such `sed` calls with a pointer to the Read tool, plus exact paths in the skills and a README note. Size S.

## Q→A log

(none yet)

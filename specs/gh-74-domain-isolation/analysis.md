---
title: "Analysis — pr-workflow: separate batches for unrelated domains on one machine"
created: 2026-12-07
item: "https://github.com/mnemcik/claude-marketplace/issues/74"
depth: full
change_size: M
verdict: proceed
---

# Analysis — pr-workflow: separate batches for unrelated domains on one machine

## Question

An owner who maintains repos in unrelated domains wants to run the PR flow for each domain as its own batch: an orchestrator, an intake and authors that see only that domain's repos, questions and authorisations. Today every role session started under one Claude Code config folder works on one repo set, with one set of standing authorisations. A second domain either joins the first one's flow or needs a whole second config folder. This affects anyone using `pr-workflow` for more than one group of repos.

It is a "how" item: the gap is stated as a fact (#74), and the question is what causes it and how to close it.

## Current state (evidence)

All `file:line` references are to `origin/main` at `4389edb` (pr-workflow 0.12.0).

**1. The domain is defined by plugin options, which Claude Code documents as user or managed settings only.**
- The repo lists and authorisations are `userConfig` options: `author_repos`, `intake_repos`, `gate_status`, `standing_merge`, `standing_triage`, `bot_logins`, `tracker_repo` (`plugins/pr-workflow/.claude-plugin/plugin.json`; `plugins/pr-workflow/README.md:84-98`). The README says they carry permissions, and agents are told never to change them (`README.md:98`).
- The values are stored under `pluginConfigs`, whose scope is "User or managed". "Claude Code ignores project and local entries because it substitutes these values into plugin hook, MCP, and LSP configurations, and a cloned repository must not be able to supply them." (https://code.claude.com/docs/en/settings-reference.md#pluginconfigs, read 2026-12-07.) The page doesn't mention the `--settings` flag for this key. For another "User or managed" key, `prependPlugins`, it says explicitly that the key is ignored "in a `--settings` file".
- Option types are `string`, `number`, `boolean`, `directory` or `file`, and string arrays with `multiple` (https://code.claude.com/docs/en/plugins/manifest-reference.md#user-configuration, read 2026-12-07).
- The values reach the plugin in two ways:
  - substituted into skill and agent text as `${user_config.KEY}`;
  - exported to hook processes as `CLAUDE_PLUGIN_OPTION_<KEY>`.

  The plugin's path variables "aren't present in the environment of commands Claude runs through the Bash tool"; the docs don't say whether the option variables are (same page). So the plugin's `bin/` commands get values only as arguments that the skill text passes them.

**2. `--settings` does carry option values today (tested, undocumented).** On Claude Code 2.1.337 (2026-12-07), three headless runs (`claude -p`, Haiku) with the plugin installed and user-scope values set:
- with `--settings '{"pluginConfigs":{"pr-workflow@mnemcik":{"options":{"tracker_repo":"probe/from-settings-flag"}}}}'`, the loaded `pr-orchestrator` skill read "One open issue per batch in `probe/from-settings-flag` (if empty, the first repo in <the user-scope `intake_repos`>)". So the flag's value won for that key, and the other keys kept their user-scope values (merged per key);
- with `--settings` setting `intake_repos` and `author_repos` to `octocat/Hello-World`, the reminder hook (`hooks/pr-guard.sh`) let `gh issue list -R mnemcik/claude-marketplace` through and stopped `gh issue list -R octocat/Hello-World`;
- the control run without `--settings` did the reverse;
- with `--settings` setting `standing_merge` to `false` and `intake_repos` to `""` while the user-scope values were `true` and four repos, the loaded `pr-intake` skill read "`standing_merge` is `false`" and "… on issues and on PRs this session didn't open, in ``." So empty and false values in the flag override set user values too.

A fourth run showed that a variable set in the environment of the `claude` process (`PR_WORKFLOW_PROFILE=probe-a`) is visible to the Bash-tool commands of that session (`printenv` printed `probe-a`).

So both the skill-text substitution and the hook's `CLAUDE_PLUGIN_OPTION_*` take the flag's values. Because the docs don't describe this, it could change in a later release. `pr-session` already passes a `--settings` JSON on every start it makes (`bin/pr-session:176`). The owner's start command for the orchestrator does the same (README, "The orchestrator").

**3. Every role reads the whole repo set.**
- The orchestrator does three things across all of `intake_repos`:
  - sweeps `needs-owner` there and in the tracker repo (`skills/pr-orchestrator/SKILL.md:15`);
  - lists `triage-applied` issues (`:25`);
  - keeps its tracker in `tracker_repo` or the first intake repo (`:43`).
- The intake:
  - applies to all of `intake_repos` (`skills/pr-intake/SKILL.md:8`) and watches all of them with one `pr-watch` call (`:130`, `:134`);
  - uses one `standing_triage` (`:46`), one `gate_status` (`:73`), one `standing_merge` (`:98`) and one `bot_logins` (`:117`).
- The author rules apply in all of `author_repos` (`skills/pr-author/SKILL.md:10`, `:24`) and use `bot_logins` (`:21`).
- The reminder hook decides author or intake from the two option variables (`hooks/pr-guard.sh:89-90`).

**4. The names that identify a run's sessions and files aren't qualified by run.**
- The orchestrator takes a window named `intake` in the owner's tmux session as proof that an intake runs (`skills/pr-orchestrator/SKILL.md:35`). It starts the intake as `--window intake` (`:80`) and is itself named `orchestrator` (README, "The orchestrator").
- Signals go to the orchestrator's session name (`skills/pr-intake/SKILL.md`, "Under an orchestrator"; `skills/pr-orchestrator/SKILL.md`, "Starting sessions"). The sources don't say how messaging resolves two sessions with the same name.
- `pr-session` writes each session's first message to `<state>/prompts/<window>.md`, and in full mode a launcher to `<window>.sh` (`bin/pr-session:162`, `:187`).
  - `<state>` defaults to `${XDG_STATE_HOME:-$HOME/.local/state}/pr-workflow/sessions` (`:40`), one folder for every config folder and tmux session on the machine.
  - The prompt file is written (`:162-174`) before the duplicate-window check (`:183-185`), so even a refused start overwrites it.
  - In manual mode (no `$TMUX`, or `--print`) the printed command reads that file later (`:178-181`), so a later start with the same window name changes what an earlier printed command will start. This is #33.
- `pr-watch` keys its lock and snapshots by the repo set (`bin/pr-watch:50`), so two different repo sets don't collide there.
- The workspace preamble is read from the `--dir` folder (`bin/pr-session:164`), so it already differs by workspace.

**5. Today's way round it is a second config folder.**
- Starting a domain's sessions with `CLAUDE_CONFIG_DIR` pointing to another folder gives them their own user settings, so their own option values.
- Each such folder needs its own login, its own plugin install and updates, and its own permissions and other settings.
- #73 reports a config folder whose plugin cache resolves through a symlink into another one. With that set-up, a role session can stop at a permission prompt when it reads its own skill file.
- `pr-session`'s prompt files are shared between config folders either way, because they live under `XDG_STATE_HOME` (point 4).
- The plugin README describes none of this.

**6. The planned long-term home.**
- #8 (filed 2026-11-18) records that plugin options are per machine and not per workspace, as one reason for moving the whole flow into a cg extension. It says the plugin "keeps running unchanged until the extension can do everything it does".
- Since then the plugin has shipped 0.3.0 to 0.12.0, including a new role and new options (`CHANGELOG.md`, pr-workflow section: orchestrator 0.7.0, standing triage 0.10.0).
- The extension, mnemcik/cg-extensions#45, is open, and cg-extensions `origin/main` has no `pr-workflow` folder (checked 2026-12-07).

**7. A related precedent.** The cg extension `gh-account-resolver` (mnemcik/cg-extensions) routes each `gh` call to an account picked from a map file in the workspace. So GitHub identity per domain is already solvable in cg workspaces without this plugin.

**Current / expected / unchanged:**
- **Current:** one repo set and one set of authorisations per config folder. Role window names and prompt files are global on the machine.
- **Expected:** an owner can run two batches for two domains at the same time on one machine, each seeing only its own repos and using its own authorisations, without a second login or plugin install.
- **Unchanged:**
  - a single-domain set-up configured as today gets the same settings, window names, intake detection and hook decisions as in 0.12.0 (only `pr-session`'s prompt file names change, for #33);
  - values that carry permissions still can't come from a repo the owner merely cloned or a file a session writes.

**Recon checked:**
- this repo's `pr-workflow` skills, `bin/` commands, hook, tests, README and CHANGELOG;
- the specs `specs/pr-orchestrator/` and `specs/gh-68-author-context/`: nothing on several batches, beyond "more than one open tracker is a question to the owner";
- issues here: #8, #33, #73;
- mnemcik/cg-extensions: #45 (open, no code) and `gh-account-resolver` (an identity map per workspace);
- consigliere `docs/extensions.md`: an extension's installed state and commit are recorded per workspace in `.cg.json`, but nothing found on per-workspace option values;
- Claude Code docs: settings reference (`pluginConfigs`, `prependPlugins`, `enabledPlugins`), plugin manifest reference (`userConfig`, environment variables), plugin components, plugin loading;
- Claude Code's behaviour with `--settings`, tested (point 2);
- external tools: none, since the gap is in this plugin's own configuration model.

**Couldn't verify:**
- whether Claude Code will keep honouring `pluginConfigs` in `--settings` (undocumented, see point 2);
- how cross-session messaging resolves two sessions with the same name.

## Validity

| Question | Answer | Evidence |
|---|---|---|
| Does the problem exist? | Yes. One option set per config folder, and every role reads all of it. | Current state 1, 3 |
| Is the expected behaviour right? | Yes. Separate batches with separate authorisations follow from the plugin's own rule that the settings carry permissions. | README:98 |
| Is it still current? | Yes, at 0.12.0. #33 covers one part (prompt files). #8 and cg-extensions#45 plan a per-workspace configuration but have no code. | Current state 4, 6 |
| Is it the right problem? | Yes, with two causes. (a) The configuration is bound to the install, not to a run. (b) The run's names (windows, prompt files, intake detection, signal targets) aren't qualified. Fixing (a) alone leaves the name collisions; fixing (b) alone still needs a config folder per domain. | Current state 1, 4 |

**Verdict:** valid.

## Options

### Recommended — A: per-run profiles carried in the `--settings` JSON, with names qualified by profile and a start-time check

- **What:**
  - **Profiles.** One JSON file per domain in a user-owned folder outside any repo, `${XDG_CONFIG_HOME:-$HOME/.config}/pr-workflow/profiles/<name>.json`. Each holds the seven option values the plugin takes today.
  - **New option.** `profile` (string, default empty) names the run.
  - **Starting a run.** `pr-session --profile <name>` reads that file and adds `pluginConfigs` for the plugin to the `--settings` JSON it already passes.
    - That block always holds **all seven** values plus `profile: <name>`. A profile that lacks any of the seven is refused: the flag merges per key, so a missing key would fall back to the user-scope value (Current state 2).
    - The launcher (an `export` before its `exec`), and in manual mode the printed command, also sets `PR_WORKFLOW_PROFILE=<name>` for that session's process only, never with `tmux set-environment`. That keeps the owner's own panes unprofiled.
    - The plugin ID for the `pluginConfigs` key is derived from the path `pr-session` runs from (`…/<marketplace>/pr-workflow/<version>/bin`), or given with `--plugin-id` (tests, a checkout). If neither gives one, `pr-session` refuses.
    - `pr-session` adds no prefix itself. With `--profile <name>`, it refuses a `--window` or an `--orchestrator` that doesn't start with `<name>-`, so the caller always passes the full qualified names.
  - **The owner's start.** The owner starts a domain's orchestrator inside tmux with `pr-session --role orchestrator --profile <name> --window <name>-orchestrator --orchestrator <name>-orchestrator --dir <workspace>`; the README gives the command. An `orchestrator:` line that names the session itself marks a first start, not a successor. The skill's cold start (`skills/pr-orchestrator/SKILL.md:31-33`) is changed to accept that and the qualified name.
  - **Guards in `pr-session`.**
    - Called from a session whose environment has `PR_WORKFLOW_PROFILE`, it refuses any other `--profile` **and a missing one**. So a session can't move a child to another domain or start it on the user-scope values.
    - It refuses a profile whose resolved tracker repo (its `tracker_repo`, or else its first intake repo) is empty, since its orchestrator would have no tracker. An author-only profile (no intake repos, a `tracker_repo`) is allowed, as empty `intake_repos` are in 0.12.0 (`skills/pr-intake/SKILL.md:8`).
    - When the profiles folder holds any profile, every start checks the run's values against every **other** source, leaving its own out:
      - a profiled run checks against the other profiles and the user-scope values (read from `${CLAUDE_CONFIG_DIR:-$HOME/.claude}/settings.json`);
      - an unprofiled run checks the user-scope values against the profiles only.

      It refuses when the run's `intake_repos` overlap another source's (non-empty sets only), so two intakes never gate and merge the same repo under different rules (`pr-watch` locks by exact repo set, `bin/pr-watch:50`). It also refuses when the run's resolved tracker repo is another source's (an empty one is skipped), since two open `PR flow batch:` trackers in one repo are a question to the owner (`skills/pr-orchestrator/SKILL.md:43`). The refusal names the conflicting profile (or "user settings") and repo.
    - Managed-settings values for `pluginConfigs` are out of scope: the check reads only the user settings file, and the README says so.
  - **Inside the run.** The skills keep reading `${user_config.*}`, which now carries the run's values (Current state 2). The hook needs no change. The orchestrator passes `--profile ${user_config.profile}` to every `pr-session` call: intake, authors and its successor.
  - **Qualified names, only when `profile` is set:**
    - windows `<profile>-orchestrator` and `<profile>-intake`, and authors `<profile>-<window>`;
    - intake detection and signal targets use those names.
  - **Start-time check.** `pr-session` writes `profile: <name>` into the first message, among the lines it writes after the preamble. Each role skill then compares the **last** `profile:` line with `${user_config.profile}` and with `PR_WORKFLOW_PROFILE` (via `printenv`), and stops on any mismatch, or when some of the three are set and others aren't. So a Claude Code release that stops honouring `pluginConfigs` in `--settings` makes runs stop, never run on the default values. A preamble that writes its own `profile:` line can at most cause a stop: the values come only from the settings.
  - **#33 fix in the same change.** Each start gets its own prompt and launcher file (`mktemp` under `<state>/prompts/`), written only after the duplicate-window check, in full and manual mode.
  - **Settings rule.** The profiles folder joins the settings that agents never change (README "Settings", and each skill's settings rule). The settings JSON `pr-session` builds also denies `Edit` and `Write` on the profiles folder and on `pr-session`'s state folder.
- **Trade-off:**
  - Small, and it keeps Claude Code's own option mechanism, so skills, hook and tests stay as they are.
  - It relies on undocumented behaviour, guarded by the start-time check.
  - The profiles are files the owner edits by hand, outside the `/config` dialog.
- **Wrong choice when:**
  - the owner won't rely on undocumented Claude Code behaviour even with a stop-on-mismatch guard; then D;
  - the owner wants each domain under its own login anyway (another account or plan), which needs separate config folders regardless (B).
- **Rabbit holes:**
  - letting a workspace or repo file choose or supply the profile (Hidden constraints);
  - a profile schema beyond today's seven values plus `profile` (identity, model, preamble path): keep to those;
  - finding the plugin's own ID for the `pluginConfigs` key when it is installed under another marketplace name: derive it from the path `pr-session` runs from, or take it as an argument;
  - migrating running sessions: they keep their version until restarted, as with every release.

### Alternative — B: a config folder per domain, documented, plus #33's fix (runner-up)

- **What:**
  - A README section "Separate domains":
    - each domain's sessions start with their own `CLAUDE_CONFIG_DIR`, with the plugin installed and configured there;
    - each domain has its own tmux session;
    - plugin caches aren't symlinked between folders (#73);
    - for a separate GitHub account, use `GH_CONFIG_DIR` or `gh-account-resolver`.
  - `pr-session` gets the same per-start prompt files as A.
  - No configuration change.
- **Trade-off:**
  - Fully documented behaviour only.
  - Each domain costs a login, a plugin install kept updated by hand, and a copy of every other setting; the folders drift apart over time.
  - It still needs qualified window names (or separate tmux sessions) and separate orchestrator names for messaging.
- **Wrong choice when:** there are more than two domains, or domains come and go.
- **Rabbit holes:** sharing the plugin cache between config folders to save updates, which brings back #73.
- **Wins instead if:**
  - the owner won't rely on undocumented behaviour and doesn't want D's size;
  - the owner already runs one config folder per domain, for example with a separate login per domain.

### Alternative — C: wait for the cg extension (#45)

- **What:** no plugin change. The extension's per-workspace configuration covers this when the extension replaces the plugin (#8).
- **Trade-off:** no work now, but nothing isolates domains until then except B's undocumented way.
- **Wrong choice when:** the extension is months away, as its open state with no code suggests (Current state 6).
- **Rabbit holes:** the same trust question as A, for configuration kept in a workspace's git, which #45 doesn't settle.
- **Wins instead if:** the extension is planned within weeks and the owner holds to #8's "keeps running unchanged".

### Alternative — D: profiles read by a plugin command, no reliance on `--settings`

- **What:** as A, but the skills stop using `${user_config.*}` for the seven values.
  - A new `bin/pr-config` prints the run's values from the profile file, and the skills read them at start and after a compaction.
  - The hook reads the profile file itself.
  - The profile name reaches child sessions through the launcher, which exports it, since `tmux new-window` doesn't pass the caller's environment.
- **Trade-off:**
  - Documented behaviour only.
  - About twice A's size: every skill's settings references change, `tests/test-skill-text.sh` (which checks `${user_config.standing_triage}`, `:39`) changes, and there's a new failure mode when the profile can't be read.
- **Wrong choice when:** Claude Code keeps honouring `--settings`, so A gets the same result for less.
- **Wins instead if:** Claude Code stops honouring `pluginConfigs` in `--settings`, or the owner wants no reliance on undocumented behaviour.

"Do nothing" in the sense of one orchestrator over a union of all domains' repos isn't credible. Standing merge and triage would be one setting for all domains, and every domain's questions and PRs would reach one owner prompt.

## Acceptance criteria

For A. Each is checkable with the plugin's shell tests (stubbed `claude`, `gh` and `tmux`, as `tests/test-pr-session.sh` and `tests/test-hooks.sh` do), or with the stated manual check:

- WHEN profiles `a` and `b` exist with different values for all seven options, and `pr-session --profile a` starts a session, THEN the `--settings` JSON it passes holds `pluginConfigs` for the plugin with exactly `a`'s seven values and `profile: a`, and the launcher sets `PR_WORKFLOW_PROFILE=a`.
- WHEN the owner runs `pr-session --role orchestrator --profile a --window a-orchestrator --orchestrator a-orchestrator`, THEN the orchestrator starts at once as a first start (it doesn't wait for a predecessor's `DONE`).
- WHEN profile `a` lacks one of the seven keys or resolves to an empty tracker repo, or its `intake_repos` overlap profile `b`'s or the user-scope `intake_repos`, or its resolved tracker repo is `b`'s or the user-scope one, or its `--window` or `--orchestrator` doesn't start with `a-`, THEN `pr-session --profile a` exits non-zero with a fixed message (naming the conflicting source and repo where there is one) and starts or prints nothing.
- WHEN a profile exists and an unprofiled start's user-scope `intake_repos` or resolved tracker repo overlap that profile's, THEN `pr-session` without `--profile` refuses in the same way, naming the profile and repo. WHEN they don't overlap, THEN it starts as in 0.12.0 (its own user-scope values are never compared with themselves).
- WHEN profile `a` has empty `intake_repos` and a `tracker_repo`, THEN `pr-session --profile a` starts normally (an author-only domain).
- WHEN `pr-session --profile b`, or `pr-session` with no `--profile`, is called from a session whose `PR_WORKFLOW_PROFILE` is `a`, THEN it exits non-zero and starts nothing.
- WHEN `pr-session --profile a` runs in manual mode, THEN the printed command sets `PR_WORKFLOW_PROFILE=a`, and a session started from it passes the start-time check.
- WHEN an orchestrator runs with profile `a` (manual check on a real run), THEN its `needs-owner` sweep, `triage-applied` listing and tracker lookup touch only `a`'s repos and `a`'s `tracker_repo`.
- WHEN that orchestrator starts an intake, authors or its successor, THEN each `pr-session` call carries `--profile a`, and the windows are `a-intake`, `a-<window>` and `a-orchestrator-<n>`.
- WHEN an intake runs with profile `a` (manual check), THEN it watches and triages only `a`'s repos and uses `a`'s `gate_status`, `standing_merge`, `standing_triage` and `bot_logins`.
- WHEN an author runs with profile `a`, THEN the author rules apply only in `a`'s `author_repos`.
- WHEN orchestrators with profiles `a` and `b` run in the same tmux session, THEN each finds only its own intake, neither start fails on the other's window names, and each session's signals name only its own orchestrator.
- WHEN a session of profile `a` runs a `gh` command with `-R` on a repo only `b` lists, THEN the reminder hook treats it as an unconfigured repo (repeat of the probe in Current state 2, as a test with a stubbed hook input).
- WHEN the last `profile:` line of the first message, `${user_config.profile}` and `PR_WORKFLOW_PROFILE` don't all agree (simulated by starting without the `pluginConfigs` block, or with a preamble that adds a `profile:` line above `pr-session`'s), THEN the role session stops before any GitHub call and says why.
- WHEN the profile file is missing, unreadable or not valid JSON, or names a key the plugin doesn't have, THEN `pr-session` exits non-zero with a fixed message and starts or prints nothing.
- WHEN `pr-session` runs twice with the same window name, in full mode in two tmux sessions, in manual mode, or as a refused duplicate, THEN each start has its own prompt file, and an earlier printed command still starts its own session's message (closes #33).
- WHEN a workspace preamble, a project or local `.claude/settings*.json`, or a repo file names a profile or option values, THEN none of them changes the values a session runs with.
- WHEN no `--profile` is given and no profile exists, THEN the settings JSON, window names, intake detection and hook decisions are the same as in 0.12.0. `tests/test-hooks.sh` and `tests/test-skill-text.sh` pass unchanged. `tests/test-pr-session.sh` changes only where it reads a prompt or launcher file by its fixed `prompts/<window>.*` name, for #33.

**Change size:** M: one milestone, one review can cover it.
- `pr-session` (`--profile`, per-start files), one new option, small skill-text edits (qualified names, passing `--profile`, the start-time check), README, tests;
- the repo's version rules: the plugin's `plugin.json`, `marketplace.json` and `CHANGELOG.md` in one commit (`CLAUDE.md`, "Versioning");
- a minor bump (0.13.0), not breaking, since nothing changes without `--profile`.

No triage estimate yet.

## Hidden constraints

- **Security, the main one.** The values carry permissions (`standing_merge`, `standing_triage`, which repos the intake gates and merges). Claude Code keeps option values out of project scope so that a cloned repository can't supply them. A holds the same line:
  - values come only from a file in the owner's own config folder, and the owner picks the profile when starting the orchestrator;
  - no workspace or repo file selects or supplies a profile;
  - children get the same profile only: the orchestrator passes it on, and `pr-session` refuses another one from a profiled session;
  - the start-time check makes a mismatch stop the run, never switch it.

  What it doesn't stop:
  - a session's Bash can still unset the variable (`env -u PR_WORKFLOW_PROFILE pr-session …`), or write the profiles folder or a launcher in the state folder. The `Edit`/`Write` deny and the settings rule cover the file tools, not a shell redirect. Whether Claude Code guards its own settings files more strongly isn't checked here (#73 shows it calling a path in its config folder a "sensitive file"); the profiles folder gets only the deny rules and the settings rule;
  - the launcher and the printed manual command carry the profile's values in plain text, in a folder only the owner's account can read.
- **Undocumented behaviour.** If a Claude Code release stops reading `pluginConfigs` from `--settings`, every profiled run stops at its start-time check, and the owner moves to D or B. Unprofiled runs are unaffected.
  - The check reads the skill-text path only. A release that kept substitution but dropped the hook's `CLAUDE_PLUGIN_OPTION_*` from the flag would pass it, and the hook would remind on the user-scope repos.
  - The hook is a reminder, not a gate (`README.md:14`), so the cost is a missed or an extra reminder, not a wrong merge. Asking for the behaviour to be documented (Claude Code feedback) would lower this risk.
- **Reversibility:** additive. Without `--profile` nothing changes, so the release can be reverted alone.
- **Failure mid-operation:** a session's values are fixed at its start. Editing a profile mid-run affects only sessions started afterwards, so a batch can run on mixed values. The README should say that a profile is changed between runs.
- **Data:** the profiles hold repo names and flags, no secrets. Tokens stay with `gh`.
- **Dependencies:** `jq`, which `pr-session` already requires.
- **Operations:**
  - the successor orchestrator, the intake's rotation fallback and compaction all keep the profile, because it is in each session's settings, not in its context;
  - running sessions keep their version until restarted;
  - an owner with one domain does nothing;
  - writing a profile whose repos are still in the user scope makes the running unprofiled batch's next start (an intake, author or successor) refuse. That fails safe. The README gives one order: wait until no unprofiled batch runs, then move the repos out of the user scope and write the profile. Editing the user-scope repo lists while a batch runs is not a supported path. It splits the batch, since its next children start on the new set while the running intake may keep the old one (the sources don't say whether a settings reload re-substitutes a loaded skill). That is already true in 0.12.0 and unchanged here.
- **Who else is affected:**
  - other users of the plugin: no change without `--profile`;
  - the cg extension (#45), which should keep the same trust rule for its per-workspace configuration;
  - #8's "keeps running unchanged", which A goes against as worded (Current state 6).

## Open decisions

| # | Decision | Recommended answer | Status |
|---|---|---|---|
| 1 | Which option to take | A: per-run profiles in the `--settings` JSON, qualified names, start-time check, #33's fix included | agreed 2026-12-08 |
| 2 | Whether to rely on Claude Code honouring `pluginConfigs` in `--settings`, which is tested but undocumented | Yes, guarded by the start-time check; also send Claude Code feedback asking for it to be documented | agreed 2026-12-08 |
| 3 | Where a run's profile is chosen | Only at a start the owner runs (`pr-session --profile`), then passed on by the orchestrator; never by a workspace or repo file | agreed 2026-12-08 |
| 4 | Whether this change closes #33 | Yes, per-start prompt files in the same PR | agreed 2026-12-08 |
| 5 | Whether a profile also carries the GitHub account | No. Keep to the seven values plus `profile`; identity per domain stays with `GH_CONFIG_DIR` or `gh-account-resolver`, named in the README | agreed 2026-12-08 |
| 6 | #8 says the plugin "keeps running unchanged" until the extension is at parity, but it has gained features since | Treat that line as superseded by practice, and say so on #8, so #45 takes over A's shape and trust rule | agreed 2026-12-08 |

## Review

**Review 1** — `specs/gh-74-domain-isolation/analysis.md` @ content hash `dd27c9c` (uncommitted; sources pinned at `4389edb`) · 2026-12-07
- Reviewers: doc-reviewer (builder check, claim check, missed option, hidden constraints, governing rules, acceptance criteria)
- Tests: not applicable (file target); security lens: not applicable to a file target
- Findings: 1 blocker, 9 should-fix, 1 nit → fixed: #33 not closed in manual mode or on a refused start (per-start files, after the duplicate check); M1 depended on M2 (one milestone now); no path for the profile to reach child sessions (now in the `--settings` JSON and the session's settings); unchanged-tests claim contradicted the design (skills keep `${user_config.*}` under A; D names the test change); `bin/` and Bash-tool assumptions untagged (D only, stated); the prompt-file and `CLAUDE_PLUGIN_DATA` claim (corrected); missed option `--settings` carrying `pluginConfigs` (tested: it does, on 2.1.337; now the recommendation); profiles as an unguarded authorisation store (settings rule, criterion); #8's "keeps running unchanged" not faced (Current state 6, decision 6); criteria gaps (`standing_triage`, author rules, successor, tracker, signals added); size missed the repo's version rules (added); C had no "wins instead if" (added). Owner's: none. Rejected: none. Dropped in validation: none.
- Builder questions: 5 answered by the redesign (`--settings` test; how the profile travels; what qualifies names; whether skills keep `${user_config.*}`; orchestrator names unique per profile), 0 minor, 0 owner's
- Verified true: `pluginConfigs` scope and the cloned-repo reason; option types; substitution into skills and hooks; `CLAUDE_PLUGIN_DATA` path; the seven options; the skill, hook, `pr-session` and `pr-watch` citations; README:98; cg-extensions has no `pr-workflow` folder
- Not verified: hooks and Bash-tool commands inheriting the `claude` process's environment; `CLAUDE_PLUGIN_DATA` under `CLAUDE_CONFIG_DIR`; how messaging resolves two sessions with the same name; the 0.12.0 date (since checked in `CHANGELOG.md`)

**Review 2** — same path @ content hash `02788ea` (uncommitted; delta of a near-full rewrite, read whole) · 2026-12-07
- Reviewers: doc-reviewer (same lenses)
- Tests: not applicable (file target); security lens: not applicable to a file target
- Findings: 0 blocker, 6 should-fix, 2 nit → fixed:
  - the owner's profiled start would be a successor or a usage error (named start command, self-naming `orchestrator:` line, cold-start change, criterion);
  - "test suites pass unchanged" false again because of #33 (unchanged limited; `test-pr-session.sh` lines named);
  - a profile missing a key inherits the user-scope value (all seven required; probe added: empty and `false` override);
  - trust boundary overstated (children only on the same profile, `pr-session` refuses another; `Edit`/`Write` deny; residual Bash and launcher exposure stated);
  - overlapping repo sets (refused; criterion);
  - the start-time check covers the skill text only (`PR_WORKFLOW_PROFILE` added to the check; hook residual stated, reminder-only);
  - nits: usage limits are per login, not per config folder (reworded); read the last `profile:` line (done).

  Owner's: none. Rejected: none. Dropped in validation: none.
- Builder questions: 5 answered (owner's start; all seven keys and empty or false values, probed; overlapping sets refused; plugin ID derived from `pr-session`'s path, my call; another profile from a session refused), 0 owner's
- Verified true: the probe outputs and what they show (per key from `out3`; hook from `hook2`); docs quotes; citations; CHANGELOG; CLAUDE.md versioning; round-1 findings 1–3, 5–7, 9–12 resolved
- Not verified: cross-session messaging with two equal names; whether Claude Code guards its own settings files more than other files

**Review 3** — same path @ content hash `cb4f975` (uncommitted; delta) · 2026-12-07
- Reviewers: doc-reviewer (same lenses)
- Tests: not applicable (file target); security lens: not applicable to a file target
- Findings: 0 blocker, 4 should-fix, 0 nit → fixed:
  - a profiled session could start an unprofiled child (a missing `--profile` is refused too; `env -u` named as residual; criterion);
  - overlap missed the user-scope set and the tracker (both refused; criterion);
  - manual mode undefined (the printed command sets the variable; criterion);
  - incomplete test citations (generalised).

  Owner's: none. Rejected: none. Dropped in validation: none.
- Builder questions: 2 minor, my call: the caller passes the full qualified window name and `pr-session` refuses one without the prefix; the plugin ID is derived from the path or given with `--plugin-id`, else refused. 0 owner's.
- Verified true: `empty.txt` and `env.txt` probes; `SKILL.md:31-33`; `README.md:14` and its fail-open line; `bin/pr-watch:50`; `bin/pr-session:67`, `:176`; round-2 findings 1, 3, 4, 6–8 resolved
- Not verified: the plugin cache path layout behind the plugin-ID derivation (since checked: `<config dir>/plugins/cache/<marketplace>/pr-workflow/<version>/bin`); whether the `Edit`/`Write` deny rules match the profiles path as written

**Review 4** — same path @ content hash `9193856` (uncommitted; delta) · 2026-12-07
- Reviewers: doc-reviewer (same lenses)
- Tests: not applicable (file target); security lens: not applicable to a file target
- Findings: 0 blocker, 1 should-fix, 2 nit → fixed:
  - the overlap guard ran only on profiled starts (it now runs on every start once a profile exists; the unchanged criterion is limited to "no profile exists"; criterion);
  - nits: an empty resolved tracker (skipped; a profile with empty `intake_repos` is refused); the prefix rule now covers `--orchestrator` too.

  Owner's: none. Rejected: none. Dropped in validation: none.
- Builder questions: 2 minor, my call: the user settings file is `${CLAUDE_CONFIG_DIR:-$HOME/.claude}/settings.json`; `PR_WORKFLOW_PROFILE` is exported per process in the launcher, never with `tmux set-environment`. 0 owner's.
- Verified true: `skills/pr-orchestrator/SKILL.md:43`; `README.md:96`; the settings-rule paths in the skills; the qualified successor and intake names fit the prefix rule; round-3 findings 1–4 and both builder questions resolved
- Not verified: other `pluginConfigs` scopes (outside the delta)

**Review 5** — same path @ content hash `ead32e4` (uncommitted; delta) · 2026-12-07
- Reviewers: doc-reviewer (same lenses)
- Tests: not applicable (file target); security lens: not applicable to a file target
- Findings: 0 blocker, 3 should-fix, 1 nit → fixed:
  - an unprofiled start compared the user scope with itself (own source left out; criterion for the non-overlapping case);
  - empty `intake_repos` always refused, unlike 0.12.0 (only an empty resolved tracker is refused; author-only criterion);
  - writing a profile could refuse a running batch's next start (order in the README; the refusal names the profile and repo);
  - nit: managed settings stated as out of scope.

  Owner's: none. Rejected: none. Dropped in validation: none.
- Builder questions: 2, answered by the fixes (what an unprofiled start compares against; author-only profiles allowed), 0 owner's
- Verified true: `pluginConfigs` stored in the user's `settings.json`, scope "User or managed"; tracker resolution; empty `intake_repos` valid in 0.12.0; round-4 findings and builder questions resolved
- Not verified: whether managed settings override `--settings` for `pluginConfigs`

**Review 6** — same path @ content hash `ebaf1ee` (uncommitted; delta) · 2026-12-07
- Reviewers: doc-reviewer (same lenses)
- Tests: not applicable (file target); security lens: not applicable to a file target
- Findings: 0 blocker, 1 should-fix, 1 nit → fixed: the README order could change a running batch's scope (one order only: wait until no unprofiled batch runs; mid-batch edits of the user scope named as unsupported, as in 0.12.0); nit: the profiled refusal criterion now names the conflicting source and repo. Owner's: none. Rejected: none. Dropped in validation: none.
- Builder questions: 1, answered by the fix (editing the user scope mid-batch isn't supported), 0 owner's
- Verified true: `pr-intake/SKILL.md:8`; `bin/pr-session:150,176` (unprofiled sessions read the user scope at start); the new criteria cover the changed guard rules; round-5 findings resolved
- Not verified: managed settings versus `--settings` (out of scope by the document)

**Review 7** — same path @ content hash `16a60b7` (uncommitted; delta) · 2026-12-07 — **clean**
- Reviewers: doc-reviewer (same lenses)
- Tests: not applicable (file target); security lens: not applicable to a file target
- Findings: 0 blocker, 0 should-fix, 1 nit → fixed after the round (wording only, no re-review): "the running intake keeps the old one" → "may keep", since the sources don't give the substitution timing. Owner's: none. Rejected: none.
- Builder questions: none
- Verified true: round-6 findings resolved; "already true in 0.12.0" holds (`bin/pr-session:150-158, 176` passes no `pluginConfigs`; skills substitute at load)
- Not verified: whether a settings reload re-substitutes plugin options into a loaded skill; managed settings versus `--settings`

## Verdict

proceed: the problem is valid, and the recommendation (A) rests on behaviour that was tested (Claude Code 2.1.337) and is guarded where it isn't documented. Seven review rounds, the last clean. The open decisions below are the owner's; decision 2 (relying on the undocumented `--settings` behaviour) is the one that would move the choice to D or B.

## Q→A log

- 2026-12-08 — Q: decisions 1–6 as recommended? → A: the owner agreed to the recommendation: A (per-run profiles in the `--settings` JSON, qualified names, start-time check, #33's fix included); rely on the tested `--settings` behaviour with the guard, and ask for it to be documented; the profile is chosen only at a start the owner runs; this change closes #33; no GitHub account in a profile; #8's "keeps running unchanged" treated as superseded, to be said on #8.
- 2026-12-08 — Q: does the plugin depend on cg? → A (from the repo): no. Nothing under `plugins/pr-workflow/` refers to cg; its only plugin dependency is `independent-review`. A workspace's cg steps reach role sessions only through that workspace's own preamble file, and A adds no cg dependency.

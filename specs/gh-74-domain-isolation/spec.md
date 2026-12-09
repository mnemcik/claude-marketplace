# Spec — pr-workflow: per-run profiles for separate domains on one machine

- **Item:** https://github.com/mnemcik/claude-marketplace/issues/74
- **Analysis:** [analysis.md](analysis.md) (evidence, the `--settings` probes, alternatives; not repeated here)
- **Owner's decisions:** analysis decisions 1–6 and S1–S7 below, agreed with two changes (decision 2 without the
  documentation request; S7 without the tracker-in-intake rule),
  https://github.com/mnemcik/claude-marketplace/issues/74#issuecomment-7547473744
- **Size:** L by triage, M by the analysis (one PR)
- **Status:** agreed (text below updated to the agreement)

Line references are to `main` at `4389edb` (`pr-workflow` 0.12.0).

## Why

Every role session under one Claude Code config folder reads one set of plugin options, so two unrelated domains
can't run as separate batches on one machine, and their names (the `intake` window, the orchestrator's name, the
prompt files) collide (#74, #33). Option A of the analysis: a **profile** per domain, carried into each session in
the `--settings` JSON `pr-session` already passes, names qualified by the profile, and a start-time check that stops
a run whose values didn't arrive.

## Terms

- **Profile:** a JSON file `<profiles>/<name>.json`, where `<profiles>` is
  `${XDG_CONFIG_HOME:-$HOME/.config}/pr-workflow/profiles`. `<name>` matches `^[A-Za-z0-9][A-Za-z0-9_]{0,31}$`: no
  dot (no `..`) and no `-`, so a qualified name `<name>-…` has one reading (with `-` allowed, profile `a`'s author
  `b-orchestrator` would be `a-b-orchestrator`, profile `a-b`'s orchestrator).
- **The seven options:** `author_repos`, `intake_repos`, `gate_status`, `standing_merge`, `standing_triage`,
  `bot_logins`, `tracker_repo` (`plugin.json` `userConfig`).
- **Resolved tracker:** `tracker_repo` if non-empty, else the first non-empty entry of `intake_repos` (an empty entry isn't a repo; `:43` reads the same), else empty
  (`pr-orchestrator/SKILL.md:43`).
- **User scope values:** `.pluginConfigs["<plugin id>"].options` in `${CLAUDE_CONFIG_DIR:-$HOME/.claude}/settings.json`
  (missing file, key or option: the option's default). Read only when the overlap check (3.2) runs; then a file that
  doesn't parse, or a repo-list or tracker value that fails the checks of 2.2, refuses the start, naming `user
  settings`. With no profile and no `--profile` the file isn't read, as in 0.12.0.
- **Plugin id:** `pr-workflow@<marketplace>` (section 2.3).
- **Profiled start:** a `pr-session` call with `--profile`. **Profiled session:** one started that way.

## Behaviour

### 1. The `profile` option

`plugin.json` `userConfig` gains `profile` (type `string`, title `Profile`, default empty), last in the list. Its
description: set only by `pr-session --profile` for a run; leave it empty in `/config`. A non-empty user-scope value
makes every role session stop at the start-time check (section 5), which fails safe.

### 2. `pr-session --profile <name>`

1. **Arguments.** New flags `--profile NAME` and `--plugin-id ID` (`ID` matching `^pr-workflow@[A-Za-z0-9._-]+$`).
   Both are checked with the other values (control characters, `need`).
2. **The profile file.** `<profiles>/<name>.json` must exist, be a regular file (not a link), and neither it nor the
   `<profiles>` folder itself may be writable by group or others; it must parse as a JSON object and hold **exactly** the seven keys: the repo lists,
   `gate_status` and `tracker_repo` strings, `standing_merge` and `standing_triage` booleans. Each repo-list entry
   (comma-separated, spaces around it trimmed; an empty entry, as from a trailing comma, is skipped) and a non-empty `tracker_repo` match `^[A-Za-z0-9._-]+/[A-Za-z0-9._-]+$`.
   A missing key, an extra key (including `profile`), a wrong type or a bad entry is refused, naming the key.
   Hardening from the code review, within this rule (listed in the PR): the folder is resolved once and checked
   where it points; the file and the folder must be owned by the user, and every folder above it by the user or
   root and not writable by group or others unless sticky (each permission refusal names the `chmod` where the user owns the path); the profile name must be the file's exact listed name; the file is read once and that copy is both checked and
   used; it must hold exactly one JSON value (an empty user settings file is no values); a profiled session runs pr-session from the plugin cache only; a `find` that fails counts as a refusal. From a profiled session,
   `--plugin-id` must equal the id derived from the script's place.
3. **Plugin id.** `--plugin-id`, else derived from the path `pr-session` runs from: its folder is `bin`, whose parent
   is a version folder, whose parent is `pr-workflow`, whose parent's name is the marketplace (the cache layout
   `…/plugins/cache/<marketplace>/pr-workflow/<version>/bin`). Needed for a profiled start and for the overlap check
   (3.2); when it is needed and neither gives one, refuse: `can't tell the plugin id; pass --plugin-id`.
4. **Settings.** The settings JSON gains
   `pluginConfigs: {"<plugin id>": {"options": {<the seven values>, "profile": "<name>"}}}`, always all eight keys
   (the flag merges per key, analysis Current state 2), and two deny rules (section 6).
5. **Names.** `--window` and `--orchestrator` must start with `<name>-`, else refused. `pr-session` adds no prefix.
6. **Environment.** The launcher gets `export PR_WORKFLOW_PROFILE=<name>` before its `exec`; the manual-mode command
   is `cd <dir> && PR_WORKFLOW_PROFILE=<name> <claude …>`. Never `tmux set-environment`.
7. **First message.** A line `profile: <name>` right after the `orchestrator:` line.
8. **The tracker.** A profile whose resolved tracker is empty is refused. Empty `intake_repos` with a `tracker_repo`
   (an author-only domain) is allowed.

### 3. Guards on every start

1. **Inherited profile.** When `PR_WORKFLOW_PROFILE` is set in `pr-session`'s environment, a start without
   `--profile`, or with another one, is refused: `this session runs profile <p>; start children with --profile <p>`.
2. **Overlap.** When `<profiles>` holds at least one `*.json` file, or `--profile` is given, every start compares its
   run's values with every **other** source:
   - a profiled start: every other profile in `<profiles>` and the user scope values;
   - an unprofiled start: every profile (its own values are the user scope values).

   It refuses, naming the source (`profile <p>` or `user
   settings`) and the repo, when (repos compared case-insensitively, lowered with jq `ascii_downcase`, which bash 3.2 lacks a builtin for; empty values skipped):
   - the two `intake_repos` sets share a repo;
   - the two resolved trackers are the same repo.

   A tracker inside another domain's `intake_repos` isn't refused (the owner's change: the batch tracker is being
   reconsidered in #77).

   `author_repos` aren't compared: an author repo in two domains is allowed (the author rules carry no standing
   authorisation). Every profile it reads is checked as in 2.2; a bad one refuses the start, naming it. Only
   the user settings file is read: managed settings are out of scope (README says so). From it, the plugin id's entry
   and every other `pr-workflow@*` entry of `pluginConfigs` count (from the intake's review), so a wrong `--plugin-id`
   can't hide the user scope's values; a `pr-workflow@` key that isn't `pr-workflow@<marketplace>` refuses, and so does a
   settings file that a folder above it, or a link on its path, hides. With a profile present and no
   plugin id (2.3), an unprofiled start refuses too; with no profile, nothing here runs, except that a profiles path that
   exists but isn't a listable folder, or can't be seen because a folder above it can't be searched or a link on its
   path leads nowhere (a dangling `~/.config` included), refuses every
   start (from the intake's review: it would hide the profiles and with them these checks).
3. **Order.** All checks, including the duplicate-window check in full mode, run before any file is written. Then
   `mkdir -p <state>/prompts`, then the settings JSON is built (the deny rules use both folders as resolved now; both
   exist, since deny rules are added only when a profile exists), then the per-start folder (4).

### 4. Per-start files (#33)

Each start writes its first message and, in full mode, its launcher into a new folder of its own,
`mktemp -d "<state>/prompts/<window>.XXXXXX"`, as `prompt.md` and `launcher.sh`, after every check (3.3) and, in full
mode, after the duplicate-window check. Manual mode prints a command that reads that folder's `prompt.md`; a later
start with the same window name writes another folder and never changes it. `pr-session` removes nothing (as today;
removing old folders is out of scope). The folder is created with mode `0700` (`mktemp -d`), the files with the
caller's umask, as today.

### 5. Start-time check (the role skills)

Each role skill (`pr-author`, `pr-intake`, `pr-orchestrator`) gets one short section near its top, "Profile check",
the same words in all three (between `<!-- profile-check -->` markers):

> Once, at the start of this session and before its first GitHub call (not again after a compaction), compare three values: the **last** `profile:` line of this session's first message (none:
> empty), `${user_config.profile}`, and `printenv PR_WORKFLOW_PROFILE` (unset: empty). If they aren't all equal, stop:
> say which values differ, and do nothing else until the owner restarts the session. If all three are empty, this run
> uses the user-scope settings, as before. A subagent carries no role and skips this check.

A subagent never carries a role (`pr-orchestrator/SKILL.md:76`, "never as a delegated subagent") and never runs
the check. After a compaction it isn't run again. After `/clear` the first message is gone (and with it the role's
data), so a profiled session that loads its skill again stops at the check and is restarted; an unprofiled one
passes, as all three values are empty. So a Claude Code release that stops honouring `pluginConfigs` in `--settings` stops profiled runs instead of running
them on user-scope values; a preamble's own `profile:` line can only cause a stop.

### 6. Settings rule

- The deny rules added in 2.4 (and on an unprofiled start whenever a profile exists, so the 0.12.0 settings stay
  unchanged when no profile exists): `Edit(/<profiles>/**)` and `Edit(/<state>/**)`, each absolute path written with
  the `//` form Claude Code uses for a filesystem path (`Edit(//Users/x/.config/pr-workflow/profiles/**)`), resolved
  when the folder exists. Claude Code applies `Edit` rules to every built-in editing tool and to Bash redirects it can
  analyse (https://code.claude.com/docs/en/permissions.md); a script or `env -u` can still get past them (analysis,
  Hidden constraints).
- **Residual named in the README (from the code review):** the folder and file checks read owner and mode bits,
  not ACLs; an ACL granting another account write access isn't seen.
  A hard link to a profile from outside the profiles folder isn't covered by the deny rules (on macOS another
  account can make one if it can reach the file; the README advises a 700 profiles folder).
- **Residual named in the README:** a profiled session's Bash can also point `pr-session` at a folder it wrote itself
  (`XDG_CONFIG_HOME=<dir> pr-session --profile <p> …`, or another `CLAUDE_CONFIG_DIR` to skip the overlap check). That
  supplies values, not only drops them; it is the same class as the analysis's shell residual (a session's shell can
  write the profiles folder outright), so it is named, not closed. Closing it would need the profile carried
  somewhere no session's shell can write, which this plugin doesn't have.
- The settings bullets (`pr-author:63`, `pr-intake:180`, `pr-orchestrator:10`) and README "Settings" also name the
  profiles folder and `pr-session`'s state folder as the owner's.

### 7. The orchestrator with a profile

In `pr-orchestrator`, where `${user_config.profile}` is non-empty (call it `<p>`):

- **Cold start (section 3):** a first message whose `orchestrator:` line equals its `window:` line is a first start,
  not a successor (`:31`; "waits for that session's `DONE orchestrator`" becomes "its `DONE <its window>`"). Step 1's expected name is `<p>-orchestrator` (a successor `<p>-orchestrator-<n>`), started
  with the README's `pr-session` command, not the bare `claude` one.
- **Intake detection (`:35`):** a window named `<p>-intake` (not `intake`).
- **Starting sessions (section 8):** every `pr-session` call adds `--profile <p>`; windows are `<p>-intake`,
  `<p>-<name>` for authors, `<p>-orchestrator-<n>` for a successor; `--orchestrator` is this session's name.
- **Literal names:** every `DONE orchestrator` and `DONE intake` (`pr-orchestrator:31`, `:72`, `:92`, `:93`, `:94`;
  `pr-intake:147`) becomes `DONE <window>` with the window named (`orchestrator` / `intake`, or `<p>-orchestrator…` /
  `<p>-intake` in a profiled run), so a profiled session sends and waits for its own name.

Without a profile, every name is as in 0.12.0. `pr-intake:162` ("`<window>` is this session's `window:` line
(`intake`)") becomes "(`intake`, or `<profile>-intake` in a profiled run)".

### 8. README

- `### pr-session`: `--profile` and `--plugin-id` in the usage; one paragraph on them (2, 3, 4).
- New `### Separate domains` under "The orchestrator": the profile file (an example with the seven keys), the
  owner's start (`<cache>/pr-workflow/<version>/bin/pr-session --role orchestrator --profile a --window a-orchestrator
  --orchestrator a-orchestrator --dir <workspace>`, inside tmux), names qualified by the profile, the overlap refusal,
  the order for moving repos out of the user scope (wait until no unprofiled batch runs, then remove them from the
  user scope, then write the profile), a profile changed only between runs, managed settings out of scope, GitHub
  identity per domain left to `GH_CONFIG_DIR` or a `gh` account switcher, and that the `--settings` behaviour is
  tested but undocumented and guarded by the start-time check.
- `## Settings`: the `profile` row ("set by `pr-session --profile`; leave empty"), and the profiles and state folders
  in the "settings carry permissions" sentence.

Any other text in the plugin that contradicts this spec is fixed in the same PR and listed in its description.

## Version

`pr-workflow` 0.13.0, not breaking (nothing changes without a profile except the prompt-file paths, which nothing
outside `pr-session` reads); `plugin.json`, `marketplace.json` and `CHANGELOG.md` in one commit. If another
`pr-workflow` version lands first, the next minor.

## Acceptance criteria

Shell tests with stubbed `claude`, `tmux` and a temporary `XDG_CONFIG_HOME`, `CLAUDE_CONFIG_DIR` and state folder,
`--plugin-id pr-workflow@m` unless the case is about the id:

1. WHEN profiles `a` and `b` differ in all seven values and `pr-session --profile a` starts, THEN the settings JSON
   holds `pluginConfigs["pr-workflow@m"].options` equal to `a`'s seven values plus `profile: "a"`, the launcher
   exports `PR_WORKFLOW_PROFILE=a`, the prompt has `profile: a` after `orchestrator:`, and `permissions.deny` holds
   `Edit(//<profiles>/**)` and `Edit(//<state>/**)` with the resolved absolute paths.
2. WHEN started in manual mode, THEN the printed command sets `PR_WORKFLOW_PROFILE=a` and reads its own folder's
   `prompt.md`.
3. WHEN profile `a` is missing, a link, group- or world-writable, not JSON, lacks a key, has an extra key, has a wrong
   type or a bad repo entry, or resolves to an empty tracker, or the name has a `-` or `.`, THEN exit 1 naming the cause, nothing written or printed.
4. WHEN `--window` or `--orchestrator` doesn't start with `a-`, THEN exit 1.
5. WHEN `a`'s `intake_repos` share a repo with `b`'s or with the user scope's, or its resolved tracker is `b`'s or the
   user scope's, THEN exit 1 naming
   `profile b` or `user settings (<plugin id>)` and the repo; WHEN the shared tracker is empty, or only `author_repos` overlap,
   THEN no refusal. WHEN the user settings file doesn't parse, THEN exit 1 naming `user settings`.
6. WHEN a profile exists and an unprofiled start's user-scope `intake_repos` or resolved tracker overlap it, THEN exit
   1 naming the profile and repo; WHEN they don't, THEN it starts, and its settings carry the deny rules but no
   `pluginConfigs`.
7. WHEN `a` has empty `intake_repos` and a `tracker_repo`, THEN it starts.
8. WHEN `PR_WORKFLOW_PROFILE=a` is set and the call has `--profile b` or no `--profile`, THEN exit 1.
9. WHEN the plugin id is neither given nor derivable (run from the repo checkout), THEN a profiled start exits 1
   naming `--plugin-id`; WHEN `pr-session` runs from `<x>/cache/mk/pr-workflow/0.13.0/bin`, THEN the id is
   `pr-workflow@mk`.
10. WHEN the same window name starts twice (full mode in two tmux sessions, manual mode, and a full-mode start refused
    as a duplicate), THEN each start has its own folder, the refused one writes none, and the first printed command
    still reads the first prompt (closes #33).
11. WHEN no profile exists and no `--profile` is given, THEN the settings JSON, the prompt's lines and the launcher
    are as in 0.12.0 apart from the files' folder, even when the user `settings.json` doesn't parse (it isn't read);
    `test-hooks.sh` passes unchanged.
14. WHEN the workspace preamble has its own `profile: x` line, THEN the prompt's last `profile:` line is
    `pr-session`'s (its key lines follow the preamble), and the settings JSON is unchanged by it.
15. WHEN `test-hooks.sh` runs the hook with `CLAUDE_PLUGIN_OPTION_INTAKE_REPOS` set to profile `a`'s repos, THEN a
    `gh` call with `-R` on a repo only `b` lists is not reminded, and one on an `a` repo is (analysis criterion on the
    hook, as a stubbed hook input).
12. `test-skill-text.sh`: the Profile check block is word for word the same in the three skills; `plugin.json` has
    `profile` (string, default empty, last); `pr-orchestrator` names `<p>-intake`, `--profile` in section 8 and the
    self-naming first start; the three settings bullets name the profiles folder; no `DONE orchestrator` or
    `DONE intake` literal is left where spec 7 replaces it.
13. Manual check (a real run on a scratch tmux server and scratch repos, recorded in the PR): with profiles `a` and
    `b` in one tmux session,
    - each owner-started orchestrator (`--orchestrator` equal to `--window`) starts at once, as a first start;
    - each finds only its own intake, and its `needs-owner` sweep, `triage-applied` list and tracker touch only its
      own repos;
    - its children carry its profile and qualified windows, and their signals name only their own orchestrator;
    - its intake reads its own `gate_status`, `standing_merge`, `standing_triage` and `bot_logins`, and its authors
      see their part 2 rules only in its `author_repos` (read from the loaded skill text);
    - a session started from the manual-mode command passes the Profile check;
    - a session started without the `pluginConfigs` block, or with a project `.claude/settings.json` in `--dir`
      naming `pluginConfigs` values, runs on the profile's (or stops at the Profile check), never on the project's;
    - a session whose preamble adds `profile:` while unprofiled stops at the Profile check before any GitHub call;
    - a profiled session that reloads its skill after `/clear` with no `profile:` line stops at the Profile check.

## Out of scope

- A profile chosen or supplied by a workspace, repo or preamble file (decision 3); GitHub identity in a profile
  (decision 5); managed settings.
- Profiled sessions without an orchestrator: a stand-alone intake and a hand-started author (`pr-orchestrator:92`,
  README "Long sessions") stay unprofiled; in a profiled domain every session starts through `pr-session`, which
  needs `--orchestrator`. A hand-started continuation for a profiled batch is started by its orchestrator.
- Removing old per-start folders; migrating running sessions (they keep their version until restarted).
- Asking Claude Code to document `pluginConfigs` in `--settings`: dropped by the owner (decision 2 as agreed).
- Any rule built on the batch tracker's place across domains (#77).

## Decisions for the owner (S1–S7)

| # | Decision | Proposed answer |
|---|---|---|
| S1 | Profile file: place, name rule, contents | `${XDG_CONFIG_HOME:-$HOME/.config}/pr-workflow/profiles/<name>.json`, name `[A-Za-z0-9][A-Za-z0-9_]{0,31}` (no `-`), exactly the seven keys; refused if a link or writable by group or others |
| S2 | #33 file layout | a `mktemp -d` folder per start (`<state>/prompts/<window>.XXXXXX/`, `prompt.md`, `launcher.sh`), nothing removed |
| S3 | Plugin id | derived from the cache path, `--plugin-id` overrides, refuse when needed and unknown |
| S4 | Deny rules on the profiles and state folders | added on profiled starts and on any start while a profile exists; not otherwise, so 0.12.0's settings stay unchanged |
| S5 | Start-time check | one shared "Profile check" block in the three skills, comparing the last `profile:` line, `${user_config.profile}` and `PR_WORKFLOW_PROFILE` |
| S6 | Version and #8 | `pr-workflow` 0.13.0, not breaking; when the PR opens, the author comments on #8 that its "keeps running unchanged" is superseded by practice and points #45 at this design and trust rule (decision 6) |
| S7 | Additions beyond the analysis (as agreed: without the tracker-in-intake rule) | `author_repos` aren't compared; repos compared case-insensitively; deny rules on unprofiled starts while a profile exists; an unprofiled start with a profile present and no plugin id refuses; the `XDG_CONFIG_HOME` / `CLAUDE_CONFIG_DIR` redirect named as a residual, not closed; profiled runs only under an orchestrator |

## Review

Independent review (`independent-review`, doc-reviewer: builder check, claim check, missed option, hidden constraints,
governing rules and faithfulness to the analysis), 2026-12-09:

- **Round 1** @ spec `7277134`, plan `0abfbc1`: 0 blocker, 6 should-fix, 6 nits, 5 builder questions → all fixed
  (literal `DONE` names; a tracker in another domain's intake repos; the folder-redirect residual named; the
  analysis's dropped criteria restored; when the Profile check runs; no profiled run without an orchestrator, out of
  scope; additions listed as S7).
- **Round 2** @ `352050f` / `e324be3` (delta): 1 should-fix (user settings read only when the overlap check runs),
  4 nits → fixed.
- **Round 3** @ `0464e92` / `171ad4f` (delta): 1 should-fix (`/clear` prose against the quoted block), 2 nits → fixed.
- **Round 4** @ `f4a1d65` (delta): **clean**; 2 nits fixed after the round (wording only, no re-review).
- Not verified: whether `--settings` `pluginConfigs` and the process environment persist across `/clear` (criterion
  13 checks it); how messaging resolves two sessions of the same name.

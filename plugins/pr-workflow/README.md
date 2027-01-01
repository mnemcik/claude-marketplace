# pr-workflow

Rules for agents working on pull requests, in three tiers, plus an orchestrator role:

| Tier | Applies to | Skill |
|---|---|---|
| Habits | any PR the session authors, any repo | `pr-workflow:pr-author` (part 1) |
| Author rules | PRs the session authors in `author_repos` | `pr-workflow:pr-author` (part 2) |
| Intake | issues, and PRs the session didn't open, in `intake_repos` | `pr-workflow:pr-intake` |
| Orchestrator | a batch of issues: plans the order, starts and watches the author and intake sessions, carries the owner's decisions to GitHub | `pr-workflow:pr-orchestrator` |

The roles: the **author** starts from an agreed issue, opens the PR only when its work is done (never a draft), answers everything on the PR and posts *"head `<sha>` ready"* after each fix round, with `pr-head-ready`, which refuses while a thread or a review is unanswered; it never requests reviews, approves, sets the gate or merges. The **intake** triages every open issue without the `triaged` label ("Triage", below), checks each PR against its issue's agreement, runs its own correctness review through a review worker ("The review worker", below; with `independent-review`'s security lens on PRs that touch code, dependency manifests or the paths the repo lists for extra scrutiny, bot PRs included), requests CodeRabbit reviews (never waiting on one: it resolves answered CodeRabbit threads and dismisses CodeRabbit's blocking reviews once its own review is clean), approves, sets the gate status and merges. The **owner** decides analyses and agrees the approach on the issue once, and says "merge it" for release PRs, recording what a release is held for in one tracking issue linked from the release PR (the intake checks it before reporting the release ready and before merging, and records cleared items in comments on it; a release go on GitHub is a comment whose first line is `merge it`, with one `override: <hold>` line per overridden hold; see `pr-intake`). The **orchestrator** plans a batch, starts one author session per item and the intake when none runs, watches them, posts the owner's answers on GitHub (never relaying them between sessions), and rotates the intake and itself when their context reaches the rotation levels (below); it never authors, reviews, gates, approves or merges. The step-by-step flow is in [`pr-intake`](skills/pr-intake/SKILL.md#the-flow).

A `PreToolUse` hook stops the first `gh` call that touches a configured repo, once per session and repo, and names the skill to load. It is a reminder, not a gate: the retry passes, and it never approves anything. Subagents get one neutral reminder for a repo the main session hasn't touched. After `/compact` or `/clear` it reminds again. After a compaction (not `/clear`), a `SessionStart` hook also adds one line to the session's context: that it was just compacted and the role skills have a rule for that. It goes into every session with the plugin enabled; a session that carries no pr-workflow role can ignore it. A `PostToolBatch` hook tells an intake or orchestrator session its context level (below, "Long sessions"); every other session costs it one `jq` call per batch of tool calls and gets nothing. A second `PreToolUse` hook denies a `sed` of the plugin's own files in the plugin cache (a path with `/plugins/cache/<marketplace>/pr-workflow/` as a file argument of a `sed` subcommand, not in a quoted message body or a heredoc), every time, and says to read the file with the Read tool: Claude Code checks `sed` as a possible write, and through a linked config folder ("Separate domains") that stops at a permission dialog no allow rule or working directory clears. It never allows anything. The `DONE` gate (`done-gate.sh`, on `SessionStart`, `Stop` and `PreToolUse` for `SendMessage`) and the author-pane notices (`pane-notices.sh`, on `PostToolBatch`) are described under "Ending a session"; for a session without a role they do nothing. A `PostToolUse` hook on `Bash` (`author-push.sh`) checks and makes the pushes of authors whose sandbox file names a check ("Pushes through a check"); in every other session it ends at once. Known limits of the `sed` hook, which leave the call to Claude Code's own check: a path in a variable or `eval`, wrappers other than `command`, `builtin`, `exec`, `env`, `nice`, `nohup`, `noglob`, `stdbuf` and `timeout` (`xargs`, `sh -c`), abbreviated wrapper long options (`timeout --sig KILL`), a `cd` earlier in the same command (relative paths are read against the call's working directory, as Claude Code reports it), `$(sed …)` inside double quotes, and commands over 128 KiB.

Known limits (all fail open, so the worst case is a missed or an extra reminder):
- `gh` inside scripts, `xargs` or `sh -c` isn't seen.
- The repo comes from `-R`/`--repo`, `cd <dir>` targets, the working directory's `origin`, `repos/<owner>/<repo>` paths and GitHub URLs anywhere in the command. A repo mentioned only in body text gets a reminder too.
- `pushd`, backslash-escaped spaces in `cd` paths, `cd -` and a bare `cd` aren't followed; chained relative `cd a && cd b` resolves each against the starting directory.
- Reminder records are small empty files under the plugin's data folder; they are removed on `/compact`, `/clear` and uninstall.

## Triage

An open issue in an intake repo that lacks the **`triaged`** label is waiting for triage, however it was filed and whatever other labels or fields it has. The intake adds the label when it has assessed the issue; removing it sends the issue back. Nobody has to label a new issue. If you triage an issue yourself, add `triaged`.

**Updating to 0.18.0 (breaking).** `needs-triage` means nothing any more: adding it neither sends an issue in nor back. Restart the intake and the orchestrator together, so both use the same label. In each intake repo that isn't switched over yet (after the update, or when you add a repo later) the intake triages nothing until you have answered one question: which open issues count as triaged already, and its proposals for the rest. It keeps this state in the `triaged` label's description, so leave that text as it is.

## The review worker

Each review round of a pull request runs in a helper of its own, the subagent `pr-workflow:pr-review-worker`, so that the diff, the review rules, the briefs and the reviewers' reports stay out of the intake's context, and an intake lasts longer before it is replaced (#88). The worker does the impact analysis and the correctness review, writes the texts to post into files in the session's scratch folder and returns a result of at most 600 words. The intake checks the texts, posts them, and does everything else itself: gate, approval, merge, triage, releases, questions to you. The worker's rules are in [`agents/pr-review-worker.md`](agents/pr-review-worker.md), the intake's side in `pr-intake`, "Review rounds".

- **At most two workers run at once,** one for each pull request. A session waits for its running workers before it is replaced.
- **A round counts only once its result is posted,** and the result goes last. So a round that was cut off is run again by the next intake, which sees on GitHub that it is missing.
- **When a worker fails,** or gives no result within an hour, the intake runs that round itself, as before 0.31.0.
- **It needs nested helpers:** the worker starts the reviewers. With `CLAUDE_CODE_MAX_SUBAGENT_SPAWN_DEPTH` at 1 it can't, and every round runs in the intake.
- **That the worker changes nothing on GitHub is a rule, not a lock:** it has a shell and the intake's sign-in. The command with which the intake posts a review always posts a comment on the reviewed commit, so a worker's file can't approve anything.
- **It needs `git` 2.39 or newer** (`pr-own-change`, below) to see that a pull request only took an update from the default branch. With an older one, each such update costs a full review round.
- Two reviews at once need more disk space for their checkouts and containers.

## Standing decisions

With `standing_decisions` on, the author or the intake settles a small gap in an agreed spec without asking you: a case the text doesn't settle, something stricter than agreed, consistent wording, an added check, or a mechanism an agreed rule needs. Scope, design, anything that relaxes a rule, anything security-relevant, anything the session can't settle, a second gap on the same rule, items with an outside contributor, releases and merges, and which PR a change lands in still come to you.

Each decision is one comment, first line `Decision within the agreement (author, standing decisions):` or `(intake, standing decisions):`. The other role checks it before the gate is set (before the merge, where no gate status is configured). Switching the setting off stops new decisions only: an intake that runs with it off still accepts a decision your account recorded, if it meets the same conditions. Its issue gets the `decision-applied` label, and the status message lists it until your next message while the issue is open. Nothing waits for you: under `standing_merge` a PR can merge before you have read its decisions, and once the merge closes the issue the message no longer lists it. Find those with `gh issue list -R <repo> --state all --label decision-applied`. To overturn one, tell the session you work in, or comment on the **issue** with the first line `Decision overturned: <the decision's URL>` and add the `decision-overturned` label. Before the gate, the approval and every merge, the intake reads your comments as they are at that moment and compares the PR with them, so an edited or deleted overturn takes effect at the next check, and what you wrote last about a decision counts. A PR that doesn't do what you said is held. If your link matches no decision, the item's PRs are held too, and the intake asks which one you mean. When the merged code is what contradicts you, the intake opens a follow-up issue that links your comment.

Three cases aren't covered: an overturn you write between the intake's last read and the merge (with the label, it gets a follow-up issue); one you write or edit after the merge without adding the label (again); and a merge somebody makes on GitHub without the intake while an earlier gate is still green.

To keep an item out, put `Standing decisions: none for this item.` in its agreed text.

## pr-watch

`bin/pr-watch` (on the session's `PATH` while the plugin is enabled) wakes a long-running intake session when anything changes on the open PRs of the intake repos: new PRs, pushes, CI, reviews, comments (edits too), merges and closes. It compares against the last snapshot the session marked handled, so nothing is lost between a wake and the restart or while no session runs. `pr-workflow:pr-intake` says how to run it.

```sh
pr-watch [--interval SECONDS] [--state-dir DIR] owner/repo[,owner/repo…]   # wait for a change (exit 0)
pr-watch [--state-dir DIR] --handled owner/repo[,owner/repo…]              # mark the reported change handled
```

With `PR_WATCH_MAX_POLLS=N` set, it exits 3 after N polls without a change; the intake uses that as an idle timeout to sweep issues, which `pr-watch` doesn't watch. Exit 4 means five polls in a row failed. Only one watcher per repo set runs at a time, and the interval is at least 10 seconds. Requires `gh` and `jq`; reads up to 100 open PRs per repo.

## The orchestrator

Start it inside tmux, from the workspace where the sessions should run:

```sh
"${CLAUDE_CONFIG_DIR:-$HOME/.claude}"/plugins/cache/<marketplace>/pr-workflow/<version>/bin/pr-session --role orchestrator \
  --window orchestrator --orchestrator orchestrator --dir <workspace>
```

It opens in a window of its own, named `orchestrator`; yours stays as it is. Outside tmux it prints the command, and you run that. (The older command, `claude --agent pr-workflow:pr-orchestrator …` with the settings written out, still works, but starts with every tool.)

It starts the intake if none runs, reads (or proposes) the batch's tracker issue, and starts authors as the owner's standing go allows. Without tmux it prints each session's command instead (manual mode). Needs Claude Code 2.1.334 or newer.

**Role agents.** Every session it starts runs as one of the plugin's agents, `pr-workflow:pr-author`, `pr-workflow:pr-intake` or `pr-workflow:pr-orchestrator`. Their bodies are empty on purpose: an agent's prompt would replace Claude Code's default system prompt. The definition carries the tool restriction (authors have no question dialog, so their questions go on GitHub). The rules stay in the skills, which the session's first message loads. The settings `pr-session` passes accept messages from other sessions and deny delegating to the role agents as subagents. A running session keeps the rules it loaded; a plugin update reaches it only through a restart.

A workspace can add its own session-start steps (project, worktree, what not to edit) in `.claude/pr-workflow/preamble.md`; `pr-session` puts it at the top of every first message.

### pr-session

```sh
pr-session --role author|intake|orchestrator --window NAME --dir DIR --orchestrator NAME \
           [--item URL] [--stop analysis|spec|implementation|spec-implementation] [--contract URL] \
           [--checkout DIR] [--add-dir DIR]... [--branch NAME] [--tracker URL] [--take-over PR_URL] \
           [--continue] [--full-start] [--profile NAME] [--plugin-id ID] [--state-dir DIR] [--print]
pr-session --list [--profile NAME] [--state-dir DIR]
pr-session --resume ID|NAME [--orchestrator NAME] [--full-start] [--profile NAME] [--plugin-id ID] \
           [--state-dir DIR] [--tmux-session NAME [--tmux-socket PATH]] [--check]
```

Opens window `NAME` in the current tmux session running `claude --agent pr-workflow:pr-<role> --name NAME --settings <JSON>`, with a first message of the preamble, the line that loads the role's skill, and the given data as `key: value` lines. `--checkout` and each `--add-dir` (repeatable) must be an absolute path to an existing folder, in valid UTF-8. Each is resolved once (links and `..`), and the resolved paths become working directories of the session, the checkout first. `--dir` is resolved once as well: the session runs in the real folder, also when a link led there, and a resume goes on in that one. A folder that is `/`, the home folder, an ancestor of the home folder or an ancestor of `--dir` is too wide and refused. Only the checkout (resolved) is also a line of the first message. Each start writes its first message (and in tmux its launcher) into a folder of its own, `<state>/prompts/<window>.XXXXXX/`, so two starts with the same window name never share a file (#33); nothing removes old folders. In tmux the command also has a `--session-id` of its own, and once the start is done that ID and the profile are written to `session` in the same folder, which lets the `DONE` gate recognise the author after a restart ("Ending a session", below). Exit 0 started; 1 refused (bad arguments, a relative, missing, non-UTF-8 or too-wide folder, a window of that name exists, a profile refusal below); 2 manual mode (no tmux, or `--print`: the command is printed); 5 the session stopped at a trust prompt, the start folder's or an added folder's (the owner answers it); 6 the window closed at once.

**After a restart** (0.32.0, #117). When tmux or the machine restarts, the sessions are gone but their conversations stay. Start the orchestrator as always: it brings back the authors that were cut off and starts a fresh intake. Each start in tmux writes what a resume needs to `start` in its folder: its arguments and the caller's `HOME`, `CLAUDE_CONFIG_DIR` and `XDG_CONFIG_HOME`. Sessions started by an older version have no such record and can't be resumed this way.
- **`pr-session --list`** prints one line for each running session of the run (the same profile, or none): `window=… role=… session=<ID> pid=… pane=… status=… settings=yes|no|- item=…`. `settings=no` means that it came back without its settings (a plain `claude --resume`). `status` is Claude Code's own word, `starting` while the session waits at a dialog of its start, or `resuming` while a call works on it. Sessions of another Claude Code config folder are only counted, on standard error. When it can't tell what runs, it prints nothing and exits 1.
- **`pr-session --resume <ID or window name>`** opens a window with the same conversation. The recorded arguments go through all checks of a new start, and the settings, the identity and the sandbox are built anew from today's configuration. A name means its newest start; a session that had `--full-start` needs it again. Outside tmux, name the tmux session for the window with `--tmux-session` (and its server's socket with `--tmux-socket`). Exit 0, 5 and 6 are those of a start; 6 can also mean that Claude Code has removed the conversation. It refuses with
  - 4: the session runs, or another call is resuming it;
  - 1: nobody can tell whether it runs, its name is in use, a start or another resume of that name isn't done yet, a start of that name was ended right after its window opened, two start folders hold its ID, a newer start replaced it, `HOME`, `CLAUDE_CONFIG_DIR` or `XDG_CONFIG_HOME` differ from the recorded ones, or a check of a start fails;
  - 3: there is no record of it, or it was started by an older version;
  - 7: its `DONE` passed, or its start folder, checkout or an added folder is gone.

  Only after 3, 6 and 7 is it certain that it doesn't run, so only then may another session take over its work.

  A start counts from the moment its window opens, also when it was ended right then. Its folder in `<state>/prompts/` then has the file `opened` and no `session`. A newer one like that holds back the older session, and any one, older too, holds back exit 3 and 7 for its window name and its own ID. The message names the folder, or for a newer start of another name that name. When that session doesn't run, delete `opened` there and try again.
- **`--check`** with `--resume` only checks whether a resume would work once the session has ended, and changes nothing. It doesn't look whether the session runs, so its 3 and 7 say nothing about that.
- **For restore tools** (a script that reopens your tmux windows): call `pr-session --resume <ID> --tmux-session <name>` for every session, with the `CLAUDE_CONFIG_DIR` it was started with. Exit 0 or 5: done. 4: it runs already. 3: not one of the run's, or too old, so resume it plainly. Anything else: leave it closed and show the message. A call takes up to 20 seconds (`PR_SESSION_WAIT`); calls for different sessions can run side by side.

**Script versions.** Claude Code adds each enabled plugin's `bin/` folder at the end of a session's `PATH`, and tmux hands the caller's `PATH` on to a new window. So the launcher first removes every `…/plugins/cache/<marketplace>/<plugin>/<version>/bin` entry; otherwise the oldest version handed on would answer to a script's plain name (#132). Every other entry stays. It does this since 0.29.1. A running session keeps its `PATH` until it ends, so in one that was started before the update the plain name `pr-session` is still an old version's, which doesn't clean anything. So after updating from an older version, every start from an older session needs the full path of the new `pr-session`. The simplest way is to replace the orchestrator first and let the new one start everything else: tell the running one to rotate and to start its successor by that full path, with the arguments its rules give; or end it, close its window and run the command under "The orchestrator". Without being told, it starts its successor by the plain name, and the old folders are handed on again. A plugin cache kept in another place than `…/plugins/cache/` isn't recognised. The command that manual mode prints doesn't change `PATH`: run it in a terminal of your own, not from inside a session.

**Long sessions.** An author carries on through Claude Code's auto-compaction, with no context thresholds: after a compaction its rule has it re-read its state from GitHub and git, and it keeps where it stands on GitHub at every boundary (an `Author status` comment on the issue where nothing else shows the next step); an author that can't recover ends early. The intake and the orchestrator rotate instead, before they compact: they drain from 50% and rotate by 70% of the context budget, the `context_budget_tokens` setting (400,000 tokens by default, so 200,000 and 280,000 tokens), and hand over what only the running session holds (`Intake hand-over` comments on PRs, the `Orchestrator hand-over` on the tracker). The trigger is the plugin's `PostToolBatch` hook, not the session's memory: it reads the session's last main-thread API usage (input, cache-creation and cache-read tokens, the number Claude Code's own context display uses) from the session transcript, and tells an intake or orchestrator session its level at 50% and every 5 points above. It knows the role from `agent_type`, so it covers sessions started with `--agent` (as `pr-session` and the orchestrator command above do), not a session started without it. The transcript's format is internal to Claude Code (checked on 2.1.319–2.1.341): a role session that gets no reading is told so once, and a compaction still makes it rotate, so a format change costs a late rotation, not a lost one. If your sessions compact well before 400,000 tokens (a smaller auto-compact window, a 200K model), set `context_budget_tokens` to that window. The next author for an author that ended early starts with `--continue` and `--branch <its branch>` (author only; it adds a `continue: yes` line) and carries that branch and its PRs. Without an orchestrator, the owner starts that next author by hand and tells it, in its window, the item, the branch and the stop point it continues.

**Ending a session (0.17.0, breaking).** A role session's `DONE <window>` counts only once the plugin's `DONE` gate passes, and then its tmux pane closes by itself. The gate is a hook, not the session's memory: on `Stop` when the final message's last line is `DONE <name>`, and on a `SendMessage` whose first line is one, it checks
- for every author and orchestrator: the workspace's end step. The `end_check` setting (Settings, or a profile's `end_check`) names a command that exits 0 within 60 seconds once the workspace's end step has run; the gate runs it with `bash -c` in the folder the session started in. That folder, and the gate's record of it, are ones the session can write, so the command must not depend on what the folder holds: absolute paths, no script, `make` target or tool config read from it. **With it empty, no `DONE` passes**: set it when you update. It is a setting, not a line in the workspace, because the gate runs it outside Claude Code's permission checks: a file the session can write would let it choose what runs;
- for an orchestrator also: a comment on the one open `PR flow batch:` tracker (`tracker_repo`, else the first intake repo) by the account `gh` is signed in as, whose first line is exactly `Orchestrator hand-over`, posted after the session started; and no background task, scheduled job, or `caffeinate`/`systemd-inhibit` that the session's tools started (seen while it runs below the session's Claude process: one started with `&` from a tool shell that has since exited is no longer below it, and isn't seen).

While an item fails, the `SendMessage` is denied and the stop blocked once with the list; a second stop goes through, the pane stays open, and its watch reports it after 15 minutes. The session's start time and folder come from the gate's `SessionStart` record (in the plugin's data folder), so a session started before the update can't pass and is ended by the owner. `pr-session` starts a pane watch (`pr-pane-close`, below) for every author it starts in tmux, and for a successor orchestrator on its predecessor's pane (the caller): the watch closes the pane when the gate has passed, and otherwise leaves it open and writes a notice (the gate didn't pass 15 minutes after a refused `DONE`, the pane or its Claude process ended first, or 24 hours passed without a `DONE`). The orchestrator is told of an author notice in its context once; a successor waits on its predecessor's watch before it starts anything. An author whose watch was lost (tmux or the machine restarted and you resumed the session, the watcher died, or the watch gave up) gets a new one when it ends a turn with `DONE`: the gate looks up its session ID in the start folders and starts a watch on the pane it now runs in, so its window closes as usual (#117). That needs a start by `pr-session` 0.27.0 or newer in tmux, and a session resumed with the same ID (`claude --resume`, also through a script). Don't add `--resume` to a start's own stored command: that has a `--session-id`, and Claude Code refuses the two together. A Claude Code session started from inside another one never closes that one's window (a session is recognised by its process name: `claude`, or a version number; an author whose process has another name keeps its window open, and so does one with anything but shells and scripts between it and its window or its hooks, such as a launcher that stays running and is compiled or written in Node. An orchestrator's own watch and its notices know only `claude`). An orchestrator's watch isn't made again: an orchestrator starting cold, or after a compaction, shows the owner `pr-pane-close list`. In manual mode no watch runs and the owner closes the windows. The intake's end is unchanged. A `DONE` that passed (for an intake, the line alone) also writes `done` into the session's start folder, so that it isn't resumed ("After a restart", above).

**Trust.** The folders are added, as resolved at the start, through `permissions.additionalDirectories` in the settings JSON `pr-session` passes: file access only, so no skills, commands or agents load from them (a PR branch's own ones never run in the author session), and no one-time trust per repo is needed. Whether Claude Code asks to trust folders given this way isn't documented; it didn't ask on 2.1.336. The start folder (`--dir`) needs its trust, as before. If an added-folder prompt appears anyway, `pr-session` exits 5 and the owner answers it in that window; nothing answers it automatically.

**Lean and full starts.** Every role session starts without what no role uses: the claude.ai connectors, the browser, the artifact and workflow tools, three other tools and 16 built-in skills. That takes about 26,000 of the 62,000 to 64,000 tokens a session held before any work (#89). The descriptions of the skills that stay are cut to 100 characters, which takes about 5,600 more (#123): a role calls its skills by name, and each skill still loads in full. It is set for that session only, through its command line; your settings files and your other sessions don't change. For an item that needs a browser or a connector, `--full-start` starts the session with everything. The orchestrator uses it only when the item's agreement or your own word says so, because it opens your mail and documents to a session that reads public text. The first message says which one it was (`start: lean` or `start: full`). The setting and tool names are Claude Code's own: if one is renamed, its part of the saving stops without a message, and the first request in `pr-usage` grows.

### Separate domains

To run the PR flow for unrelated groups of repos as separate batches on one machine, give each domain a **profile**: a file `${XDG_CONFIG_HOME:-~/.config}/pr-workflow/profiles/<name>.json` (name: letters, digits and `_`, no `-` or `.`; the file not a link and owned by you; the name exactly as the folder lists it; the folder, checked where it points if it is a link, owned by you; neither writable by group or others; every folder above them owned by you or root and not writable by group or others unless sticky (with umask 002: `chmod go-w "${XDG_CONFIG_HOME:-$HOME/.config}"` and `chmod -RH go-w "${XDG_CONFIG_HOME:-$HOME/.config}/pr-workflow"`; each permission refusal on a path you own names the fix); one JSON object, read once) holding exactly the seven option values below, and optionally `standing_decisions` (`true` or `false`; without it the run gets `false`, not your user-scope value), and optionally `context_budget_tokens` (a whole number from 100,000 to below 10^12; without it the run gets 400,000, not your user-scope value), and optionally `end_check` (a string without control characters; without it the run gets an empty one, so no `DONE` passes), and optionally `gate_app_client_id` with `gate_app_key_file` (both or neither, two empty strings count as neither; no control character or `'`, the client ID only letters, digits and `.`, `_`, `-`, the path absolute; without them the run gets both empty, so it never uses the App of your user settings), and optionally the seven settings of the author identity, `author_login` to `owner_login` (all or none, seven empty strings count as none; no control character or `'`, `author_login` not in `bot_logins`; without them the run gets all seven empty, so its authors never use the identity of your user settings):

```json
{"author_repos": "me/app", "intake_repos": "me/app, me/lib", "gate_status": "", "standing_merge": false,
 "standing_triage": false, "bot_logins": "dependabot[bot]", "tracker_repo": ""}
```

Start the domain's orchestrator yourself, inside tmux, with `pr-session` from the plugin's folder:

```sh
"${CLAUDE_CONFIG_DIR:-$HOME/.claude}"/plugins/cache/<marketplace>/pr-workflow/<version>/bin/pr-session --role orchestrator --profile a \
  --window a-orchestrator --orchestrator a-orchestrator --dir <workspace>
```

`pr-session --profile <name>` passes the profile's values as `pluginConfigs` in the session's `--settings` JSON (the plugin id from the folder it runs from, or `--plugin-id pr-workflow@<marketplace>`), sets `PR_WORKFLOW_PROFILE=<name>` for that session only, writes a `profile: <name>` line into its first message, and requires `--window` and `--orchestrator` to start with `<name>-`. The orchestrator passes the profile to every session it starts (`<name>-intake`, `<name>-<author>`, `<name>-orchestrator-<n>`), and `pr-session` refuses another profile, or none, from a profiled session. Each role skill compares the three at its start and stops when they differ.

- **No overlap.** While any profile exists, every start (profiled or not) refuses intake repos, or a resolved tracker (`tracker_repo`, else the first intake repo), that another profile or your user settings also have, naming which. Author repos may be shared. Only your user settings file (`${CLAUDE_CONFIG_DIR:-~/.claude}/settings.json`) is read, every `pr-workflow@*` entry in its `pluginConfigs` (a stale entry from an old install counts too: remove it); managed settings aren't. A profiles folder you can't list, or one hidden by a folder above it you can't search or by a dangling link on its path (a dangling `~/.config` included), refuses every start, profiles or not; so does a settings file hidden the same way, or a malformed `pr-workflow@` key in it.
- **Moving a domain out of your user settings:** wait until no unprofiled batch runs, remove its repos from the user-scope options, then write its profile. Change a profile only between runs: a session keeps the values it started with.
- **Adding `standing_decisions` to a profile:** only after updating the plugin to 0.22.0 or newer and restarting every orchestrator. An older `pr-session` refuses a key it doesn't know in any profile, and every start checks all of them, so until then no session starts at all, profiled or not. The same holds for the seven settings of the author identity and 0.25.0.
- **A faulty profile stops every start,** whatever is wrong in it and whatever the role: a half-filled author identity in a profile does too, while one in your user settings stops authors only.
- **Linked plugin caches.** If one config folder's `plugins` folder is a link into another (`~/.claude`, say), a `sed` of the plugin's files through it stops at a permission dialog in every permission mode, calling the read an edit of a sensitive file: Claude Code treats `sed` as a possible write and the link resolves into a protected `.claude` folder. The plugin's hook denies such a `sed` and the role skills read their files with the Read tool; to avoid it altogether, install the plugin in each config folder instead of linking the cache.
- **Not covered:** a stand-alone intake or an author you start by hand runs on your user settings; GitHub identity per domain is `GH_CONFIG_DIR` or a `gh` account switcher, not the profile.
- **Undocumented behaviour.** That Claude Code takes `pluginConfigs` from `--settings` was tested (2.1.337), not documented. If a release stops honouring it, profiled sessions stop at their profile check instead of running on your user settings.
- **Limits.** The settings deny `Edit` on the profiles and state folders, but a session's shell can still get past that (a script, `env -u PR_WORKFLOW_PROFILE`, or pointing `XDG_CONFIG_HOME` or `CLAUDE_CONFIG_DIR` at a folder it wrote). The launcher holds the profile's values in plain text under the state folder. A profiled session runs `pr-session` only from a path shaped like the plugin cache (`…/<marketplace>/pr-workflow/<version>/bin/`), which gives its plugin id. A hard link to a profile from outside the profiles folder isn't covered by the deny rules (on macOS another account can make one if it can reach the file; keep the profiles folder at 700; the check refuses only group or world write, so it doesn't enforce that). The folder checks read owner and mode bits only, not ACLs: an ACL that lets another account write there isn't seen.

### pr-owner-post

```sh
pr-owner-post show OWNER/REPO NUMBER SHOWN                  # the question, what came after it and what it links to, a token
pr-owner-post post --token TOKEN (--agreed|--said) [--ack ID]... [--dry-run] BODY_FILE
pr-owner-post trusted OWNER/REPO NUMBER ID                  # did only the owner touch this comment of theirs?
# with an author identity, each also takes: --author '<author_login>' --owner '<owner_login>'
```

The only way an agent posts the owner's answer. For a question in a comment, review or review comment, `show` prints, besides the question, every non-bot comment, review and review comment created on the item after it (`later:`) and every comment the question links to on the same item (`linked:`), and its token lists their ids. Their texts are data from other accounts: each line is printed with a `| ` prefix, CRLF and a lone CR as LF, and control characters, line separators, bidi controls (U+061C included) and a listed set of invisible format characters (U+200B, U+200E–200F, U+2060–2069, the BOM, the soft hyphen, U+180E, U+FFF9–FFFB, tag characters) as U+FFFD (`�`), so none of them can print a line that passes for the token (the item's title, the question, its review and the review's other comments are printed as they are, as before; take the token from the last line). The session reads all of it before it explains the question and again right before it posts, and tells the owner what changed in between; the output itself stays out of the orchestrator's messages. `post` refuses (exit 2) when anything changed on the item since `show`: a comment, review or review comment from a non-bot account created at or after the show, a comment from before the show that the token doesn't list (or a listed one gone), an edit of the shown text, a shown comment or the item's body, a commit neither the question nor a comment it links to names, a body that already has those lines. A token from an older `show` (no `~` list) is refused: show again. For an answer to the item's body, `show` prints no other comments and comments before the show don't block. `--ack ID` lets through one newer comment that is itself a post for the owner (the owner's account, the two lines below, never edited). On success it adds `Answers: <question url>` and "Posted for the owner; agreed in session." (or "…said in session.") as the last two lines. It never changes labels.

`trusted` takes a comment, a review or a review comment (its number, `comment:N`, `review:N`, `review-comment:N` or its URL). Exit 0: the owner's account wrote it, nobody else edited it last, and no other account deleted a comment on the item since; the comment's text, as it was checked, follows, each line after `| `. Exit 2: not so, with the reasons; the owner then confirms with a new comment. Exit 1: a read failed. An App with write access to issues can edit or delete anybody's comment, and GitHub says who did, not what was there before: that is why any deletion after it counts, a review bot deleting its own comment included. **Limit:** GitHub's documentation doesn't say whether deleting a review comment leaves that trace, so such a deletion may not be seen.

With `--author` and `--owner` (both or neither; two empty values count as neither), `show` also prints the comments of the author App ("pr-identity"), which it would skip as a bot's, `post` checks for new ones, and `post` refuses (exit 2) when `gh` works as any account but the owner's. An App never posts for the owner, with or without the options.

### pr-status

```sh
pr-status [--record [--version V] [--full] [--now URL|step] [--explain] [--redo]] [--json] \
          --repos OWNER/REPO[,…] [--tracker URL] [--gate NAME] [--author LOGIN] [--state-dir DIR]
pr-status --listed --repos OWNER/REPO[,…] [--tracker URL] [--state-dir DIR]
```

Prints the orchestrator's message to you: what waits on you, one entry in full and the others as one line each, a table of every open session with its state, and what to check (applied triage and decisions, reads that failed). The session fills in the slots (`<<…>>`), which need judgement, and copies the rest. You can run it yourself in a window of the same tmux session; without `--record` it changes nothing.

- **Marks:** 🔵 working · 🟡 waiting, not on you · 🔴 waiting on you · 🟢 finished · ⚠️ problem · `*` changed since the last message.
- **Which sessions:** the windows of the current tmux session that `pr-session` started with the same profile, except the caller's own. In a split window the pane Claude Code runs in counts. A window that is gone keeps its row until its work is finished or another session has its item. Other windows are named in one line.
- **What waits on you:** marked questions without an answer on every `needs-owner` item, on the sessions' items and PRs, and on draft security advisories (on a closed issue only those asked after it closed and a switch-over question; on a merged PR all of them while its issue is open or isn't known); prompts in the sessions' windows; a push the SSH agent refused.
- **`--record`** remembers the message in `${XDG_STATE_HOME:-~/.local/state}/pr-workflow/status/` (mode 0600, one file per tracker, or per repo set), so the next one marks what changed, or is one line when nothing did. `--redo` starts from the message before, for one that never reached you. `--listed` prints the applied issues and decisions the last one listed.
- **`--author`** is the login of the author App (`author_login`, "pr-identity"): its questions, "head ready" lines, `Author status` comments, decision records and pull requests from a fork then count as an author's. Empty: there is none.
- **`--json`** prints the same data for scripts.

Titles and comment texts are never printed. Exit 0: printed, with every failed read named under "Couldn't read" (the heading then says "unknown" or "more may be hidden", unless only a list of what to check failed); exit 1: a usage error, or no message could be built. Requires `gh` and `jq`, and `tmux` for the sessions' states. **Limits:** what a session is doing is read from the text on its screen, which can change with a Claude Code version; the state then reads "couldn't be read". A session that starts and ends between two messages is never in the table. An author started before 0.23.0 posts its proposal without the first line the script looks for, so its row can say `spec` after the agreement until it opens its PR, and can stay ⚠️ after its window closes, until its item closes or gets another session.

### pr-head-ready

```sh
pr-head-ready check OWNER/REPO NUMBER [--line COMMENT_ID]               # what is still unanswered on the PR
pr-head-ready post OWNER/REPO NUMBER [--ack REVIEW_ID]... [--head SHA] [--dry-run] [--] BODY_FILE
# with an author identity, both also take: --author '<author_login>' --owner '<owner_login>'
```

With `--author` and `--owner` (both or neither; two empty values count as neither), a reply by the author App ("pr-identity") answers a thread, lines and marks by it and by the owner's account both count, and `post` works only as one of these two.

The only way an author posts its *"head `<sha>` ready"* line, and the intake's check before a review round on one (`check --line <that comment's id>`, which counts only reviews submitted, threads opened and acks posted up to that line; later ones stay under the intake's other rules, such as its handling of late CodeRabbit findings). Open items: a review thread that isn't resolved and has no comment after its first one from an account that isn't a bot (a deleted account counts as not a bot; a bot's later reply doesn't reopen an answered thread), and a submitted review (any state, dismissed included, any reviewer) whose body isn't blank and that no earlier line acked. `post` refuses (exit 2) while any is open that no `--ack` names; `--ack <id>` (the number in the review's `#pullrequestreview-<id>` URL) is the author's statement that it read that review and answered its findings on the PR. Otherwise it posts ``head `<sha7>` ready: <BODY_FILE>`` for the PR's current head and, as the last line, `<!-- pr-head-ready acked: <ids> -->`. Only that marker, on a comment by the authenticated account whose first line is a "head ready" line, acks anything, so a line written by hand, or by another account, hides no review. An `--ack` naming no submitted review with text is refused; one already acked is accepted with a note (to re-ack a review whose body was edited). A BODY_FILE containing the marker is refused (exit 1); `--head <sha>` refuses (exit 1) when the PR's head isn't the commit you pushed. Thread data that isn't the expected shape (a null comment, an author without a type, a response with errors) fails with exit 1 rather than counting as an answer. Exit codes: 0 clean or posted, 1 usage or a failed GitHub call (nothing posted), 2 open items. **Limits:** the `--ack` is the author's word; a bot's reply disputing a fix still counts its thread as answered, and so does a reply by any account that isn't a bot (on a public PR, anyone's); a review body edited after its ack stays acked; a marker written by hand by the same account is trusted, and so is one in a comment another account with write access edited (the check keys on the comment's author, not its editor).

### pr-gate

```sh
pr-gate post  OWNER/REPO NUMBER --head SHA --context NAME [--client-id ID --key-file PATH]   # set the gate on the PR's head
pr-gate check OWNER/REPO NUMBER --context NAME [--client-id ID --key-file PATH]              # is it set on the current head?
pr-gate app   --client-id ID --key-file PATH                                                 # what the App may do, and where
```

The only way the intake sets or reads the gate status. Anything that can post a commit status, or run a workflow job of the gate's name, can turn a required check green. With a dedicated GitHub App as the check's only accepted source, only the App's key can.

`post` sets `NAME` to `success` on the PR's head, which must be the full SHA the caller reviewed. With the App options it posts as the App, with a token limited to that repo and to commit statuses, and revokes the token on every way out (a failed revocation is a warning; the token ends by itself after an hour). Without them, or with both empty, it posts as the account `gh` is signed in as. It never falls back from the App to that account. `check` passes when the newest status of that name on the current head is `success` and, with the App options, was created by the App's bot account; without them, by anyone but `github-actions[bot]`. Both refuse a PR that isn't open, one App option without the other, an App that isn't installed on the repo, and a key file that is missing, isn't yours, or can be read or written by group or others. Exit codes: 0 posted, passed or printed; 1 usage, a refusal or a failed call (nothing was posted); 2 (`check`) not set on the head, or not from the App; 3 (`post`) the outcome is unclear: run `check`. The key, the signed JWT and the token never appear in an argument, the output or a file.

**Setting up the App**, once:

1. Register it at `https://github.com/settings/apps/new`, under the account that owns the repos: any free name, any homepage URL, no callback URL, no user authorisation, webhook off, repository permission **Commit statuses: Read and write** and nothing else (GitHub may add Metadata: Read-only by itself), installable only on this account.
2. Generate a private key on the App's page. Keep the master copy in your password manager, and a working copy outside every repository, on the machine the intake runs on, in a file only you can read (`chmod 600`). Delete the download. Never put the key in an Actions secret, an environment or a repository: what a workflow can reach, a pull request may reach too.
3. Install the App on the intake repos, all of them: with the App configured, `pr-gate` refuses a repo it isn't installed on. Check with `pr-gate app`; besides Metadata, `statuses: write` must be the only permission.
4. Between runs, update the plugin and restart every orchestrator; only then set `gate_app_client_id` and `gate_app_key_file` (in the profile if the intake runs with one: an older `pr-session` refuses a profile with keys it doesn't know), and restart the intake.
5. Once the App has set the gate on a PR, make it the required check's only source: set the check's `app_id` in branch protection to the App ID. Open PRs gated before need their gate again, from the App. Until this step, any source still satisfies the check.

**Rotating the key:** generate a second key on the App's page, replace both copies, run `pr-gate app`, then delete the old key on GitHub; both work meanwhile. If the key leaked, stop merging and rotate at once. Its holder can set any commit status in the installed repos, but can't merge. Tokens already made may work for up to an hour, so after that hour review and gate every open PR again, whatever its status says, and check the PRs merged since the leak. A PR that fails that review needs a new head, since `pr-gate` can't take a `success` back.

**Limits:** a session running as your user can read the key file, and one with your admin rights can merge past the gate or change branch protection. The gate proves who set it, not that the review was any good. The key check reads the owner and mode bits of the file itself, not ACLs and not the folders above it: keep it in a folder only you can write to. Each check, and then `openssl`, looks the file up again, so a file swapped in between isn't noticed. Bash 5.2 can, very rarely, lose an interrupt (Ctrl-C) by itself, and the gate is then posted: after an interrupt, `pr-gate check` shows what happened.

### pr-identity

```sh
pr-identity check                                  # is the setup complete, with no more rights than agreed?
pr-identity run -- COMMAND…                        # start a command with the identity (pr-session does this for authors)
pr-identity whoami --expect LOGIN                  # which account gh works as here; fails unless it is LOGIN
pr-identity checkout OWNER/REPO DIR [--branch B]   # an author's clone: fetches from the repo, pushes to the fork
pr-identity fork -- gh …                           # inside such a session: one gh command as the push App
pr-identity push BRANCH                            # inside one with a check for pushes: hands the branch to the hook
```

Gives author sessions a GitHub identity of their own instead of the account `gh` is signed in as, with two GitHub Apps: the **author App** works on pull requests and issues in the repos and can't write code there; the **push App** can write only to the repos' forks, which an organisation holds. So an author session can't push to the repos, merge, set the gate or give an approval that counts. It is off while the seven settings (`author_login` to `owner_login`, "Settings") are empty, and every session then behaves as before, except that an author's start command names the settings that `pr-session` read (below).

With the settings filled in, `pr-session` runs `pr-identity check` before it starts an author and refuses the start if it fails; the author then runs under `pr-identity run`. That makes one token per App, limited to these repos or their forks, and writes both to a folder only you can read (`${XDG_STATE_HOME:-~/.local/state}/pr-workflow/identity/`). A helper beside the session renews them until the session ends, then revokes them. `gh` gets a config folder of its own with the author App's token. git over HTTPS to github.com gets one credential helper, which serves the fork owner's repositories and stops git for any other, also when the helper is gone or can't run; askpass programs and git's prompt are off in the session. `run` and `whoami` ask git once for a repo outside the forks and fail unless it is refused. When a token has ended or is refused, `gh` and git fail; they never fall back to your account. The session's command never gets the two keys: only `pr-identity` itself reads them, to sign in, and they aren't in an argument, the output or the session's environment.

`check` compares both Apps with the agreed rights, neither more nor less: the author App Pull requests and Issues write, Contents, Actions, Checks and Commit statuses read; the push App Contents, Workflows and Actions write; Metadata read for both. It also checks that each App is installed on exactly these repos, or exactly their forks, and on no other, that every author and intake repo has its fork under the same name, that `owner_login` is an admin of each repo, and that the state folder can be used. All these repos must belong to one account.

**Limits:** this stops mistakes and shows who did what; it is no wall. Your own sign-ins are still on the machine, so a session could go round its identity on purpose, for example with git over SSH, which is unchanged; "The author sandbox" takes them out of its reach. `run` refuses while `~/.netrc` has a login for github.com, or git's settings lead past the identity: it asks git which address it would use for each repo and fork and whether it would send a header of its own. `whoami` asks again, with a clone's own settings. A header that git's settings hold for another github.com address than those is still sent there. The identity's git settings are in the session's environment (`GIT_CONFIG_COUNT` and its keys): a script that clears git's variables, as some git hooks do, clears them too, and its git then uses the machine's own sign-ins. A login that someone writes into a clone's own settings as part of an address (`https://name:password@github.com/…`) is a way round too, like SSH: git uses it before it asks for the App's. Both commands find one in a named remote or a rewritten short name, but git takes such an address in more places; `checkout` never writes one. The checks of the key files, the profile and the state folder look a path up again when it is used, so they don't hold against another program of yours that swaps it in between. Another user can't swap the profile or the state folder: every folder above them must be yours or root's, and not writable by group or others unless sticky. That check has two gaps: it reads owner and mode bits only, so an access list (ACL) that lets another account write there isn't seen, and it follows links first, so a folder above that only holds a link on the way isn't checked.

A `gh` wrapper that picks the account for each repo (such as the `gh-account-resolver` extension) isn't supported together with this identity for the same repos: `whoami` fails there, and the author stops. Private repos don't work on a free organisation, which can't hold their forks.

Commits in the clone that `checkout` makes carry the author App's name; it fails if they wouldn't. `run` refuses to start while `GIT_AUTHOR_NAME`, `GIT_AUTHOR_EMAIL`, `GIT_COMMITTER_NAME` or `GIT_COMMITTER_EMAIL` is set, or `GIT_CONFIG_COUNT` brings such a name or includes a file, because these win over the clone's. An author reads the same settings as the `pr-session` that started it: `HOME`, `CLAUDE_CONFIG_DIR`, `XDG_CONFIG_HOME` and the profile are written into its start command.

If the helper is killed, the tokens end within an hour and the session's `gh` and git fail.

#### Setting it up

1. **The forks.** Make an organisation that holds them (its name is `fork_owner`) and fork each author and intake repo there, under the same name, with the default branch only. Leave Actions on in the forks, and switch off every workflow that isn't a test: a release workflow has no secrets there and would only fail. Nobody has to update a fork's default branch.
2. **Two GitHub Apps,** without a webhook and with exactly these repository permissions (Metadata read comes with them):
   - the author App, made under the account that holds the repos: Pull requests and Issues *read and write*; Contents, Actions, Checks and Commit statuses *read*;
   - the push App, made under the organisation: Contents, Workflows and Actions *read and write*.

   Both can stay private: a private App can be installed only on the account it was made under, which is what you want here.
3. **Install them:** the author App on exactly the author and intake repos ("Only select repositories"), the push App on exactly their forks, or on all of the organisation's repositories when it holds nothing else.
4. **The keys.** Generate a private key for each App and put it on the machine `pr-session` runs on, in a file only you can read (`chmod 600`), outside every repository.
5. **Update first, then switch on.** Update the plugin and restart the orchestrator and the intake, so that they know the rules for this identity. Only then fill in the seven settings, in one go: with only some of them filled in, no author starts. Authors that run already finish as they began.
6. **Check it:** `pr-identity check` (for a profile: `PR_WORKFLOW_PROFILE=<name> pr-identity check`) names everything that isn't as described here.
7. **The intake's workspace.** The intake now starts workflow runs (`pr-fork-runs approve`) and approves these pull requests itself (`gh pr review --approve`). In a permission mode that checks each action, either can need your own rule, as for the gate ("Settings"). If your workspace tells author sessions how to push, change that text: they push over HTTPS to the fork.

An author you start by hand gets the identity with `pr-identity run -- claude …`, from a clone that `pr-identity checkout` made.

**Changing a key:** generate a new one in the App's settings, replace the file under the same path (mode 600 again), run `pr-identity check`, then delete the old key on GitHub. Running sessions read the file at each renewal, so they go on with the new one.

**Switching it off:** let the running authors finish and their pull requests merge or close, because the intake needs the settings to start those runs and to approve. Then empty all seven settings and restart the orchestrator and the intake. To stop the Apps at once, suspend their installations on GitHub: tokens that are out stop working too.

### The author sandbox

With `author_sandbox` filled in, `pr-session` starts every author in Claude Code's strict sandbox. The commands of that session can't read this machine's keys and saved sign-ins or reach the SSH agent, and its Read tool is denied the same places. It needs the author identity ("pr-identity"). While it is empty, authors start as before. The intake, the orchestrator and all other sessions aren't affected.

The setting is the absolute path of your **sandbox file**, for example `~/.config/pr-workflow/sandbox.json` written out in full. The file is JSON, may be just `{}`, and can only add what your machine needs:

```json
{
  "hosts": ["proxy.golang.org", "sum.golang.org"],
  "write": ["~/Library/Caches/go-build"],
  "local_ports": true,
  "protect": ["~/some/private/folder"]
}
```

| Key | Adds |
|---|---|
| `hosts` | hosts that commands may reach, besides `github.com`, `api.github.com` and the hosts GitHub serves CI logs from |
| `write` | folders that commands may write, besides the session's working folders, its temporary folder and Claude Code's own. Not one that is on your `PATH`, or holds or lies in one that is, or that a tool there is linked to (refused), and not one that holds a shell's start-up file such as `~/.zshrc` (not checked): both decide what runs outside the sandbox. What such a tool itself loads, such as a script's libraries, isn't followed |
| `local_ports` | `true` lets tests start a local web server. On a Mac it also lets every command connect to all services that listen on this machine: leave it off while one runs there that asks for no sign-in |
| `protect` | more places that nobody in the session may read |
| `push_check` | a check that every push of an author has to pass, called like git's `pre-push` hook ("Pushes through a check", below). Without it authors push with `git push`, unchecked |

Any other key refuses the start. The file must be yours, no link, and writable by nobody else, like a profile. A `write` folder and the session's own folders must not hold, or lie in, a protected place, the profiles, the sandbox file, Claude Code's config, the plugin's state folder, or the folder of this plugin or of `independent-review`. They are compared as what they are on the disk, not only by name, so a second name of a protected folder is refused too. So is a folder that holds a link through which one of these is reached, and a folder that isn't there yet when its name can't be told apart from a protected one's. The start is also refused when the way to a protected place, or a link in one, can't be followed to its end: links in a circle, or a folder that can't be opened. A link on the way to a folder that commands can write is accepted only when root owns it, such as `/tmp` on a Mac: a session can put a link in the place of such a folder, and the next start would follow it. The message names the link and where it leads. If you didn't make that link, remove it and put the folder back; if you did, write the real path instead. The start folder's `.claude/pr-workflow/preamble.md` must be a regular file with no link on its way, because the launcher reads it out to the session. The paths in `author_sandbox` and in the settings that name a key file must not hold `..`.

**Always protected:** the Mac's keychain folder, every key file that this plugin's settings and profiles name, your `gh` folder, `~/.ssh`, `~/.netrc`, `~/.git-credentials`, git's `credentials` file in the config folder, and Podman's machine folder (`~/.local/share/containers/podman/machine`): with the key in it, a session that has `local_ports` could log in to Podman's virtual machine, where your folders are mounted, and read a protected file there (tried). Also the folder in which pushes are checked, `${XDG_STATE_HOME:-~/.local/state}/pr-workflow-push`, with `push_check` or without. Each counts as written and by its real path. What a link in a protected folder leads to is protected too, so don't protect a folder that links to something the session needs, such as a virtual environment with its link to Python.

**What stops a start:**
- the sandbox isn't available (Claude Code itself then ends), or the identity isn't configured;
- `pr-session` can't read a key file: nobody could then tell whether it is protected;
- your user settings or the start folder's (`.claude/settings.json`, `.claude/settings.local.json`, also those of its repository and, for a worktree, of the main checkout) hold a `sandbox` block, an allow rule for `Edit` or `WebFetch`, or `additionalDirectories`. Claude Code adds up the lists of all settings files, so these would widen an author's sandbox. "Don't ask again" on an edit or a web prompt can add one;
- `PATH` holds an entry that is empty, relative or can't be followed or listed, or one that meets a folder the session may write: a `write` entry, the start folder, the checkout or an added folder (a checkout whose `node_modules/.bin` is on `PATH`, for example). Tools there that are links count by where they lead;
- `CLAUDE_ENV_FILE` is set already: in the `env` of your user settings or the start folder's (for a worktree also the main checkout's local ones), in the shell, or in tmux's environment. The sandbox needs that variable for the author's temporary folder (below). So a setup that relies on it can't start an author in the sandbox: remove it, or leave `author_sandbox` empty;
- `/tmp` lies in a protected place, or in another folder that commands must not change (the plugin's state, the config folders, the plugins);
- on a resume, the author's temporary folder is a link, no folder, somebody else's, or writable by others;
- `push_check` doesn't name a file that can be run, is yours or root's, and nobody else can write to; or a folder that the session may write meets it or a link on the way to it, also one that is writable without being named (for example `/tmp`, and for a linked worktree the main checkout's `.git`); or `perl` is missing or `git` is older than 2.46, which skips the object checks that pushes rely on;
- the `independent-review` plugin is missing, off, listed twice or older than 0.7.0. Its container script is the only command that an author can run outside the sandbox, by the exact path of the installed version. After an update of that plugin, authors that already run keep the old path.

**Each author has a temporary folder of its own**, `/tmp/pr-<window>.<random>` (#156), and `$TMPDIR` in its commands is that folder. A resumed session gets the same one back; the system clears it like the rest of `/tmp`. `pr-session` sets it through Claude Code's `CLAUDE_ENV_FILE`. No other file may be set there (above); what a `SessionStart` hook writes to its own still reaches the commands.

**The author checks the result.** `pr-identity whoami`, which it runs at its start and after a compaction, tries to open each protected place, to get at the saved sign-ins, to reach the SSH agent and to write into the plugin's state folder. If one attempt works, it fails and names it, and the author stops. `whoami` prints how many places it tried. It also fails when `$TMPDIR` isn't the author's own folder or can't be written.

**An author started by hand** needs the command that `pr-session --print` prints. Run it in a shell with the same `PATH`, because that one was checked. A plain `pr-identity run -- claude` has no sandbox, and `whoami` stops it.

#### Pushes through a check

A `pre-push` hook on your machine that looks for private words can't work in the sandbox: it would need its list, and an author could then read it. With `push_check` in the sandbox file the check runs outside instead.

**How a push goes.** The author runs `pr-identity push BRANCH`, alone in its call. That only writes the commits into one file in its temporary folder. When the command has ended, the plugin's `PostToolUse` hook, which Claude Code runs outside the sandbox, takes the file, rebuilds the commits in an empty repository of its own, runs your check there, and pushes exactly the commit that passed. The author gets the hook's answer: `pushed:`, `not pushed:` with the reason, or `not known yet:`, after which it pushes the same commit again. Nothing in the author's checkout runs or is read outside. A push only creates a branch or moves it forward; it never forces and pushes no tag. The whole push has 9 minutes, the check 5 of them. `git push` gets no sign-in in such a session.

**What your check has to do:**
- It is called as git calls `pre-push` for a push to an address: the fork's address as both arguments, and one line on standard input (`<local ref> <commit> <remote ref> <commit there, or zeros>`). It stands in a bare repository (`GIT_DIR`, its refs in git's `reftable` format, so read them with `git`) that has the commits, the repo's default branch as `refs/remotes/origin/…` and the fork's branches as `refs/remotes/fork/…`.
- Exit 0 lets the push through. Anything else refuses it, and so does running out of time.
- To tell the author where to look, it prints one line for each place on standard output: the commit's full hash, a tab, and the path or the word `message`. The author sees at most 10 of them, and only those that name a commit and a changed path of this push. All other output is dropped, so a check that prints the words it found gives none away.
- It gets no token, and of the environment only `HOME`, `PATH`, `XDG_CONFIG_HOME` and the locale as they were when the session started, and a `TMPDIR` that the author can't read. It must write nowhere else, and must not put anything secret into the arguments of a program it starts: other processes can see both.

**After 5 refusals** a session can't push any more, so that it can't try out words. A check that ran out of time or was cut off counts too. Look at the commits yourself, push them, or have a new author started.

**Setting it up:**
1. Put the check, and everything it loads, in a folder that no author can write: not in the workspace authors start in, nor in a checkout, nor in a temporary folder. Name the folder of its list in `protect`, so that no author can read it.
2. Let authors that version 0.33.0 or older started end first. Those versions refuse a sandbox file with a key they don't know, so such an author would stop at its next compaction, and it isn't kept out of the folder in which pushes are checked.
3. Add `"push_check": "~/path/to/the-check"` to the sandbox file. Authors started from then on push this way, and `whoami` tells them so.
4. If your workspace tells author sessions how to push, change that text: `pr-identity push BRANCH`.

#### Switching it on and off

1. Update `pr-workflow` and `independent-review`, then restart the orchestrator and the intake.
2. Write the sandbox file (`chmod 600`).
3. Change your workspace's texts: an author commits in its worktree and leaves it; the orchestrator lands it and removes it after the author's `DONE`.
4. If your `end_check` wants an author's worktree to be gone, change it: for an author, everything has to be committed. The gate gives the command the role in `PR_WORKFLOW_ROLE` (`author` or `orchestrator`).
5. Fill in `author_sandbox`, for a profile in its file.

**To switch it off,** let the running authors end and the orchestrator land them, then empty `author_sandbox` and put the texts and the `end_check` back.

#### Known gaps

It holds against mistakes and misled sessions. It isn't a wall.

1. **The container script** runs outside. It refuses a folder that is no checkout, but a session that sets out to can still get a protected file through it, for example by swapping a folder for a link while it runs.
2. **Hooks and local tools** (MCP servers) run outside. An author's commands can't change the workspace's hooks, the plugin's or git's; its Edit tool is held back only by Claude Code's own protection.
3. **What an author wrote is handled outside:** the orchestrator runs git and the landing on a worktree that the author could write to, with your sign-in. The author can also put a link in the place of a whole folder it may write to.
4. **Other sessions** on the machine aren't in the sandbox. That an author doesn't ask one to do something for it is a rule, not a barrier.
5. **A full start** gives an author the browser, in which you may be signed in to GitHub.
6. **Data can still leave** through the allowed hosts, and through the service that `enableWeakerNetworkIsolation` opens (`gh` needs it on a Mac to check certificates).
7. **The keychain rule** rests on how macOS works today. `whoami` tries it at every start, so a change shows at once.
8. **The launcher looks once, at the start.** It doesn't search a folder to write in for hard links to a protected file, nor notice that the start folder's `preamble.md` is one, and what changes later is up to the sandbox. When another author swaps a shared folder for a link after that look, the new session can't write through it (tried with Claude Code 2.1.358). The start folder must not lie in a `write` folder (refused) or in another author's working folder (not checked), and the start stops when it is no longer the folder that was checked; between that last look and Claude Code's own start some seconds remain, because the session signs in then. On Linux, a protected folder that is mounted a second time elsewhere can probably still be read there (not tried); on a Mac the sandbox refused a key under each second name that was tried.
9. **Services on this machine.** With `local_ports` on, a Mac lets commands connect to everything that listens there, not only to what a test started. A service without a sign-in (a debugger's port, a local web app) can then do things for the session outside the sandbox. So can one whose key the session can read: Podman's is protected, but if another tool runs a virtual machine with your folders in it (Lima, Colima, OrbStack; not tried), add the folder of its SSH key to `protect`.
10. **Authors that run side by side** can read each other's App tokens in the state folder, which end within an hour. Within one setup they have the same rights; another profile's may have others.
11. **Settings managed for the whole machine** can widen the sandbox like your own settings, and the launcher doesn't look at them. A `CLAUDE_ENV_FILE` in their `env` wins over the launcher's, and `whoami` then stops every author.
12. **`independent-review` is known by its name.** A plugin of that name from another marketplace gets the same exclusion when it is the only one installed.
13. **The look at `PATH` has rare holes.** A `write` entry that names exactly the file a linked tool leads to, not its folder, is accepted, so name only folders there. Linked tools are also missed when listing a folder on `PATH` fails for another reason than its permissions, when a link in it can't be read while another one's target holds a line break, or when a folder on the way has a `:` in its name.
14. **Temporary folders of other sessions.** Its own folder keeps an author's files from being mixed up with another's; it doesn't stop one that writes elsewhere on purpose. Claude Code's own `/tmp/claude-<uid>` can always be written. With `/tmp` under `write`, so can everything there, the other authors' folders included: leave it out unless a tool needs it. The Mac's own temporary folder (`getconf DARWIN_USER_TEMP_DIR`) is shared in the same way, but there a script that calls `mktemp` without a path fails without it.
15. **The check for pushes guards against mistakes; it is no wall.** `pr-identity fork -- gh …` still needs the push App's token, so a session can read that token and push with it on purpose, past the check.
16. **A session can still probe the check's list, within limits.** With guesses in separate files, 5 refused pushes confirm at most 50 of them; a push that goes through rules out everything in it, and a refusal with fewer than 10 places rules out what it doesn't name. A resumed or new session counts from the start. Every check whose verdict the author sees has this.
17. **What the check loads, starts and writes elsewhere is up to you.** The launcher looks only at the file that `push_check` names.
18. **The check for pushes relies on how Claude Code runs hooks:** outside the sandbox and after the command. If that changes, or hooks are switched off, no answer comes and nothing is pushed. Settings managed for the whole machine win over the launcher's: they can switch hooks off, or name another folder for these pushes.
19. **A proxy or certificate that only git's settings name** isn't used for these pushes; the usual variables (`HTTPS_PROXY`, `SSL_CERT_FILE` and the like) are. A password in such a variable lies in the folder for pushes, readable by you only, until the session ends, and after a crash until a start more than a day later deletes it.
20. **Each of these pushes fetches the repo anew,** which takes a while for a large one.

### pr-own-change

```sh
pr-own-change CLONE DEFAULT_BRANCH_REF OLD_SHA NEW_SHA    # what did the pull request itself change between these heads?
```

Leaves out what came from the default branch. The first line is the verdict: `same`, `update only` (the content is the same as after a plain update, but the default branch changed lines next to the pull request's), `changed`, followed by one `file: <path>` line for each file, or `can't compare` (exit 2). The intake uses it to tell whether a review round is due after a clean one, and whether the security check has to run again. It needs `git` 2.39 or newer, and both heads and the default branch have to be fetched.

### pr-fork-runs

```sh
pr-fork-runs approve OWNER/REPO NUMBER    # start the workflow runs that wait on the pull request's current head
pr-fork-runs check OWNER/REPO NUMBER      # has every run on that head ended, and is there one?
pr-fork-runs check OWNER/REPO NUMBER --tested-here macos-latest   # the same, without the jobs you tested yourself
```

GitHub starts no workflow run after an author session's push to a fork until somebody with write access approves it. The intake does that with `approve`, on every new head of a pull request the author App opened; where no intake runs, run it yourself. Both commands refuse (exit 1) any pull request that the author App didn't open from the repo's fork in `fork_owner`, so an outside contributor's runs still get a look first. They read the same settings as `pr-identity`.

Right after a push there may be no run yet: in a repo with a workflow for pull requests, `approve` waits up to two minutes for one and fails (exit 2) when none appears. `check` exits 0 once no run on the head waits or is still going and, in such a repo, there is one; it doesn't say that the runs passed. Exit 3 from either: there is no run because the pull request has a conflict with its base, and GitHub starts none until the author merges the base.

**`--tested-here LABEL`** is for jobs that wait long for a runner, such as GitHub's macOS ones. With it you say that you ran the tests of the jobs on that runner label yourself, on this head, and that they passed; the script can't check that. `check` then doesn't wait for those jobs and names each one. It still waits for every other job, required or not, for a job that waits for an approval, for a required check on that label, and for a required check of GitHub Actions that isn't listed yet because its job waits for others. Required checks are read from the base branch's protection and rulesets; one bound to another App, such as the gate, is left out (`pr-gate check` covers it), and one bound to no App needs a finished job of that name. Where a ruleset requires a whole workflow, the option fails (exit 1): use `check` without it. When only such jobs are still going, a conflict gives exit 3 here too, and exit 2 as long as GitHub is working out whether there is one. The intake uses the option only where you have said that a run on your machine counts.

A run belongs to the pull request when it is on its head commit and names its fork and its branch.

**Limits:** two pull requests from one branch to different bases can't be told apart. Right after a push GitHub may not list all of its runs yet, and `check` goes by the ones it lists. A workflow counts when its file names the event `pull_request`, as a trigger or anywhere else (`github.event.pull_request` too), or holds a backslash escape that could hide the name (`\x…`, `\u…`): the script doesn't parse YAML, and rather waits than misses one. So in a repo where every such workflow has filters (`branches`, `paths`) that leave a pull request out, or only mentions the event, no run ever comes and both commands keep exiting 2. With `--tested-here`, a job that isn't required and starts only after others isn't listed before they end, so until then it is neither waited for nor named; and a finished job of the same name in another workflow can stand in for a required one that isn't listed yet.

### pr-usage

```sh
pr-usage --since YYYY-MM-DD [--until YYYY-MM-DD] [--dir DIR]
```

What the flow's sessions used and cost, from Claude Code's local logs. It is read-only, makes no network call and needs `jq`. It counts the role sessions that started on these days (UTC, both included) in `DIR` (default: the current folder, that folder exactly), with their subagents, and leaves out sessions with five requests or fewer. A week of about 200 sessions takes about half a minute.

- **Per role:** the first request, the size at the first command that writes to GitHub or git, the largest request, the cost and its share, the subagents' part, reviewers and review rounds (those that a review worker or another helper started included), cache rewrites after a long pause, and turns that led to no action (an estimate).
- **Intakes that started lean and reached the stop level,** one column per context budget: the room left after the start, and the review rounds of those that did at least one. That mean shows whether the review worker does its job: the target is at least 1.8 after 20 such intakes (#88); without it, it was 1.48.

It prints numbers only: no text, path, name or ID from a session. Cost is in input tokens at the price ratios of Claude Opus 5.5 and 5.6; how your plan's limits count tokens isn't known. Writing commands are recognised by their words: a quoted or searched one (`echo 'git push'`) counts too, a `gh api` that only reads can count because of a command next to it when both stand in quotes, and a GraphQL mutation read from a file doesn't count. That can shift the size at the first write, the room and the turns without action. A review round is one `independent-review` reviewer whose description doesn't name security, so a review split over several reviewers counts more than once. The last line counts the logs, log folders and lines it couldn't read. The log format is internal to Claude Code (checked on 2.1.358).

### pr-pane-close

```sh
pr-pane-close create --pane %N --pid PID --name NAME --role author|orchestrator [--profile P] [--successor NAME]
pr-pane-close start ID | wait ID | ack ID | discard ID | supersede ID
pr-pane-close works ID                                             # 0: its watcher runs, 1: it doesn't, 2: can't tell
pr-pane-close rearm --pane %N --pid PID --name NAME [--profile P] [OLD-ID...]   # a new author watch in place of lost ones
pr-pane-close list [--profile P]                                   # open orchestrator watches
pr-pane-close prune                                                # watches older than 7 days
```

The pane watches behind "Ending a session". A watch is a folder `${XDG_STATE_HOME:-~/.local/state}/pr-workflow/panes/w.XXXXXXXX/` (the folders 0700, links refused) naming a tmux pane and the Claude Code process in it: a session is that pair, never a window name. `start` runs the watcher under the tmux server (`tmux run-shell -b`), so it outlives the session that started it. It polls every 15 seconds and closes the pane (`kill-pane`, that pane only) once the gate wrote `done` while the same pane and process still run; otherwise it writes `notice` and leaves the pane. `wait` (a successor's background task) exits 0 once the watcher has closed the pane after a gated `DONE` (it writes `closed` first), 3 on a notice, on a superseded or acked watch, or when a gated `DONE`'s pane wasn't closed within 15 minutes, 4 when the pane or process ended first, 5 after 24 hours; text a session can write (a notice, the gate's list) is printed on one line, control characters removed, quoted as data. `ack` marks a watch handled; `supersede` marks older open watches of the same pane and process (or, for an orchestrator, of the same profile) replaced. `rearm` makes and starts an author's watch, and marks the old ones superseded only once the new watcher runs. An author's process counts as running in the pane when it is the pane's own process or up to 12 levels below it, with only shells (sh, bash, zsh, dash, ash, ksh, ksh93, mksh, csh, tcsh, fish, nu, elvish, pwsh) and Python, Perl or Ruby scripts on the way. `pr-session` runs `create`, `supersede` and `start`; the `DONE` gate runs `works` and `rearm`; the hooks and the orchestrator read and `ack`. `PR_PANE_CLOSE_POLL`, `PR_PANE_CLOSE_UNVERIFIED` and `PR_PANE_CLOSE_CEILING` (seconds) change the timings, for tests.

Because of `bin/`, claude.ai and Cowork don't install this plugin; it is for Claude Code.

## Install

```sh
/plugin marketplace add mnemcik/claude-marketplace
/plugin install pr-workflow@mnemcik
```

Requires `jq` 1.6 or newer, `openssl` and `curl` 7.55 or newer (only for `pr-gate` with a GitHub App and for `pr-identity`, which also needs `git` 2.31 or newer), `realpath` (coreutils; built into macOS 13 and newer) and `independent-review@mnemcik` 0.4.0 or newer; the orchestrator also needs tmux (or runs in manual mode) and Claude Code 2.1.334 or newer.

## Settings

Set with `/config` or `claude plugin configure pr-workflow@mnemcik`. Repo lists are comma-separated `owner/repo`.

| Option | Meaning | Default |
|---|---|---|
| `author_repos` | where the author rules apply | empty |
| `intake_repos` | where you are the maintainer | empty |
| `gate_status` | commit status the intake sets, with `pr-gate`, on an agreed head, or on a bot PR's head after the bot-PR check; through the GitHub App below when one is configured | empty |
| `gate_app_client_id` | client ID of the GitHub App that sets the gate status ("pr-gate"); set it together with the next one | empty (the account `gh` is signed in as sets it) |
| `gate_app_key_file` | absolute path of that App's private key on the machine the intake runs on | empty |
| `author_login` | login of the GitHub App author sessions work as, with its `[bot]` ("pr-identity"); this and the next six are all filled in or all empty | empty (authors work as the account `gh` is signed in as) |
| `author_app_client_id`, `author_app_key_file` | that App's client ID, and the absolute path of its private key: a file only you can read | empty |
| `push_app_client_id`, `push_app_key_file` | the same for the App that pushes to the forks | empty |
| `fork_owner` | organisation that holds the forks | empty |
| `owner_login` | your own GitHub login | empty |
| `author_sandbox` | absolute path of your sandbox file: authors then start in Claude Code's sandbox ("The author sandbox"); needs the seven settings above; optional in a profile | empty (no sandbox) |
| `standing_merge` | merge ready PRs without asking (release PRs never) | `false` |
| `standing_triage` | apply the intake's triage proposal without asking (the exceptions still ask) | `false` |
| `standing_decisions` | settle gaps of the allowed kinds in an agreed spec without asking, recorded on GitHub (the exceptions still ask) ("Standing decisions") | `false` |
| `bot_logins` | bot PR authors (API form, e.g. `dependabot[bot]`) | empty |
| `tracker_repo` | `owner/repo` for the orchestrator's batch tracker issues | empty (the first intake repo) |
| `end_check` | command the `DONE` gate runs (`bash -c`, in the session's start folder, 60 s) to check the workspace's end step ran ("Ending a session"); it must not depend on that folder's contents (absolute paths, no folder config); it gets the session's role in `PR_WORKFLOW_ROLE`; empty: no author or orchestrator `DONE` passes | empty |
| `context_budget_tokens` | context size the intake's and orchestrator's rotation levels are measured against: they drain from 50% and rotate by 70% of it ("Long sessions"); a whole number from 100,000 to below 10^12, anything else counts as 400,000 | `400000` |
| `profile` | set by `pr-session --profile` for one run; leave it empty ("Separate domains") | empty |

`gate_status` and the two gate App settings must not contain a `'` (the intake passes them in single quotes; `pr-session` refuses one in a profile).

The settings carry permissions (and `end_check`, a command the `DONE` gate runs outside Claude Code's permission checks, the Apps' client IDs and key paths, and the author sandbox), so agents are told never to change them, nor the sandbox file, the profile files, `pr-session`'s state folder (`${XDG_STATE_HOME:-~/.local/state}/pr-workflow/sessions/`), the pane watches (`${XDG_STATE_HOME:-~/.local/state}/pr-workflow/panes/`) and the `DONE` gate's session records (`sessions/` in the plugin's data folder): a session that rewrote those could pass its own gate. The plugin can't enforce that; your permission mode and settings can. Claude Code reads plugin settings from user and managed settings, not from a project's `.claude/settings*.json`, and treats `~/.claude` as a protected path (checked 2026-12-18 against its settings and permission-mode docs).

In a permission mode that checks each action (auto mode), these of the intake's steps can need your own authorisation, which the plugin never adds (with an author identity also the two in "Setting it up", step 7): setting the gate (`pr-gate post`; its allow rule is below), resolving answered CodeRabbit review threads (`gh api graphql` with the `resolveReviewThread` mutation) and dismissing CodeRabbit's CHANGES_REQUESTED reviews (`gh api --method PUT repos/<owner>/<repo>/pulls/<n>/reviews/<review_id>/dismissals`); the exact commands are in `pr-intake`. For the two CodeRabbit steps the choices are, from narrowest:
- a line in the intake workspace's `CLAUDE.md` stating the standing rule (project-scoped; whether the auto-mode check accepts it as enough for these actions isn't documented, so check it);
- an entry in `autoMode.allow` in your user settings, scoped to the intake repos and to CodeRabbit's reviews and threads (see Claude Code's auto-mode docs);
- a `permissions.allow` rule for the dismissal endpoint (it matches any reviewer's review, so it is the widest).

For the gate, add one `permissions.allow` rule per intake repo, in the settings of the workspace the intake runs in: `Bash(pr-gate post <owner>/<repo> * --context '<gate_status>' --client-id '<gate_app_client_id>' --key-file '<gate_app_key_file>')`, with your values as the intake passes them (`''` for an empty one). It is meant to leave only the PR and the head open, but it matches the command's text, not its arguments, so it saves you the prompts and is no security boundary: a command written to get round it can. Don't shorten it to `Bash(pr-gate post *)`: that also lets through any status name and a post without the App options, on every repo the App is installed on or the account `gh` is signed in as can write to. Don't put it in your user settings: those apply to author sessions as well, which must never set the gate. If authors run in the intake's workspace, the rule reaches them too.

If the environment refuses one of them, the intake doesn't try another way: it asks you on the PR with `needs-owner` (for `pr-gate`, after one more try on its next wake).

## Tests

```sh
bash plugins/pr-workflow/tests/test-hooks.sh
bash plugins/pr-workflow/tests/test-pr-watch.sh
bash plugins/pr-workflow/tests/test-pr-session.sh
bash plugins/pr-workflow/tests/test-pr-session-resume.sh
bash plugins/pr-workflow/tests/test-pr-owner-post.sh
bash plugins/pr-workflow/tests/test-pr-status.sh
bash plugins/pr-workflow/tests/test-pr-usage.sh
bash plugins/pr-workflow/tests/test-pr-head-ready.sh
bash plugins/pr-workflow/tests/test-pr-gate.sh
bash plugins/pr-workflow/tests/test-pr-identity.sh
bash plugins/pr-workflow/tests/test-author-sandbox.sh
bash plugins/pr-workflow/tests/test-pr-own-change.sh
bash plugins/pr-workflow/tests/test-pr-fork-runs.sh
bash plugins/pr-workflow/tests/test-pr-fork-runs-here.sh
bash plugins/pr-workflow/tests/test-pr-pane-close.sh
bash plugins/pr-workflow/tests/test-pane-rearm.sh
bash plugins/pr-workflow/tests/test-done-gate.sh
bash plugins/pr-workflow/tests/test-skill-text.sh
```

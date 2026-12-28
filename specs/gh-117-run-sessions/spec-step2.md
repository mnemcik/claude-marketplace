# Spec: list a run's sessions, and bring back a cut-off one (#117, step 2 of 2)

- **Item:** https://github.com/mnemcik/claude-marketplace/issues/117
- **Direction:** https://github.com/mnemcik/claude-marketplace/issues/117#issuecomment-8061238902. Reasons and evidence:
  [analysis.md](analysis.md), "Step 2". Step 1 is merged ([spec-step1.md](spec-step1.md)).
- **Also solved here:** https://github.com/mnemcik/claude-marketplace/issues/145 (R6), because it changes the same start code.
- **Version:** `pr-workflow` 0.32.0 (the next free minor), not breaking.
- **Based on:** `main` at `5cb7858` (0.31.0). Paths are under `plugins/pr-workflow/`.

## What changes

After a restart, `pr-session --list` shows which sessions of the run are running, and `pr-session --resume` opens a cut-off one
again: the same conversation, with the settings, folders, identity and sandbox that a new start gives it. The orchestrator uses
both at its cold start, so cut-off authors go on without a question to the owner.

## Terms

- **Start folder:** `<state>/sessions/prompts/<window>.XXXXXX/`, one per start. Its `session` file (step 1) holds the session ID
  and exists only when the start opened a window.
- **Run:** all sessions that `pr-session` started with the same profile, or all without one.
- **Resumable start:** a start folder with a valid `session` file and a valid `start` file (R1).

## Checked with Claude Code 2.1.358

On macOS, with throwaway sessions, an empty config folder and a local stand-in for the API:

- `claude --resume <id>` together with `--name`, `--settings`, `--no-chrome` and a message after `--` continues the conversation
  under the same ID.
- `claude --resume <id>` of a session that **runs** is not refused: both processes then write to one conversation. So the check
  has to be ours.
- `claude agents --json` lists running sessions by ID, name and process. It does **not** list one that waits at a dialog during
  its start, such as the trust prompt.
- The command line of a running session keeps its `--agent` and its `--session-id` or `--resume <id>`, also under the author
  identity (seen on all eight role sessions of a running batch).
- With an ID that has no conversation, Claude Code ends at once.
- The trust prompt now reads "Trust this folder?". `pr-session` and `pr-status` look for older texts and miss it (R6).

## R1: what a start records

1. Every start in full mode writes the file `start` into its start folder before the window opens: one `key=value` line for each
   argument, with the folders as resolved (`dir` as an absolute path), plus the caller's `HOME`, `CLAUDE_CONFIG_DIR` and
   `XDG_CONFIG_HOME` (empty when unset). No value can hold a line break; the start refuses those already.
2. The `session` file stays as in step 1.
3. The launcher sets or unsets `HOME`, `CLAUDE_CONFIG_DIR` and `XDG_CONFIG_HOME` for every role, as it does for authors
   today. Otherwise tmux's own environment could give an intake or an orchestrator another config folder than the
   recorded one. The command that manual mode prints stays as it is.
4. The `DONE` gate writes the file `done` into the session's start folder when a `Stop` ends with `DONE <its own window name>`
   and the checklist passes. For an intake, which has no checklist, the line alone is enough. The gate blocks and allows as
   before.

## R2: `pr-session --list [--profile NAME]`

One line for each running session of the run, and nothing else on standard output:

`window=<name> role=<role> session=<id> pid=<n or -> pane=<%n or -> status=<status> settings=<yes|no|-> item=<URL or ->`

- **A session runs** when `claude agents --json` lists its ID with a process, or when a process of the user has a role agent
  (`--agent pr-workflow:pr-…`) and its ID (`--session-id` or `--resume`) in its command line. A `pr-identity run` has the same words
  and doesn't count: it is either the helper beside a session, or a start whose call still works on it.
- `status` is what `claude agents` says of that process; `starting` when it doesn't list it (a dialog during the start); and
  `resuming`, without a process, while a call of `--resume` works on the session.
- `pane` is the pane of the tmux server at hand whose process is the session's or an ancestor of it, else `-`.
- `settings=yes` when the process's command line has the role agent and `--settings`; `-` for `resuming`.
- It covers the caller's Claude Code config folder. Sessions recorded with another one are counted on standard error, with that
  folder's path.
- When Claude Code can't be asked, its answer isn't readable, or `ps` fails, it exits 1 and lists nothing: that is never "not running".
- Sessions started by hand, and those of another profile, are never shown.

## R3: `pr-session --resume ID|NAME`

`[--orchestrator NAME] [--full-start] [--profile NAME] [--plugin-id ID] [--state-dir DIR] [--tmux-session NAME [--tmux-socket PATH]] [--check]`.
Any other option is refused. A name means its newest start, by the time of `prompt.md`, which a resume doesn't change. The
recorded profile is used; another one, given with `--profile` or inherited by the caller, refuses (exit 1). A given `--plugin-id` wins over the recorded one.

1. **It goes through the code of a new start.** The recorded values take the place of the arguments, and every check of a start
   runs on them: folders, URLs, branch, profile, author identity and author sandbox. Settings, identity and sandbox are built
   anew from today's configuration. Nothing recorded is executed.
2. **The command** is that of a start, with `--resume <id>` in place of `--session-id <id>`. The message goes into `resume.md` in the
   same start folder, and `launcher.sh` is written anew; `prompt.md` stays as it is, so `pr-status` reads the same facts as before.
3. **The message** says that the session was cut off and runs again, and what comes first: for an author or an intake its rule
   for "after a compaction", for an orchestrator its cold start from step 2. An author or intake also gets an `orchestrator:`
   line, with `--orchestrator` or else the recorded name. No preamble: the conversation has it.
4. **An author gets a new pane watch,** as at a start. An orchestrator gets no watch on the caller's pane: the caller isn't its
   predecessor.
5. **It refuses, says why and opens nothing.** The exit code tells what can be done. **3, 6 and 7 are given only
   when it is certain that the session doesn't run**, because these are the codes after which somebody else may go on with its
   conversation or its item. So the running check comes first, for every ID, also one that no start folder has. (`--check` leaves it out, so there these codes
   say nothing about running.) When several
   grounds hold, the first of this table counts:

   | Exit | Grounds |
   |---|---|
   | 4, **runs** | the session runs (R2), or another call is resuming it |
   | 1, **can't be told, or the name is in use** | whether it runs can't be read; a running session has its name, or the tmux session has a window of that name |
   | 3, **no record** | no start folder has the ID or name, or it was started by an older version and has no `start` file |
   | 1, **not now** | see below |
   | 7, **over** | its `DONE` passed (`done`, R1.4), or its `dir`, checkout or an added folder is gone |

   Exit 1, "not now", is: a newer start exists (for an author one for the same item, for an intake or orchestrator one of that
   role; only starts of the same profile that opened a window count); two start folders hold its ID; another check of a start
   fails (a missing folder is 7, and the checks that need it are left out); the recorded `HOME`, `CLAUDE_CONFIG_DIR` or
   `XDG_CONFIG_HOME` differ from the caller's (the message names the variable and the recorded value; they are compared and
   never taken over, because a session can write the state folder); or the start was a full one and `--full-start` isn't
   given, or the other way round, so that the orchestrator's check of who allowed the full start (its section 8) also comes
   before a resume.
6. **When it opened the window,** the exit codes are those of a start: 0, 5 at a trust prompt, 6 when the window closed at once. For
   6 the message also names a missing conversation as a possible reason.
7. **One at a time.** Before its running check, the call renames `session` to `session.resuming.<its process number>`. A rename
   works for one caller only. At its end it renames the file back, whether it opened the window (then after the watcher's start) or not.
   Every search for an ID or a name reads both files, so a session that is being resumed is never "no record". If the call was
   killed, no process with that number is a `pr-session` any more, and the next call renames the file to its own; a window that the
   killed call had opened is found by the running check. While the file is away the gate makes no watch, as during a start, but it
   still finds the folder to write `done` (it reads both names, and once more when it found neither).
8. **`--check`** runs all checks except those that the running session itself fails (it runs, its name, its window), and changes
   nothing. Exit 0: a resume would go through once the session has ended.
9. **Outside tmux** it refuses unless `--tmux-session` names the session to open the window in (`--tmux-socket`: the server's
   socket, else the default server's). Both also work inside tmux. The call sets `TMUX` to that server for everything it
   starts, so the new window's watch runs there too.

## R4: the orchestrator's rules (`skills/pr-orchestrator`)

- **Section 3, cold start.** Step 3 begins with `pr-session --list`; when that fails, the owner is told and nothing is resumed or
  replaced.
  - **This session** is listed with `settings=no`: start a successor first (section 10).
  - **The intake** is listed with `settings=yes`: it goes on. It isn't listed, but `pr-session --resume intake --check` exits 0: it was
    cut off, and a fresh one starts without the question whether one runs elsewhere, because its state is on GitHub. Otherwise as
    today.
- **Section 3, a new step between "State" and "Start": cut-off authors.** The tracker says which authors should run: the entries that
  aren't ticked and have no later "author ended early", each with the window of its newest "item started" or "author resumed"
  comment.
  - **Not listed, and that comment is older than this tmux server** (`tmux display -p '#{start_time}'`): a restart cut it off.
    `pr-session --resume <window> --orchestrator <this session>`, without asking, and tell the owner which ones. After every resume
    that worked (exit 0 or 5), here and below, post "author resumed: <window>" on the tracker.
    A window that is gone but whose comment is newer than the server is handled as today.
  - **When this resume refuses:** exit 3, 6 or 7: the fallback continuation of section 8. Exit 4, or listed as `resuming`: start
    nothing, and list again on the next wake. Exit 1: the owner gets the message, and no other author starts on that item.
  - **Listed with `settings=no`:** one question to the owner, for all of them together. On his yes, for each: `--resume <window>
    --check`; only when it passes, list again, close its window, wait until `--list` no longer shows it, and resume it.
    When `--check` refuses, with any code, close nothing and start nothing for that item, and tell him why. When the resume after
    the close refuses, the rule above applies. An intake is closed and a fresh one started.
  - **A full start:** when the "item started" comment says so, do section 8's check of who allowed it, then add `--full-start` to
    `--resume` and `--check`.
  - **Manual mode:** no resume; a cut-off author is handled as today.
- **Section 8:** the one exception to "You don't close author windows" is the step above.
- `pr-author` and `pr-intake` stay as they are: the message (R3.3) points to a rule they have.

## R5: README

- `--list`, `--resume` and `--check` with the refusals and exit codes, what is recorded, and what happens after a restart.
- **For restore tools:** call `--resume <id> --tmux-session <name>` for every session. Exit 0 or 5: done. 4: it runs already. 3: not one of the
  run's, or too old: resume it plainly. Anything else: leave it closed and show the message. A call takes up to 20 seconds
  (`PR_SESSION_WAIT`), and calls for different sessions can run side by side.
- "Ending a session": a launcher written in Node that stays running keeps an author's window open too, like a compiled one
  (a point from [the last review of step 1](https://github.com/mnemcik/claude-marketplace/pull/133#pullrequestreview-6516179276)).

## R6: small fixes in the same code

- **#145.1:** the launcher also stops when, without the plugin folders, `PATH` has only empty entries left.
- **#145.2:** the comment on the launcher's environment names `PATH` as the exception.
- **#145.3:** the launcher compares `PATH` entries byte by byte, so a plugin folder with invalid UTF-8 in its name goes too.
- **The trust prompt:** `pr-session` and `pr-status` also know "Trust this folder?". Without this, a start or a resume that waits
  there is reported as started.

## Acceptance criteria

In brackets: the criteria of the [analysis](analysis.md#acceptance-criteria).

1. (9) `--list` shows the running sessions of its profile with the values of R2. It shows none of another profile and none that
   `pr-session` didn't start, also when a window has a role session's name. A session that waits at its trust prompt is shown.
2. (9) WHEN `claude agents` fails or prints something else than a list, THEN `--list` exits 1 with an empty standard output.
3. (10) WHEN a cut-off session is resumed, for each role, with and without a profile, THEN a window opens with the same session
   ID, role, name, folders, settings, profile and config folder as a new start with the same arguments gives, and an author's
   window closes after its `DONE`.
4. WHEN the author identity or the author sandbox is configured, THEN a resumed author runs under it, and a check of either that
   fails refuses the resume. The identity's helper alone never makes a session "running".
5. (11) Each ground in R3.5 refuses with its exit code, also when a later one of the table holds too, names itself, opens no window and leaves the start folder as it was.
6. (12) `--check` passes for a session that runs without its settings, refuses on every other ground of R3.5, and changes nothing.
   Outside tmux, `--resume` without `--tmux-session` refuses; with it, the window opens there, and an author's
   watch works there.
7. (13) WHEN two calls resume one session at the same time, THEN one window opens and the other call refuses. WHEN a call failed
   or was killed before it opened the window, THEN a later one works; WHEN it was killed after that, THEN a later one exits 4 while the
   session runs.
8. (14) An unknown ID or name, and a start by an older version, exit 3 and change nothing; while a session with that ID runs, it is 4, and while
   one has that name, 1.
9. WHEN an author's or orchestrator's `DONE` passes, or an intake ends with its `DONE`, THEN its start folder has `done`. WHEN the
   `DONE` is refused, or carries another name, THEN it hasn't.
10. A recorded value that a start refuses, or a start folder that is a link or somebody else's, is never used.
11. (15) By hand, with throwaway sessions on their own tmux server and real Claude Code: a server is ended in the middle of a run,
    `--list` and `--resume` bring the author back, and its window closes after `DONE`.
12. The three points of #145 and the trust prompt's text are fixed, each with a test.
13. The existing tests pass. Besides setup lines, one assertion changes: the list of files in a start folder gets `start`.

## Different from the analysis

- **`pr-status` keeps its rule** for which windows belong to the run (window name and start folder). The analysis wanted to
  replace it with the session ID. It works after a resume as it is, because name and start folder stay the same, and a change
  there would touch the most intricate script of the plugin for little.
- **Another config folder is refused,** not taken from the record (R3.5). A restore tool sets `CLAUDE_CONFIG_DIR` itself.
- **`--check` names the first ground,** like a start, not all of them.
- **The rename in R3.7 replaces a lock that is held as long as the session lives.** After the call, the session's command line shows
  that it runs.

## Known limits

- Only sessions started after the update can be resumed. Older ones since 0.27.0 are listed.
- After `/clear` or `/branch` a session has a new ID. While it runs it is listed under its old one, by its command line. Cut off, a
  resume brings back the conversation from before.
- The gate writes `done` only in the default state folder, not in one given with `--state-dir`.
- An orchestrator whose `DONE` passed and that the owner then kept working can't be resumed; a fresh one starts.
- A resumed session keeps the rule text that it loaded at its start; its scripts and settings are those of the version that
  resumes it.
- A session can write the state folder, as the README says. A made-up record can at most start a session with values that a start
  accepts; an author in the sandbox can't write there.
- What the session had in its input box, and its background tasks, are gone.
- Changing a restore script to call `--resume` is up to its owner.

## Related issues

Searched 2026-12-28 in claude-marketplace, consigliere, cg-extensions and cg-extensions-registry: the titles of all open issues
and of those closed since 2026-09-29, and the text of all issues for "pr-session", "resume", "session id", "restart", "start
folder" and "launcher". No other tracker was searched. The [table in the analysis](analysis.md#related-issues) still holds.
What is new or changed since:

| Issue | What they have in common | What happens to it |
|---|---|---|
| https://github.com/mnemcik/claude-marketplace/issues/145 (open) | gaps in the launcher that `pr-session` writes | solved here (R6) |
| https://github.com/mnemcik/claude-marketplace/issues/132 (closed) | the launcher cleans `PATH` | limits the design: a resume uses the same launcher code |
| https://github.com/mnemcik/consigliere/issues/456 (open) | identity and sandbox of authors, in the same start code | stays its own; a resumed author gets both (R3.1). An author resumed plainly has neither: `settings=no` shows it |
| https://github.com/mnemcik/claude-marketplace/issues/148 (open) | what the sandbox leaves open during a start | stays its own; a resume runs the same checks and leaves the same open |
| https://github.com/mnemcik/claude-marketplace/issues/126 (open) | windows that `pr-status` misses | stays its own; `pr-status` keeps its rule |
| https://github.com/mnemcik/claude-marketplace/issues/99 (open) | a running session isn't told of a new plugin version | stays its own; see "Known limits" |
| https://github.com/mnemcik/claude-marketplace/issues/51 (open) | a relative `--state-dir` breaks a session's files | stays its own; a resume reads the same folder |
| https://github.com/mnemcik/claude-marketplace/issues/58, https://github.com/mnemcik/claude-marketplace/issues/57 (open) | noticing ended sessions; pausing a run | stay their own; both can use `--list` and `--resume` |

## Work and tests

One pull request: `bin/pr-session` (R1–R3, R6), `hooks/done-gate.sh` (R1.4), `lib/session-state.sh` (R6), the orchestrator's skill,
README, changelog and version files.

- **`tests/test-pr-session.sh`:** the new files, the launcher for each role, R6.
- **`tests/test-pr-session-resume.sh` (new),** with stand-ins for `tmux` and `claude`: criteria 1 to 8 and 10. The command of a
  resume is compared with that of a new start with the same arguments; only the ID option and the message file may differ.
- **`tests/test-done-gate.sh`:** criterion 9.
- **`tests/test-skill-text.sh`:** the orchestrator's new lines.
- Every new check is tried once with its code removed, to see its test fail. All suites run on macOS and in a Linux container.

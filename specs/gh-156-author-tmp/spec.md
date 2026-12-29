# Spec: each sandboxed author has a temporary folder of its own (#156)

- **Item:** https://github.com/mnemcik/claude-marketplace/issues/156
- **Agreed:** https://github.com/mnemcik/claude-marketplace/issues/156#issuecomment-8175747003, with one addition: a value that a
  `SessionStart` hook writes to its `CLAUDE_ENV_FILE` still reaches the commands (second row of the table below, criterion 10).
- **Version:** `pr-workflow` 0.33.0, breaking for setups that set `CLAUDE_ENV_FILE` themselves (R2.1).
- **Based on:** `main` at `81db627` (0.32.0). Paths are under `plugins/pr-workflow/`.

## What changes

`$TMPDIR` in a sandboxed author's commands is `/tmp/claude-<uid>` today, the same folder for every session of the user. After
this change it is a new folder that only this author uses. Two authors that both write `$TMPDIR/pr.md` write two files.

It guards against mistakes. Whether an author can still reach another session's files on purpose depends on the sandbox file's
`write` entries ("What stays open").

## What was tried

Claude Code 2.1.358 on macOS, throwaway sessions with an empty config folder and a local stand-in for the API, **without** a
sandbox (one can't be started inside another):

| Tried | Result |
|---|---|
| `CLAUDE_ENV_FILE` set before the start, naming a script that exports `TMPDIR` | The Bash tool's commands get that `TMPDIR` instead of the one they had, in a new session and after `--resume`. |
| The same with a `SessionStart` hook that appends a variable to the file it gets in `CLAUDE_ENV_FILE` | The hook gets a file of the session's own, not the one set before the start, which stays unchanged. The commands get both the `TMPDIR` and the hook's variable, in a new session and after `--resume`. |
| `CLAUDE_ENV_FILE` in the `env` of settings files too | A settings file's goes before the shell's, also when it is empty there. The order: the main checkout's local file, the start folder's local file, its `settings.json`, the user settings. One in `--settings` goes before all of them, and the hook's variable still arrives with it. |
| Write tool, file in a folder that is no working folder | Asks for permission. |
| The same with the allow rule `Edit(//<folder>/**)` | Writes, and the Read tool reads there too. |
| `mktemp -d` on a Mac with `TMPDIR` set | Ignores `TMPDIR` and uses the Mac's own temporary folder (`/var/folders/…/T`), with a random name. |

The docs describe `CLAUDE_ENV_FILE` as a script that runs before each Bash command in the same shell process
(https://code.claude.com/docs/en/env-vars). They don't say that this holds for sandboxed commands ("Not tried", below).

## Rules

**R1, the folder.** For an author in the sandbox, `pr-session` makes `/tmp/pr-<name>`, mode 700, where `<name>` is that of the
start folder (`<window>.XXXXXX`, random). It uses the real path (`/private/tmp/…` on a Mac) everywhere.
1. A new start refuses when something of that name is there already.
2. A resume uses the same folder again. It makes it anew when it is gone, and refuses when what is there is a link, no folder,
   somebody else's, or one that others can write; `--resume --check` says the same.
3. A start is refused when `/tmp` lies in a protected place, or in another folder that commands must not change (the plugin's
   state, the config folders, the plugins).
4. Nothing removes the folder at the end. It is left to the system's own clearing of `/tmp`, like today's files.

**R2, how commands get it.** `pr-session` writes the script `env.sh` into the start folder, which an author can't change, and
sets `CLAUDE_ENV_FILE` to it and `PR_WORKFLOW_TMPDIR` to the folder, in the launcher and in the command that `--print` prints.
`CLAUDE_ENV_FILE` is also in the `env` of the session's `--settings`, by its absolute path.

1. An author doesn't start while `CLAUDE_ENV_FILE` has a value already: in the `env` of a settings file that the session would
   load, in the shell, or, for a window, in tmux's environment. The settings files go first, in the order above, and an empty
   value there counts as none. The refusal names where it is set, and says to remove it or to start without the sandbox. No
   path is looked at. A resume, with `--check` too, follows the same rule. Settings managed for the whole machine aren't
   looked at (README, known gaps).

The script:

2. makes the folder again if the system cleared it during a long session;
3. exports `TMPDIR`. When a link, no folder or somebody else's folder is there by then, it says so and sets a `TMPDIR` that
   can't exist, so that what is there isn't used and `whoami` fails.

It works in zsh and bash.

**R3, what the author may do there.** The folder is added to the sandbox's `allowWrite`, and `Edit(//<folder>/**)` to the allow
rules, so that the Write tool doesn't stop at a question. Nothing else is opened. It isn't an added working folder, because a
new one can bring up a trust question at each start.

**R4, the check from inside.** When `PR_WORKFLOW_TMPDIR` is set, `pr-identity whoami` fails if `TMPDIR` is another folder (it
names both) or can't be written. Otherwise it prints the line `temporary folder: <folder>`. Without the variable (authors that
started before the update) nothing is checked, so the update stops no running author (compare #153).

**R5, texts.**
- `pr-author`, "The sandbox": temporary files go into `$TMPDIR`, never directly into `/tmp`; the tools other than Bash need the
  written-out path.
- README, "The author sandbox": the folder, and the points of "What stays open".

Intake, orchestrator, authors without the sandbox, and the settings of the plugin stay as they are.

## What stays open

An author can still **write** to these places. This change doesn't close them:

| Place | Why it is open | What closing it takes |
|---|---|---|
| `/tmp`, with the other authors' new folders in it | Only where the sandbox file has `/tmp` under `write`, as in the setup where this was seen | The owner removes the entry. What then fails: whatever writes to `/tmp` by name. One unit test of `mnemcik/consigliere` is reported to. |
| The Mac's own temporary folder (`/var/folders/…/T`), shared with sessions outside the sandbox | Only where the sandbox file has it under `write` | The owner could remove it, but on a Mac every script that calls `mktemp` without a path then fails, this plugin's own suites included. Recommended: keep it. |
| `/tmp/claude-<uid>`, with Claude Code's own files of other sessions | Claude Code's default for sandboxed commands | `CLAUDE_CODE_TMPDIR` per session ("Not taken"). |

So while `/tmp` is under `write`, this change ends mix-ups between authors, but not deliberate changes. Without that entry, no
other sandboxed author should be able to write to an author's folder (step 4 below tries it). **Removing it is the owner's
choice, and this change doesn't depend on it.** Reading isn't limited in either case.

## Not tried: needs a real session outside the sandbox

To be done with the branch's plugin before the merge, by whoever can start one. Steps, with an author sandbox configured:

1. Start two authors with `pr-session`, windows `t1` and `t2`, on a harmless item. In each, run
   `echo "$TMPDIR"; echo "$$" > "$TMPDIR/pr.md"; cat "$TMPDIR/pr.md"`, then `cat "$TMPDIR/pr.md"` again in `t1`.
   Expected: two folders `/private/tmp/pr-t1.…` and `/private/tmp/pr-t2.…`, and `t1` still reads its own number.
2. In `t1`, run `pr-identity whoami --expect <author login>`. Expected: the line `temporary folder: …`.
3. In `t1`, let the Write tool write `<that folder>/w.md`. Expected: no question.
4. With a sandbox file **without** `/tmp` under `write`, start both again. In `t1`, run `echo x > <folder of t2>/x`.
   Expected: refused. Then remove `t1`'s own folder from outside and run `echo "$TMPDIR"; ls -ld "$TMPDIR"` in `t1`.
   Expected: it is there again.
5. End `t1`'s process and run `pr-session --resume t1`. Expected: the same folder, with its files.

If step 1 shows `/tmp/claude-<uid>`, `CLAUDE_ENV_FILE` doesn't reach sandboxed commands. The design then fails as a whole and
comes back as a question. Linux stays not tried, like the rest of the sandbox (#148).

## Acceptance criteria

1. A sandboxed start makes the folder (mode 700, real path); two starts of one window name get two folders.
2. The settings hold exactly one more `allowWrite` entry and one more allow rule, both for that folder.
3. `env.sh`, run by bash and by zsh, exports that `TMPDIR`, makes a missing folder again, doesn't use a link in its place,
   and runs no other file. A `CLAUDE_ENV_FILE` that is set already, in each of the places of R2.1, refuses a start and a
   resume, and the message names the place.
4. The launcher and the printed command set both variables, and the settings hold `CLAUDE_ENV_FILE` by its absolute path, also
   with a relative `--state-dir`.
5. A resume keeps the folder and its files, makes a missing one, and refuses a link, a file and somebody else's folder.
6. A sandbox file that protects `/tmp` refuses the start.
7. `whoami` passes with the right folder, fails with another or a read-only one, and checks nothing without the variable.
8. Intake, orchestrator and an author without the sandbox start exactly as before.
9. All suites pass; the version is bumped in its three places.
10. What a `SessionStart` hook writes to its `CLAUDE_ENV_FILE` still reaches the commands, in a new session and after a resume.
    Shown by the trial above, because Claude Code does it and not this plugin.

## Not taken

- **`CLAUDE_CODE_TMPDIR` for each author.** It would also separate Claude Code's own files. But the messages of 2.1.358 tie the
  place of the sockets that sessions use to message each other to it as well, a long path makes sandboxed commands fall back to
  a shared folder (docs), and a user reports a read-only `$TMPDIR` with it. It is worth a trial of its own.
- **A `SessionStart` hook that writes to `CLAUDE_ENV_FILE`.** Users report that this is lost after a resume
  (issues 52774 and 98933 in anthropics/claude-code).
- **Only a rule in the skill.** The author has to remember it each time, and the mix-up was exactly such a slip.
- **A folder under the home folder.** `/tmp` in `write` wouldn't reach it, but nothing would clear it.

## Related issues

Searched: the titles of all open issues and of those closed since 2026-09-30 in `mnemcik/claude-marketplace` and
`mnemcik/consigliere`, and the text of all issues of the owner's repositories for `TMPDIR`, "temporary folder" and
`/tmp sandbox`. Other trackers were not searched, except for the two reports named above.

| Issue | In common | What happens to it |
|---|---|---|
| #148, what the sandbox leaves open | The shared folder isn't on its list | Stays. "What stays open" goes into the README's known gaps. |
| #155, pushes of sandboxed authors | Changes the same start code and `pr-identity` | Stays, comes after this one. |
| #157, reading the start folders | Same start folder; `env.sh` is one more file in it, and no reader has to know it | Stays, comes after this one. |
| #153, the switch stops running authors | `whoami` gets a new check | Stays; R4 avoids the same effect. |
| #33 (closed), prompt files named by window only | The same kind of mix-up, solved with a random folder for each start | Its outcome is reused: the same name. |
| mnemcik/consigliere#500 (closed), git hooks in the sandbox | Hit the same behaviour of `mktemp` on a Mac | Nothing to do; it supports keeping the Mac's temporary folder under `write`. |
| mnemcik/consigliere#456, the sandbox | Where the sandbox was agreed | R3 adds one folder of the author's own to what it may write. |

# Spec: a role session's plain script names run the version it loaded (#132)

- **Item:** https://github.com/mnemcik/claude-marketplace/issues/132
- **Version:** `pr-workflow` 0.29.1 (a fix; the next free patch). Size: **S**, one pull request.
- **Based on:** `main` at `13a3f54` (0.29.0). Paths are under `plugins/pr-workflow/`.

## Cause

1. While a plugin is enabled, Claude Code adds the plugin's `bin/` folder at the end of the session's `PATH`.
2. `pr-session` opens the new window with `tmux new-window`. For a command from a client that isn't attached, which every
   call from a session is, tmux gives the new window the caller's `PATH` instead of its own. Tried on tmux 3.8 with a
   server of its own: a folder that only the caller had on `PATH` was on the window's, and not in the server's
   environment. `new-window -e PATH=…` doesn't help: the caller's `PATH` still won.
3. So each session hands its list on, and each new version joins at the end. The first folder that has a script answers.
   On 2026-12-28 the orchestrator, the intake and an author each had nine versions, 0.21.0 to 0.29.0, in that order.

## What changes

**R1. The launcher cleans `PATH`.** The launcher that `pr-session` writes for a new window (all three roles, with and without
a profile, lean and full) removes from its `PATH`, before it starts anything, every entry of the form
`…/plugins/cache/<marketplace>/<plugin>/<version>/bin`, with or without a slash at its end. Every other entry stays, in
its order. Claude Code then adds the folders of the plugins that are enabled, in the version it loads.

**R2. Every plugin's folder goes, not only this one's.** Other plugins' scripts are handed on in the same way.

**R3. Nothing else changes:** no rule, setting or option, no script name, and not the command that manual mode and `--print`
print. That command is for a terminal of the owner's, which has none of these folders.

**R4. Documentation.** The README's `pr-session` section says what the launcher removes and why, and that the first start after
the update has to call `pr-session` by the full path of the new version: in a session that is already running, the plain name
is still an old version's, which doesn't clean anything. The changelog entry says the same.

## Acceptance criteria

- **AC1.** WHEN `pr-session` runs with several versions' `bin/` folders on `PATH`, THEN the command that the launcher starts has
  none of them on its `PATH`, and all other entries in their order.
- **AC2.** The same for another plugin's folder, for each of the three roles, and with a profile.
- **AC3.** An entry that only looks similar (`…/plugins/cache/x/bin`, a folder with a space in its name, an ordinary `bin`)
  stays.
- **AC4.** WHEN no such folder is on `PATH`, THEN `PATH` reaches the command unchanged.
- **AC5.** The printed command of manual mode is the same as before.
- **AC6.** By hand, before the pull request opens: a start on a tmux server of its own, from a shell with old folders on `PATH`,
  shows a clean `PATH` in the window; and a short run of the real Claude Code with a cleaned `PATH` finds each script once,
  in the installed version.

AC1 to AC5 are cases in `tests/test-pr-session.sh`.

## Known limits

- Sessions that already run keep their `PATH` until they end.
- A session started past `pr-session` from inside another session, for example with `tmux new-window` by hand, still
  gets the caller's list.
- A version that is installed while a session runs isn't the session's (#99).

## Not taken

- **Full paths in the rules** (`${CLAUDE_SKILL_DIR}/../../bin/…` at each call): it leaves the list growing, touches every call
  in three size-limited skills, and one forgotten call brings the silent fault back.
- **A `SessionStart` hook that puts the loaded version first:** it would also cover sessions started past `pr-session`, but
  runs in every session of every workspace with the plugin and leaves the cause in place. It can be added if such
  sessions turn out to matter.
- **`tmux new-window -e PATH=…`:** has no effect here (Cause, 2).

## Against the sandbox plan

Checked against `specs/gh-456-author-sandbox/` as agreed in
https://github.com/mnemcik/consigliere/issues/456#issuecomment-8130917169:

- The launcher runs outside the sandbox and cleans `PATH` before Claude Code starts, so the sandbox doesn't affect it, and it
  needs no exception and no new setting.
- The plan's check in `pr-identity whoami` (A6) only counts if the loaded version answers. That is what this change ensures.
- The container script's exception (A9) names the exact path of the installed version, so it doesn't depend on `PATH`.
- An author started by hand (A7) uses the printed command in the owner's terminal (R3).
- Its plan's step 0 asks for "a new author session runs the scripts of the version it loaded". AC6 shows it before the merge,
  the first author started after the update shows it in use.

## Related issues

Searched: the titles of all open issues and of those closed in the last 90 days in `mnemcik/claude-marketplace`,
`mnemcik/consigliere`, `mnemcik/cg-extensions` and `mnemcik/cg-extensions-registry`, the text of all their issues, and the links
between them. No other tracker was searched.

| Issue | In common | What happens to it |
|---|---|---|
| mnemcik/consigliere#456, open: author sessions with their own identity, in the sandbox | relies on the loaded version's `pr-identity` | own item; its step 3 can start once this is merged and installed |
| mnemcik/claude-marketplace#99, open: a running session isn't told about a new version | both leave a session on old code after an update | own item; this one only makes a new session consistent |
| mnemcik/claude-marketplace#117, open: which sessions belong to a run | its step 2 may change the same launcher | own item; whichever lands second takes in the other's change |
| mnemcik/claude-marketplace#51, open: `pr-session` leftovers, among them the printed command | same script | own item; the printed command isn't touched here |
| mnemcik/claude-marketplace#102, open: an ordinary session can become the orchestrator | such a session doesn't come from the launcher | own item; its own `PATH` isn't cleaned, but every session it starts with `pr-session` is |
| mnemcik/cg-extensions#106, open: an agent session can't start another one as a window | a window opened from a session gets the caller's `PATH` there too | own item; its solution has to remove these folders as well |
| mnemcik/cg-extensions#45, open: the workflow as an extension | takes over the launcher | own item; it takes this over too |
| mnemcik/cg-extensions#92, closed: tmux sessions get the server's environment | the opposite case: a new tmux *session* takes the server's values | nothing to do; it doesn't change what `new-window` passes on |

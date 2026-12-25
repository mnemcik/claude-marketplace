# Spec — a lean start for role sessions, and `pr-usage` (#89)

- **Item:** https://github.com/mnemcik/claude-marketplace/issues/89
- **Analysis:** [analysis.md](analysis.md) (measurements, options, criteria)
- **Decided:** the four decisions as recommended, in one pull request, size M
  (https://github.com/mnemcik/claude-marketplace/issues/89#issuecomment-8048617298)
- **Agreed:** not yet
- **Not part of this:** the rest of a session's start (#123), a limit on review rounds (#115), #88's rule on repeated
  advisory questions, and its worker. The owner changes `context_budget_tokens` to 450,000 himself after the release.

References are to `main` at `b805d0c` (`pr-workflow` 0.23.0).

## 1. The lean start

`pr-session` starts every role session (author, intake, orchestrator) with the **lean set**, in addition to what it
passes today:

- settings: `disableClaudeAiConnectors: true`, `enableArtifact: false`, `disableWorkflows: true`;
- `permissions.deny`, after today's entries: `ScheduleWakeup`, `ReportFindings`, `ShareOnboardingGuide`;
- `skillOverrides`, each `"off"`: `dataviz`, `claude-api`, `update-config`, `keybindings-help`, `loop`, `schedule`,
  `run`, `eval-builder`, `plugin-authoring`, `fewer-permission-prompts`, `claude-approvals`, `claude-in-chrome`,
  `ship-local`, `steward`, `init`, `workflow-authoring`;
- the flag `--no-chrome`.

Rules:

1. The set is written in one place, in `pr-session`. It is the same for all roles, with and without a profile, and in
   manual mode.
2. It reaches the session only through its command line. No settings file is written.
3. The rest of what `pr-session` passes stays as it is: the message setting, the deny rules, the added folders, the
   profile's values.

## 2. `--full-start`

1. `pr-session --full-start` starts the session with exactly today's settings and without `--no-chrome`.
2. It adds the line `full-start: yes` to the first message, so the session and `pr-usage` can tell. A lean start adds no
   line.
3. It works for every role. It says nothing about the next session: a successor starts lean unless it gets the flag too.

**When the orchestrator uses it** (`pr-orchestrator`, section 8): for an author whose item needs a browser or a
claude.ai connector. Only these say so: the item's agreement, the owner's own word, or an `Author status` by the owner's
account (below). Issue or pull request text by anyone else never does, because the flag gives a session access to the
owner's private data. The "item started" comment on the tracker then says `full start`, and a continuing author of that
queue entry gets the flag again.

**When an author finds out later** (`pr-author`, "Under an orchestrator"): it doesn't work around the missing tool. It
ends early as "Long items" describes, with an `Author status` whose `next:` line says that the step needs a full start and
why. The orchestrator's fallback continuation then starts the next author with the flag.

## 3. The first orchestrator

The README's start command becomes `pr-session`, as it already is with a profile:

```sh
"${CLAUDE_CONFIG_DIR:-$HOME/.claude}"/plugins/cache/<marketplace>/pr-workflow/<version>/bin/pr-session --role orchestrator \
  --window orchestrator --orchestrator orchestrator --dir <workspace>
```

- The orchestrator opens in a new tmux window named `orchestrator`; the owner's own window stays. Outside tmux the command
  is printed, and the owner runs it.
- `pr-orchestrator` section 3, step 1 names this command for both cases. The rule that a session whose `orchestrator:` line
  equals its `window:` line starts at once is there already.
- The old command keeps working: it starts without the lean set, as today.

## 4. `pr-usage`

```sh
pr-usage --since YYYY-MM-DD [--dir DIR]
```

A read-only command that reads Claude Code's local session logs (`${CLAUDE_CONFIG_DIR:-~/.claude}/projects`) and prints
Markdown tables. It needs `jq`, like the other commands. It makes no network call and writes no file.

**Which sessions.** A session counts when its log names one of the three role agents, it started on or after `--since`
(00:00 UTC), and it started in `--dir` (default: the current folder), so that test sessions elsewhere stay out. A session
with five requests or fewer is left out and counted in a line below the table. Size never decides. Subagents belong to the
session that started them.

**Table 1, one column per role:**

| Row | Meaning |
|---|---|
| Sessions | how many, and how many of them were full starts |
| First request | median tokens of the first request |
| At the first write | median tokens at the first command that writes to GitHub or git |
| Largest | median of the largest request |
| Share of the cost | the role with its subagents, of all roles together |
| Cost per session | median, with subagents, in thousand input tokens |
| Subagents | their share of the role's cost |
| Reviewers per session | mean number of `independent-review` subagents started |
| Review rounds per session | mean; a round is counted as in #88 (below) |
| Idle rewrites | number, and share of the role's cost |
| Turns without action | number, and share of the role's cost; an estimate |

**Table 2, for the decision on #88's worker (intake only):**

| Row | Meaning |
|---|---|
| Sessions that reached the stop level | the plugin's context notice (50% of the budget) is in the log |
| Room after the start | mean over these: the stop level minus the size at the first write |
| Review rounds, sessions with at least one that reached the stop level | how many sessions, and their mean; the number to compare with 1.8 |

**Definitions:**

- *Size* of a request: input + cache-creation + cache-read tokens, from the main thread.
- *Cost*, in input tokens: input 1, cache write 2 (one hour) or 1.25 (five minutes), cache read 0.05, output 5. These are
  the ratios of Claude Opus 5.5 and 5.6. The output names them, and says when another model was used in a counted log.
- *Review round*: one reviewer subagent whose description doesn't name a security review. The correctness and the security
  reviewer of one round so count once.
- *Idle rewrite*: a request more than 55 minutes after the previous one that writes more than 40,000 tokens to the cache
  and reads less than 30% of its size from it.
- *Turn without action*: a turn started by a background notification or another session's message, in which the session
  starts no subagent, loads no skill, edits no file, sends no message and runs no command that writes to GitHub or git.

**Output rules:**

- Only numbers, role names, the date and fixed words are printed: no text, path, name or ID from a session. A model other
  than those two is counted, not named.
- A log or subagent log that can't be read, and a line that isn't valid JSON, are counted in a line below the tables. The
  numbers then come from what could be read. The line is always there, also with zero.
- No session found: it says so and exits 0. Wrong arguments, no `jq` or no logs folder: a message and exit 1.

**One difference from the analysis.** It expected "about 134,000 tokens" of room at a budget of 450,000. That figure took
the start as 117,000 tokens, an estimate that sorts texts by one workspace's folder names, which a plugin can't know. The
size at the first write is exact and works in every workspace, but it is later in the session (132,000), so the same room
reads **about 119,000** here. The decision itself uses the review rounds and doesn't change.

## 5. Acceptance criteria

1. WHEN `pr-session` starts any role, THEN the session's settings are today's plus the lean set and the command has
   `--no-chrome`, also with folders, with a profile and in manual mode; no settings file changes.
2. WHEN `--full-start` is given, THEN the settings are exactly today's, there is no `--no-chrome`, and the first message
   has the line `full-start: yes`; without the flag it has none.
3. WHEN a session of each role starts lean on the machine measured in the analysis, THEN its first request holds at most
   42,000 tokens (62,000 to 64,000 today).
4. WHEN a session of each role runs lean, THEN every tool, skill and subagent its role skill names is available, and so are
   the session messages, `independent-review`, `/code-review` and the workspace's end step.
5. WHEN the first orchestrator is started with the README's command, THEN it has the same lean set.
6. `pr-orchestrator` says when `--full-start` is used, whose word counts for it, and that a continuing author gets it
   again; `pr-author` says what an author without the needed tool does.
7. WHEN `pr-usage` runs over made-up logs, THEN every row has the value worked out by hand: sessions before the date, in
   another folder, without a role, and with five requests or fewer stay out; a request logged in several lines counts once;
   subagents count for their session.
8. WHEN a made-up log holds a marker text in every field `pr-usage` reads, THEN the marker is not in the output.
9. WHEN a log can't be read or holds a broken line, THEN the count below the tables says so and the rest is still counted.
10. WHEN `pr-usage` runs over the week the analysis measured, THEN the first request, the size at the first write and the
    cost shares are within 5% of the analysis. The pull request says where a definition above explains a difference.
11. **Unchanged:** who may do what in the flow, today's deny rules, profiles, sessions outside the flow.

Checked after the release, not by the pull request: after 20 lean intake sessions the owner gets table 2 for the decision
on #88.

## 6. Limits

- The setting and tool names are Claude Code's. If it renames one, that part of the saving silently stops; the first
  request in `pr-usage` shows it. New built-in tools aren't in the set until someone adds them.
- The log format is internal to Claude Code (checked on 2.1.358).
- The share of turns without action is an estimate, because it recognises writing commands by their words.

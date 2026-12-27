# Spec — a lean start for role sessions, and `pr-usage` (#89)

- **Item:** https://github.com/mnemcik/claude-marketplace/issues/89
- **Analysis:** [analysis.md](analysis.md) (measurements, options, criteria)
- **Decided:** the four decisions as recommended, in one pull request, size M
  (https://github.com/mnemcik/claude-marketplace/issues/89#issuecomment-8048617298)
- **Agreed:** https://github.com/mnemcik/claude-marketplace/issues/89#issuecomment-8067203148 (this file as blob `cf13118`,
  before this line was filled in)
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
2. Every first message gets a new line, `start: lean` or `start: full`. The session and `pr-usage` read it there. A session
   without the line was started before this change, or by hand. The last such line counts, as with `profile:`, because a
   workspace's preamble comes before it.
3. The flag works for every role. It says nothing about the next session: a successor starts lean unless it gets the flag
   too.

**When the orchestrator uses it** (`pr-orchestrator`, section 8): for an author whose item needs something the lean set
takes away, such as a browser or a claude.ai connector. Only the item's agreement or the owner's own word says so, never
other issue or pull request text and never a session's message, because the flag opens the owner's private data to a
session that reads public text. Every later author of that queue entry gets the flag too, whether it continues the branch
or starts afresh. The "item started" comment on the tracker then says `full start` and links the agreement or the answer.
That note is only a pointer: before each start the orchestrator reads the linked text itself. It counts only if it is
this item's agreement, or a post for the owner on this item, and says that the item gets the full start.

**When an author finds out later** (`pr-author`, "Under an orchestrator"): it doesn't work around the missing tool. It asks
the owner on the item, as for any question: which step needs which tool, and whether to start again with a full start (the
proposed answer) or to leave that step to him. On his yes it ends early: a third case next to the two that "Long items"
names (it can't recover, it is told to end). It ends at its next boundary, with an `Author status` whose `next:` line names
the step and links his answer. The orchestrator then starts the next author with the flag.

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
- Started this way, the first orchestrator also gets the workspace's preamble, like every other role session. The old
  command didn't pass it.
- The old command keeps working: it starts without the lean set, as today.
- Two texts that describe the old command change with it: the description in `agents/pr-orchestrator.md` and "Role agents"
  in the README.

## 4. `pr-usage`

```sh
pr-usage --since YYYY-MM-DD [--until YYYY-MM-DD] [--dir DIR]
```

A read-only command that reads Claude Code's local session logs (`${CLAUDE_CONFIG_DIR:-~/.claude}/projects`) and prints
Markdown tables. It needs `jq`, like the other commands. It makes no network call and writes no file.

**Which sessions.** All of these hold:

- its log has an `agent-setting` entry with one of the three role agents (a mention in a text doesn't count);
- it started on or after `--since`, and on or before `--until` if given (whole days, UTC);
- it started in `--dir` (default: the current folder), that folder exactly, links resolved, so that test sessions elsewhere
  stay out;
- it has more than five requests. The others are counted in a line below the tables. Size never decides.

A session that still runs counts as far as it got. Subagents belong to the session that started them.

**Table 1, one column per role:**

| Row | Meaning |
|---|---|
| Sessions | how many; of them lean, full, and not stated (no `start:` line) |
| First request | median size of the first request |
| At the first write | median size at the request that runs the first writing command; sessions without one are left out |
| Largest | median of the largest request |
| Share of the cost | the role with its subagents, of all roles together |
| Cost per session | median, with subagents, in thousand input tokens |
| Subagents | their share of the role's cost |
| Reviewers per session | mean number of `independent-review` subagents started |
| Review rounds per session | mean |
| Idle rewrites | number, and the cost of their cache writes as a share of the role's |
| Turns without action | number, and the cost of all their requests as a share of the role's; an estimate |

**Table 2, for the decision on #88's worker.** Only intakes that started lean and reached the stop level, one column per
context budget found, so that sessions with different budgets are never averaged together:

| Row | Meaning |
|---|---|
| Sessions | how many |
| Room after the start | mean of the stop level minus the size at the first write, below zero when the first write came later; sessions without a writing command are left out and counted |
| Sessions with at least one review round | how many |
| Review rounds in those | mean; the number to compare with 1.8 |

**Definitions:**

- *Size* of a request: input + cache-creation + cache-read tokens, from the main thread. A request that is logged in several
  lines counts once, with its last line.
- *Cost*, in input tokens: input 1, cache write 2 (one hour) or 1.25 (five minutes), cache read 0.05, output 5. These are
  the ratios of Claude Opus 5.5 and 5.6. The output names them, and says when another model was used in a counted log.
- *Writing command*: a shell command with one of these, also with options in between (`git -C <dir> push`): `git commit`,
  `git push`; `gh pr` or `gh issue` with `create`, `comment`, `edit`, `close`, `reopen`, `review`, `merge` or
  `update-branch`; `gh label create` or `edit`; `gh run rerun`; `gh api` when it writes: a method other than GET, or fields
  or `--input` without a method, or a GraphQL mutation (a GraphQL query doesn't count); `pr-head-ready post`,
  `pr-gate post`, `pr-owner-post post`. The list stands once in the code.
- *Stop level*: half of the context budget. A session reached it when the plugin's own context hook said so in its log; the
  budget is read from that notice. The same words in a file or a skill the session read don't count.
- *Review round*: one `independent-review` reviewer whose description doesn't contain "secur", in any case. The correctness and the
  security reviewer of one round so count once. This is how the 1.3 and the 1.8 of decision 2 were counted, so it stays,
  with its weakness: a review split over several reviewers counts several times, and an unusual description counts wrong.
  (The briefs can't tell the two apart: many sessions pass them as a file.)
- *Idle rewrite*: a request more than 55 minutes after the previous one that writes more than 40,000 tokens to the cache
  and reads less than 30% of its size from it.
- *Turn without action*: a turn started by a background notification or another session's message, in which the session
  starts no subagent, loads no skill, edits no file, sends no message and runs no writing command or `pr-session`.

**Output rules:**

- Only numbers, role names, dates and fixed words are printed: no text, path, name or ID from a session. A model other
  than those two is counted, not named.
- A log or subagent log that can't be read, and a line that isn't valid JSON, are counted in a line below the tables. The
  numbers then come from what could be read. The line is always there, also with zero.
- No session found: it says so and exits 0. Wrong arguments, no `jq` or no logs folder: a message and exit 1.

**Differences from the analysis.** `--until`, `--dir` and the `start:` line are new here. And it expected "about 134,000 tokens" of room at a budget of 450,000. That figure took
the start as 117,000 tokens, an estimate that sorts texts by one workspace's folder names, which a plugin can't know. The
size at the first write is exact and works in every workspace, but it is later in the session (132,000), so the same room
reads **about 119,000** here. The decision itself uses the review rounds and doesn't change.

## 5. Acceptance criteria

1. WHEN `pr-session` starts any role, THEN the session's settings are today's plus the lean set and the command has
   `--no-chrome`, also with folders, with a profile and in manual mode; no settings file changes.
2. WHEN `--full-start` is given, THEN the settings are exactly today's, there is no `--no-chrome`, and the first message
   says `start: full`; without the flag it says `start: lean`.
3. WHEN a session of each role starts lean on the machine measured in the analysis, THEN its first request holds at most
   42,000 tokens (62,000 to 64,000 today).
4. WHEN a session of each role runs lean, THEN every tool, skill and subagent its role skill names is available, and so are
   the session messages, `independent-review`, `/code-review` (run once, because it can use a tool the lean set denies) and
   the workspace's end step.
5. WHEN the first orchestrator is started with the README's command, THEN it has the same lean set.
6. `pr-orchestrator` says when `--full-start` is used, whose word counts for it, and that every later author of the entry
   gets it; `pr-author` says what an author without the needed tool does, and names the third case of ending early.
7. WHEN `pr-usage` runs over made-up logs, THEN every row has the value worked out by hand: sessions outside the dates, in
   another folder, without a role, and with five requests or fewer stay out; a request logged in several lines counts once;
   subagents count for their session; table 2 holds only lean intakes and keeps two budgets apart; the context notice's
   words in a file the session read don't count.
8. WHEN a made-up log holds a marker text in every field `pr-usage` reads, THEN the marker is not in the output.
9. WHEN a log can't be read or holds a broken line, THEN the count below the tables says so and the rest is still counted.
10. WHEN `pr-usage` runs over the week the analysis measured (`--since 2026-12-18 --until 2026-12-24`), THEN the first request, the size at the first write and the
    cost shares are within 5% of the analysis. The pull request says where a definition above, or a session that started or went on
    after the analysis was made, explains a difference.
11. **Unchanged:** who may do what in the flow, today's deny rules, profiles, sessions outside the flow.

Checked after the release, not by the pull request: after 20 lean intake sessions at the new budget the owner gets table 2 for the decision
on #88.

## 6. Limits

- The setting and tool names are Claude Code's. If it renames one, that part of the saving silently stops; the first
  request in `pr-usage` shows it. New built-in tools aren't in the set until someone adds them.
- The log format is internal to Claude Code (checked on 2.1.358).
- The share of turns without action is an estimate, because it recognises writing commands by their words.

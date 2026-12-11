# Analysis — where a hook can get a session's context size

- **Item:** https://github.com/mnemcik/claude-marketplace/issues/81
- **Asked by:** the owner's answer to the first proposal
  (https://github.com/mnemcik/claude-marketplace/issues/81#issuecomment-7598809427): the mechanism must not depend on
  the status line or anything in it; investigate the options for getting a session's context size, in particular
  whether it can be obtained the same way the status line gets it, and any other source; propose again with the
  options compared.
- **Read:** 2026-12-10, Claude Code docs (hooks, status line, sessions, model config, environment variables,
  monitoring, Agent SDK) and local session transcripts of Claude Code 2.1.319–2.1.341.

## The need

A hook in an intake or orchestrator session has to learn, after each batch of tool calls, how full that session's
context is, so it can tell the session when it reaches the drain and rotation levels. It needs the tokens in the
context now and something to measure them against.

## How the status line gets it

The status line doesn't measure anything: Claude Code hands it numbers it already holds. Its
`context_window.total_input_tokens` is "the sum of `input_tokens`, `cache_creation_input_tokens`, and
`cache_read_input_tokens`", and the `context_window` values "describe the live context window from the most recent
API response"; `used_percentage` divides that by the auto-compact window (or `context_window_size` with auto-compact
off), and `context_window_size` is the model's window, which Claude Code knows per model
(https://code.claude.com/docs/en/statusline, https://code.claude.com/docs/en/model-config). So the status line's
number is **the usage block of the last API response**, summed.

That usage block is also written to the session's transcript, whose path every hook gets as `transcript_path`
(https://code.claude.com/docs/en/hooks, common input fields). Checked in local transcripts:

- Each main-thread assistant entry (`"type": "assistant"`, `isSidechain` false) carries `message.usage` with
  `input_tokens`, `cache_creation_input_tokens` and `cache_read_input_tokens`, the same three fields; their sum is the
  status line's `total_input_tokens` for that response.
- A compaction writes an entry `"type": "system", "subtype": "compact_boundary"` with `compactMetadata.preTokens`.
  In one transcript the last usage sum before the boundary was 295,707 and `preTokens` 295,971: the sum tracks
  Claude Code's own count.
- The entry `"type": "agent-setting"` records the agent the session runs as, namespaced:
  `"agentSetting": "pr-workflow:pr-author"` in an author session started by `pr-session`.

So the **tokens** can be had the same way the status line gets them, from the same API usage, without the status
line. The **window** is the part a hook can't read: the transcript doesn't record `context_window_size` or the
auto-compact window. Claude Code derives them from the model and from settings (`/autocompact`, the
`autoCompactWindow` setting, `--autocompact`, or `CLAUDE_CODE_AUTO_COMPACT_WINDOW`, which "takes precedence over the
command, the flag, and the `autoCompactWindow` setting"; https://code.claude.com/docs/en/model-config,
https://code.claude.com/docs/en/env-vars). The documented default is the one that matters: "By default, your session
uses `auto` … On current models with a native 1M context window, `auto` is 400K, so your session compacts near 400K
tokens", "at about 367K tokens" (model-config, "Compaction near 400K on a 1M model"; Claude Code before 2.1.334 used
1M until compaction). The local transcripts agree: all 30 auto-compactions on 2.1.335–2.1.340 came at 362,850–372,182
tokens (the two above, at 296k and 225k, are from 2.1.319–2.1.322). `CLAUDE_CODE_DISABLE_1M_CONTEXT=1` "treats the
model as having a 200K context window"; Opus 4.6 and Sonnet 4.6 without `[1m]` "compact at the 200K boundary".

## Options

| # | Source | Tokens | Window | Documented | Works in an interactive tmux session | Cost and risk |
|---|---|---|---|---|---|---|
| A | **Transcript** (`transcript_path`): the last main-thread usage, summed | yes, the status line's own number | no | the path yes; the entry format no: "internal to Claude Code and changes between versions, so scripts that parse these files directly can break on any release" (https://code.claude.com/docs/en/sessions) | yes, every hook gets the path | Reads the tail of a file per batch; can break on a Claude Code release; "written asynchronously and may lag" |
| B | **OpenTelemetry** (`claude_code.api_request` events, `llm_request` spans: input, cache-read, cache-creation tokens per request) | yes, per request | no | yes | only if the owner runs a collector and sets the exporter variables at launch | A collector to run and query; exporter settings can't come from a repo's settings; tracing is beta. Heavy for one number |
| C | **Agent SDK** `get_context_usage()` / `getContextUsage()`: total, max, percentage | yes | yes | yes | no: it reads a session the program itself runs through the SDK | Role sessions would have to run under an SDK host instead of `claude --agent` in tmux: a different product |
| D | **`/context`** | yes | yes | output format no | no: a slash command the session's own model can't run, and no hook can call | — |
| E | **`PreCompact` / `PostCompact` hooks**, `compact_boundary` | only at compaction (`preTokens`) | — | the hooks yes | yes | Fire only when compaction happens: too late for a 50% or 70% rule; useful as a backstop |
| F | **`SessionStart` / `PreModelSwitch` `context_tokens`** | only on `resume`/`fork`, or on a model switch | no | yes | yes | Not a running value |
| G | **Estimate** (transcript file size, or token-counting API on the transcript) | rough / exact | no | — | yes | Size is a poor proxy (tool results, images, compaction); the counting API needs an API key and a request per batch |
| H | Status line (the first proposal) | yes | yes | yes | yes | Ruled out by the owner |

No option gives the window without the status line or the SDK. So with A the rule's numbers have to be measured
against something the hook knows.

## The window, if not read

**Owner's decision** (https://github.com/mnemcik/claude-marketplace/issues/81#issuecomment-7616931641): fixed levels,
200,000 and 280,000 tokens, changed by one plugin setting, instead of deriving the window (the options below are
kept as the record of what was compared).

1. **Fixed token levels** (for example 100,000 and 140,000, 50% and 70% of a 200k window): needs no window, but on
   today's default window (400K) that is 25% and 35%, about twice the rotations the agreed "about 50% / about 70%"
   means, and the session's own `/context` would show a different percentage than the hook.
2. **The configured window, else a 200k default**: right when `CLAUDE_CODE_AUTO_COMPACT_WINDOW` is set, half the
   real window otherwise.
3. **The window derived by Claude Code's documented rules**, as far as a hook can see them: the variable
   `CLAUDE_CODE_AUTO_COMPACT_WINDOW` (a hook "inherits the parent environment", hooks docs) read with Claude Code's
   number spellings; else `autoCompactWindow` in the user settings (under `modelSettings.<model>` first, for the
   transcript's `message.model`); else the default: 200K for Opus 4.6 and Sonnet 4.6, 1M with a valid
   `CLAUDE_AUTOCOMPACT_PCT_OVERRIDE` (1–100; not in cloud sessions), otherwise 400K; held to 200K by `CLAUDE_CODE_DISABLE_1M_CONTEXT=1`. With the
   percentage override, the levels are measured against the compaction point it sets. Not visible to the hook: a
   window set by `--autocompact` or in project or managed settings, `[1m]` variants of the 200K models, and the
   sessions Claude Code runs past 400K by default (resumed past 400K, more than about 180K of system prompt and
   tools, scheduled or self-hosted sessions), and a cloud session with the percentage override. For those the owner sets the variable, and the compaction backstop
   applies.
4. **A full model table** in the hook: goes stale with every model; 3 needs only the documented defaults and the
   two 200K models the docs name.

## Recommendation

**A with window 3**: the hook reads the last main-thread usage from the transcript (the status line's own number,
from the same API response) and measures it against the window Claude Code's documented rules give, 400,000 tokens
unless configured otherwise. With the default window, 50% and 70% are 200,000 and 280,000 tokens, the levels the
owner sees as 50% and 70% elsewhere. It treats a `compact_boundary` newer than the last usage as "level unknown until
the next response". The format risk is handled by making a failure visible, not silent: a role session whose
transcript yields no reading gets one line saying so, so a Claude Code release that changes the format shows up
within a few batches rather than as a missing rotation. The parser is tested on fixture transcripts in the shapes
seen (2.1.319–2.1.341).

- **Why not B:** right numbers, but an external collector for every user of the plugin, for one value per session.
- **Why not C:** would replace how role sessions run.
- **Why not 1 or 2:** they measure against a window the sessions don't have.
- **Why not 4:** stale by design.
- **Backstop:** the existing `SessionStart` compaction line (#68) stays, and a compaction makes the intake and the
  orchestrator rotate at the next boundary (spec), so a broken reading costs at most the late rotation the issue
  describes, not a lost one.

## What this changes in the first proposal

The recorder (`pr-context-record`), the `statusLine` in `pr-session`'s settings and the owner's-status-line question
go. The hook reads the transcript instead of a record; its "level" is tokens against the window above; the session
folder is the plugin's data folder, like the other hooks'. Sessions started with `--agent` are covered whatever
started them (the README's plain orchestrator command too); a session without `--agent` still isn't. The rotation
rules, the hand-overs and the version stay as proposed. The Claude Code minimum becomes 2.1.334 (the 400K `auto`
default; `PostToolBatch` is in every installed version checked, 2.1.332–2.1.341).

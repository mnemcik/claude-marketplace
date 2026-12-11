#!/bin/bash
# pr-workflow PostToolBatch hook: tells an intake or orchestrator session how full
# its context is, as a statement of fact, at the drain level (50% of the context
# budget) and every 5 points above it, so the role skill's rotation rule has a
# trigger the session doesn't have to remember to check (#81).
#
# The level is the session's last main-thread API usage (input + cache creation +
# cache read tokens), the number Claude Code also shows in the status line, read
# from the session transcript. The transcript's entry format is internal to Claude
# Code: a session that gets no reading is told so once. Authors, subagents and
# sessions without --agent get nothing, and cost one jq call.
trap 'exit 0' ERR
input=$(cat) || exit 0

role=$(printf '%s' "$input" | jq -r 'if has("agent_id") then "" else (.agent_type // "") end' 2>/dev/null) || exit 0
case "$role" in
  pr-workflow:pr-intake|pr-intake) role=pr-intake ;;
  pr-workflow:pr-orchestrator|pr-orchestrator) role=pr-orchestrator ;;
  *) exit 0 ;;
esac

session=$(printf '%s' "$input" | jq -r '.session_id // empty' 2>/dev/null) || exit 0
transcript=$(printf '%s' "$input" | jq -r '.transcript_path // empty' 2>/dev/null) || exit 0
data=${CLAUDE_PLUGIN_DATA:-}
[ -n "$session" ] && [ -n "$data" ] || exit 0
safe_session=$(printf '%s' "$session" | tr -c 'A-Za-z0-9_-' '_')
dir="$data/context"
mkdir -p "$dir" 2>/dev/null || exit 0
# State goes only into a real folder, never through a link.
{ [ -d "$dir" ] && [ ! -L "$dir" ]; } || exit 0
told_file="$dir/$safe_session.told"
noread_file="$dir/$safe_session.noread"
# Only regular files, never a link or a special file (a FIFO would block the hook).
for f in "$told_file" "$noread_file"; do
  { [ -e "$f" ] || [ -L "$f" ]; } && { [ -L "$f" ] || [ ! -f "$f" ]; } && exit 0
done
# Checked again right before each read: a regular file, not a link.
regular() { [ -f "$1" ] && [ ! -L "$1" ]; }
# Writes go through a temp file in the folder, renamed into place.
put() {
  local t
  t=$(mktemp "$dir/.tmp.XXXXXX" 2>/dev/null) || return 0
  { printf '%s\n' "$2" > "$t" && mv -f "$t" "$1"; } 2>/dev/null || rm -f "$t"
}

# The context budget: the plugin option, a whole number from 100,000 to below 10^12; else
# 400,000. A whole number may come in decimal or exponent form (400000.0, 4e5).
budget=$(awk 'BEGIN { v = ARGV[1]; ARGV[1] = ""
  if (v ~ /^[0-9]+(\.[0-9]+)?([eE][+]?[0-9]+)?$/ && v + 0 == int(v + 0) && v + 0 >= 100000 && v + 0 < 1e12) printf "%.0f", v + 0 }' \
  "${CLAUDE_PLUGIN_OPTION_CONTEXT_BUDGET_TOKENS:-}" 2>/dev/null) || budget=""
case "$budget" in ''|*[!0-9]*) budget=400000 ;; esac

say() {
  jq -nc --arg m "$1" '{hookSpecificOutput: {hookEventName: "PostToolBatch", additionalContext: $m}}'
}
prune() { find "$dir" -maxdepth 1 -type f \( -name '*.told' -o -name '*.noread' -o -name '.tmp.*' \) -mtime +7 -delete 2>/dev/null || true; }

# The newest usage entry or compaction boundary, read from the end of the transcript:
# 1, 4, 16, then 32 MiB until one is found. The first line of a tail may be cut and is
# skipped like any line that isn't JSON.
reading=""
if [ -n "$transcript" ] && [ -f "$transcript" ]; then
  for mib in 1 4 16 32; do
    reading=$(tail -c $((mib * 1048576)) -- "$transcript" 2>/dev/null | jq -R -n -r '
      [inputs | (try fromjson catch empty) | select(type == "object")
        | if .type == "system" and .subtype == "compact_boundary" then "boundary"
          elif .type == "assistant" and (.isSidechain != true)
               and ((.message.usage.input_tokens | type) == "number")
               and ((.message.usage.cache_creation_input_tokens | type) == "number")
               and ((.message.usage.cache_read_input_tokens | type) == "number")
          then (.message.usage.input_tokens + .message.usage.cache_creation_input_tokens
                + .message.usage.cache_read_input_tokens | floor | tostring)
          else empty end]
      | last // empty' 2>/dev/null) || reading=""
    [ -n "$reading" ] && break
    [ "$(wc -c < "$transcript" 2>/dev/null || echo 0)" -le $((mib * 1048576)) ] && break
  done
fi
# The transcript is data: a token count that isn't 1 to 15 digits counts as no reading.
case "$reading" in
  boundary) ;;
  *[!0-9]*) reading="" ;;
  *) [ "${#reading}" -le 15 ] || reading="" ;;
esac

if [ -z "$reading" ]; then
  # No reading: say so once, at the third such batch in a row.
  count=0; said=0
  regular "$noread_file" && { read -r count said < "$noread_file" || true; } 2>/dev/null
  case "$count" in ''|*[!0-9]*) count=0 ;; esac
  [ "$said" = 1 ] || said=0
  count=$((count + 1))
  if [ "$count" -ge 3 ] && [ "$said" = 0 ]; then
    say "pr-workflow: this $role session's context level can't be read from its transcript (the transcript format may have changed in this Claude Code version), so no rotation level can be reported."
    said=1
  fi
  put "$noread_file" "$count $said"
  prune
  exit 0
fi

# A reading resets the run of batches without one, not the once.
if regular "$noread_file"; then
  read -r _ said < "$noread_file" 2>/dev/null || said=0
  put "$noread_file" "0 ${said:-0}"
fi

told=0; regular "$told_file" && { told=$(cat "$told_file" 2>/dev/null) || told=0; }
case "$told" in ''|*[!0-9]*) told=0 ;; esac

if [ "$reading" = boundary ]; then
  # Compacted, no response since: the level is unknown until the next one.
  rm -f "$told_file"
  exit 0
fi

tokens=$reading
level=$((tokens * 100 / budget))
step=0
[ "$level" -ge 50 ] && step=$((50 + (level - 50) / 5 * 5))

line=""
if [ "$step" -lt "$told" ]; then
  # A drop (a compaction, or old tool results cleared): reset, and say where it is now.
  if [ "$step" -ge 50 ]; then put "$told_file" "$step"; line=1; else rm -f "$told_file"; fi
elif [ "$step" -gt "$told" ]; then
  put "$told_file" "$step"; line=1
fi
prune
[ -n "$line" ] || exit 0

if [ "$level" -ge 70 ]; then
  say "pr-workflow: context at $tokens tokens, $level% of the $budget-token budget ($role), at or past the 70% rotation level of the $role skill."
else
  say "pr-workflow: context at $tokens tokens, $level% of the $budget-token budget ($role). The $role skill's rotation rule drains from 50% and rotates by 70%."
fi
exit 0

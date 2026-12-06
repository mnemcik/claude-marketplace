#!/bin/bash
# pr-workflow SessionStart hook (compact|clear): the loaded rules may be gone
# from context, so forget this session's reminders and remind again. After a
# compaction (not after /clear), also print one line, which Claude Code adds to
# the session's context: a statement of fact, not an instruction (the role
# skills hold the rule for after a compaction).
trap 'exit 0' ERR
input=$(cat) || exit 0
source=$(printf '%s' "$input" | jq -r '.source // empty' 2>/dev/null) || source=""
if [ "$source" = compact ]; then
  echo "pr-workflow: this session was just compacted. The pr-workflow role skills (pr-author, pr-intake, pr-orchestrator) each have a rule for after a compaction; the conversation summary may be out of date against GitHub and git."
fi
session=$(printf '%s' "$input" | jq -r '.session_id // empty' 2>/dev/null) || exit 0
data=${CLAUDE_PLUGIN_DATA:-}
[ -n "$session" ] && [ -n "$data" ] || exit 0
safe_session=$(printf '%s' "$session" | tr -c 'A-Za-z0-9_-' '_')
rm -rf -- "$data/seen/$safe_session"
exit 0

#!/bin/bash
# Offline checks of the role texts. Run: bash plugins/pr-workflow/tests/test-skill-text.sh
set -u
here=$(cd "$(dirname "$0")/.." && pwd)
pass=0; fail=0
ok() { pass=$((pass+1)); }
no() { fail=$((fail+1)); echo "FAIL: $1"; }
block() { awk '/<!-- signals -->/{on=1} on{print} /<!-- \/signals -->/{on=0}' "$1"; }

# The Signals block is word for word the same in the three role skills.
ref=$(block "$here/skills/pr-orchestrator/SKILL.md")
[ -n "$ref" ] && ok || no "pr-orchestrator has no Signals block"
for s in pr-author pr-intake; do
  if [ "$(block "$here/skills/$s/SKILL.md")" = "$ref" ]; then ok; else no "Signals block in $s differs from pr-orchestrator's"; fi
done

# The role agents: empty bodies, no memory field; only pr-author removes a tool.
for a in pr-author pr-intake pr-orchestrator; do
  f="$here/agents/$a.md"
  [ -f "$f" ] || { no "agents/$a.md missing"; continue; }
  body=$(awk 'BEGIN{n=0} /^---[[:space:]]*$/{n++; next} n>=2{print}' "$f" | tr -d '[:space:]')
  [ -z "$body" ] && ok || no "agents/$a.md has a body (it would replace Claude Code's system prompt)"
  grep -q '^memory:' "$f" && no "agents/$a.md has a memory field" || ok
  grep -q "^name: $a\$" "$f" && ok || no "agents/$a.md name"
  grep -qi 'never delegate' "$f" && ok || no "agents/$a.md description must say it is not for delegation"
  if [ "$a" = pr-author ]; then
    grep -q '^disallowedTools: AskUserQuestion$' "$f" && ok || no "pr-author must remove AskUserQuestion"
  else
    grep -q '^disallowedTools:' "$f" && no "agents/$a.md must not remove tools" || ok
  fi
done

echo "skill-text tests: $pass passed, $fail failed"
[ "$fail" = 0 ]

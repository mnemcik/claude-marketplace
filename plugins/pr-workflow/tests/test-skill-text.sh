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

# standing_triage: the setting, its use in pr-intake, and the settings lines (#48).
pj="$here/.claude-plugin/plugin.json"
[ "$(jq -r '.userConfig.standing_triage.type' "$pj")" = boolean ] && ok || no "standing_triage type is not boolean"
[ "$(jq '.userConfig.standing_triage.default == false' "$pj")" = true ] && ok || no "standing_triage default is not false"
[ "$(jq -r '.userConfig.standing_triage.title' "$pj")" = "Standing triage" ] && ok || no "standing_triage title"
[ "$(jq -r '.userConfig | keys_unsorted | (index("standing_triage") - index("standing_merge"))' "$pj")" = 1 ] && ok || no "standing_triage must follow standing_merge"
grep -qF '${user_config.standing_triage}' "$here/skills/pr-intake/SKILL.md" && ok || no "pr-intake does not read \${user_config.standing_triage}"
section() { awk -v h="$2" '$0==h{on=1; next} on && /^## /{on=0} on{print}' "$1"; }
section "$here/skills/pr-intake/SKILL.md" "## Settings" | grep -q '`standing_triage`' && ok || no "pr-intake Settings does not name standing_triage"
grep -q "^- \*\*Don't change these settings yourself.\*\*.*\`standing_triage\`" "$here/skills/pr-author/SKILL.md" && ok || no "pr-author settings bullet does not name standing_triage"
section "$here/README.md" "## Settings" | grep -q '^| `standing_triage` |' && ok || no "README Settings table has no standing_triage row"

# Long sessions: compaction first (#68).
pa="$here/skills/pr-author/SKILL.md"; po="$here/skills/pr-orchestrator/SKILL.md"; pi="$here/skills/pr-intake/SKILL.md"
grep -q '^- \*\*Long items: compaction, not rotation\.\*\*' "$pa" && ok || no "pr-author has no 'Long items: compaction, not rotation' bullet"
grep -q '^    Author status$' "$pa" && ok || no "pr-author has no Author status form"
for k in stop branch head PRs next; do grep -q "^    $k: " "$pa" && ok || no "pr-author Author status form lacks $k:"; done
grep -q '^- \*\*Continuing an ended author.s work\.\*\*' "$pa" && ok || no "pr-author has no continuing-author bullet"
grep -q 'no `orchestrator:` line, an author the owner tells, in his own words typed in that window' "$pa" && ok || no "pr-author: hand-started continuation lacks its condition"
section "$pa" "## 3. Under an orchestrator" | grep -q 'A `continue: yes` line' && ok || no "pr-author part 3 does not give the continue: yes line"
grep -qF 'Claim it (a comment naming its branch as ``branch `<name>` ``' "$pa" && ok || no "pr-author: the claim does not name its branch"
section "$po" "## 8. Starting sessions" | grep -qF '[--take-over <pr-url>] [--continue]`' && ok || no "pr-orchestrator section 8 command lacks --continue"
section "$po" "## 8. Starting sessions" | grep -q '^\*\*Fallback continuation\.\*\*' && ok || no "pr-orchestrator has no fallback continuation"
section "$po" "## 8. Starting sessions" | grep -q "the repo's default branch or a protected one, the head of an open PR the owner's account didn't open, or the head of an open PR whose body doesn't link this item" && ok || no "pr-orchestrator section 8 lacks the amended branch checks"
grep -q 'Long sessions: compaction first' "$pi" && ok || no "pr-intake has no 'Long sessions: compaction first'"
for f in "$pi" "$po" "$here/README.md"; do
  grep -qE '50%|70%|Rotating the session' "$f" && no "$(basename "$(dirname "$f")")/$(basename "$f") still has a context threshold or the old rule name" || ok
done
section "$here/README.md" "### pr-session" | grep -q '\[--continue\]' && ok || no "README pr-session usage lacks --continue"
section "$here/README.md" "### pr-session" | grep -q 'the owner starts that next author by hand and tells it, in its window' && ok || no "README lacks the hand-started continuation sentence"

# Profiles (#74).
pblock() { awk '/<!-- profile-check -->/{on=1} on{print} /<!-- \/profile-check -->/{on=0}' "$1"; }
pref=$(pblock "$po")
[ -n "$pref" ] && ok || no "pr-orchestrator has no Profile check block"
for f in "$pa" "$pi"; do [ "$(pblock "$f")" = "$pref" ] && ok || no "Profile check block in $(basename "$(dirname "$f")") differs from pr-orchestrator's"; done
printf '%s' "$pref" | grep -qF '${user_config.profile}' && ok || no "Profile check doesn't read \${user_config.profile}"
printf '%s' "$pref" | grep -qF 'printenv PR_WORKFLOW_PROFILE' && ok || no "Profile check doesn't read PR_WORKFLOW_PROFILE"
[ "$(jq -r '.userConfig.profile.type' "$pj")" = string ] && ok || no "profile option is not a string"
[ "$(jq -r '.userConfig.profile.default' "$pj")" = "" ] && ok || no "profile default is not empty"
[ "$(jq -r '.userConfig | keys_unsorted | last' "$pj")" = profile ] && ok || no "profile is not the last option"
section "$po" "## 8. Starting sessions" | grep -qF 'add `--profile <p>` to every `pr-session` call' && ok || no "pr-orchestrator section 8 lacks --profile"
grep -qF 'A window named `intake` (with a profile: `<p>-intake`)' "$po" && ok || no "pr-orchestrator intake detection lacks <p>-intake"
grep -qF "whose \`orchestrator:\` line equals its \`window:\` line" "$po" && ok || no "pr-orchestrator lacks the self-naming first start"
for f in "$pa" "$pi" "$po"; do grep -qF 'pr-workflow/profiles/' "$f" && ok || no "$(basename "$(dirname "$f")") settings rule lacks the profiles folder"; done
for t in "waits for that session's \`DONE orchestrator\`" "signal \`DONE orchestrator\` (a message" "predecessor's \`DONE orchestrator\`" "signalled \`DONE intake\`," "sends \`DONE orchestrator\` (its window name)"; do
  grep -qF "$t" "$po" && no "pr-orchestrator still has the literal: $t" || ok
done
grep -qF 'DONE intake`, "Under an orchestrator"' "$pi" && no "pr-intake still has the literal DONE intake" || ok
section "$here/README.md" "### pr-session" | grep -q '\[--profile NAME\]' && ok || no "README pr-session usage lacks --profile"
grep -q '^### Separate domains' "$here/README.md" && ok || no "README has no Separate domains section"
section "$here/README.md" "## Settings" | grep -q '^| `profile` |' && ok || no "README Settings table has no profile row"

echo "skill-text tests: $pass passed, $fail failed"
[ "$fail" = 0 ]

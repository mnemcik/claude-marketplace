#!/bin/bash
# Offline tests for pr-workflow's hooks. Run: bash plugins/pr-workflow/tests/test-hooks.sh
set -u
here=$(cd "$(dirname "$0")/.." && pwd)
guard="$here/hooks/pr-guard.sh"
reset="$here/hooks/session-reset.sh"
cguard="$here/hooks/cache-read-guard.sh"
tmp=$(mktemp -d)
trap 'rm -rf "$tmp"' EXIT

export CLAUDE_PLUGIN_DATA="$tmp/data"
export CLAUDE_PLUGIN_OPTION_AUTHOR_REPOS="Owner/Alpha, owner/beta"
export CLAUDE_PLUGIN_OPTION_INTAKE_REPOS="owner/alpha"

# A git checkout whose origin is a configured repo, and one that isn't.
git init -q "$tmp/alpha" && git -C "$tmp/alpha" remote add origin git@github-alias:owner/alpha.git
git init -q "$tmp/other" && git -C "$tmp/other" remote add origin https://github.com/someone/else.git

pass=0; fail=0
run() { # session agent cwd command -> prints hook stdout
  jq -n --arg s "$1" --arg a "$2" --arg c "$3" --arg cmd "$4" \
    '{session_id:$s, cwd:$c, hook_event_name:"PreToolUse", tool_name:"Bash", tool_input:{command:$cmd}} + (if $a == "" then {} else {agent_id:$a} end)' \
    | "$BASH" "$guard"
}
expect() { # name expected(deny|none) output
  local got=none
  printf '%s' "$3" | grep -q '"permissionDecision": *"deny"' && got=deny
  if [ "$got" = "$2" ]; then pass=$((pass+1)); else fail=$((fail+1)); echo "FAIL: $1 (expected $2, got $got): $3"; fi
}

expect "first call to a configured repo via -R"      deny "$(run s1 '' "$tmp/other" 'gh pr view 1 -R owner/alpha')"
expect "second call, same session and repo"          none "$(run s1 '' "$tmp/other" 'gh pr comment 1 -R owner/alpha -b hi')"
expect "second configured repo gets its own"          deny "$(run s1 '' "$tmp/other" 'gh pr view 2 --repo owner/beta')"
expect "unconfigured repo"                            none "$(run s1 '' "$tmp/other" 'gh pr view 3 -R someone/else')"
expect "repo from cwd remote (ssh alias)"             deny "$(run s2 '' "$tmp/alpha" 'gh pr list')"
expect "gh api implicit POST, endpoint path"          deny "$(run s3 '' "$tmp/other" 'gh api repos/owner/alpha/issues/1/comments -f body=x')"
expect "github URL argument"                          deny "$(run s4 '' "$tmp/other" 'gh pr view https://github.com/owner/beta/pull/7')"
expect "compound command with cd"                     deny "$(run s5 '' "$tmp/other" 'cd /x && gh pr checks 4 -R OWNER/ALPHA')"
expect "not a gh call"                                none "$(run s6 '' "$tmp/alpha" 'echo gh pr view; ghost run')"
expect "subagent after main was reminded"             none "$(run s1 agentA "$tmp/other" 'gh pr diff 1 -R owner/alpha')"
expect "subagent, repo the main session hasn't seen"  deny "$(run s7 agentB "$tmp/other" 'gh pr diff 1 -R owner/alpha')"
expect "same subagent again"                          none "$(run s7 agentB "$tmp/other" 'gh pr diff 1 -R owner/alpha')"
expect "another subagent, same repo"                  deny "$(run s7 agentC "$tmp/other" 'gh pr diff 1 -R owner/alpha')"
expect "agent record doesn't count for main"          deny "$(run s7 '' "$tmp/other" 'gh pr view 1 -R owner/alpha')"
expect "env prefix before gh"                         deny "$(run s10 '' "$tmp/other" 'GH_PAGER=cat gh pr view 1 -R owner/alpha')"
expect "body URL to another repo, cwd configured"     deny "$(run r1 '' "$tmp/alpha" 'gh pr comment 5 --body "overlaps https://github.com/x/other/pull/3"')"
expect "body text repos/a/b, cwd configured"          deny "$(run r2 '' "$tmp/alpha" 'gh pr comment 5 --body "see repos/a/b for details"')"
expect "body text -R a/b, cwd configured"             deny "$(run r3 '' "$tmp/alpha" 'gh pr create --title t --body "use -R a/b to target"')"
expect "heredoc body URL, cwd configured"             deny "$(run r4 '' "$tmp/alpha" "$(printf 'gh pr create --body-file - <<EOF\nsee github.com/x/y\nEOF')")"
expect "cd into a configured checkout, no -R"         deny "$(run r5 '' "$tmp/other" "cd $tmp/alpha && gh pr view 1")"
expect "cd with quoted path"                          deny "$(run r6 '' "$tmp/other" "cd '$tmp/alpha'; gh pr view 1")"
expect "-R without a separator"                       deny "$(run r7 '' "$tmp/other" 'gh pr view 1 -Rowner/alpha')"
expect "body links a second configured repo"          deny "$(run r8 '' "$tmp/other" 'gh pr comment 5 -R owner/alpha --body "see github.com/owner/beta/pull/1"')"
expect "second call: the other configured repo next"  deny "$(run r8 '' "$tmp/other" 'gh pr comment 5 -R owner/alpha --body "see github.com/owner/beta/pull/1"')"
expect "third call: both seen"                        none "$(run r8 '' "$tmp/other" 'gh pr comment 5 -R owner/alpha --body "see github.com/owner/beta/pull/1"')"
expect "malformed input"                              none "$(printf 'not json' | "$BASH" "$guard")"
expect "no plugin data dir"                           none "$(CLAUDE_PLUGIN_DATA='' run s8 '' "$tmp/other" 'gh pr view 1 -R owner/alpha')"

# Reason text names the right skill.
out=$(run s9 '' "$tmp/other" 'gh pr view 1 -R owner/beta')
printf '%s' "$out" | grep -q 'load `pr-workflow:pr-author` (`pr-workflow:pr-orchestrator` if this session coordinates the PR flow), then' && pass=$((pass+1)) || { fail=$((fail+1)); echo "FAIL: author-only reason: $out"; }

# Reset after compaction/clear: reminded again.
printf '{"session_id":"s1","hook_event_name":"SessionStart","source":"compact"}' | "$BASH" "$reset" >/dev/null
expect "reminded again after reset"                   deny "$(run s1 '' "$tmp/other" 'gh pr view 1 -R owner/alpha')"

# The compaction line (#68): printed on compact only; the reset runs on both.
line='this session was just compacted'
outc=$(printf '{"session_id":"c1","hook_event_name":"SessionStart","source":"compact"}' | "$BASH" "$reset")
printf '%s' "$outc" | grep -qF "$line" && pass=$((pass+1)) || { fail=$((fail+1)); echo "FAIL: compact prints the line: $outc"; }
[ "$(printf '%s\n' "$outc" | wc -l | tr -d ' ')" = 1 ] && pass=$((pass+1)) || { fail=$((fail+1)); echo "FAIL: compact prints one line: $outc"; }
expect "first call after compact reset (c1)"          deny "$(run c1 '' "$tmp/other" 'gh pr view 1 -R owner/alpha')"
expect "second call (c1)"                             none "$(run c1 '' "$tmp/other" 'gh pr view 1 -R owner/alpha')"
outl=$(printf '{"session_id":"c1","hook_event_name":"SessionStart","source":"clear"}' | "$BASH" "$reset"); rc=$?
[ -z "$outl" ] && [ "$rc" = 0 ] && pass=$((pass+1)) || { fail=$((fail+1)); echo "FAIL: clear prints nothing (rc $rc): $outl"; }
expect "reminded again after clear"                   deny "$(run c1 '' "$tmp/other" 'gh pr view 1 -R owner/alpha')"
outn=$(printf '{"session_id":"c2","hook_event_name":"SessionStart","source":"compact"}' | CLAUDE_PLUGIN_DATA='' "$BASH" "$reset"); rc=$?
printf '%s' "$outn" | grep -qF "$line" && [ "$rc" = 0 ] && pass=$((pass+1)) || { fail=$((fail+1)); echo "FAIL: compact without data dir prints the line (rc $rc): $outn"; }
outw=$(printf '{"session_id":"a/b c","hook_event_name":"SessionStart","source":"compact"}' | "$BASH" "$reset")
printf '%s' "$outw" | grep -qF "$line" && pass=$((pass+1)) || { fail=$((fail+1)); echo "FAIL: odd session id still prints the line: $outw"; }
outs=$(printf '{"hook_event_name":"SessionStart","source":"compact"}' | "$BASH" "$reset")
printf '%s' "$outs" | grep -qF "$line" && pass=$((pass+1)) || { fail=$((fail+1)); echo "FAIL: no session id still prints the line: $outs"; }
for inp in '{"session_id":"c3","source":"startup"}' '{"session_id":"c3","source":"resume"}' '{"session_id":"c3"}' 'not json'; do
  o=$(printf '%s' "$inp" | "$BASH" "$reset"); rc=$?
  [ -z "$o" ] && [ "$rc" = 0 ] && pass=$((pass+1)) || { fail=$((fail+1)); echo "FAIL: no line for $inp (rc $rc): $o"; }
done
# The line is a statement, not an order (hooks docs: factual statements).
printf '%s' "$outc" | grep -qiE '(^|[.;:] )(re-read|read|follow|send|do|run|stop) ' && { fail=$((fail+1)); echo "FAIL: line reads as an instruction: $outc"; } || pass=$((pass+1))

# A profiled session (#74): the hook reads its run's values from CLAUDE_PLUGIN_OPTION_*,
# which carry profile a's repos; a repo only profile b lists is unconfigured there.
pa() { CLAUDE_PLUGIN_OPTION_AUTHOR_REPOS="o/a1" CLAUDE_PLUGIN_OPTION_INTAKE_REPOS="o/a1, o/a2" run "$@"; }
expect "profile a: a's repo reminded"                 deny "$(pa p1 '' "$tmp/other" 'gh pr view 1 -R o/a2')"
expect "profile a: b's repo not configured"           none "$(pa p1 '' "$tmp/other" 'gh pr view 1 -R o/b1')"
expect "profile a: user-scope repo not configured"    none "$(pa p2 '' "$tmp/other" 'gh pr view 1 -R owner/alpha')"

# The context level (#81): PostToolBatch, intake and orchestrator sessions only.
ctx="$here/hooks/context-level.sh"
tr_main() { # file tokens: a main-thread assistant entry whose usage sums to tokens
  jq -nc --argjson t "$2" '{type:"assistant", isSidechain:false, message:{model:"claude-opus-5-5", usage:{input_tokens:2, cache_creation_input_tokens:1000, cache_read_input_tokens:($t - 1002), output_tokens:50}}}' >> "$1"
}
tr_side() { jq -nc --argjson t "$2" '{type:"assistant", isSidechain:true, message:{usage:{input_tokens:$t, cache_creation_input_tokens:0, cache_read_input_tokens:0}}}' >> "$1"; }
tr_boundary() { printf '%s\n' '{"type":"system","subtype":"compact_boundary","compactMetadata":{"trigger":"auto","preTokens":367000}}' >> "$1"; }
tr_other() { printf '%s\n' '{"type":"user","message":{"content":"hi"}}' 'not json {' >> "$1"; }
crun() { # session agent_type transcript [agent_id] -> hook stdout
  jq -nc --arg s "$1" --arg a "$2" --arg t "$3" --arg id "${4:-}" \
    '{session_id:$s, transcript_path:$t, hook_event_name:"PostToolBatch", tool_calls:[]}
     + (if $a == "" then {} else {agent_type:$a} end) + (if $id == "" then {} else {agent_id:$id} end)' \
    | "$BASH" "$ctx"
}
cexp() { # name expected(none|drain|rotate|noread) output [extra grep]
  local got=none
  if [ -n "$3" ]; then
    if ! printf '%s' "$3" | jq -e '.hookSpecificOutput.hookEventName == "PostToolBatch" and (.hookSpecificOutput.additionalContext|type) == "string"' >/dev/null 2>&1; then got=badjson
    elif printf '%s' "$3" | grep -q "can't be read"; then got=noread
    elif printf '%s' "$3" | grep -q 'rotation level of'; then got=rotate
    elif printf '%s' "$3" | grep -q 'drains from 50%'; then got=drain
    else got=other; fi
  fi
  if [ "$got" = "$2" ] && { [ -z "${4:-}" ] || printf '%s' "$3" | grep -qF -- "$4"; }; then pass=$((pass+1)); else fail=$((fail+1)); echo "FAIL: $1 (expected $2${4:+ with '$4'}, got $got): $3"; fi
}
T="$tmp/t1.jsonl"; : > "$T"
step() { tr_main "$T" "$1"; crun k1 pr-workflow:pr-intake "$T"; }
cexp "196000: below the drain level"          none   "$(step 196000)"
cexp "208000: drain line"                     drain  "$(step 208000)" "208000 tokens, 52% of the 400000-token budget (pr-intake)"
cexp "212000: same step"                      none   "$(step 212000)"
cexp "220000: next step"                      drain  "$(step 220000)" "55%"
cexp "280000: rotation line"                  rotate "$(step 280000)" "70%"
cexp "296000: same step"                      none   "$(step 296000)"
cexp "300000: next step"                      rotate "$(step 300000)" "75%"
cexp "drop to 80000"                          none   "$(step 80000)"
cexp "back to 200000"                         drain  "$(step 200000)" "50%"
step 288000 >/dev/null
cexp "288000 then 244000: line at once"       drain  "$(step 244000)" "61%"
tr_boundary "$T"
cexp "compact boundary after the last usage"  none   "$(crun k1 pr-workflow:pr-intake "$T")"
cexp "after the boundary, 210000 again"       drain  "$(step 210000)" "52%"
tr_main "$T" 300000; tr_side "$T" 10; tr_other "$T"
cexp "sidechain and other entries skipped"    rotate "$(crun k1 pr-workflow:pr-intake "$T")" "300000 tokens"
T2="$tmp/t2.jsonl"; : > "$T2"; tr_main "$T2" 290000
head -c 6291456 /dev/zero | tr '\0' 'x' >> "$T2"; printf '\n' >> "$T2"
cexp "usage 6 MiB before the end still found" rotate "$(crun k2 pr-orchestrator "$T2")" "(pr-orchestrator)"
T3="$tmp/t3.jsonl"; : > "$T3"; tr_main "$T3" 250000
cexp "bare agent name pr-intake"               drain  "$(crun k3 pr-intake "$T3")"
cexp "budget option 1000000: 25%, nothing"     none   "$(CLAUDE_PLUGIN_OPTION_CONTEXT_BUDGET_TOKENS=1000000 crun k4 pr-workflow:pr-orchestrator "$T3")"
cexp "budget option 300000: 83%"               rotate "$(CLAUDE_PLUGIN_OPTION_CONTEXT_BUDGET_TOKENS=300000 crun k5 pr-workflow:pr-orchestrator "$T3")" "83% of the 300000-token budget"
cexp "budget option 3e5: 300000"               rotate "$(CLAUDE_PLUGIN_OPTION_CONTEXT_BUDGET_TOKENS=3e5 crun k5b pr-workflow:pr-orchestrator "$T3")" "300000-token"
cexp "budget option 300000.0: 300000"          rotate "$(CLAUDE_PLUGIN_OPTION_CONTEXT_BUDGET_TOKENS=300000.0 crun k5c pr-workflow:pr-orchestrator "$T3")" "300000-token"
cexp "budget option empty: default"            drain  "$(CLAUDE_PLUGIN_OPTION_CONTEXT_BUDGET_TOKENS= crun k5d pr-workflow:pr-orchestrator "$T3")" "400000-token"
cexp "budget option 300000.5: default"        drain  "$(CLAUDE_PLUGIN_OPTION_CONTEXT_BUDGET_TOKENS=300000.5 crun k5e pr-workflow:pr-orchestrator "$T3")" "400000-token"
cexp "budget option 1e12: default"             drain  "$(CLAUDE_PLUGIN_OPTION_CONTEXT_BUDGET_TOKENS=1e12 crun k5f pr-workflow:pr-orchestrator "$T3")" "400000-token"
T6="$tmp/t6.jsonl"; : > "$T6"; tr_main "$T6" 600000000000
cexp "budget 999999999999 kept whole (no 2^31 clamp)" drain "$(CLAUDE_PLUGIN_OPTION_CONTEXT_BUDGET_TOKENS=999999999999 crun k5g pr-workflow:pr-orchestrator "$T6")" "60% of the 999999999999-token budget"
cexp "budget 999999999999.5: default"          rotate "$(CLAUDE_PLUGIN_OPTION_CONTEXT_BUDGET_TOKENS=999999999999.5 crun k5h pr-workflow:pr-orchestrator "$T6")" "400000-token"
cexp "budget option invalid: default"          drain  "$(CLAUDE_PLUGIN_OPTION_CONTEXT_BUDGET_TOKENS=abc crun k6 pr-workflow:pr-orchestrator "$T3")" "400000-token"
cexp "budget option below 100000: default"     drain  "$(CLAUDE_PLUGIN_OPTION_CONTEXT_BUDGET_TOKENS=50000 crun k7 pr-workflow:pr-orchestrator "$T3")" "400000-token"
before=$(find "$tmp/data" -type f 2>/dev/null | sort)
cexp "author session: nothing"                 none   "$(crun k8 pr-workflow:pr-author "$T3")"
cexp "subagent of a role session: nothing"     none   "$(crun k9 pr-workflow:pr-intake "$T3" agent1)"
cexp "no agent_type: nothing"                  none   "$(crun k10 '' "$T3")"
[ "$(find "$tmp/data" -type f 2>/dev/null | sort)" = "$before" ] && pass=$((pass+1)) || { fail=$((fail+1)); echo "FAIL: non-role sessions wrote state"; }
cexp "no plugin data folder: nothing"          none   "$(CLAUDE_PLUGIN_DATA='' crun k11 pr-workflow:pr-intake "$T3")"
cexp "missing transcript, batch 1"             none   "$(crun k12 pr-workflow:pr-intake "$tmp/none.jsonl")"
cexp "missing transcript, batch 2"             none   "$(crun k12 pr-workflow:pr-intake "$tmp/none.jsonl")"
cexp "missing transcript, batch 3: once"       noread "$(crun k12 pr-workflow:pr-intake "$tmp/none.jsonl")" "pr-intake session"
cexp "missing transcript, batch 4"             none   "$(crun k12 pr-workflow:pr-intake "$tmp/none.jsonl")"
T4="$tmp/t4.jsonl"; tr_other "$T4"
crun k13 pr-workflow:pr-intake "$T4" >/dev/null; crun k13 pr-workflow:pr-intake "$T4" >/dev/null
tr_main "$T4" 10000
cexp "a reading resets the run"                none   "$(crun k13 pr-workflow:pr-intake "$T4")"
: > "$T4"; tr_other "$T4"
cexp "after the reset, batch 1 of a new run"   none   "$(crun k13 pr-workflow:pr-intake "$T4")"
cexp "after the reset, batch 2"                none   "$(crun k13 pr-workflow:pr-intake "$T4")"
cexp "after the reset, batch 3"                noread "$(crun k13 pr-workflow:pr-intake "$T4")"
o=$(printf 'not json' | "$BASH" "$ctx"); rc=$?
[ -z "$o" ] && [ "$rc" = 0 ] && pass=$((pass+1)) || { fail=$((fail+1)); echo "FAIL: malformed input (rc $rc): $o"; }
# The lines are statements, not orders.
for o in "$(crun k14 pr-workflow:pr-intake "$T3")" "$(CLAUDE_PLUGIN_OPTION_CONTEXT_BUDGET_TOKENS=300000 crun k15 pr-workflow:pr-intake "$T3")"; do
  printf '%s' "$o" | jq -r .hookSpecificOutput.additionalContext | grep -qiE '(^|[.;:] )(rotate|drain|stop|start|post|read|run) ' && { fail=$((fail+1)); echo "FAIL: line reads as an instruction: $o"; } || pass=$((pass+1))
done
# An old file in the context folder is pruned.
touch -t 202001010000 "$tmp/data/context/old.told"
crun k16 pr-workflow:pr-intake "$T3" >/dev/null
[ ! -e "$tmp/data/context/old.told" ] && pass=$((pass+1)) || { fail=$((fail+1)); echo "FAIL: old file not pruned"; }
# Pruning: only old state files at the top of the context folder, on the same call.
mkdir -p "$tmp/data/context/sub"; touch -t 202001010000 "$tmp/data/context/sub/x.told" "$tmp/data/context/other.txt" "$tmp/data/context/old2.noread"
crun k16 pr-workflow:pr-intake "$T3" >/dev/null
[ ! -e "$tmp/data/context/old2.noread" ] && [ -e "$tmp/data/context/sub/x.told" ] && [ -e "$tmp/data/context/other.txt" ] && pass=$((pass+1)) || { fail=$((fail+1)); echo "FAIL: pruning scope"; }
# Token counts: 15 digits read, 16 digits no reading.
T7="$tmp/t7.jsonl"; : > "$T7"; tr_main "$T7" 999999999999999
cexp "15-digit token count read"               rotate "$(crun k21 pr-workflow:pr-intake "$T7")" "999999999999999 tokens"
T8="$tmp/t8.jsonl"; printf '%s\n' '{"type":"assistant","message":{"usage":{"input_tokens":1000000000000000,"cache_creation_input_tokens":0,"cache_read_input_tokens":0}}}' > "$T8"
cexp "16-digit token count: no reading"        none   "$(crun k22 pr-workflow:pr-intake "$T8")"
[ "$(cat "$tmp/data/context/k22.noread")" = "1 0" ] && pass=$((pass+1)) || { fail=$((fail+1)); echo "FAIL: 16 digits not counted as no reading"; }
# A special file as a state file: nothing read or written, the hook doesn't block.
# The hook runs in the background with its own input and output files; if it is still
# running after 5 s, the FIFO is opened read-write to unblock it, so a regression fails
# here instead of hanging the suite.
fifo="$tmp/data/context/k23.told"; mkfifo "$fifo"
jq -nc --arg t "$T3" '{session_id:"k23", transcript_path:$t, hook_event_name:"PostToolBatch", agent_type:"pr-workflow:pr-intake"}' > "$tmp/k23.in"
"$BASH" "$ctx" < "$tmp/k23.in" > "$tmp/k23.out" 2>/dev/null & hp=$!
blocked=""; for _ in 1 2 3 4 5 6 7 8 9 10; do kill -0 "$hp" 2>/dev/null || break; sleep 0.5; done
if kill -0 "$hp" 2>/dev/null; then blocked=1; exec 3<>"$fifo"; exec 3>&-; kill "$hp" 2>/dev/null; fi
wait "$hp" 2>/dev/null
[ -z "$blocked" ] && [ -p "$fifo" ] && pass=$((pass+1)) || { fail=$((fail+1)); echo "FAIL: FIFO state file blocked the hook or was replaced"; }
# Writes leave no temp files behind.
[ -z "$(find "$tmp/data/context" -maxdepth 1 -name '.tmp.*')" ] && pass=$((pass+1)) || { fail=$((fail+1)); echo "FAIL: temp files left"; }
# An out-of-range token count is no reading: no line, nothing on stderr.
T5="$tmp/t5.jsonl"; printf '%s\n' '{"type":"assistant","message":{"usage":{"input_tokens":1e30,"cache_creation_input_tokens":0,"cache_read_input_tokens":0}}}' > "$T5"
o=$(crun k17 pr-workflow:pr-intake "$T5" 2>"$tmp/err"); rc=$?
[ -z "$o" ] && [ "$rc" = 0 ] && [ ! -s "$tmp/err" ] && pass=$((pass+1)) || { fail=$((fail+1)); echo "FAIL: 1e30 tokens (rc $rc): $o $(cat "$tmp/err")"; }
# Links: a linked context folder or state file gets no write.
L="$tmp/ldata"; mkdir -p "$L/real"; ln -s "$L/real" "$L/context"
o=$(CLAUDE_PLUGIN_DATA="$L" crun k18 pr-workflow:pr-intake "$T3"); [ -z "$o" ] && [ -z "$(ls "$L/real")" ] && pass=$((pass+1)) || { fail=$((fail+1)); echo "FAIL: linked context folder written: $o"; }
ln -s "$tmp/victim" "$tmp/data/context/k19.told"
o=$(crun k19 pr-workflow:pr-intake "$T3"); [ -z "$o" ] && [ ! -e "$tmp/victim" ] && pass=$((pass+1)) || { fail=$((fail+1)); echo "FAIL: linked state file written: $o"; }
# A transcript path starting with - is read as a path.
cp "$T3" "$tmp/-t.jsonl"; o=$(cd "$tmp" && crun k20 pr-workflow:pr-intake "-t.jsonl")
printf '%s' "$o" | grep -q '250000 tokens' && pass=$((pass+1)) || { fail=$((fail+1)); echo "FAIL: dash path: $o"; }
# hooks.json names the hook on PostToolBatch.
jq -e '.hooks.PostToolBatch[0].hooks[0].command | endswith("/hooks/context-level.sh\"") or endswith("/hooks/context-level.sh")' "$here/hooks/hooks.json" >/dev/null && pass=$((pass+1)) || { fail=$((fail+1)); echo "FAIL: hooks.json PostToolBatch entry"; }

# cache-read-guard (#73): sed on the plugin's own cache files is denied, every time.
crg() { # cwd command -> hook stdout
  printf '%s' "$2" | jq -Rs --arg c "$1" '{session_id:"g1", cwd:$c, hook_event_name:"PreToolUse", tool_name:"Bash", tool_input:{command:.}}' | "$BASH" "$cguard"
}
P=/h/.claude-B/plugins/cache/mnemcik/pr-workflow/0.15.0/skills/pr-intake/SKILL.md
Q='/h/my dir/plugins/cache/mp/pr-workflow/0.1.0/README.md'
O=/h/.claude/plugins/cache/mnemcik/independent-review/1.0.0/skills/x/SKILL.md
# Criterion 1: denied.
expect "sed range on a cache file"                    deny "$(crg /w "sed -n '/^## A/,/^## B/p' $P")"
expect "same sed again (every time)"                  deny "$(crg /w "sed -n '/^## A/,/^## B/p' $P")"
expect "after cd ... &&"                              deny "$(crg /w "cd /w && sed -n 1,20p $P")"
expect "after VAR= prefix"                            deny "$(crg /w "LC_ALL=C sed -n 1p $P")"
expect "double-quoted path with a space"              deny "$(crg /w "sed -n 1p \"$Q\"")"
expect "single-quoted path"                           deny "$(crg /w "sed -n 1p '$P'")"
expect "\$HOME path"                                  deny "$(crg /w 'sed -n 1p "$HOME/.claude/plugins/cache/m/pr-workflow/0.15.0/README.md"')"
r3=$(crg /w 'sed -n 1p "$HOME/.claude/plugins/cache/m/pr-workflow/0.15.0/README.md"' | jq -r '.hookSpecificOutput.permissionDecisionReason')
case "$r3" in *"Read $HOME/.claude/plugins/cache/m/pr-workflow/0.15.0/README.md with"*) pass=$((pass+1)) ;; *) fail=$((fail+1)); echo "FAIL: \$HOME expanded in the reason: $r3" ;; esac
r4=$(crg '' 'sed -n 1p ${HOME}/.claude/plugins/cache/m/pr-workflow/x' | jq -r '.hookSpecificOutput.permissionDecisionReason')
case "$r4" in *"Read $HOME/.claude/plugins/cache/m/pr-workflow/x with"*) pass=$((pass+1)) ;; *) fail=$((fail+1)); echo "FAIL: \${HOME} with no cwd: $r4" ;; esac
r5=$(crg /w 'sed -n 1p "$CFG/plugins/cache/m/pr-workflow/x"' | jq -r '.hookSpecificOutput.permissionDecisionReason')
case "$r5" in *'Read $CFG/plugins/cache/m/pr-workflow/x with'*) pass=$((pass+1)) ;; *) fail=$((fail+1)); echo "FAIL: other variable named as written: $r5" ;; esac
r6=$(crg /w "sed -n 1p \$'$P'" | jq -r '.hookSpecificOutput.permissionDecisionReason')
case "$r6" in *"Read $P with"*) pass=$((pass+1)) ;; *) fail=$((fail+1)); echo "FAIL: \$'...' word: $r6" ;; esac
expect "timeout 5 sed"                                deny "$(crg /w "timeout 5 sed -n 1p $P")"
expect "nice -n 5 sed"                                deny "$(crg /w "nice -n 5 sed -n 1p $P")"
expect "env -i sed"                                   deny "$(crg /w "env -i sed -n 1p $P")"
expect "env -u X sed"                                 deny "$(crg /w "env -u X sed -n 1p $P")"
expect "stdbuf -oL sed"                               deny "$(crg /w "stdbuf -oL sed -n 1p $P")"
expect "timeout -s KILL 5 sed"                        deny "$(crg /w "timeout -s KILL 5 sed -n 1p $P")"
expect "long wrapper options with a separate value"   deny "$(crg /w "timeout --signal KILL --kill-after 5 10 sed -n 1p $P")"
expect "env --unset / nice --adjustment / stdbuf --output" deny "$(crg /w "env --unset X nice --adjustment 5 stdbuf --output L sed -n 1p $P")"
expect "BSD -i '' into the cache"                     deny "$(crg /w "sed -i '' 1d $P")"
expect "-e script, file after"                        deny "$(crg /w "sed -e 1p -n $P")"
expect "--expression=, file after"                    deny "$(crg /w "sed --expression=1p $P")"
expect "-f value is a file argument"                  deny "$(crg /w "sed -f $P README.md")"
expect "--file= value"                                deny "$(crg /w "sed --file=$P README.md")"
expect "combined -ne"                                 deny "$(crg /w "sed -ne 1p $P")"
expect "second of several files"                      deny "$(crg /w "sed -n 1p a.md $P")"
expect "sed after a pipe"                             deny "$(crg /w "true | sed -n 1p $P")"
expect "sed in \$( )"                                 deny "$(crg /w "x=\$(sed -n 1p $P)")"
expect "/usr/bin/sed"                                 deny "$(crg /w "/usr/bin/sed -n 1p $P")"
expect "sed after then"                               deny "$(crg /w "if true; then sed -n 1p $P; fi")"
expect "relative path inside the cache"               deny "$(crg /h/.claude/plugins/cache/m/pr-workflow/0.15.0 'sed -n 1p skills/pr-author/SKILL.md')"
expect "output redirect into the cache"               deny "$(crg /w "sed -n 1p README.md > $P")"
expect "sed after a heredoc"                          deny "$(crg /w "$(printf 'cat <<EOF\nhello\nEOF\nsed -n 1p %s' "$P")")"
reason=$(crg /w "sed -n 1p $P" | jq -r '.hookSpecificOutput.permissionDecisionReason')
case "$reason" in *"Read tool"*"$P"*|*"$P"*"Read tool"*) pass=$((pass+1)) ;; *) fail=$((fail+1)); echo "FAIL: reason names the Read tool and the path: $reason" ;; esac
expect "&> target into the cache"                     deny "$(crg /w "sed -n 1p README.md &> $P")"
expect "command sed / env sed"                        deny "$(crg /w "command sed -n 1p $P; env LC_ALL=C sed -n 1p README.md")"
expect "relative path from the marketplace folder"    deny "$(crg /h/.claude/plugins/cache/m 'sed -n 1p pr-workflow/0.15.0/README.md')"
expect "relative path from the plugins folder"        deny "$(crg /h/.claude/plugins 'sed -n 1p cache/m/pr-workflow/0.15.0/README.md')"
expect "./ relative path from the marketplace folder" deny "$(crg /h/.claude/plugins/cache/m 'sed -n 1p ./pr-workflow/0.15.0/README.md')"
expect "./cache from the plugins folder"              deny "$(crg /h/.claude/plugins 'sed -n 1p ./cache/m/pr-workflow/x')"
expect "../ into the plugin from a sibling"           deny "$(crg /h/.claude/plugins/cache/m/other 'sed -n 1p ../pr-workflow/0.15.0/README.md')"
expect "../ leaving the cache passes"                 none "$(crg /h/.claude/plugins/cache/m/pr-workflow/0.15.0 'sed -n 1p ../../../../../../w/README.md')"
expect "// and /./ in an absolute path"               deny "$(crg /w 'sed -n 1p /h//plugins/./cache/m//pr-workflow/x')"
expect "cwd with // and /./ inside the cache"         deny "$(crg /h/.claude/plugins//cache/./m/pr-workflow/0.15.0 'sed -n 1p README.md')"
expect "relative path with no cwd passes"             none "$(crg '' 'sed -n 1p ../plugins/cache/m/pr-workflow/x')"
expect "relative path from a config folder"           deny "$(crg /h/.claude 'sed -n 1p plugins/cache/m/pr-workflow/0.15.0/README.md')"
r2=$(crg /h/.claude/plugins/cache/m/pr-workflow/0.15.0 'sed -n 1p skills/x/SKILL.md' | jq -r '.hookSpecificOutput.permissionDecisionReason')
case "$r2" in *"Read /h/.claude/plugins/cache/m/pr-workflow/0.15.0/skills/x/SKILL.md with"*) pass=$((pass+1)) ;; *) fail=$((fail+1)); echo "FAIL: reason gives the resolved path: $r2" ;; esac
# Criterion 2: other commands on the cache pass.
expect "cat a cache file"                             none "$(crg /w "cat $P")"
expect "ls and diff of the cache"                     none "$(crg /w "ls /h/.claude/plugins/cache/m/pr-workflow/; diff $P /tmp/x")"
expect "bin/ command by full path"                    none "$(crg /w "/h/.claude/plugins/cache/m/pr-workflow/0.15.0/bin/pr-watch --help")"
expect "pr-session from the cache"                    none "$(crg /w '"${CLAUDE_CONFIG_DIR:-$HOME/.claude}"/plugins/cache/m/pr-workflow/0.15.0/bin/pr-session --role intake')"
# Criterion 3: quoted words, heredoc bodies, other subcommands, input redirection pass.
expect "gh body quotes a sed in backticks"            none "$(crg /w "gh issue comment 73 --body \"Ran \\\`sed -n 1p $P\\\` and it asked.\"")"
expect "gh body single-quoted"                        none "$(crg /w "gh issue comment 73 --body 'ran sed -n 1p $P; it asked'")"
expect "git commit heredoc body"                      none "$(crg /w "$(printf 'git commit -F - <<'"'"'EOF'"'"'\nfix: sed -n 1p %s\nEOF' "$P")")"
expect "<<- heredoc with tab-indented end"            none "$(crg /w "$(printf 'cat <<-EOF\n\tsed -n 1p %s\n\tEOF' "$P")")"
expect "sed on a repo file, then cat of the cache"    none "$(crg /w "sed -n 1p README.md; cat $P")"
expect "input redirection only"                       none "$(crg /w "sed -n 1p < $P")"
expect "here-string"                                  none "$(crg /w "sed -n p <<< $P")"
expect "process substitution input to diff"           none "$(crg /w "diff <(cat $P) README.md")"
long=$(printf 'x %s sed -n 1p ' "$P"; for _ in $(seq 1 400); do printf 'sed -n 1p %s; ' "$P"; done)
expect "long quoted body full of sed and cache paths" none "$(crg /w "gh pr comment 1 --body \"$long\"")"
expect "a comment names the cache path"               none "$(crg /w "sed -n 1p README.md  # cf $P")"
expect "a comment line, then sed on a repo file"      none "$(crg /w "$(printf '# sed -n 1p %s\nsed -n 1p README.md' "$P")")"
expect "# inside a word is not a comment"             deny "$(crg /w "sed -n 1p a#b $P")"
huge=$(head -c 140000 /dev/zero | tr '\0' x)
expect "just under 128 KiB is still checked"          deny "$(crg /w "sed -n 1p $P; echo ${huge:0:130000}")"
wide=$(printf '\303\251%.0s' $(seq 1 70000))
expect "over 128 KiB in bytes, not characters"        none "$(crg /w "sed -n 1p $P; echo $wide")"
expect "command over 128 KiB passes (limit)"          none "$(crg /w "sed -n 1p $P; echo $huge")"
# Criterion 4: sed whose file arguments name no pr-workflow cache path.
expect "sed on a repo file"                           none "$(crg /w 'sed -n 1,5p README.md')"
expect "sed on another plugin's cache"                none "$(crg /w "sed -n 1p $O")"
expect "script mentions the cache path"               none "$(crg /w "sed -n 's|/plugins/cache/x/pr-workflow/|X|p' README.md")"
expect "-e script mentions the cache path"            none "$(crg /w "sed -e 's|/plugins/cache/x/pr-workflow/|X|' README.md")"
expect "BSD -i '' edit, script names the cache"      none "$(crg /w "sed -i '' 's|/plugins/cache/m/pr-workflow/|X|' README.md")"
expect "BSD -i .bak edit, script names the cache"     none "$(crg /w "sed -i .bak 's|/plugins/cache/m/pr-workflow/|X|' README.md")"
expect "GNU -i edit, script names the cache"          none "$(crg /w "sed -i 's|/plugins/cache/m/pr-workflow/|X|' README.md")"
expect "fd number before > inside the cache"          none "$(crg /h/.claude/plugins/cache/m/pr-workflow/0.15.0 'sed -n 1p /w/README.md 2>/dev/null')"
expect ">&2 inside the cache"                         none "$(crg /h/.claude/plugins/cache/m/pr-workflow/0.15.0 'sed -n 1p /w/README.md >&2')"
expect "-l value then file"                           none "$(crg /w 'sed -l 80 -n l README.md')"
expect "no sed at all"                                none "$(crg /w "head -3 $P")"
expect "word containing sed is not sed"               none "$(crg /w "used=1 parsed -n 1p $P")"
# Criterion 5: fails open.
expect "malformed input (cache guard)"                none "$(printf 'not json' | "$BASH" "$cguard")"
expect "empty input (cache guard)"                    none "$(printf '' | "$BASH" "$cguard")"
mkdir -p "$tmp/nojq" && ln -sf "$(command -v cat)" "$tmp/nojq/cat"
expect "no jq (cache guard)"                          none "$(jq -n --arg cmd "sed -n 1p $P" '{cwd:"/w",tool_input:{command:$cmd}}' | PATH="$tmp/nojq" "$BASH" "$cguard" 2>/dev/null)"
# hooks.json names it on Bash with the sed filter.
jq -e '.hooks.PreToolUse[] | select(.matcher=="Bash") | .hooks[] | select(.if=="Bash(sed *)") | .command | endswith("/hooks/cache-read-guard.sh")' "$here/hooks/hooks.json" >/dev/null && pass=$((pass+1)) || { fail=$((fail+1)); echo "FAIL: hooks.json cache-read-guard entry"; }

echo "passed: $pass, failed: $fail"
[ "$fail" = 0 ]

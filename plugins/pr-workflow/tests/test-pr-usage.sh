#!/bin/bash
# Offline tests for bin/pr-usage, on made-up logs. Run: bash plugins/pr-workflow/tests/test-pr-usage.sh
# The numbers in the messages (c7 …) are the acceptance criteria of specs/gh-89-token-cost/spec.md.
set -u
here=$(cd "$(dirname "$0")/.." && pwd)
pu="$here/bin/pr-usage"
tmp=$(cd "$(mktemp -d)" && pwd -P)
trap 'chmod -R u+rwX "$tmp"; rm -rf "$tmp"' EXIT
export CLAUDE_CONFIG_DIR="$tmp/cfg"
P="$tmp/cfg/projects/p"; mkdir -p "$P" "$tmp/ws" "$tmp/other"; ln -s "$tmp/ws" "$tmp/link"
pass=0; fail=0
ok() { pass=$((pass + 1)); }
shown=""
no() { # name [output]: the same output is shown once
  fail=$((fail + 1)); echo "FAIL: $1"
  [ -z "${2:-}" ] || [ "$2" = "$shown" ] || { shown=$2; printf '%s\n' "$2" | sed 's/^/    /'; }
}
has() { case "$OUT" in *"$2"*) ok ;; *) no "$1: lacks: $2" "$OUT" ;; esac; }
hasnt() { case "$OUT" in *"$2"*) no "$1: has: $2" "$OUT" ;; *) ok ;; esac; }
run() { OUT=$("$BASH" "$pu" "$@" 2>&1); RC=$?; }
rc() { if [ "$RC" = "$2" ]; then ok; else no "$1: exit $RC, want $2" "$OUT"; fi; }

# Log lines. M is a marker put into every text a log holds; it must never be printed (c8).
M=SECRETMARK
CWD="$tmp/ws"; DAY=2026-03-02
role() { jq -nc --arg r "$1" --arg m "$M" '{type: "agent-setting", agentSetting: $r, sessionId: $m}'; }
user() { # time text
  jq -nc --arg t "${DAY}T$1.000Z" --arg x "$2" --arg c "$CWD" --arg m "$M" '{type: "user", timestamp: $t, cwd: $c, gitBranch: $m, message: {role: "user", content: ($x + "\n" + $m)}}'; }
# asst time id input write read output [content-json] [model] [write-5m]
asst() {
  jq -nc --arg t "${DAY}T$1.000Z" --arg id "$2" --argjson i "$3" --argjson w "$4" --argjson r "$5" --argjson o "$6" \
    --argjson c "${7:-[]}" --arg mo "${8:-claude-opus-5-6}" --argjson m5 "${9:-0}" --arg cwd "$CWD" --arg m "$M" \
    '{type: "assistant", timestamp: $t, cwd: $cwd, message: {id: $id, model: $mo, content: ([{type: "text", text: $m}] + $c),
      usage: {input_tokens: $i, cache_creation_input_tokens: $w, cache_read_input_tokens: $r, output_tokens: $o,
              cache_creation: {ephemeral_5m_input_tokens: $m5, ephemeral_1h_input_tokens: ($w - $m5)}}}}'; }
tool() { jq -nc --arg n "$1" --argjson i "$2" '[{type: "tool_use", id: "t", name: $n, input: $i}]'; }
sh_() { tool Bash "$(jq -nc --arg c "$1" '{command: $c}')"; }
agent() { tool Agent "$(jq -nc --arg s "$1" --arg d "$2 $M" --arg m "$M" '{subagent_type: $s, description: $d, prompt: $m}')"; }
notice() { jq -nc --arg m "$M" --arg b "$1" '{type: "attachment", attachment: {type: "hook_additional_context", hookEvent: "PostToolBatch", content: ["pr-workflow: context at 230000 tokens, 51% of the \($b)-token budget (pr-intake). " + $m]}}'; }
filler() { # n: small requests, size 2,000, cost 100 each
  local k; for k in $(seq "$1"); do asst "10:00:$(printf %02d "$k")" "f$k" 0 0 2000 0; done; }
IR=independent-review:code-reviewer

# Intake A: lean, budget 450,000. Worked out by hand:
#  a1  input 1000, write 9000 (1 h), read 0, output 100       size  10,000  cost 1000+18000+500       = 19,500
#  a2  two lines, the last one counts: write 2000 (5 min 1000), read 98,000, output 200
#                                                             size 100,000  cost 1250+2000+4900+1000  =  9,150  runs the first write
#  a3  a woken turn that only reads: read 100,000, output 10  size 100,000  cost 5000+50              =  5,050  without action
#  a4  a woken turn that comments: read 100,000, output 10                                               5,050
#  a5  61 minutes later: write 200,000, read 30,000           size 230,000  cost 400000+1500          = 401,500  idle rewrite (400,000)
#  a6  read 230,000, output 0                                 size 230,000  cost                      =  11,500
#  main 451,750; subagents 10,000 (correctness: input 10,000) + 5,000 (security: input 5,000) = 466,750
{ role pr-workflow:pr-intake; user 08:00:00 $'start: full\nrole: intake\nstart: lean'
  asst 08:00:01 a1 1000 9000 0 100
  asst 08:00:10 a2 0 2000 98000 1 "$(sh_ 'which pr-head-ready; git status')" claude-opus-5-6 1000
  asst 08:00:11 a2 0 2000 98000 200 "$(sh_ 'git -C "/a b" commit -m x')" claude-opus-5-6 1000
  user 08:01:00 '<task-notification> watcher'
  asst 08:01:01 a3 0 0 100000 10 "$(sh_ 'gh pr view 1; gh api repos/o/r/pulls/1 --jq ".[] | .x" | cut -f1')"
  user 08:02:00 'Another session sent: <cross-session-message from="x">'
  asst 08:02:01 a4 0 0 100000 10 "$(sh_ 'gh pr comment 1 -F f')"
  asst 09:03:02 a5 0 200000 30000 0 "$(agent $IR 'Correctness review')"
  asst 09:03:03 a6 0 0 230000 0 "$(agent $IR 'SECURITY review')"
  notice 450000; } > "$P/a.jsonl"
mkdir -p "$P/a/subagents/deep"
asst 09:04:00 s1 10000 0 0 0 > "$P/a/subagents/agent-1.jsonl"
asst 09:04:00 s2 5000 0 0 0 > "$P/a/subagents/deep/agent-2.jsonl"
# Intake B: lean, budget 500,000, no round, never writes. The context notice's words also stand in a file it read.
{ role pr-intake; user 08:00:00 'start: lean'; asst 08:00:01 b1 20000 0 0 0; filler 5; notice 500000; } > "$P/b.jsonl"
# Intake C: started before the change (no start line), three rounds, over the budget: never in table 2.
{ role pr-workflow:pr-intake; user 08:00:00 hello; asst 08:00:01 c1 30000 0 0 0 "$(agent $IR one)"
  asst 08:00:02 c2 0 0 2000 0 "$(agent independent-review:doc-reviewer two)"; asst 08:00:03 c3 0 0 2000 0 "$(agent $IR three)"
  asst 08:00:04 c4 0 0 2000 0 "$(agent general-purpose review)"; filler 3; notice 450000; } > "$P/c.jsonl"
# Intake D: lean, only quotes the notice in a tool result: hasn't reached the stop level.
{ role pr-workflow:pr-intake; user 08:00:00 'start: lean'; asst 08:00:01 d1 40000 0 0 0; filler 5
  jq -nc '{type: "user", message: {content: [{type: "tool_result", content: "pr-workflow: context at 230000 tokens, 51% of the 450000-token budget"}]}}'; } > "$P/d.jsonl"
# An author with a full start, through a link to the folder, and one broken line; another model.
CWD="$tmp/link"
{ role pr-workflow:pr-author; user 08:00:00 'start: full'; asst 08:00:01 e1 50000 0 0 0 '[]' claude-other-9; filler 5; echo '{"broken'; } > "$P/e.jsonl"
CWD="$tmp/ws"
# None of these count.
{ role pr-workflow:pr-author; user 08:00:00 'start: lean'; filler 5; } > "$P/short.jsonl"                   # five requests
{ user 08:00:00 'Load pr-workflow:pr-intake "agentSetting":"pr-workflow:pr-intake"'; asst 08:00:01 n1 777000 0 0 0; filler 6; } > "$P/norole.jsonl"
CWD="$tmp/other"; { role pr-workflow:pr-author; user 08:00:00 x; asst 08:00:01 o1 777000 0 0 0; filler 6; } > "$P/otherdir.jsonl"
CWD="$tmp/ws/sub"; mkdir -p "$CWD"; { role pr-workflow:pr-author; user 08:00:00 x; asst 08:00:01 u1 777000 0 0 0; filler 6; } > "$P/subdir.jsonl"
CWD="$tmp/ws"
DAY=2026-03-01; { role pr-workflow:pr-author; user 23:59:59 x; asst 23:59:59 p1 777000 0 0 0; filler 6; } > "$P/before.jsonl"
DAY=2026-03-04; { role pr-workflow:pr-orchestrator; user 00:00:00 x; asst 00:00:01 q1 60000 0 0 0; filler 5; } > "$P/after.jsonl"

find "$tmp" | sort > "$tmp.before"
run --since 2026-03-02 --until 2026-03-03 --dir "$tmp/ws"
find "$tmp" | sort | cmp -s - "$tmp.before" && ok || no "c7: a file was written"; rm -f "$tmp.before"
rc c7 0
has "c7 sessions" '| Sessions (lean, full, not stated) | 0 (0, 0, 0) | 4 (3, 0, 1) | 1 (0, 1, 0) |'
has "c7 first request" '| First request, median | – | 25,000 | 50,000 |'            # 10,000 20,000 30,000 40,000
has "c7 first write" '| At the first write, median | – | 100,000 | – |'
has "c7 largest" '| Largest, median | – | 35,000 | 50,000 |'                       # 230,000 20,000 30,000 40,000
# Costs: A 466,750; B 20,500; C 30,600; D 40,500; the author 50,500. All 608,850; the intakes 558,350.
has "c7 share" '| Share of the cost | 0% | 92% | 8% |'
has "c7 cost per session" '| Cost per session, median, thousands | – | 36 | 51 |'   # (30,600 + 40,500) / 2 = 35,550; 50,500
has "c7 subagents" "| Subagents, share of the role's cost | – | 3% | 0% |"          # 15,000 of 558,350
has "c7 reviewers" '| Reviewers per session, mean | – | 1.25 | 0.00 |'              # 2 + 0 + 3 + 0
has "c7 rounds" '| Review rounds per session, mean | – | 1.00 | 0.00 |'             # 1 + 0 + 3 + 0
has "c7 idle" '| Idle rewrites (share of cost) | 0 (–) | 1 (72%) | 0 (0%) |'        # 400,000 of 558,350
has "c7 quiet" '| Turns without action (share of cost), estimate | 0 (–) | 1 (1%) | 0 (0%) |'
has "c7 table 2: two budgets apart" '| Context budget | 450,000 | 500,000 |'
has "c7 table 2: only lean intakes at the stop level" '| Sessions | 1 | 1 |'
has "c7 table 2: room" '| Room after the start, mean | 125,000 | – |'               # 225,000 - 100,000
has "c7 table 2: no writing command" '| Left out of the room: no writing command | 0 | 1 |'
has "c7 table 2: sessions with a round" '| Sessions with a review round | 1 | 0 |'
has "c7 table 2: rounds" '| Review rounds in those, mean | 1.00 | – |'
has "other model" '1 counted sessions also used another model'
hasnt "other model isn't named" claude-other
has "c9 broken line, short session" "Left out: 1 sessions with five requests or fewer. Couldn't read: 0 logs or log folders, 1 lines."
hasnt "c8 marker" "$M"; hasnt "c8 path" "$tmp"
whole=$OUT
# The folder: the current one by default, and through a link.
OUT=$(cd "$tmp/ws" && "$BASH" "$pu" --since 2026-03-02 --until 2026-03-03 2>&1); [ "$OUT" = "$whole" ] && ok || no "default folder" "$OUT"
run --since 2026-03-02 --until 2026-03-03 --dir "$tmp/link"; [ "$OUT" = "$whole" ] && ok || no "--dir through a link" "$OUT"
# Without --until, later days count; the first day is included, the last one too.
run --since 2026-03-02 --dir "$tmp/ws"; has "no --until" '| Sessions (lean, full, not stated) | 1 (0, 0, 1) | 4'
run --since 2026-03-04 --until 2026-03-04 --dir "$tmp/ws"; has "one day" '| 1 (0, 0, 1) | 0 (0, 0, 0) | 0 (0, 0, 0) |'; has "nobody lean" "None yet."
run --since 2027-01-01 --dir "$tmp/ws"; rc "no session" 0; has "no session" "No session found."; has "no session: the last line" "Couldn't read: 0 logs or log folders, 0 lines."
# The limits of the definitions, one intake on its own day: 100,000 + 100,000 (55 minutes later, not more: no idle rewrite)
# + 102,500 (half of it read: none) + 200 + 100,500 (the one idle rewrite, 100,000) + 80,000 (40,000 written, not more) = 483,200.
DAY=2026-04-01
{ role pr-workflow:pr-intake; user 08:00:00 'start: lean'; asst 08:00:01 g1 100000 0 0 0; asst 08:55:01 g2 0 50000 0 0; asst 09:56:00 g3 0 50000 50000 0
  filler 2; asst 10:57:00 g4 0 50000 10000 0; user 11:58:00 '<task-notification> x' | jq -c '.isMeta = true'; asst 11:58:01 g5 0 40000 0 0
  asst 11:58:02 g6 900000 0 0 0 | jq -c '.isSidechain = true'; asst 11:58:03 g7 900000 0 0 0 '[]' '<synthetic>'
  notice 450000 | jq -c '.attachment.hookEvent = "SessionStart"'
  jq -nc '{type: "attachment", attachment: {type: "hook_additional_context", hookEvent: "PostToolBatch", content: [{a: 1}]}}'; } > "$P/g.jsonl"
run --since $DAY --until $DAY --dir "$tmp/ws"
has "limits: one session" '| 0 (0, 0, 0) | 1 (1, 0, 0) | 0 (0, 0, 0) |'; has "limits: cost" '| Cost per session, median, thousands | – | 483 | – |'
has "limits: largest" '| Largest, median | – | 100,000 | – |'; has "limits: idle" '| 0 (–) | 1 (21%) | 0 (–) |'
has "limits: quiet" 'estimate | 0 (–) | 0 (0%) | 0 (–) |'; has "limits: another hook's notice" "None yet."; has "limits: lines" "0 logs or log folders, 0 lines."
rm "$P/g.jsonl"
# A review worker's reviewers count for its session (#88), once per round. An intake with one round of its own; worker 1 with a
# correctness and a security reviewer (one round), worker 2 with one reviewer (one round), worker 3 that stopped at a deviation
# (none), and helpers that aren't reviewers: 2 + 2 + 1 = 5 reviewers, 1 + 1 + 1 = 3 rounds. An author whose helper starts one: 1.
DAY=2026-04-02
{ role pr-workflow:pr-intake; user 08:00:00 'start: lean'; asst 08:00:01 h1 1000 0 0 0 "$(agent pr-workflow:pr-review-worker 'Review round')"
  asst 08:00:02 h2 1000 0 0 0 "$(agent $IR 'Correctness review')"; asst 08:00:03 h3 1000 0 0 0 "$(agent $IR 'Security review')"; filler 4; notice 450000; } > "$P/h.jsonl"
mkdir -p "$P/h/subagents"; S="$P/h/subagents"
side() { jq -c '.isSidechain = true'; }
{ asst 08:01:00 w1 1000 0 0 0 "$(agent $IR 'Correctness review')" | side; asst 08:01:01 w2 1000 0 0 0 "$(agent $IR 'Security review')" | side; } > "$S/agent-w1.jsonl"
asst 08:01:02 r1 1000 0 0 0 "$(sh_ 'git diff')" | side > "$S/agent-r1.jsonl"
asst 08:02:00 w3 1000 0 0 0 "$(agent $IR 'Correctness review')" | side > "$S/agent-w2.jsonl"
asst 08:03:00 w4 1000 0 0 0 "$(agent Explore 'Correctness review')" | side > "$S/agent-w3.jsonl"
{ role pr-workflow:pr-author; user 08:00:00 'start: lean'; asst 08:00:01 k1 1000 0 0 0; filler 5; } > "$P/k.jsonl"
mkdir -p "$P/k/subagents"; asst 08:01:00 k2 1000 0 0 0 "$(agent $IR 'Correctness review')" | side > "$P/k/subagents/agent-1.jsonl"
run --since $DAY --until $DAY --dir "$tmp/ws"
has "workers: reviewers" '| Reviewers per session, mean | – | 5.00 | 1.00 |'; has "workers: rounds" '| Review rounds per session, mean | – | 3.00 | 1.00 |'
has "workers: the number for #88" '| Review rounds in those, mean | 3.00 |'; hasnt "workers: marker" "$M"
rm -r "$P/h" "$P/k" "$P/h.jsonl" "$P/k.jsonl"
# A linked subagents folder counts too.
mv "$P/a/subagents" "$tmp/subs"; ln -s "$tmp/subs" "$P/a/subagents"
run --since 2026-03-02 --until 2026-03-03 --dir "$tmp/ws"; [ "$OUT" = "$whole" ] && ok || no "linked subagents folder" "$OUT"
rm "$P/a/subagents"; mv "$tmp/subs" "$P/a/subagents"
# CDPATH doesn't change what a relative --dir means.
mkdir -p "$tmp/cd/ws"; OUT=$(cd "$tmp" && CDPATH="$tmp/cd" "$BASH" "$pu" --since 2026-03-02 --until 2026-03-03 --dir ws 2>&1); [ "$OUT" = "$whole" ] && ok || no "CDPATH" "$OUT"

# c9: logs that can't be read (root reads everything, so only as another user).
if [ "$(id -u)" != 0 ]; then
  chmod 000 "$P/d.jsonl" "$P/a/subagents/agent-1.jsonl"
  run --since 2026-03-02 --until 2026-03-03 --dir "$tmp/ws"; rc c9 0
  has "c9 two unreadable" "Couldn't read: 2 logs or log folders, 1 lines."; has "c9 the rest counts" '| 3 (2, 0, 1) |'; hasnt "c9 no path" "$tmp"
  chmod 600 "$P/d.jsonl" "$P/a/subagents/agent-1.jsonl"
  mkdir "$tmp/cfg/projects/closed"; chmod 000 "$tmp/cfg/projects/closed" "$P/a/subagents/deep"
  run --since 2026-03-02 --until 2026-03-03 --dir "$tmp/ws"
  has "c9 folders that can't be read" "Couldn't read: 2 logs or log folders, 1 lines."; hasnt "c9 folders: no path" "$tmp"
  chmod 700 "$tmp/cfg/projects/closed" "$P/a/subagents/deep"; rmdir "$tmp/cfg/projects/closed"
  chmod 000 "$P/a"; run --since 2026-03-02 --until 2026-03-03 --dir "$tmp/ws"; chmod 700 "$P/a"
  has "c9 a closed session folder" "Couldn't read: 1 logs or log folders, 1 lines."; hasnt "c9 closed session folder: no path" "$tmp"
else echo "skip: unreadable logs (running as root)"; fi

# A valid line with wrong types counts as broken; the rest of its log still counts.
cp "$P/b.jsonl" "$tmp/b"
for l in '{"type":"assistant","message":{"id":"x","usage":{"input_tokens":"'$M'"}}}' '{"type":"assistant","message":"'$M'"}' \
  '{"type":"assistant","message":{"content":[{"type":"tool_use","name":"Bash","input":"'$M'"}]}}' '["'$M'"]' \
  '{"type":"attachment","attachment":"'$M'"}' '{"type":"assistant","message":{"usage":"'$M'"}}' '{"type":"assistant","message":{"usage":{"cache_creation":7}}}'; do echo "$l"; done >> "$P/b.jsonl"
run --since 2026-03-02 --until 2026-03-03 --dir "$tmp/ws"
[ "$OUT" = "${whole/, 1 lines./, 8 lines.}" ] && ok || no "c9 wrong types" "$OUT"; cp "$tmp/b" "$P/b.jsonl"
# A log that goes away between the search and the read: counted, and its path isn't shown.
mkdir "$tmp/gone"; printf '#!/bin/bash\n%q "$@"\n[ "$2" != -mindepth ] || echo %q\n' "$(command -v find)" "$P/vanished.jsonl" > "$tmp/gone/find"; chmod +x "$tmp/gone/find"
OUT=$(PATH="$tmp/gone:$PATH" "$BASH" "$pu" --since 2026-03-02 --until 2026-03-03 --dir "$tmp/ws" 2>&1)
has "c9 vanished log" "Couldn't read: 1 logs or log folders, 1 lines."; hasnt "c8 vanished log: no path" "$tmp"
# The logs folder may be a link.
mkdir "$tmp/linked"; ln -s "$tmp/cfg/projects" "$tmp/linked/projects"
CLAUDE_CONFIG_DIR="$tmp/linked" run --since 2026-03-02 --until 2026-03-03 --dir "$tmp/ws"; [ "$OUT" = "$whole" ] && ok || no "a linked logs folder" "$OUT"

# Usage errors.
run; rc "no --since" 1
for d in 2026-3-2 2026-02-30 yesterday; do run --since "$d"; rc "bad date $d" 1; done
run --since 2026-03-02 --until 2026-03-01; rc "until before since" 1
run --since 2026-03-02 --dir "$tmp/nowhere"; rc "no such folder" 1
run --since 2026-03-02 --bogus; rc "unknown argument" 1
CLAUDE_CONFIG_DIR="$tmp/none" run --since 2026-03-02; rc "no logs folder" 1; hasnt "no logs folder: no path" "$tmp"
mkdir "$tmp/nojq"; for c in dirname sed; do ln -s "$(command -v $c)" "$tmp/nojq/$c"; done
OUT=$(PATH="$tmp/nojq" "$BASH" "$pu" --since 2026-03-02 2>&1); RC=$?; rc "no jq" 1; has "no jq" "needs jq"

# The list of writing commands.
many=$(printf ' -c "a b"%.0s' $(seq 60))
w() { # want command
  local g; g=$(jq -nr -L "$here/lib" --arg c "$2" 'include "usage"; $c | writes')
  [ "$g" = "$1" ] && ok || no "writes($2) = $g, want $1"; }
w false "git$many status"; w true "git$many push"
w true $'git \\\n  commit -m x'; w true $'gh pr \\\n  create'; w true $'gh api repos/x -X \\\n    DELETE'; w false $'gh api repos/x --method \\\n    GET -f a=b'
[ "$(jq -n -L "$here/lib" 'include "usage"; {name: "Bash", input: {command: "\"$b/pr-session\" --role author"}} | acts')" = true ] && ok || no "a quoted pr-session path is an action"
w true $'gh api repos/x -f\ta=b'; w true "gh api graphql -f query='"$'\n''mutation { x }'"'"
w true 'q="mutation {x}"; gh api graphql -f query="$q"'
while IFS= read -r c; do w true "$c"; done <<'E'
gh pr -R "$o"/r comment 1
git -c user.name="A B" commit -m x
gh --repo=o/r issue close 1
git commit -qm x
cd /x && git push
git -C /a/b push origin HEAD
git -c a.b=c -C "/a b" commit
git --no-pager commit
gh pr create --title x
gh -R o/r pr comment 1
gh pr -R o/r merge 1
gh pr update-branch 1
gh issue edit 1 --add-label x
gh issue reopen 1
gh label create x
gh label edit x
gh run rerun 1
gh api -X POST repos/o/r/x
gh api repos/o/r/x --method=PATCH
gh api -X $M repos/o/r/x
gh api repos/o/r/x -f a=b
gh api repos/o/r/x -F body=@f --jq '.a | .b'
gh api repos/o/r/x --input f
gh api graphql -f query='mutation($i:ID!){x}'
gh api "graphql" -f query='mutation($i:ID!){x}'
gh api "repos/o/r/issues/1/comments" -f body="see graphql"
gh api repos/x --jq '.graphql' -X POST
gh api repos/x -f$A
/x/bin/pr-head-ready post o/r 1 f
"$b/pr-gate" post o/r abc
pr-owner-post post --token t
E
while IFS= read -r c; do w false "$c"; done <<'E'
git status
git log --oneline
git stash push
git --no-pager stash push
git --no-pager log --grep push
gh api -X "GET" repos/x -f a=b
gh pr view 1
gh pr list
gh issue view 1 --comments
gh run view 1
gh label list
gh api repos/o/r/x
gh api repos/o/r/x --jq '.a' | cut -f1
gh api repos/o/r/x; grep -F x y
gh api -X GET repos/o/r/x -f per_page=100
gh api repos/o/r/x --method GET -f a=b
gh api graphql -f query='query($o:String!){x}' -f o=a
gh api 'graphql' -f query='query{x}'
gh api repos/x --jq '.graphql'
which pr-head-ready pr-gate
pr-head-ready check o/r 1
pr-owner-post show o/r 1 body
legit commit
E

echo "pr-usage tests: $pass passed, $fail failed"
[ "$fail" = 0 ]

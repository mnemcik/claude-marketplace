#!/bin/bash
# Offline tests for bin/pr-status. Run: bash plugins/pr-workflow/tests/test-pr-status.sh
# The numbers in the messages (c1 …) are the acceptance criteria of specs/gh-55-status-format/spec-pr2.md.
set -u
here=$(cd "$(dirname "$0")/.." && pwd)
ps="$here/bin/pr-status"; panes="$here/tests/fixtures/panes"
tmp=$(cd "$(mktemp -d)" && pwd -P)
trap 'rm -rf "$tmp"' EXIT
pass=0; fail=0
ok() { pass=$((pass + 1)); }
no() { fail=$((fail + 1)); echo "FAIL: $1"; [ -z "${2:-}" ] || printf '%s\n' "$2" | sed 's/^/    /'; }
has() { case "$OUT" in *"$2"*) ok ;; *) no "$1: lacks: $2" "$OUT" ;; esac; }
hasnt() { case "$OUT" in *"$2"*) no "$1: has: $2" "$OUT" ;; *) ok ;; esac; }

# Fake gh: fixtures by request; every call is logged. A missing item fixture fails, as GitHub would.
mkdir -p "$tmp/bin"
cat > "$tmp/bin/gh" <<'E'
#!/bin/bash
[ "$1" = api ] || exit 1; shift
o="" r="" n="" b="" c="" v="" path="" all=""
while [ $# -gt 0 ]; do
  case "$1" in
    -f|-F) case "$2" in o=*) o=${2#o=} ;; r=*) r=${2#r=} ;; n=*) n=${2#n=} ;; b=*) b=${2#b=} ;; c=*) c=${2#c=} ;; v=*) v=${2#v=} ;; esac; shift 2 ;;
    --jq) shift 2 ;;
    --paginate) all=1; shift ;;
    *) path=$1; shift ;;
  esac
done
echo "$path $o/$r n=$n b=$b c=$c" >> "$FIX/calls"
out() { if [ -f "$1.fail" ]; then exit 1; elif [ -f "$1" ]; then cat "$1"; elif [ -n "${2:-}" ]; then echo "$2"; else exit 1; fi; }
case "$path" in
  user) echo owner ;;
  graphql)
    [ ! -f "$FIX/kill" ] || kill -9 $(ps -o ppid= -p "$PPID")
    if [ -n "$b" ] && [ -z "$all" ] && [ -f "$FIX/branch_${r}_$b" ]; then jq -s '.[0]' "$FIX/branch_${r}_$b"   # one page
    elif [ -n "$b" ]; then out "$FIX/branch_${r}_$b" '{"data":{"repository":{"pullRequests":{"nodes":[]}}}}'
    elif [ -n "$c" ]; then out "$FIX/item_${r}_$n.$c"
    elif [ -f "$FIX/item_${r}_$n.once" ]; then cat "$FIX/item_${r}_$n.once"; rm "$FIX/item_${r}_$n.once"
    else out "$FIX/item_${r}_$n"; [ ! -f "$FIX/slow" ] || sleep 3; fi ;;
  repos/*/issues\?labels=*) l=${path#*labels=}; p=${path#repos/*/}; out "$FIX/label_${p%%/*}_${l%%&*}" '[]' ;;
  repos/*/security-advisories\?*) p=${path#repos/*/}; out "$FIX/adv_${p%%/*}" '[]' ;;
  repos/*/security-advisories/*) p=${path#*security-advisories/}; out "$FIX/advc_${p%%/*}" '[]' ;;
  *) exit 1 ;;
esac
E
cat > "$tmp/bin/tmux" <<'E'
#!/bin/bash
[ ! -f "$FIX/tmux.fail" ] || exit 1
case "$1" in
  display) case "$*" in *session_id*) echo '$1' ;; *window_id*) echo '@0' ;; *pid*) cat "$FIX/server" 2>/dev/null || echo 100 ;; esac ;;
  list-panes) cat "$FIX/windows" ;;
  capture-pane) shift; while [ $# -gt 0 ]; do [ "$1" = -t ] && cat "$FIX/pane_${2#%}"; shift; done ;;
esac
E
chmod +x "$tmp/bin/gh" "$tmp/bin/tmux"
export PATH="$tmp/bin:$PATH" FIX="$tmp/fix" TMUX=x TMUX_PANE=%0 PR_STATUS_RETRY=0
unset PR_WORKFLOW_PROFILE XDG_STATE_HOME
U=https://github.com/o/r
NOW=$(date -u +%s)
at() { jq -nr --argjson t "$((NOW - $1 * 60))" '$t | todate'; }   # MINUTES ago
S="$tmp/state"

reset() { rm -rf "$FIX" "$S"; mkdir -p "$FIX" "$S/sessions/prompts"; WN=0; : > "$FIX/calls"
  printf '@0 %%0 0 2.1.0\torchestrator\n' > "$FIX/windows"; }
touch_at() { # FILE MINUTES-ago
  local d; d=$(date -r "$((NOW - $2 * 60))" +%Y%m%d%H%M.%S 2>/dev/null || date -d "@$((NOW - $2 * 60))" +%Y%m%d%H%M.%S); touch -t "$d" "$1"; }
FN=100000
start() { # WINDOW MINUTES-ago "key: value"…
  local w=$1 m=$2 d; FN=$((FN + 1)); d="$S/sessions/prompts/$w.$FN"; mkdir -p "$d"; shift 2
  { printf 'Workspace steps.\n\nitem: https://github.com/o/r/issues/999\n\nLoad the `pr-workflow:pr-author` skill and follow it.\n\nwindow: %s\n' "$w"; printf '%s\n' "$@"; } > "$d/prompt.md"
  touch_at "$d/prompt.md" "$m"; }
window() { # NAME PANE-fixture [command]
  WN=$((WN + 1)); printf '@%s %%%s 0 %s\t%s\n' "$WN" "$WN" "${3:-2.1.0}" "$1" >> "$FIX/windows"; sed "s/a-one/$1/g" "$panes/$2" > "$FIX/pane_$WN"; }
split() { # NAME PANE-fixture COMMAND: a second pane, listed first, as the active one would be read
  local id; id=$(grep "	$1\$" "$FIX/windows" | head -1 | cut -d' ' -f1); WN=$((WN + 1))
  { printf '%s %%%s 0 %s\t%s\n' "$id" "$WN" "$3" "$1"; cat "$FIX/windows"; } > "$FIX/w2"; mv "$FIX/w2" "$FIX/windows"; cp "$panes/$2" "$FIX/pane_$WN"; }
close() { grep -v "	$1\$" "$FIX/windows" > "$FIX/w2"; mv "$FIX/w2" "$FIX/windows"; }
author() { # NAME ISSUE STOP PANE [MINUTES] [branch]
  start "$1" "${5:-100}" "role: author" "item: $U/issues/$2" "stop: $3" ${6:+"branch: $6"}; window "$1" "$4"; }
intake() { start intake 300 "role: intake"; window intake "${1:-prompt}"; }
issue() { # N STATE [jq edit]
  jq -n --arg u "$U/issues/$1" --arg s "$2" --arg c "$(at 5000)" --arg d "$(at 5)" '{data:{repository:{issueOrPullRequest:{__typename:"Issue",url:$u,body:"b",state:$s,createdAt:$c,
    closedAt:(if $s=="OPEN" then null else $d end),lastEditedAt:null,author:{login:"owner",__typename:"User"},labels:{nodes:[]},timelineItems:{nodes:[]},closedByPullRequestsReferences:{nodes:[]},refs:{nodes:[]},
    comments:{pageInfo:{hasNextPage:false,endCursor:null},nodes:[]}}}}}' > "$FIX/item_r_$1"; [ -z "${3:-}" ] || edit "$1" "$3"; }
pr() { # N BRANCH STATE [jq edit]: opened 60 minutes ago with its last commit, checks green
  jq -n --arg u "$U/pull/$1" --arg s "$3" --arg c "$(at 60)" --arg k "$(at 61)" --arg d "$(at 5)" '{data:{repository:{issueOrPullRequest:{__typename:"PullRequest",url:$u,body:"b",state:$s,createdAt:$c,
    closedAt:(if $s=="OPEN" then null else $d end),mergedAt:(if $s=="MERGED" then $d else null end),lastEditedAt:null,isDraft:false,headRefOid:"abc1234def",mergeStateStatus:"CLEAN",author:{login:"owner",__typename:"User"},
    labels:{nodes:[]},timelineItems:{nodes:[]},closingIssuesReferences:{nodes:[]},commits:{nodes:[{commit:{committedDate:$k,statusCheckRollup:{contexts:{pageInfo:{hasNextPage:false},nodes:[]}}}}]},
    comments:{pageInfo:{hasNextPage:false,endCursor:null},nodes:[]},reviews:{pageInfo:{hasNextPage:false,endCursor:null},nodes:[]}}}}}' > "$FIX/item_r_$1"
  jq -n --arg u "$U/pull/$1" --arg s "$3" --arg c "$(at 60)" '{data:{repository:{pullRequests:{nodes:[{url:$u,state:$s,createdAt:$c,isCrossRepository:false,author:{login:"owner",__typename:"User"}}]}}}}' > "$FIX/branch_r_$2"
  [ -z "${4:-}" ] || edit "$1" "$4"; }
edit() { jq ".data.repository.issueOrPullRequest |= ($2)" "$FIX/item_r_$1" > "$FIX/x" && mv "$FIX/x" "$FIX/item_r_$1"; }
CID=1000
comment() { # N MINUTES BODY [login] [edited-minutes]
  CID=$((CID + 1)); LAST="$U/issues/$1#issuecomment-$CID"
  local ty=User; case "${4:-}" in *bot*) ty=Bot ;; esac
  jq --arg u "$LAST" --arg b "$3" --arg c "$(at "$2")" --arg l "${4:-owner}" --arg t "$ty" --arg e "$([ -z "${5:-}" ] || at "$5")" \
    '.data.repository.issueOrPullRequest.comments.nodes += [{url:$u,body:$b,createdAt:$c,lastEditedAt:(if $e=="" then null else $e end),author:{login:$l,__typename:$t}}]' "$FIX/item_r_$1" > "$FIX/x" && mv "$FIX/x" "$FIX/item_r_$1"; }
review() { # N MINUTES BODY [login] [inline comment body]
  CID=$((CID + 1)); LAST="$U/pull/$1#pullrequestreview-$CID"
  jq --arg u "$LAST" --arg i "$U/pull/$1#discussion_r$CID" --arg b "$3" --arg c "$(at "$2")" --arg l "${4:-owner}" --arg ib "${5:-}" \
    '.data.repository.issueOrPullRequest.reviews.nodes += [{url:$u,body:$b,submittedAt:$c,lastEditedAt:null,author:{login:$l,__typename:"User"},comments:{pageInfo:{hasNextPage:false},
      nodes:(if $ib=="" then [] else [{url:$i,body:$ib,createdAt:$c,lastEditedAt:null,author:{login:$l,__typename:"User"}}] end)}}]' "$FIX/item_r_$1" > "$FIX/x" && mv "$FIX/x" "$FIX/item_r_$1"
  [ -z "${5:-}" ] || LAST="$U/pull/$1#discussion_r$CID"; }
answer() { comment "$1" "$2" "$(printf 'Yes.\n\nAnswers: %s\nPosted for the owner; %s in session.' "$3" "${4:-agreed}")"; }
label() { # LABEL N… : the label list and the label on the item
  local l=$1 n; shift
  for n in "$@"; do edit "$n" ".labels.nodes += [{name:\"$l\"}]"; jq '{html_url: .data.repository.issueOrPullRequest.url, type: {name: "Bug"}, issue_field_values: [{issue_field_name: "Priority", single_select_option: {name: "Low"}}]}' "$FIX/item_r_$n"; done | jq -s . > "$FIX/label_r_$l"; }
event() { edit "$1" ".timelineItems.nodes += [$2]"; }
check() { edit "$1" ".commits.nodes[0].commit.statusCheckRollup.contexts.nodes += [$2]"; }
run() { OUT=$("$ps" --repos o/r --gate the-gate --state-dir "$S" "$@" 2>&1); RC=$?; }
rec() { run --record "$@"; }
row() { printf '%s\n' "$OUT" | grep -F "| $1" ; }
is_row() { # criterion, window, mark, text
  local r; r=$(row "$2"); case "$r" in "| $3 | $2"*" | $4 |") ok ;; *) no "$1: row of $2 is not '$3 … $4'" "${r:-$OUT}" ;; esac; }

part_message() {
reset; intake; run
[ "$OUT" = "<<what just happened: one or two sentences, the outcome first>>

## ✅ Needs you: nothing

## Sessions ($(printf '%s' "$OUT" | sed -n 's/^## Sessions (\(.*\) UTC)$/\1/p') UTC)

| | Window | Item | State |
|---|---|---|---|
| 🟡 | intake | – | idle, watching |

🔵 working · 🟡 waiting, not on you · 🔴 waiting on you · 🟢 finished · ⚠️ problem · * changed

<<a short bullet only the session knows, such as free author slots; or nothing>>" ] && ok || no "c1: the empty message" "$OUT"

# Three questions: the one of an open session first, then the others, oldest first.
reset; intake; author a-one 1 spec prompt; for n in 1 2 3; do issue $n OPEN; done
comment 1 10 "Question for the owner: proposed agreement. Ok?"; Q1=$LAST; comment 2 50 "Question for the owner: b?"; Q2=$LAST; comment 3 90 "Question for the owner (intake): c?"; Q3=$LAST
label needs-owner 1 2 3; rec --version 1.2.3
has c2 "## 👉 Needs you: one decision (1 of 3)

<<the question, as one full sentence in bold>>
$Q1
<<what the item"
has c2 "Also waiting, in this order:
- $Q3 (asked 1 h ago)
- $Q2 (asked 50 min ago)
"
has c1 "* changed
pr-workflow 1.2.3
"
case "$OUT" in *"<<the question again, in bold, answerable in a word>>") ok ;; *) no "c1: the question is last" "$OUT" ;; esac
is_row c8 a-one 🔴 "spec: waits for your answer"
rec; [ "$(printf '%s\n' "$OUT" | wc -l | tr -d ' ')" = 1 ] && ok || no "c9: one line when nothing changed" "$OUT"
has c9 "Nothing new since "; has c9 " UTC. Needs you: one decision (1 of 3)."
rec --now "$Q2"; has "c2 --now" "one full sentence in bold>>
$Q2
"; has c9 "Sessions: unchanged since "; has c9 "UTC (2 open)."; hasnt c9 "| | Window"
rec; has "c2: --now is kept" "Nothing new since"
answer 2 1 "$Q2"; edit 2 '.labels.nodes=[]'; label needs-owner 1 3; rec; has "c2: the pick ends with its answer" "(1 of 2)"; has c3 "Still open: $Q1 (asked 10 min ago, explained at "; hasnt c3 "<<the options"
rec --explain; has "c3 --explain" "<<the options"; has "c3" "$Q1"
rec --now "$U/issues/77"; has "c2: a bad pick" "Couldn't read: --now $U/issues/77 (nothing open has that URL)"
# A step the session guides him through holds only while it is passed.
rec --now step; has "c10 step" "## 👉 Needs you: one step (1 of 3)

<<the step, in full>>
"; hasnt "c10 step" "<<the options"
rec; has "c10: back to the questions" "one decision (1 of 2)"
# A successor's first message: whole table, explained again, nothing changed.
rec; rec --version 9; has "c10 successor" "<<the options"; has "c10 successor" "| | Window"; hasnt "c10 successor" " * |"
rec --full; has "c10 --full" "<<the options"; has "c10 --full" "| | Window"
}

part_changes() {
# New and edited comments since the question, and since it was explained; a bot's isn't named.
reset; intake; issue 1 OPEN; comment 1 50 "older" ; comment 1 40 "Question for the owner: a?"; Q=$LAST; comment 1 30 "a thought" somebody; N=$LAST; comment 1 20 "noise" "x[bot]"; B=$LAST
comment 1 60 "edited later" owner 10; E=$LAST; label needs-owner 1; rec
has c3 "New or edited since the question was asked:
- $E (by owner, edited, 10 min ago)
- $N (by somebody, new, 30 min ago)"; hasnt c3 "$B"
rec; has c3 "Nothing new since"
comment 1 -1 "more" somebody; rec; has "c3 new comment" "New or edited since it was last explained:
- $LAST (by somebody, new"; has c3 "<<the options"; hasnt c3 "$N"
reset; intake; issue 1 OPEN; comment 1 40 "Question for the owner: a?"; label needs-owner 1; rec; rec
edit 1 ".comments.nodes[0].lastEditedAt = \"$(at -1)\""; rec; has "c3 edited question" "<<the options"

# A changed row: the whole table, with the mark on that row only. A peek changes nothing.
reset; intake; author a-one 1 spec prompt; author a-two 2 spec working; issue 1 OPEN; issue 2 OPEN; rec; hasnt "c9 first" " * |"
sed 's/x/x/' "$panes/working" > "$FIX/pane_2"; run; hasnt "c10 peek" "* |"; has "c10 peek" "| | Window"
rec; row a-one | grep -q "| a-one \* |" && ok || no "c9: a changed row is marked" "$OUT"; row a-two | grep -q "\*" && no "c9: an unchanged row is marked" "$OUT" || ok
rec; has c9 "Nothing new"
# A comment written while the script was reading is new to the next message.
reset; intake; issue 1 OPEN; comment 1 40 "Question for the owner: a?"; label needs-owner 1; rec; TR=$(jq -r .time "$S"/status/*.json)
comment 1 0 "meanwhile" somebody; jq --arg t "$TR" '.data.repository.issueOrPullRequest.comments.nodes[-1].createdAt=$t' "$FIX/item_r_1" > "$FIX/x"; mv "$FIX/x" "$FIX/item_r_1"; rec; has "c3 meanwhile" "$LAST (by somebody, new"
reset; intake; issue 1 OPEN; comment 1 40 "Question for the owner: a?"; label needs-owner 1; touch "$FIX/slow"; rec; T1=$(date -u +%s); rm "$FIX/slow"   # the item's read takes 3 seconds: 2 before the end is after the start
comment 1 0 "meanwhile" somebody; jq --argjson t "$((T1 - 2))" '.data.repository.issueOrPullRequest.comments.nodes[-1].createdAt=($t | todate)' "$FIX/item_r_1" > "$FIX/x"; mv "$FIX/x" "$FIX/item_r_1"; rec; has "c3 while reading" "$LAST (by somebody, new"
# A prompt that was shown before is no news; the pick and what was explained survive a failed read and a bad --now.
reset; intake; author a-one 1 spec dialog; issue 1 OPEN; rec; has "c9 step" "one step (1 of 1)"; rec; has "c9 step" "Nothing new since"; has "c9 step" "Needs you: one step (1 of 1)."
sed -i.bak 's/look/look, blocked in 1:24/' "$FIX/pane_2"; rec; sed -i.bak 's/1:24/0:59/' "$FIX/pane_2"; rec; has "c9 a countdown" "Nothing new since"
rec --explain; has "c3 --explain on a step" "<<the step, in full>>"
sed -i.bak 's/rm -r build/git push --force/' "$FIX/pane_2"; rec; has "c9 another prompt in the same window" "<<the step, in full>>"; hasnt c12 "git push"
{ echo "first line of a long prompt"; for i in 1 2 3 4 5 6 7 8 9 10 11 12 13 14 15 16 17 18 19 20 21; do echo "   line $i"; done; cat "$FIX/pane_2"; } > "$FIX/x"; mv "$FIX/x" "$FIX/pane_2"; rec; sed -i.bak 's/^first line/other line/' "$FIX/pane_2"; rec; has "c9 a long prompt" "<<the step, in full>>"
reset; intake dialog; rec; rec; has "c9 intake prompt" "Nothing new since"; sed -i.bak 's/rm -r build/ls/' "$FIX/pane_1"; rec; has "c9 another prompt of the intake" "<<the step, in full>>"
reset; intake; issue 1 OPEN; issue 2 OPEN; comment 1 10 "Question for the owner: a?"; Q1=$LAST; comment 2 50 "Question for the owner: b?"; label needs-owner 1 2; rec --now "$Q1"; rec --now "$U/issues/77"; has "c2 bad pick keeps the pick" "Still open: $Q1"
touch "$FIX/item_r_1.fail"; rec; hasnt "c2 failed read" "$Q1"; rm "$FIX/item_r_1.fail"; rec; has "c2 pick after a failed read" "Still open: $Q1"
# --redo brings the marks back.
reset; intake; author a-one 1 spec prompt; issue 1 OPEN; rec; cp "$panes/working" "$FIX/pane_2"; rec; has "c10 redo" "| a-one * |"; rec --full; hasnt "c10 redo" "| a-one * |"
cp "$panes/prompt" "$FIX/pane_2"; rec; rec --redo; has "c10 redo marks" "| a-one * |"
# --listed and --redo.
issue 5 OPEN; issue 6 OPEN; label triage-applied 5; rec; has "s4 triage" "- Triage applied, to check: $U/issues/5 (Bug, Low)"
run --listed; [ "$OUT" = "triage $U/issues/5" ] && ok || no "c10 --listed" "$OUT"
label triage-applied 5 6; run; run --listed; hasnt "c10: a peek and --listed" "issues/6"
rec; has c10 "issues/6"; rec --redo; has "c10 --redo" "issues/6"; has "c10 --redo" "| | Window"; rec --redo; has "c10 --redo twice" "issues/6"
[ "$(jq -c '.before.listed.triage' "$S"/status/*.json)" = "[\"$U/issues/5\"]" ] && ok || no "c10: --redo keeps the message before" "$(cat "$S"/status/*.json)"
[ "$(ls -l "$S"/status/*.json | cut -c1-10)" = "-rw-------" ] && ok || no "s5: the record's mode"
# A tracker takes over the repo set's record.
rec --tracker "$U/issues/99"; has "s5 takeover" "Nothing new"; [ "$(ls "$S"/status/*.json | wc -l | tr -d ' ')" = 2 ] && ok || no "s5: a record per tracker"
# A damaged record.
for f in "$S"/status/*.json; do echo '{' > "$f"; done; rec; has c11 "Couldn't read: the last message's record (damaged"; has c11 "| | Window"; has c11 "## ⚠️ Needs you: unknown"
for f in "$S"/status/*.json; do echo '{' > "$f"; done; run --listed; [ "$RC" = 1 ] && ok || no "c11: --listed on a damaged record"
# A record whose inner parts are wrong is damaged too, and the next message repairs it.
for e in '.rows=[1]' '.sessions[0].branches=null' '.listed={}' '.explained={a:1}' '.before={v:1}' '.now=3'; do
  reset; intake; author a-one 1 spec prompt; issue 1 OPEN; rec; F=$(ls "$S"/status/*.json); jq "$e" "$F" > "$FIX/x"; cp "$FIX/x" "$F"
  run --listed; [ "$RC" = 1 ] && ok || no "c11: --listed with $e" "$OUT"; rec; [ "$RC" = 0 ] && ok || no "c11: a record with $e" "$OUT"; has "c11 $e" "the last message's record (damaged"; rec; hasnt "c11 repaired" "damaged"; done
# A folder in the record's place, and a tmp from the environment.
reset; intake; rec; F=$(ls "$S"/status/*.json); rm "$F"; mkdir "$F"; echo x > "$tmp/keep"; tmp="$tmp/keep" rec; has "s5: a folder at the record's path" "couldn't be recorded"; [ -z "$(ls "$F")" ] && ok || no "s5: wrote into the folder"
reset; mkdir -p "$tmp/else2"; ln -s "$tmp/else2" "$S/status"; intake; (export tmp="$tmp/keep"; rec); [ -f "$tmp/keep" ] && ok || no "s5: deleted a file the environment named"
# Decisions, on the issue and on its PRs.
reset; intake; issue 4 OPEN "$(printf '.refs.nodes=[{source:{url:"%s/pull/8",author:{login:"owner",__typename:"User"}}},{source:{url:"%s/pull/9",author:{login:"other",__typename:"User"}}}]' $U $U)"; pr 8 b8 MERGED
comment 4 9 "Decision within the agreement (author, standing decisions): x"; D1=$LAST; comment 4 8 "Decision within the agreement (author, standing decisions): y" other; D2=$LAST
review 8 7 "" owner "Decision within the agreement (intake, standing decisions): z"; D3=$LAST; label decision-applied 4; rec
has "s4 decision" "- Decision applied, to check: $D1"; has "s4 decision" "- Decision applied, to check: $D3"; hasnt "s4 decision" "$D2"
run --listed; has "c10 --listed decision" "decision $U/issues/4 $D3"
}

part_questions() {
q() { # what, expected open (yes|no)
  run --json; printf '%s' "$OUT" | jq -e --arg q "$Q" 'any(.needs[]; .kind == "question" and .url == $q)' >/dev/null && st=yes || st=no; [ "$st" = "$2" ] && ok || no "c4: $1 should be open: $2" "$OUT"; }
reset; intake; issue 1 OPEN; comment 1 40 "Question for the owner: a?"; Q=$LAST; label needs-owner 1; q "a comment" yes
answer 1 30 "$Q" said; q "an answered one" no; has "s4 labelled" '"kind": "labelled"'
edit 1 ".comments.nodes[0].lastEditedAt = \"$(at 20)\""; q "one edited after the answer" yes
reset; intake; issue 1 OPEN; comment 1 40 "Question for the owner: a?"; Q=$LAST; label needs-owner 1
comment 1 30 "$(printf 'x\n\nAnswers: %s\nPosted for the owner; agreed in session.' "$Q")" other; q "answered by another account" yes
comment 1 29 "$(printf 'x\n\nAnswers: %s\nPosted for the owner; agreed in session.' "$Q")" owner 28; q "answered by an edited post" yes
comment 1 27 "$(printf 'x\n\n> Answers: %s\nPosted for the owner; agreed in session.' "$Q")"; q "a quoted answer line" yes
reset; intake; issue 1 OPEN; comment 1 40 "Question for the owner: a?" other; Q=$LAST; label needs-owner 1; q "another account's question" no
comment 1 39 "> Question for the owner: a?"; Q=$LAST; q "a quoted one" no
reset; intake; pr 7 b OPEN; review 7 40 "Question for the owner: a?"; Q=$LAST; label needs-owner 7; q "a review" yes; answer 7 1 "$Q"; q "an answered review" no
review 7 40 "" owner "Question for the owner: a?"; Q=$LAST; q "a review comment" yes; answer 7 1 "$Q"; q "an answered review comment" no
reset; intake; issue 1 OPEN '.body="Question for the owner: a?"'; Q="$U/issues/1"; label needs-owner 1; run; has "c4 body" "(1 of 1)"; hasnt "c4 body" "labelled"; answer 1 1 "$Q"; run; has "c4 answered body" "one decision"; edit 1 '.labels.nodes=[]'; run; has "c4 answered body, no label" "✅ Needs you: nothing"
# The tracker's body is bookkeeping, never a question.
edit 1 '.comments.nodes=[]'; run --tracker "$U/issues/1"; has "c4 tracker body" "✅ Needs you: nothing"
# Triage questions close on `triaged`, or when the owner's account reopened the issue; a switch-over question doesn't.
for t in "triage proposal." "triage switch-over"; do
  reset; intake; issue 1 OPEN; comment 1 40 "Question for the owner (intake): $t"; Q=$LAST; label needs-owner 1; q "$t" yes
  event 1 "{createdAt:\"$(at 50)\",label:{name:\"triaged\"},actor:{login:\"owner\",__typename:\"User\"}}"; q "$t, triaged before" yes
  event 1 "{createdAt:\"$(at 30)\",label:{name:\"triaged\"},actor:{login:\"owner\",__typename:\"User\"}}"; case "$t" in *switch*) q "$t, triaged" yes ;; *) q "$t, triaged" no ;; esac
done
reset; intake; issue 1 OPEN; comment 1 40 "Question for the owner (intake): triage proposal."; Q=$LAST; label needs-owner 1
event 1 "{createdAt:\"$(at 30)\",actor:{login:\"other\",__typename:\"User\"}}"; q "reopened by another" yes; event 1 "{createdAt:\"$(at 29)\",actor:{login:\"owner\",__typename:\"User\"}}"; q "reopened by the owner" no
# Closed items.
reset; intake; issue 1 CLOSED; comment 1 40 "Question for the owner (intake): triage proposal."; Q=$LAST; label needs-owner 1; q "on a closed issue" no; hasnt c4 '"kind": "labelled"'
comment 1 1 "Question for the owner: after closing?"; Q=$LAST; q "asked after closing" yes
reset; intake; issue 1 CLOSED; comment 1 40 "Question for the owner (intake): triage switch-over"; Q=$LAST; label needs-owner 1; q "a switch-over question on a closed issue" yes
reset; intake; pr 7 b MERGED '.closingIssuesReferences.nodes=[{state:"OPEN",closedAt:null}]'; comment 7 40 "Question for the owner: a?"; Q=$LAST; label needs-owner 7; q "on a merged PR whose issue is open" yes
edit 7 ".closingIssuesReferences.nodes=[{state:\"CLOSED\",closedAt:\"$(at 9)\"}]"; q "on a merged PR whose issue is closed" no
edit 7 ".closingIssuesReferences.nodes += [{state:\"OPEN\",closedAt:null}]"; q "on a merged PR with one issue still open" yes
CLOSES=".closingIssuesReferences.nodes=[{state:\"CLOSED\",closedAt:\"$(at 9)\"}]"
reset; intake; pr 7 b OPEN "$CLOSES"; comment 7 40 "Question for the owner: a?"; Q=$LAST; label needs-owner 7; q "on an open PR whose issues are closed" yes
edit 7 '.comments.nodes=[]'; run --json; has "c4 a label on an open PR whose issues are closed" '"kind": "labelled"'
reset; intake; author a-one 1 spec prompt 100 b; issue 1 CLOSED; pr 7 b OPEN; comment 7 40 "Question for the owner: a?"; Q=$LAST; q "on a session's open PR whose item is closed" yes
reset; intake; pr 7 b MERGED; comment 7 40 "Question for the owner: a?"; Q=$LAST; label needs-owner 7; q "on a merged PR with no issue known" yes
# An earlier PR of a session's branch goes by the session's issue, whatever it closes itself.
reset; intake; author a-one 1 implementation prompt 100 b; issue 1 OPEN; pr 7 b MERGED "$CLOSES"; comment 7 40 "Question for the owner: a?"; Q=$LAST; label needs-owner 7; pr 8 b OPEN
jq -s '.[0].data.repository.pullRequests.nodes += .[1] | .[0]' "$FIX/branch_r_b" <(jq '[.data.repository.pullRequests.nodes[0] | .url |= sub("8$"; "7") | .state = "MERGED"]' "$FIX/branch_r_b") > "$FIX/x"; mv "$FIX/x" "$FIX/branch_r_b"; q "on an earlier merged PR of an open issue" yes
run; is_row "c8 a question on an earlier PR" a-one 🔴 "pull request: waits for your answer"
# A body too long for a command's argument.
( . "$here/lib/owner-questions.sh"; is_owner_post "$(head -c 300000 /dev/zero | tr '\0' x; printf '\n\nAnswers: %s\n%s' "$Q" "$M_SAID")" owner owner null ) && ok || no "c4: a long body"
reset; intake; issue 1 OPEN; comment 1 40 "Question for the owner (intake): Triage Switch-over"; Q=$LAST; label needs-owner 1; event 1 "{createdAt:\"$(at 30)\",label:{name:\"triaged\"},actor:{login:\"owner\",__typename:\"User\"}}"; q "a switch-over question in other letters" yes
# Advisories.
reset; intake; echo '[{"ghsa_id":"GHSA-aaaa-bbbb-cccc","html_url":"'$U'/security/advisories/GHSA-aaaa-bbbb-cccc"}]' > "$FIX/adv_r"; Q="$U/security/advisories/GHSA-aaaa-bbbb-cccc#advisory-comment-5"
jq -n --arg u "$Q" --arg c "$(at 40)" '[{html_url:$u,body:"Question for the owner (intake): fix?",user:{login:"owner",type:"User"},created_at:$c,updated_at:$c}]' > "$FIX/advc_GHSA-aaaa-bbbb-cccc"; q "an advisory's" yes
jq --arg q "$Q" --arg c "$(at 30)" '. + [{html_url:"x",body:"Yes.\n\nAnswers: \($q)\nPosted for the owner; said in session.",user:{login:"owner",type:"User"},created_at:$c,updated_at:$c}]' "$FIX/advc_GHSA-aaaa-bbbb-cccc" > "$FIX/x"; mv "$FIX/x" "$FIX/advc_GHSA-aaaa-bbbb-cccc"; q "an answered advisory's" no
# More comments than one page.
reset; intake; issue 1 OPEN; label needs-owner 1; comment 1 40 "Question for the owner: a?"; Q=$LAST; cp "$FIX/item_r_1" "$FIX/item_r_1.P2"; edit 1 '.comments = {pageInfo:{hasNextPage:true,endCursor:"P2"},nodes:[]}'; q "one on the second page" yes
}

# The author App of the author identity (mnemcik/consigliere#456): with --author its posts are an author's.
part_identity() {
A="au-app[bot]"
app() { edit "$1" ".comments.nodes[-1].author = {login: \"${2:-au-app}\", __typename: \"${3:-Bot}\"}"; }   # the last comment is by it
open_q() { run ${1:+--author "$1"} --json; printf '%s' "$OUT" | jq -e --arg q "$Q" 'any(.needs[]; .kind == "question" and .url == $q)' >/dev/null && st=yes || st=no; [ "$st" = "$2" ] && ok || no "id: $3 should be open: $2" "$OUT"; }
ask() { reset; intake; issue 1 OPEN; comment 1 40 "$1"; Q=$LAST; app 1 "${2:-}" "${3:-}"; label needs-owner 1; }
ask "Question for the owner: a?"; open_q "$A" yes "the App's question"; open_q "AU-App[bot]" yes "the App's question, another case"; open_q "" no "the App's question without --author"; open_q "other[bot]" no "another App's question"
answer 1 30 "$Q"; open_q "$A" no "the App's question, answered by the owner"
ask "Question for the owner: a?"; comment 1 30 "$(printf 'Yes.\n\nAnswers: %s\nPosted for the owner; agreed in session.' "$Q")"; app 1; open_q "$A" yes "one the App answered itself (AC8)"
ask "Question for the owner: a?" au-app User; open_q "$A" no "a person with the App's name"
ask "Question for the owner (intake): a?"; open_q "$A" no "the App in the intake's form"
ask "Question for the owner: a?"; run --author ""; hasnt "id: an empty --author" "issuecomment-$CID"
# An App with the owner's own name is never the owner.
ask "Question for the owner: a?" owner Bot; open_q "" no "a question by an App with the owner's name"
reset; intake; issue 1 OPEN; comment 1 40 "Question for the owner: a?"; Q=$LAST; label needs-owner 1; answer 1 30 "$Q"; app 1 owner; open_q "" yes "one answered by an App with the owner's name"
reset; intake; issue 1 OPEN; comment 1 40 "Question for the owner (intake): triage proposal."; Q=$LAST; label needs-owner 1; event 1 "{createdAt:\"$(at 30)\",actor:{login:\"owner\",__typename:\"Bot\"}}"; open_q "" yes "one on an issue such an App reopened"
event 1 "{createdAt:\"$(at 29)\",actor:{login:\"owner\"}}"; run; has "id: an answer without the account's type" "Couldn't read"
for t in User Bot; do
  reset; intake; issue 4 OPEN ".refs.nodes=[{source:{url:\"$U/pull/8\",author:{login:\"owner\",__typename:\"$t\"}}}]"; pr 8 b8 OPEN; label decision-applied 4; run --json
  grep -q "pull/8\|number:8\|n=8" "$FIX/calls" && st=read || st="not read"; [ "$st" = "$([ $t = User ] && echo read || echo "not read")" ] && ok || no "id: a pull request by $t owner that mentions the issue: $st" "$(cat "$FIX/calls")"
done
# The pull request comes from the fork, and its head-ready line, status comment and records are the App's.
forkpr() { reset; intake; author a-one 1 implementation prompt 100 b; issue 1 OPEN; pr 7 b OPEN; edit 7 '.author = {login: "au-app", __typename: "Bot"}'
  jq -c --arg t "${1:-Bot}" '.data.repository.pullRequests.nodes[0] |= (.isCrossRepository = true | .author = {login: "au-app", __typename: $t})' "$FIX/branch_r_b" > "$FIX/x"; mv "$FIX/x" "$FIX/branch_r_b"; }
forkpr; run --author "$A"; is_row "id: its pull request" a-one 🟡 "pull request: waits for the intake"; run; is_row "id: without --author" a-one 🟡 "implementation: at its prompt, its own step is next"
for t in User Bot; do forkpr; jq -c --arg t $t '.data.repository.pullRequests.nodes[0] |= (.isCrossRepository = false | .author = {login: "owner", __typename: $t})' "$FIX/branch_r_b" > "$FIX/x"; mv "$FIX/x" "$FIX/branch_r_b"; run
  if [ $t = User ]; then is_row "id: the owner's branch" a-one 🟡 "pull request: waits for the intake"; else is_row "id: a branch of an App with the owner's name" a-one 🟡 "implementation: at its prompt, its own step is next"; fi; done
forkpr User; run --author "$A"; is_row "id: a person's fork" a-one 🟡 "implementation: at its prompt, its own step is next"
forkpr; edit 7 ".commits.nodes[0].commit.committedDate=\"$(at 10)\""; run --author "$A"; is_row "id: a new head" a-one 🟡 "pull request: at its prompt, its own step is next"
comment 7 9 'head `abc1234` ready: fixed'; app 7; run --author "$A"; is_row "id: its head-ready line" a-one 🟡 "pull request: waits for the intake"
comment 7 8 "not ready: a thread"; app 7; run --author "$A"; is_row "id: only the maintainer side takes it back" a-one 🟡 "pull request: waits for the intake"
reset; intake; issue 1 OPEN; comment 1 9 "Decision within the agreement (author, standing decisions):"; app 1; D=$LAST; comment 1 8 "Decision within the agreement (intake, standing decisions):"; app 1; label decision-applied 1
run --author "$A"; has "id: its decision" "$D"; hasnt "id: never an intake's" "$LAST"; run; hasnt "id: its decision without --author" "$D"
for a in "au-app" "a b[bot]" "x'[bot]"; do run --author "$a"; [ "$RC" = 1 ] && ok || no "id: --author $a" "$OUT"; done
# An author's clone fetches from the repo and pushes to the fork: what the fork lacks isn't pushed.
export GIT_CONFIG_GLOBAL=/dev/null GIT_CONFIG_NOSYSTEM=1; local c="$tmp/fc"
g() { git -C "$c" -c user.name=t -c user.email=t@example.com "$@" >/dev/null 2>&1; }
git init -q --bare "$tmp/r.git"; git init -q --bare "$tmp/f.git"; git init -q "$c"; g checkout -b main; g commit --allow-empty -m 1; g remote add origin "$tmp/r.git"; g push -u origin main; g remote add fork "$tmp/f.git"; g config remote.pushDefault fork; g config push.default current
g checkout -b b --track origin/main; g commit --allow-empty -m 2
un() { bash -c '. "$1"; unpushed "$2"' _ "$here/lib/session-state.sh" "$c"; }
[ "$(un)" = none ] && ok || no "id: a branch the fork doesn't have" "$(un)"; g push fork b; [ "$(un)" = 0 ] && ok || no "id: pushed to the fork" "$(un)"; g commit --allow-empty -m 3; [ "$(un)" = 1 ] && ok || no "id: one commit more" "$(un)"
for d in simple "" ; do if [ -n "$d" ]; then g config push.default "$d"; else g config --unset push.default; fi; [ "$(un)" = 1 ] && ok || no "id: pushed to the fork, push.default '$d'" "$(un)"; done
g checkout -b c; [ "$(un)" = none ] && ok || no "id: a branch the fork lacks, git's default" "$(un)"; g checkout b
g config remote.pushDefault origin; g config push.default simple; [ "$(un)" = 2 ] && ok || no "id: pushes where it fetches, as before" "$(un)"
g config --unset remote.pushDefault; [ "$(un)" = 2 ] && ok || no "id: no push remote, as before" "$(un)"
}

part_rows() {
reset; intake working; author a-one 1 spec-implementation working 100 b; issue 1 OPEN; author a-two 2 implementation prompt 100 b2; issue 2 OPEN; author a-old 3 spec prompt 900; author a-old 4 analysis prompt 50; issue 3 OPEN; issue 4 OPEN
start a-other 10 "role: author" "profile: other" "item: $U/issues/9" "stop: spec"; window a-other prompt; window notes prompt; window 'we ird|x' prompt
sed '/a-old/{x;s/^/x/;/^xx/{x;d;};x;}' "$FIX/windows" > "$FIX/w2"; mv "$FIX/w2" "$FIX/windows"; run
is_row c5 a-one 🔵 "spec: working"; is_row c5 a-two 🟡 "implementation: at its prompt, its own step is next"; is_row "c5 reused name" a-old 🟡 "analysis: at its prompt, its own step is next"; is_row c5 intake 🔵 working
has c5 "| a-old | $U/issues/4 |"; hasnt "c5 the caller" "| orchestrator"; hasnt "c5 another profile" "a-other"; has c5 "Not part of this run, as far as the script can tell: notes, we?ird?x"
PR_WORKFLOW_PROFILE=other run; has "c5 profile" "| a-other |"; hasnt "c5 profile" "| a-one |"
[ "$(printf '%s\n' "$OUT" | grep -c 'issues/999')" = 0 ] && ok || no "s3: a line before the Load line was read"

# The case of 2026-12-04: merged, while the last line on the screen is still READY.
reset; intake; author a-one 1 implementation prompt 100 b; issue 1 CLOSED; pr 7 b MERGED; run; is_row c6 a-one 🟡 "pull request: merged, the session is closing"; has c6 "| $U/pull/7 |"
sed "s/a-one/a-one/" "$panes/working" > "$FIX/pane_2"; run; is_row c6 a-one 🔵 "pull request: merged, the session is closing"
cp "$panes/done" "$FIX/pane_2"; run; is_row c7 a-one 🟢 "pull request: finished, its window is still open"
# Between two PRs, and after a proposal, an open session isn't finished before it has ended.
issue 1 OPEN; cp "$panes/prompt" "$FIX/pane_2"; run; is_row c7 a-one 🟡 "implementation: at its prompt, its own step is next"
cp "$panes/done" "$FIX/pane_2"; run; is_row c7 a-one 🟢 "implementation: finished, its window is still open"
comment 1 1 "Author status
stop: implementation"; run; is_row "c7 more PRs to come" a-one ⚠️ "implementation: ended before its work was finished"

# Windows that are gone.
gone() { # expected text in OUT
  reset; intake; author a-one 1 "$1" working 100 b; issue 1 OPEN; rec; close a-one; eval "$2"; rec; has "c7 gone: $1, $3" "$3"; }
gone spec : "| ⚠️ | a-one * | $U/issues/1 | spec: closed before its work was finished |"
rec; has "c7 stays" "Nothing new"; rec --full; is_row "c7 stays" a-one ⚠️ "spec: closed before its work was finished"
gone spec 'comment 1 5 "Question for the owner: how?"; answer 1 4 "$LAST"' "closed before its work was finished"
gone spec 'comment 1 5 "Question for the owner: proposed agreement."' "- Left the table: a-one (its work is finished)"
rec --full; hasnt "c7 once" "Left the table"; hasnt "c7 once" "a-one"
gone analysis 'comment 1 5 "Question for the owner: proposed analysis."' "- Left the table: a-one (its work is finished)"
gone analysis 'comment 1 500 "Question for the owner: proposed analysis."' "analysis: closed before its work was finished"
gone implementation 'pr 7 b MERGED' "- Left the table: a-one (its work is finished)"
gone implementation 'pr 7 b OPEN' "pull request: closed before its work was finished"
gone implementation 'author a-two 1 implementation working 1 b' "- Left the table: a-one (another session has its item)"
gone implementation 'issue 1 CLOSED' "- Left the table: a-one (its work is finished)"
# After a rotation: neither the old orchestrator nor the new one has a row or a bullet; the authors keep theirs.
reset; intake; author a-one 1 spec working; issue 1 OPEN; start orchestrator-2 5 "role: orchestrator"; window orchestrator-2 prompt; run; is_row "c5 rotation" a-one 🔵 "spec: working"; hasnt "c5 rotation" "orchestrator-2"
# A gone session without an item leaves the table once; two intakes have a row each.
reset; intake; start a-one 100 "role: author" "stop: spec" "item: nonsense"; window a-one prompt; rec; close a-one; rec; has "c7 no item" "- Left the table: a-one (it is closed, and its item was never known)"; rec --full; hasnt "c7 no item, once" "a-one"
reset; intake prompt; start intake-2 5 "role: intake"; window intake-2 dialog; run; is_row "s3 two intakes" "intake " 🟡 "idle, watching"; is_row "s3 two intakes" intake-2 🔴 "waits for you at a prompt in its window"; has "s3 two intakes" "In window intake-2:"
reset; start intake 9 "role: intake"; window intake dialog; start intake-2 5 "role: intake"; window intake-2 prompt; run; has "s3 a prompt in the first of two intakes" "In window intake:"
# A PR given by its /issues/ URL.
reset; intake; author a-one 7 implementation prompt 100 b; pr 7 b OPEN; run; hasnt "s3 a PR as an issue URL" "couldn't be read"; has "s3 a PR as an issue URL" "✅ Needs you: nothing"
for w in "done ⚠️ ended" "dialog 🔴 waits_for_you_at_a_prompt_in_its_window"; do set -- $w; reset; intake "$1"; run; is_row "c8 intake" intake "$2" "$(echo "$3" | tr _ ' ')"; done
# An intake that is gone.
reset; run; is_row s3 intake ⚠️ "not running"
}

part_prs() {
p() { # expected mark, words, then a command that changes the PR
  reset; intake; author a-one 1 implementation prompt 100 b; issue 1 OPEN; pr 7 b OPEN; eval "$3"; run; is_row "c8 [$3]" a-one "$1" "pull request: $2"; }
A="at its prompt, its own step is next"; I="waits for the intake"
CR='{__typename:"CheckRun",name:"t",startedAt:"2026-01-01T00:00:00Z",checkSuite:{workflowRun:{workflow:{name:"w"}}},'
CL='Review 1 (maintainer side) at `abc1234`: clean'; NC='Review 1 (maintainer side) at `abc1234`: not clean, two points'
p 🟡 "$I" :
p 🟡 "$A" 'edit 7 ".isDraft=true"'
p 🟡 "$A" 'edit 7 ".commits.nodes[0].commit.committedDate=\"$(at 10)\""'
p 🟡 "$I" 'edit 7 ".commits.nodes[0].commit.committedDate=\"$(at 10)\""; comment 7 9 "head \`abc1234\` ready: fixed"'
p 🟡 "$A" 'comment 7 9 "head \`fff1234\` ready: fixed"'
p 🟡 "$I" 'comment 7 9 "head \`fff1234\` ready: x"; comment 7 8 "head \`abc1234\` ready: y"'
p 🟡 "$A" 'comment 7 9 "head \`abc1234\` ready: y"; comment 7 8 "not ready: a thread"'
p 🟡 "$I" 'comment 7 9 "head \`abc1234\` ready: y"; comment 7 8 "not ready: a thread" other'
# It also takes back the head the PR was opened with (#88), until a newer "head ready" line.
p 🟡 "$A" 'comment 7 8 "not ready: a deviation the owner refused"'
p 🟡 "$I" 'comment 7 8 "not ready: a deviation" other'
p 🟡 "$I" 'comment 7 9 "not ready: a deviation"; comment 7 8 "head \`abc1234\` ready: y"'
p 🟡 "$I" 'comment 7 8 "this is not ready: yet"'
p 🟡 "$A" 'edit 7 ".mergeStateStatus=\"DIRTY\""'
p 🟡 "$A" 'edit 7 ".mergeStateStatus=\"BEHIND\""'
p 🟡 "$I" 'edit 7 ".mergeStateStatus=\"UNKNOWN\""'
p 🟡 "$A" 'edit 7 ".mergeStateStatus=\"DIRTY\""; jq ".data.repository.issueOrPullRequest.mergeStateStatus=\"UNKNOWN\"" "$FIX/item_r_7" > "$FIX/item_r_7.once"'
p 🟡 "$A" 'check 7 "$CR status:\"COMPLETED\",conclusion:\"FAILURE\"}"'
p 🟡 "$I" 'check 7 "$CR status:\"COMPLETED\",conclusion:\"FAILURE\"}"; check 7 "$CR status:\"COMPLETED\",conclusion:\"SUCCESS\"} | .startedAt=\"2026-01-02T00:00:00Z\""'
p 🟡 "$I" 'check 7 "{__typename:\"StatusContext\",context:\"the-gate\",state:\"FAILURE\",createdAt:\"2026-01-01T00:00:00Z\"}"'
p 🟡 "$A" 'check 7 "{__typename:\"StatusContext\",context:\"x\",state:\"ERROR\",createdAt:\"2026-01-01T00:00:00Z\"}"'
p 🟡 "$I" 'check 7 "$CR status:\"QUEUED\",conclusion:null}"'
p 🟡 "waits for CI" 'check 7 "$CR status:\"QUEUED\",conclusion:null}"; review 7 5 "$CL"'
p 🟡 "waits for CI" 'check 7 "$CR status:\"COMPLETED\",conclusion:\"ACTION_REQUIRED\"}"; review 7 5 "$CL"'
p 🟡 "waits for CI, a check was cancelled" 'check 7 "$CR status:\"COMPLETED\",conclusion:\"CANCELLED\"}"; review 7 5 "$CL"'
p 🟡 "$I" 'review 7 5 "$CL"'
p 🟡 "waits for CI" 'check 7 "$CR status:\"COMPLETED\",conclusion:\"SUCCESS\"}"; check 7 "$CR status:\"QUEUED\",conclusion:null} | .startedAt=null"; review 7 5 "$CL"'
p 🟡 "$A" 'review 7 5 "$NC"'
p 🟡 "$A" 'review 7 5 "**Review 2 (maintainer side) at \`abc1234\`: not clean.** More"'
p 🟡 "$I" 'review 7 5 "$NC" other'
p 🟡 "$A" 'review 7 5 "Review 1 (maintainer side) at \`fff1234\`: not clean"'
p 🟡 "$I" 'check 7 "$CR status:\"QUEUED\",conclusion:null}"; review 7 5 "Review 1 (maintainer side) at \`fff1234\`: clean"'
p 🟡 "$I" 'review 7 6 "Review 1 (maintainer side) at \`fff1234\`: not clean"; review 7 5 "$CL"'
p 🟡 "$I" 'review 7 5 "I think it is not clean"'
p 🟡 "$I" 'review 7 90 "$NC"'
p 🟡 "$I" 'review 7 9 "$NC"; comment 7 5 "head \`abc1234\` ready: replied"'
p 🔴 "waits for your answer" 'comment 7 5 "Question for the owner: x?"'
# A fork's PR, and another account's, with the same branch name.
reset; intake; author a-one 1 implementation prompt 100 b; issue 1 OPEN; pr 7 b OPEN; for e in '.isCrossRepository=true' '.author.login="other"'; do jq ".data.repository.pullRequests.nodes[0] |= ($e)" "$FIX/branch_r_b" > "$FIX/x"; cp "$FIX/branch_r_b" "$FIX/keep"; mv "$FIX/x" "$FIX/branch_r_b"
run; is_row "c8 $e" a-one 🟡 "implementation: $A"; mv "$FIX/keep" "$FIX/branch_r_b"; done
# The branch's own PR behind a page of a fork's.
reset; intake; author a-one 1 implementation prompt 100 b; issue 1 OPEN; pr 7 b OPEN; { jq '.data.repository.pullRequests.nodes[0].isCrossRepository=true' "$FIX/branch_r_b"; cat "$FIX/branch_r_b"; } > "$FIX/x"; mv "$FIX/x" "$FIX/branch_r_b"; run; is_row "c8 second page" a-one 🟡 "pull request: $I"
# The agreement moves a spec-implementation on; an older one counts only for a continuing author.
reset; intake; author a-one 1 spec-implementation prompt 100 b; issue 1 OPEN; comment 1 50 "Question for the owner: proposed agreement."; answer 1 40 "$LAST"; run; is_row s3 a-one 🟡 "implementation: $A"
comment 1 60 "x"; Q=$(jq -r '.data.repository.issueOrPullRequest.comments.nodes[0].url' "$FIX/item_r_1"); answer 1 5 "$Q" said; run; is_row "s3 a later said" a-one 🟡 "implementation: $A"
reset; intake; author a-one 1 spec-implementation prompt 10 b; issue 1 OPEN; comment 1 50 "Question for the owner: proposed agreement."; answer 1 40 "$LAST"; run; is_row s3 a-one 🟡 "spec: $A"
echo "continue: yes" >> "$(ls -d "$S"/sessions/prompts/a-one.*)/prompt.md"; run; is_row s3 a-one 🟡 "implementation: $A"
# Take-over: the old PR until the stand-in has its own. No branch and no checkout.
reset; intake; start a-one 100 "role: author" "item: $U/issues/1" "stop: implementation" "branch: b" "take-over: $U/pull/8"; window a-one prompt; issue 1 OPEN; pr 8 zz OPEN; run; has s3 "| $U/pull/8 |"
reset; intake; author a-one 1 implementation prompt; issue 1 OPEN; run; is_row s3 a-one ⚠️ "implementation: couldn't be read"
}

part_screens() {
s() { # pane, expected state
  local st; st=$(. "$here/lib/session-state.sh"; screen_state a-one "${3:-2.1.0}" "${4:-0}" < "$panes/$1"); [ "$st" = "$2" ] && ok || no "c8: screen $1 is '$st', not '$2'"; }
s working working; s working-agents working; s prompt "at prompt"; s odd-footer unknown; s dialog dialog; s trust dialog; s trust-folder dialog; s done ended; s done-typed "at prompt"; s prompt ended zsh; s prompt ended 2.1.0 1; s push-refused "at prompt"; s done-refused "at prompt"; s done-recap ended; s done-after-recap ended; s done-recap-sign-inside ended; s done-no-timer ended; s done-then-recap-then-more "at prompt"; s done-then-more-no-timer "at prompt"; s talks-of-prompts "at prompt"; s talks-working working
s done-no-timer-recap ended; s done-other-bullet ended; s done-other-bullet-more "at prompt"; s done-quoted-timer "at prompt"; s dialog-idle-choice dialog; s dialog-working-choice dialog; s dialog-odd-footer dialog; s dialog-agents dialog; s dialog-wrapped-cursor dialog; s choice-after-done unknown; s choice-no-number-after-done unknown; s idle-typed-cursor "at prompt"; s choice-over-rule unknown; s choice-over-rule-idle unknown; s choice-wrapped unknown; s typed-list "at prompt"; s choice-unknown-footer unknown
# What runs on while a prompt is open doesn't make it a new one; another command or address does.
d() { # what, sed edit, same|other
  local a b; a=$(. "$here/lib/session-state.sh"; dialog_sum < "$panes/dialog-busy"); b=$(sed -E "$2" "$panes/dialog-busy" | (. "$here/lib/session-state.sh"; dialog_sum)); [ "$a" = "$b" ] && b=same || b=other; [ "$b" = "$3" ] && ok || no "c9: a prompt with $1 is $b, not $3"; }
d "another running time" 's/1m 17s/2m 3s/' same; d "another token count" 's/5\.0k/6.1k/' same; d "another spinner line" 's/✽ Working…/✻ Thinking…/' same; d "another countdown" 's/1:24/0:59/' same
d "an agent's running time" 's/3m 11s/3m 12s/' same; d "another time in the command" 's/10:30/11:45/' other; d "another listed file" 's/rm old/drop all/' other
d "another time in brackets in the command" 's/sleep \(5s\)/sleep (6s)/' other; d "another count in the command" 's/↓ 7k/↓ 8k/' other; d "another blocked-in in the command" 's/blocked in 2:22/blocked in 3:33/' other
d "another port" 's/0\.1:80/0.1:81/' other; d "another command" 's/curl/wget/' other
# A split window: the pane Claude Code runs in counts, and with none or two of them nothing is claimed.
reset; intake; author a-one 1 spec dialog; issue 1 OPEN; split a-one prompt zsh; run; is_row "s3 split" a-one 🔴 "spec: waits for you at a prompt in its window"; [ "$(printf '%s\n' "$OUT" | grep -c '| a-one ')" = 1 ] && ok || no "s3: one row for a split window" "$OUT"
reset; intake; author a-one 1 spec dialog; issue 1 OPEN; split a-one prompt 2.1.0; run; is_row "s3 two of them" a-one ⚠️ "spec: couldn't be read"; has "s3 two of them" "Couldn't read: window a-one (several panes, and it"; has "s3 two of them" "## ⚠️ Needs you: unknown"; hasnt "s3 two of them" "its screen shows"
reset; intake; author a-one 1 spec dialog; author a-two 2 spec odd-footer; issue 1 OPEN; issue 2 OPEN; run
is_row c8 a-one 🔴 "spec: waits for you at a prompt in its window"; is_row c8 a-two ⚠️ "spec: couldn't be read"
has c2 "## 👉 Needs you: one step (1 of 1, more may be hidden)

<<the step, in full>>
In window a-one: a prompt waits for you there"; has c11 "Couldn't read: window a-two (its screen shows"
# A long screen, with SIGPIPE ignored as some terminals start programs: nothing but the message is printed.
sed -n 2p "$panes/push-refused" > "$FIX/pane_2"; for i in 1 2 3 4 5 6 7 8 9 10 11 12; do cat "$FIX/pane_2" "$FIX/pane_2" > "$FIX/x"; mv "$FIX/x" "$FIX/pane_2"; done; cat "$panes/working" >> "$FIX/pane_2"
E=$( (trap '' PIPE; "$ps" --repos o/r --state-dir "$S" 2>&1 >/dev/null) ); [ -z "$E" ] && ok || no "something on stderr" "$E"
# awk says nothing about the patterns (gawk warns about an escape it doesn't know).
grep -E "^PAT_[A-Z]+='.*\\\\\." "$here/lib/session-state.sh" | grep -Ev '^PAT_(CHOICE|IDLE|PUSH)=' && no "a pattern given to awk has an escape" || ok
command -v gawk >/dev/null && { mkdir -p "$tmp/g"; ln -sf "$(command -v gawk)" "$tmp/g/awk"; E=$(PATH="$tmp/g:$PATH" "$ps" --repos o/r --state-dir "$S" 2>&1 >/dev/null); [ -z "$E" ] && ok || no "gawk warns" "$E"; }
# Commits that aren't pushed, and a refused push. A real repository, never the user's configuration.
export GIT_CONFIG_GLOBAL=/dev/null GIT_CONFIG_NOSYSTEM=1
g() { git -C "$tmp/co" -c user.name=t -c user.email=t@example.com "$@" >/dev/null 2>&1; }
git init -q --bare "$tmp/up.git"; git init -q "$tmp/co"; g checkout -b b; g commit --allow-empty -m 1; g remote add origin "$tmp/up.git"
sess() { reset; intake; start a-one 100 "role: author" "item: $U/issues/1" "stop: spec" "checkout: $tmp/co"; window a-one "$1"; issue 1 OPEN; run; }
sess prompt; is_row c8 a-one 🟡 "spec: at its prompt, its own step is next, branch not pushed"
g push -u origin b; sess prompt; is_row c8 a-one 🟡 "spec: at its prompt, its own step is next"
sess push-refused; is_row "s4: nothing waits for the push" a-one 🟡 "spec: at its prompt, its own step is next"
g commit --allow-empty -m 2; sess working; is_row c8 a-one 🔵 "spec: working"
reset; intake; author a-one 1 spec push-refused 100 b; issue 1 OPEN; run; has "c11 a refused push" "Couldn't read: window a-one (a push was refused there"; has "c11 a refused push" "## ⚠️ Needs you: unknown"
sess push-refused; is_row c8 a-one 🔴 "spec: waits for you to unlock the SSH agent, 1 commit not pushed"; has s4 "one step (1 of 1)"; has s4 "In window a-one: its push was refused, unlock the SSH agent"
}

part_failures() {
f() { # what fails, expected line, "hidden" when the heading must not say nothing
  reset; intake; author a-one 1 implementation prompt 100 b; issue 1 OPEN; pr 7 b OPEN; eval "$1"; run; [ "$RC" = 0 ] && ok || no "c11 [$1]: exit $RC" "$OUT"; has "c11 [$1]" "- Couldn't read: $2"
  [ -z "${3:-}" ] || { has "c11 [$1]" "## ⚠️ Needs you: unknown"; hasnt "c11 [$1]" "✅"; }; }
f 'touch "$FIX/label_r_needs-owner.fail"' "o/r, label needs-owner (GitHub didn't answer)" hidden
f 'touch "$FIX/label_r_triage-applied.fail"' "o/r, label triage-applied"
f 'touch "$FIX/adv_r.fail"' "o/r, draft security advisories (no answer or no access)" hidden
f 'rm "$FIX/item_r_1"' "o/r#1 (GitHub didn't answer)" hidden; is_row c11 a-one ⚠️ "implementation: couldn't be read"
f 'rm "$FIX/item_r_7"' "o/r#7 (GitHub didn't answer)" hidden
f 'touch "$FIX/branch_r_b.fail"' "o/r, the pull request of branch b" hidden; is_row c11 a-one ⚠️ "implementation: couldn't be read"
f 'echo "{}" > "$FIX/item_r_1"' "o/r#1 (GitHub didn't answer)" hidden
f 'touch "$FIX/tmux.fail"' "the tmux session (tmux didn't answer)" hidden
f 'sed -i.bak "s/^item: .*r.issues.1$/item: nonsense/" "$S"/sessions/prompts/a-one.*/prompt.md' "window a-one (its first message names no item)" hidden
f 'review 7 5 x; edit 7 ".reviews.nodes[0].comments.pageInfo.hasNextPage=true"' "o/r#7 (more than 100 comments" hidden
f 'pr 8 zz OPEN; start a-two 100 "role: author" "item: $U/issues/1" "stop: implementation"; window a-two prompt' "window a-two (neither its checkout nor its first message names a branch)" hidden
f 'echo "take-over: nope" >> "$(ls -d "$S"/sessions/prompts/a-one.*)/prompt.md"' "window a-one (its take-over line" hidden
f 'edit 7 ".closingIssuesReferences.pageInfo.hasNextPage=true"' "o/r#7 (more than 100 comments" hidden
f 'rec; mv "$S/sessions/prompts" "$S/away"' "the start folders (" hidden
# Before the first session was ever started there is no such folder, and nothing hides.
reset; for i in 1 2 3; do OUT=$(XDG_STATE_HOME="$tmp/new" "$ps" --repos o/r --record --full 2>&1); has "c11 a new computer, message $i" "✅ Needs you: nothing"; hasnt "c11 a new computer, message $i" "Couldn't read"; done
rm -r "$S"; run; has "c11 a wrong --state-dir" "Couldn't read: the start folders ("; has "c11 a wrong --state-dir" "## ⚠️ Needs you: unknown"
# A window that got another name is still open; once closed, it is closed.
reset; intake; author a-one 1 spec dialog; issue 1 OPEN; rec; sed -i.bak 's/	a-one$/	my-note/' "$FIX/windows"; rec; is_row "c7 renamed" a-one ⚠️ "spec: couldn't be read"; has "c7 renamed" "## ⚠️ Needs you: unknown"; hasnt "c7 renamed" "closed before"
close my-note; rec; is_row "c7 renamed, then closed" a-one ⚠️ "spec: closed before its work was finished"
# Every session of the last message, a prompt open in its window, against everything that window can look like now: it is
# never closed or "not running", and "Needs you" never says nothing. Once the window is closed, it is.
world() { reset; intake; author a-one 1 spec prompt; issue 1 OPEN; issue 2 OPEN
  start x-prof 900 "role: author" "item: $U/issues/2" "stop: spec" "profile: other"; start x-orch 900 "role: orchestrator"; start x-role 900 "role: cook"; start x-auth 900 "role: author" "item: $U/issues/2" "stop: spec"
  start intake-2 900 "role: intake"; mkdir "$S/sessions/prompts/x-empty.zzzzzz"; }
rename() { sed -i.bak "s/	$1\$/	$2/" "$FIX/windows"; }
for who in a-one intake; do for as in "$who" my-note x-prof x-orch x-role x-auth intake-2 x-empty; do
  world; n=2; [ "$who" = a-one ] || n=1; cp "$panes/dialog" "$FIX/pane_$n"; rec
  [ "$as" != "$who" ] || rm -r "$S/sessions/prompts/$who".*; [ "$as" = "$who" ] || rename "$who" "$as"
  for again in 1 2; do rec --full; c="c7 $who is now $as, message $again"
    hasnt "$c" "closed before"; hasnt "$c" "not running"; hasnt "$c" "Needs you: nothing"; hasnt "$c" "Left the table"
    case "$OUT" in *"Needs you: unknown"*|*"more may be hidden"*) ok ;; *"In window intake-2: a prompt waits"*) ok ;; *) no "$c: the heading is sure" "$OUT" ;; esac
  done
  close "$as"; rec --full; if [ "$who" = a-one ]; then has "c7 $who as $as, closed" "a-one"; has "c7 $who as $as, closed" "spec: closed before its work was finished"; else has "c7 $who as $as, closed" "not running"; fi
done; done
# With another profile the intake's name has its prefix, also in a first message.
reset; window work-intake dialog; PR_WORKFLOW_PROFILE=work rec; is_row "c7 a profile's intake" work-intake ⚠️ "couldn't be read"; has "c7 a profile's intake" "Needs you: unknown"
reset; window intake dialog; rec; is_row "c7 an intake without its folder" intake ⚠️ "couldn't be read"; hasnt "c7 an intake without its folder" "Not part of this run"
# A record from before the intakes were in it.
reset; start boss 300 "role: intake"; window boss prompt; rec; for f in "$S"/status/*.json; do jq -c 'del(.intakes)' "$f" > "$FIX/x" && cat "$FIX/x" > "$f"; done; rm -r "$S/sessions/prompts/boss".*; rec; is_row "c7 an older record" boss ⚠️ "couldn't be read"
# A message written outside tmux keeps the ids.
world; rm -r "$S/sessions/prompts/x-auth".*; rec; ( unset TMUX TMUX_PANE; rec ); rename a-one my-note; rec; is_row "c7 renamed after a message outside tmux" a-one ⚠️ "spec: couldn't be read"; hasnt "c7 renamed after a message outside tmux" "closed before"
# A renamed window whose name a new session has now: both are there, also in the next message, until the old one is closed.
world; cp "$panes/dialog" "$FIX/pane_2"; rec; rename a-one my-note; window a-one prompt
for i in 1 2; do rec --full; has "c7 a second a-one, message $i" "| ⚠️ | a-one"; has "c7 a second a-one, message $i" "| 🟡 | a-one"; has "c7 a second a-one, message $i" "Needs you: unknown"; done
close my-note; rec --full; is_row "c7 a second a-one, the first closed" a-one 🟡 "spec: at its prompt, its own step is next"; hasnt "c7 a second a-one, the first closed" "Couldn't read"
world; cp "$panes/dialog" "$FIX/pane_1"; rec; rename intake intake-old; window intake prompt
for i in 1 2; do rec --full; has "c7 a second intake, message $i" "| ⚠️ | intake"; has "c7 a second intake, message $i" "| 🟡 | intake"; has "c7 a second intake, message $i" "Needs you: unknown"; done
close intake-old; rec --full; hasnt "c7 a second intake, the first closed" "⚠️ | intake"; has "c7 a second intake, the first closed" "Needs you: nothing"
# An intake that got another intake's name is that one; one that was closed and started again is one row.
world; rec; rename intake intake-2; rec; hasnt "c7 an intake renamed to an intake" "couldn't be read"; is_row "c7 an intake renamed to an intake" intake-2 🟡 "idle, watching"
world; rec; close intake; window intake prompt; close a-one; window a-one prompt; rec --full; hasnt "c7 started again" "couldn't be read"; hasnt "c7 started again" "closed before"; hasnt "c7 started again" "Left the table"; hasnt "c7 started again" "not running"; has "c7 started again" "Needs you: nothing"
# A message without tmux, or while it fails, loses no session: not an intake of another name, not an old author.
for how in outside fails; do
  reset; start intake-2 300 "role: intake"; window intake-2 dialog; author a-one 1 spec dialog 20000; issue 1 OPEN; rec
  if [ $how = outside ]; then ( unset TMUX TMUX_PANE; rec; rec ); else : > "$FIX/tmux.fail"; rec; rec --full; is_row "c7 tmux $how" intake-2 ⚠️ "couldn't be read"; rm "$FIX/tmux.fail"; fi
  cp -R "$FIX" "$tmp/fix2"; cp -R "$S" "$tmp/s2"; rename a-one my-note; rename intake-2 my-other; rec --full; c="c7 tmux $how, then renamed"
  is_row "$c" a-one ⚠️ "spec: couldn't be read"; is_row "$c" intake-2 ⚠️ "couldn't be read"; has "$c" "Needs you: unknown"
  rm -rf "$FIX" "$S"; mv "$tmp/fix2" "$FIX"; mv "$tmp/s2" "$S"; close a-one; rec; is_row "c7 tmux $how, then closed" a-one ⚠️ "spec: closed before its work was finished"
done
# So does a message outside tmux that doesn't show a session, because its work counts as finished.
world; cp "$panes/dialog" "$FIX/pane_2"; comment 1 50 "Question for the owner: proposed agreement"; answer 1 40 "$LAST"; rec; ( unset TMUX TMUX_PANE; rec --full; hasnt "c7 finished, outside tmux" "a-one"; echo "$pass $fail" > "$tmp/sub" ); read -r pass fail < "$tmp/sub"
rename a-one my-note; rec --full; has "c7 finished, a message outside tmux, renamed" "Needs you: unknown"; has "c7 finished, a message outside tmux, renamed" "| a-one"; close my-note; rec --full; has "c7 finished, a message outside tmux, closed" "- Left the table: a-one (its work is finished)"
# What only the message that --redo replaces had seen isn't lost either.
reset; intake; issue 1 OPEN; rec; author a-one 1 spec dialog; rec; rename a-one my-note; for how in --redo --full; do rec $how; is_row "c10 $how, seen once" a-one ⚠️ "spec: couldn't be read"; has "c10 $how, seen once" "Needs you: unknown"; done
reset; issue 1 OPEN; rec; intake dialog; rec; rename intake my-note; rec --redo; is_row "c10 --redo, an intake seen once" intake ⚠️ "couldn't be read"
# One window is one row, whatever its names.
reset; intake; rec; close intake; rm -r "$S/sessions/prompts/intake".*; window intake prompt; for i in 1 2; do rec --full; [ "$(row intake | grep -c .)" = 1 ] && ok || no "c7 one row for a new window, message $i" "$OUT"; done
reset; intake; rec; rename intake intake-2; for i in 1 2; do rec --full; [ "$(printf '%s' "$OUT" | grep -c '| intake')" = 1 ] && ok || no "c7 one row for a renamed window, message $i" "$OUT"; done
# The first message, with tmux failing.
reset; intake; : > "$FIX/tmux.fail"; rec; is_row "c7 tmux fails at first" intake ⚠️ "couldn't be read"; hasnt "c7 tmux fails at first" "not running"
# A corrected item isn't a closed window; renamed there and back, only its own row stays open.
world; rec; rm -r "$S/sessions/prompts/a-one".*; start a-one 90 "role: author" "item: $U/issues/2" "stop: spec"; rec; hasnt "c7 a corrected item" "closed"; hasnt "c7 a corrected item" "Couldn't read"; has "c7 a corrected item" "$U/issues/2"; hasnt "c7 a corrected item" "$U/issues/1"
world; rec; rename a-one x-auth; rec; rename x-auth a-one; rec; is_row "c7 renamed and back" a-one 🟡 "spec: at its prompt, its own step is next"; hasnt "c7 renamed and back" "couldn't be read"
# A list of windows that isn't complete closes nothing.
world; rec; grep -v '^@0 ' "$FIX/windows" | grep -v 'a-one$' > "$FIX/w2"; mv "$FIX/w2" "$FIX/windows"; rec; hasnt "c7 an incomplete list" "closed before"; has "c7 an incomplete list" "Needs you: unknown"; has "c7 an incomplete list" "Couldn't read: the tmux session"
# One window that couldn't be looked at: nothing is "not running" or closed.
world; rec; mkdir "$tmp/jqw"; printf '#!/bin/bash\ncase "$*" in *"--arg n intake --arg k"*) exit 1 ;; esac\nexec %s "$@"\n' "$(command -v jq)" > "$tmp/jqw/jq"; chmod +x "$tmp/jqw/jq"
( PATH="$tmp/jqw:$PATH"; rm -r "$S/sessions/prompts/intake".*; close a-one; rec; c="c7 a window not looked at"; has "$c" "Couldn't read: the tmux windows"; hasnt "$c" "not running"; hasnt "$c" "closed before"; has "$c" "Needs you: unknown"; echo "$pass $fail" > "$tmp/sub" ); read -r pass fail < "$tmp/sub"
# A read that is killed.
reset; intake; issue 1 OPEN; label needs-owner 1; : > "$FIX/kill"; run; has "c11 a killed read" "Couldn't read: a GitHub read (it stopped"; has "c11 a killed read" "Needs you: unknown"
# A damaged part before the last message.
world; rec; rec --full; for f in "$S"/status/*.json; do jq -c '.before.intakes = [1]' "$f" > "$FIX/x" && cat "$FIX/x" > "$f"; done; rec --redo; has "c10 damaged before" "Couldn't read: the last message's record"
# A read that neither answers nor fails is a failed one.
reset; intake; issue 1 OPEN; label needs-owner 1; mkdir "$tmp/jqbin"; real=$(command -v jq)
printf '#!/bin/bash\n[ "$*" != "-c .entries |= sort_by(.created)" ] || exit 1\nexec %s "$@"\n' "$real" > "$tmp/jqbin/jq"; chmod +x "$tmp/jqbin/jq"
( PATH="$tmp/jqbin:$PATH"; run; has "c11 a read without a result" "Couldn't read: a GitHub read (item)"; hasnt "c11 a read without a result" "Needs you: nothing"; echo "$pass $fail" > "$tmp/sub" ); read -r pass fail < "$tmp/sub"
# After a restart of tmux the same id is another window.
reset; intake; author a-one 1 spec prompt; issue 1 OPEN; rec; echo 200 > "$FIX/server"; sed -i.bak 's/	a-one$/	my-note/' "$FIX/windows"; rec; is_row "c7 a new server" a-one ⚠️ "spec: closed before its work was finished"; hasnt "c7 a new server" "Couldn't read"
# Renamed to a name that has a start folder of its own.
reset; intake; author a-one 1 spec dialog; issue 1 OPEN; issue 2 OPEN; start a-two 900 "role: author" "item: $U/issues/2" "stop: spec"; rec; sed -i.bak 's/	a-one$/	a-two/' "$FIX/windows"; rec; hasnt "c7 renamed to a known name" "closed before"; is_row "c7 renamed to a known name" a-one ⚠️ "spec: couldn't be read"
# Without tmux, an old folder without a first message is history; a new one isn't.
reset; mkdir "$S/sessions/prompts/a-old.zzzzzz"; touch_at "$S/sessions/prompts/a-old.zzzzzz" 90000; ( unset TMUX TMUX_PANE; run; hasnt "c11 an old empty folder" "Couldn't read"; touch "$S/sessions/prompts/a-old.zzzzzz"; run; has "c11 a new empty folder" "Couldn't read: window a-old ("; echo "$pass $fail" > "$tmp/sub" ); read -r pass fail < "$tmp/sub"
f 'edit 1 ".comments.nodes=[null]"' "o/r#1 (GitHub didn't answer)" hidden
f 'edit 7 ".reviews.nodes=[null]"' "o/r#7 (GitHub didn't answer)" hidden
f 'edit 7 ".reviews=null"' "o/r#7 (GitHub didn't answer)" hidden
f 'edit 1 ".state=null"' "o/r#1 (GitHub didn't answer)" hidden
f 'edit 1 "del(.comments.pageInfo)"' "o/r#1 (GitHub didn't answer)" hidden
f 'edit 1 ".comments.nodes=[{url:\"u\",createdAt:\"2026-01-01T00:00:00Z\"}]"' "o/r#1 (GitHub didn't answer)" hidden
f 'edit 1 ".labels.nodes=[null]"' "o/r#1 (GitHub didn't answer)" hidden
# A checkout that is gone, and no branch in the first message.
for x in analysis spec implementation; do reset; intake; start a-one 100 "role: author" "item: $U/issues/1" "stop: $x" "checkout: $tmp/nowhere"; window a-one prompt; issue 1 OPEN; run
  has "c11 lost checkout, $x" "Couldn't read: window a-one (neither its checkout"; has "c11 lost checkout, $x" "## ⚠️ Needs you: unknown"; done
# An open window isn't closed because its start folder went away or says nothing.
open_window() { # what happens to the start folder D
  reset; intake; author a-one 1 spec dialog; issue 1 OPEN; comment 1 5 "Question for the owner: proposed agreement."; answer 1 4 "$LAST"; rec; D=$(ls -d "$S"/sessions/prompts/a-one.*); eval "$1"; rec
  hasnt "c7 open [$1]" "closed before"; hasnt "c7 open [$1]" "Left the table"; is_row "c7 open [$1]" a-one ⚠️ "spec: couldn't be read"; has "c7 open [$1]" "## ⚠️ Needs you: unknown"; has "c7 open [$1]" "Couldn't read: window a-one ("; close a-one; rec; has "c7 then closed [$1]" "$2"; }
G="Left the table: a-one (its work is finished)"
open_window 'rm -r "$D"' "$G"; open_window 'rm "$D/prompt.md"' "$G"; open_window 'mv "$D/prompt.md" "$D/x"; ln -s x "$D/prompt.md"' "$G"; open_window 'sed -i.bak "/^role:/d" "$D/prompt.md"' "$G"
# A folder without a first message counts when it is the newer one.
reset; intake; author a-one 1 spec prompt; issue 1 OPEN; mkdir "$S/sessions/prompts/a-one.zzzzzz"; run; has "c11 a newer empty folder" "Couldn't read: window a-one (its start folder"
touch_at "$S/sessions/prompts/a-one.zzzzzz" 9000; run; hasnt "c11 an older empty folder" "Couldn't read"
# A session that closed and whose item was never known.
reset; intake; start a-one 100 "role: author" "stop: spec" "item: nonsense"; window a-one prompt; rec; close a-one; rec; has "c11 no item" "## ⚠️ Needs you: unknown"; has "c11 no item" "Couldn't read: window a-one (it closed, and"
# Empty answers, and entries without what is needed of them.
f ': > "$FIX/label_r_needs-owner"' "o/r, label needs-owner (GitHub didn't answer)" hidden
f 'echo "[{}]" > "$FIX/label_r_needs-owner"' "o/r, label needs-owner (GitHub didn't answer)" hidden
f ': > "$FIX/branch_r_b"' "o/r, the pull request of branch b" hidden
f 'echo "{\"data\":{\"repository\":{\"pullRequests\":{\"nodes\":[null]}}}}" > "$FIX/branch_r_b"' "o/r, the pull request of branch b" hidden
f ': > "$FIX/adv_r"' "o/r, draft security advisories" hidden
f 'echo "[{}]" > "$FIX/adv_r"' "o/r, draft security advisories" hidden
f 'edit 7 ".closingIssuesReferences.nodes=[null]"' "o/r#7 (GitHub didn't answer)" hidden
# Root reads everything, so these two only run for another user.
[ "$(id -u)" = 0 ] || { reset; intake; author a-one 1 spec prompt; issue 1 OPEN; rec; close a-one; for x in 000 600; do chmod $x "$S/status"; run --record; run --listed; [ "$RC" = 1 ] && ok || no "c11 --listed, record folder $x" "$OUT"; run --record; has "c11 record folder $x" "Couldn't read: the last message's record"; has "c11 record folder $x" "## ⚠️ Needs you: unknown"; done; chmod 700 "$S/status"
  reset; intake; author a-one 1 spec working; issue 1 OPEN; rec; chmod 000 "$S/sessions"; rec; is_row "c7 folders unreadable" a-one ⚠️ "spec: couldn't be read"; hasnt "c7 folders unreadable" "closed before"; chmod 700 "$S/sessions"
  reset; intake; chmod 000 "$S/sessions"; run; has "c11 never seen, but unreadable" "Couldn't read: the start folders ("; chmod 700 "$S/sessions"
  f 'chmod 000 "$(ls -d "$S"/sessions/prompts/a-one.*)/prompt.md"' "window a-one (its start folder can't be read or has no usable first message)" hidden
  f 'D=$(ls -d "$S"/sessions/prompts/a-one.*); chmod 000 "$D"' "window a-one (its start folder can't be read or has no usable first message)" hidden; chmod 700 "$D"
  # Without tmux too; and a window of the last message isn't called closed for it.
  for x in prompt.md .; do ( unset TMUX TMUX_PANE; f "D=\$(ls -d \"\$S\"/sessions/prompts/a-one.*); chmod 000 \"\$D/$x\"" "window a-one (its start folder can't be read or has no usable first message)" hidden; hasnt "c11 no tmux" "awk:"; chmod 700 "$D"; echo "$pass $fail" > "$tmp/sub" ); read -r pass fail < "$tmp/sub"; done
  reset; intake; author a-one 1 spec prompt; issue 1 OPEN; rec; chmod 000 "$(ls -d "$S"/sessions/prompts/a-one.*)/prompt.md"; rec; is_row "c11 still open" a-one ⚠️ "spec: couldn't be read"; hasnt "c11 still open" "awk:"; }
# A label list of what to check hides no question, and neither do a PR's further linked PRs.
f 'touch "$FIX/label_r_decision-applied.fail"' "o/r, label decision-applied"; has "c11 a list to check" "✅ Needs you: nothing"
f 'label decision-applied 1; edit 1 ".refs.pageInfo.hasPreviousPage=true"' "o/r#1 (more linked pull requests"; has "c11 a list to check" "✅ Needs you: nothing"
# Whatever goes unread, an unread row alone keeps the heading from "nothing".
J=$(. "$here/lib/owner-questions.sh"; jq -nr "$OWNER_JQ$(sed 's/^\. as \$F/{owner:"o",now:0,manual:false,tracker:"",gate:"",intakes:[],kept:{sessions:[],intakes:[]},others:[],opt:{},sessions:[{window:"w",item:"https:\/\/github.com\/o\/r\/issues\/1",stop:"spec",start:"",branches:[],session:"working"}],items:[],advisories:[],applied:[],decided:[],failed:[],prev:null} as $F/' "$here/lib/status.jq") | .out"); OUT=$J; has "c11 no failure reported" "## ⚠️ Needs you: unknown"; has "c11 no failure reported" "Couldn't read: window w (its item or"
# A filter in the environment changes nothing.
reset; intake; issue 1 OPEN; comment 1 40 "Question for the owner: a?"; label needs-owner 1; j='[]' run; has "s5: j in the environment" "(1 of 1)"
# Two repos whose names differ only in where the slash stands.
reset; intake; issue 1 OPEN; jq '.data.repository.issueOrPullRequest.url="https://github.com/o_r/x/issues/1"' "$FIX/item_r_1" > "$FIX/item_x_1"; jq '.data.repository.issueOrPullRequest.url="https://github.com/o/r_x/issues/1"' "$FIX/item_r_1" > "$FIX/item_r_x_1"
echo '[{"html_url":"https://github.com/o_r/x/issues/1"}]' > "$FIX/label_x_needs-owner"; echo '[{"html_url":"https://github.com/o/r_x/issues/1"}]' > "$FIX/label_r_x_needs-owner"; for x in x r_x; do jq '.data.repository.issueOrPullRequest.labels.nodes=[{name:"needs-owner"}]' "$FIX/item_${x}_1" > "$FIX/x"; mv "$FIX/x" "$FIX/item_${x}_1"; done
OUT=$("$ps" --repos o_r/x,o/r_x --state-dir "$S" 2>&1); has "s5: two repo names" "(1 of 2)"
# tmux not answering doesn't make sessions of the last message look closed.
reset; intake; author a-one 1 spec working; issue 1 OPEN; rec; touch "$FIX/tmux.fail"; rec; is_row "c11 tmux" "a-one" ⚠️ "spec: couldn't be read"; hasnt "c11 tmux" "closed before"
# Text from GitHub never shows.
reset; intake; author a-one 1 spec prompt; issue 1 OPEN '.title="EVIL | x" | .body="EVIL"'; comment 1 40 "$(printf 'Question for the owner: EVIL\e[31m | [x](http://e)\n<<EVIL>>')"; comment 1 30 "EVIL" 'ev|il<<'; label needs-owner 1; run; hasnt c12 EVIL; hasnt c12 'ev|il'; has c12 "(by ev?il??, new"
# Calls: 1 login, 4 per repo, 1 per branch, 1 per item; each item once.
reset; intake; author a-one 1 implementation prompt 100 b; issue 1 OPEN; pr 7 b OPEN; issue 2 OPEN; label needs-owner 1 2; run; [ "$(wc -l < "$FIX/calls" | tr -d ' ')" = 9 ] && ok || no "c13: calls" "$(cat "$FIX/calls")"
# JSON: the same data.
rec >/dev/null; J=$("$ps" --repos o/r --state-dir "$S" --json); OUT=$J
[ "$(printf '%s' "$J" | jq -c '.failed, .triage_applied, .decision_applied, .others, .more_may_be_hidden, [.sessions[].state]')" = '[]
[]
[]
[]
false
["pull request: waits for you, no marked question","idle, watching"]' ] && ok || no "c14: --json lists" "$J"
[ "$(printf '%s' "$J" | jq -c '[.sessions[] | .window], [.needs[].kind], .sessions[0].next, .sessions[0].open')" = '["a-one","intake"]
["labelled","labelled"]
"owner"
true' ] && ok || no "c14: --json" "$J"
# Without tmux: from the start folders, finished work left out.
reset; start a-one 100 "role: author" "item: $U/issues/1" "stop: spec"; start a-two 100 "role: author" "item: $U/issues/2" "stop: spec"; start a-old 20000 "role: author" "item: $U/issues/3" "stop: spec"; issue 1 OPEN; issue 2 CLOSED
( unset TMUX TMUX_PANE; run; is_row s5 a-one 🟡 "spec: its own step is next"; hasnt s5 a-two; hasnt s5 a-old; is_row s5 intake 🟡 "couldn't be read"; has s5 "✅ Needs you: nothing"; echo "$pass $fail" > "$tmp/sub" ); read -r pass fail < "$tmp/sub"
# The intake's screen can hide a prompt too.
reset; intake odd-footer; run; is_row c11 intake ⚠️ "couldn't be read"; has "c11 intake" "Couldn't read: window intake (its screen shows"; has "c11 intake" "## ⚠️ Needs you: unknown"
# A name from the repo's settings, and a take-over line with more than the PR's URL.
reset; intake; issue 5 OPEN; label triage-applied 5; jq '.[0].type.name="Bug](http://e) |"' "$FIX/label_r_triage-applied" > "$FIX/x"; mv "$FIX/x" "$FIX/label_r_triage-applied"; run; has c12 "(Bug??http???e? ?, Low)"
reset; intake; start a-one 100 "role: author" "item: $U/issues/1" "stop: implementation" "branch: b" "take-over: $U/pull/8/files"; window a-one prompt; issue 1 OPEN; pr 8 zz OPEN; run; has "s3 take-over" "| $U/pull/8 |"
reset; intake; start a-one 100 "role: author" "item: $U/issues/1" "stop: implementation" "branch: b" "take-over: https://e.example/x|y"; window a-one prompt; issue 1 OPEN; run; hasnt "c12 take-over" "e.example"; has c11 "Couldn't read: window a-one (its take-over line"
# Calls with everything: 1 login, 4 for the repo, 1 for the advisory, 1 for the item, 1 more page, 1 for the decision's PR, 1 branch, 1 PR and its retry.
reset; intake; author a-one 1 implementation prompt 100 b; issue 1 OPEN; cp "$FIX/item_r_1" "$FIX/item_r_1.P2"; edit 1 '.comments.pageInfo={hasNextPage:true,endCursor:"P2"}'; pr 7 b OPEN; jq '.data.repository.issueOrPullRequest.mergeStateStatus="UNKNOWN"' "$FIX/item_r_7" > "$FIX/item_r_7.once"
edit 1 ".refs.nodes=[{source:{url:\"$U/pull/8\",author:{login:\"owner\",__typename:\"User\"}}}]"; pr 8 zz MERGED; label decision-applied 1; echo '[{"ghsa_id":"GHSA-aaaa-bbbb-cccc","html_url":"x"}]' > "$FIX/adv_r"; run; [ "$(wc -l < "$FIX/calls" | tr -d ' ')" = 12 ] && ok || no "c13: all calls" "$(cat "$FIX/calls")"
# Usage.
for a in "--full" "--now step" "--repos bad" "--tracker nope" "--nope"; do run $a; [ "$RC" = 1 ] && ok || no "usage: $a"; done
rm -rf "$S/status"; mkdir -p "$S" "$tmp/else"; ln -s "$tmp/else" "$S/status"; rec; has "s5: a linked record folder" "couldn't be recorded"; [ -z "$(ls "$tmp/else")" ] && ok || no "s5: wrote through a link"
}

# The parts are independent; each runs in its own process with its own folders.
if [ $# -gt 0 ]; then "part_$1"; echo "pr-status tests ($1): $pass passed, $fail failed"; [ "$fail" = 0 ]; exit; fi
rc=0
for p in message changes questions identity rows prs screens failures; do bash "$0" "$p" > "$tmp/out.$p" 2>&1 & done; wait
for p in message changes questions identity rows prs screens failures; do cat "$tmp/out.$p"; tail -1 "$tmp/out.$p" | grep -q 'passed, 0 failed$' || rc=1; done
exit $rc

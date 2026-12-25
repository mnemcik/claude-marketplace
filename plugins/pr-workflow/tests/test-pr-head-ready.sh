#!/bin/bash
# Offline tests for bin/pr-head-ready. Run: bash plugins/pr-workflow/tests/test-pr-head-ready.sh
set -u
here=$(cd "$(dirname "$0")/.." && pwd)
hr="$here/bin/pr-head-ready"
tmp=$(mktemp -d)
trap 'rm -rf "$tmp"' EXIT

# Stub gh. REST: `gh api [--paginate] <path> [--jq F]` reads $FIX/<path with / as _>.json. GraphQL: a reviewThreads
# query reads $FIX/threads-<after|first>.json, a thread-comments query $FIX/node-<id>-<after>.json. A POST saves its
# input to $FIX/posted.json and prints $FIX/post.json through --jq. A missing fixture fails (exit 1).
mkdir -p "$tmp/bin"
cat > "$tmp/bin/gh" <<'EOF'
#!/bin/bash
[ "$1" = api ] || exit 1; shift
path="" jqf="" method=GET query="" after="" id="" pag=""
while [ $# -gt 0 ]; do
  case "$1" in
    --jq) jqf=$2; shift 2 ;;
    --method) method=$2; shift 2 ;;
    --input) shift 2 ;;
    --paginate) pag=" paginate"; shift ;;
    -f|-F) case "$2" in query=*) query=${2#query=} ;; after=*) after=${2#after=} ;; id=*) id=${2#id=} ;; esac; shift 2 ;;
    *) path=$1; shift ;;
  esac
done
echo "$method $path$pag" >> "$FIX/calls"
if [ "$method" = POST ]; then cat > "$FIX/posted.json"; f="$FIX/post.json"
elif [ "$path" = graphql ]; then
  case "$query" in
    *reviewThreads*) f="$FIX/threads-${after:-first}.json" ;;
    *viewer*) f="$FIX/viewer.json" ;;
    *'node(id'*) f="$FIX/node-$id-$after.json" ;;
    *) exit 1 ;;
  esac
else f="$FIX/$(printf '%s' "$path" | tr / _).json"; fi
[ -f "$f" ] || exit 1
if [ -n "$jqf" ]; then jq -rc "$jqf" "$f"; else cat "$f"; fi
EOF
chmod +x "$tmp/bin/gh"
export PATH="$tmp/bin:$PATH" FIX="$tmp/fix"

H=abcdef1234567890abcdef1234567890abcdef12
U=https://github.com/o/r/pull/5
setup() {
  rm -rf "$FIX"; mkdir -p "$FIX"
  echo '{"login":"me"}' > "$FIX/user.json"
  echo '{"state":"open","head":{"sha":"'$H'"}}' > "$FIX/repos_o_r_pulls_5.json"
  echo '[]' > "$FIX/repos_o_r_issues_5_comments.json"
  echo '[]' > "$FIX/repos_o_r_pulls_5_reviews.json"
  threads_page first '[]' false ""
  echo '{"html_url":"'$U'#issuecomment-999"}' > "$FIX/post.json"
  printf 'fixed all of review 1; replied on every thread.\n' > "$tmp/body.md"
}
threads_page() { # after nodes-json hasNext endCursor
  jq -n --argjson n "$2" --argjson h "$3" --arg c "$4" '{data:{repository:{pullRequest:{reviewThreads:{pageInfo:{hasNextPage:$h, endCursor:(if $c == "" then null else $c end)}, nodes:$n}}}}}' > "$FIX/threads-$1.json"
}
# thread id resolved author-types… (Bot, User or null for a deleted account) → one thread node
thread() {
  local id=$1 res=$2; shift 2
  local cs='[]' i=0
  for t in "$@"; do
    if [ "$t" = null ]; then a=null; else a="{\"__typename\":\"$t\"}"; fi
    cs=$(jq -c --argjson a "$a" --arg u "$U#discussion_r$id$i" --arg at "${TAT:-2026-12-13T20:00:00Z}" --arg pub "${TPUB:-${TAT:-2026-12-13T20:00:00Z}}" '. + [{url:$u, createdAt:$at, publishedAt:$pub, author:$a}]' <<< "$cs"); i=$((i+1))
  done
  jq -nc --arg id "$id" --argjson r "$res" --argjson c "$cs" '{id:$id, isResolved:$r, comments:{pageInfo:{hasNextPage:false, endCursor:null}, nodes:$c}}'
}
add_review() { # id user type state body [submitted_at|null]
  local sa=${6:-2026-12-13T20:00:00Z}
  jq --argjson id "$1" --arg u "$2" --arg t "$3" --arg s "$4" --arg b "$5" --arg sa "$sa" \
    '. + [{id:$id, html_url:("'$U'#pullrequestreview-\($id)"), user:{login:$u, type:$t}, state:$s, body:$b, submitted_at:(if $sa == "null" then null else $sa end)}]' \
    "$FIX/repos_o_r_pulls_5_reviews.json" > "$FIX/x" && mv "$FIX/x" "$FIX/repos_o_r_pulls_5_reviews.json"
}
add_comment() { # id user body [created_at]
  jq --argjson id "$1" --arg u "$2" --arg b "$3" --arg at "${4:-2026-12-13T21:00:00Z}" '. + [{id:$id, html_url:("'$U'#issuecomment-\($id)"), user:{login:$u}, body:$b, created_at:$at}]' \
    "$FIX/repos_o_r_issues_5_comments.json" > "$FIX/x" && mv "$FIX/x" "$FIX/repos_o_r_issues_5_comments.json"
}
posted() { jq -r .body "$FIX/posted.json" 2>/dev/null; }

pass=0; fail=0
ok() { pass=$((pass+1)); }
no() { fail=$((fail+1)); echo "FAIL: $1"; [ -n "${out:-}" ] && printf '  | %s\n' "$out" | head -20; }
run() { out=$("$hr" "$@" 2>&1); rc=$?; }
expect() { # name rc [pattern] [!pattern]
  local name=$1 want=$2
  if [ "$rc" != "$want" ]; then no "$name: exit $rc, want $want"; return; fi
  if [ -n "${3:-}" ] && ! printf '%s' "$out" | grep -qF -- "$3"; then no "$name: output lacks '$3'"; return; fi
  if [ -n "${4:-}" ] && printf '%s' "$out" | grep -qF -- "$4"; then no "$name: output has '$4'"; return; fi
  ok
}
not_posted() { [ -f "$FIX/posted.json" ] && no "$1: posted" || ok; }

# 1. Clean PR.
setup; run check o/r 5; expect "clean check" 0 "clean: o/r#5 @ abcdef1"
setup; run post o/r 5 "$tmp/body.md"; expect "clean post" 0 "posted: $U#issuecomment-999"
[ "$(posted)" = "$(printf 'head `abcdef1` ready: fixed all of review 1; replied on every thread.\n\n<!-- pr-head-ready acked:  -->')" ] && ok || no "clean post: exact body was: $(posted)"

# 2. Threads.
setup; threads_page first "[$(thread T1 false Bot)]" false ""; run check o/r 5; expect "bot-only thread open" 2 "open thread: $U#discussion_rT10"
setup; threads_page first "[$(thread T1 false Bot)]" false ""; run post o/r 5 "$tmp/body.md"; expect "post refused on open thread" 2 "REFUSED"; not_posted "open thread"
setup; threads_page first "[$(thread T1 false Bot User)]" false ""; run check o/r 5; expect "non-bot reply answers" 0 "clean"
setup; threads_page first "[$(thread T1 false Bot User Bot)]" false ""; run check o/r 5; expect "later bot reply doesn't reopen" 0 "clean"
setup; threads_page first "[$(thread T1 false Bot Bot)]" false ""; run check o/r 5; expect "bot reply only stays open" 2 "open thread"
setup; threads_page first "[$(thread T1 true Bot)]" false ""; run check o/r 5; expect "resolved thread" 0 "clean"
setup; threads_page first "[$(thread T1 false Bot null)]" false ""; run check o/r 5; expect "deleted-account reply answers" 0 "clean"
setup; threads_page first "[$(thread T1 false User)]" false ""; run check o/r 5; expect "maintainer thread without reply open" 2 "open thread"

setup; threads_page first '[{"id":"T9","isResolved":false,"comments":{"pageInfo":{"hasNextPage":false,"endCursor":null},"nodes":[]}}]' false ""
run check o/r 5; expect "thread with no comments is open" 2 "open thread: thread T9 (no comments)"

# Malformed thread data fails closed (exit 1), never as an answer.
setup; t=$(thread T1 false Bot | jq -c '.comments.nodes += [null]'); threads_page first "[$t]" false ""
run check o/r 5; expect "a null comment node fails" 1 "review threads"
setup; t=$(thread T1 false Bot | jq -c '.comments.nodes += [{url:"u", createdAt:"t", author:{}}]'); threads_page first "[$t]" false ""
run check o/r 5; expect "an author without __typename fails" 1 "review threads"
setup; t=$(thread T1 false Bot | jq -c '.comments.nodes += [{url:"u", createdAt:"t", author:{__typename:null}}]'); threads_page first "[$t]" false ""
run check o/r 5; expect "a null __typename fails" 1 "review threads"
setup; jq 'del(.data.repository.pullRequest.reviewThreads.pageInfo)' "$FIX/threads-first.json" > "$FIX/x" && mv "$FIX/x" "$FIX/threads-first.json"
run check o/r 5; expect "a page without pageInfo fails" 1 "review threads"
setup; t=$(thread T1 false Bot | jq -c 'del(.comments.pageInfo)'); threads_page first "[$t]" false ""
run check o/r 5; expect "a thread without comments.pageInfo fails" 1 "review threads"
setup; t=$(thread T1 false Bot | jq -c '.comments.pageInfo = {hasNextPage:true, endCursor:null}'); threads_page first "[$t]" false ""
run check o/r 5; expect "more comments but no cursor fails" 1 "review threads"
setup; threads_page first "[$(thread T1 false Bot User)]" true ""; run check o/r 5; expect "more threads but no cursor fails" 1 "review threads"
setup; t=$(thread T1 false Bot | jq -c '.comments.nodes += [{url:"u", createdAt:"t"}]'); threads_page first "[$t]" false ""
run check o/r 5; expect "a comment without an author key fails" 1 "review threads"
setup; threads_page first "[null]" false ""; run check o/r 5; expect "a null thread node fails" 1 "review threads"
setup; jq '. + {errors:[{message:"partial"}]}' "$FIX/threads-first.json" > "$FIX/x" && mv "$FIX/x" "$FIX/threads-first.json"
run check o/r 5; expect "a response with errors fails" 1 "review threads"
setup; t=$(thread T1 false Bot Bot | jq -c '.comments.pageInfo = {hasNextPage:true, endCursor:"K1"}'); threads_page first "[$t]" false ""
echo '{"data":{"node":{"comments":{"pageInfo":{"hasNextPage":false,"endCursor":null},"nodes":[null]}}}}' > "$FIX/node-T1-K1.json"
run check o/r 5; expect "a null node on a later comments page fails" 1 "review threads"
# Comments and reviews are read with --paginate.
setup; run check o/r 5; grep -qx 'GET repos/o/r/issues/5/comments paginate' "$FIX/calls" && grep -qx 'GET repos/o/r/pulls/5/reviews paginate' "$FIX/calls" && ok || no "comments and reviews are read with --paginate: $(cat "$FIX/calls")"

# 3. Reviews.
setup; add_review 11 coderabbitai Bot CHANGES_REQUESTED "5 actionable comments"; run check o/r 5
expect "un-acked review" 2 "review needs an answer: $U#pullrequestreview-11 (coderabbitai, CHANGES_REQUESTED) — pass --ack 11"
setup; add_review 11 coderabbitai Bot CHANGES_REQUESTED "x"; run post o/r 5 "$tmp/body.md"; expect "post refused on un-acked review" 2 "pass --ack 11"; not_posted "un-acked review"
setup; add_review 11 coderabbitai Bot CHANGES_REQUESTED "x"; add_review 12 me User COMMENTED "y"; run post o/r 5 --ack 12 --ack 11 --ack 11 "$tmp/body.md"
expect "acked reviews post" 0 "posted:"; posted | tail -1 | grep -qx '<!-- pr-head-ready acked: 11,12 -->' && ok || no "marker lists 11,12: $(posted | tail -1)"
setup; add_review 11 me User COMMENTED ""; add_review 12 me User COMMENTED $' \n\t'; add_review 13 me User PENDING "draft" null; run check o/r 5
expect "blank and pending reviews skipped" 0 "clean"
setup; add_review 11 coderabbitai Bot DISMISSED "x"; run check o/r 5; expect "dismissed review counts" 2 "pullrequestreview-11"
setup; add_review 11 me User COMMENTED "x"; add_review 12 coderabbitai Bot COMMENTED "y"; run post o/r 5 --ack 11 "$tmp/body.md"
expect "a partial ack is refused" 2 "pass --ack 12" "pass --ack 11"; not_posted "partial ack"

# 4. Bad acks.
setup; add_review 11 me User COMMENTED "x"; run post o/r 5 --ack 11 --ack 77 "$tmp/body.md"; expect "unknown ack id" 2 "--ack 77: no such review"; not_posted "unknown ack"
setup; add_review 11 me User COMMENTED ""; run post o/r 5 --ack 11 "$tmp/body.md"; expect "ack of a blank review" 2 "--ack 11: no such review"; not_posted "blank ack"
setup; run post o/r 5 --ack abc "$tmp/body.md"; expect "non-numeric ack" 1 "numeric id"; not_posted "non-numeric ack"
setup; run post o/r 5 --ack "$tmp/body.md"; expect "ack without value" 1 ""; not_posted "ack without value"

# 5. Markers.
setup; add_review 11 coderabbitai Bot COMMENTED "x"; add_comment 1 me $'head `abc1234` ready: earlier\n\n<!-- pr-head-ready acked: 11 -->\n'
run check o/r 5; expect "marker acks" 0 "clean"
run post o/r 5 --ack 11 "$tmp/body.md"; expect "re-ack noted" 0 "--ack 11: already acked in $U#issuecomment-1"
setup; add_review 11 coderabbitai Bot COMMENTED "x"; add_comment 1 other $'head `abc1234` ready: x\n\n<!-- pr-head-ready acked: 11 -->'
run check o/r 5; expect "another account's marker acks nothing" 2 "pass --ack 11"
setup; add_review 11 coderabbitai Bot COMMENTED "x"; add_comment 1 me $'head `abc1234` ready: x'
run check o/r 5; expect "unmarked line acks nothing" 2 "pass --ack 11"
setup; add_review 11 coderabbitai Bot COMMENTED "x"; add_comment 1 me $'head `abc1234` ready: x\n<!-- pr-head-ready acked: 11 -->\nmore text'
run check o/r 5; expect "marker not on the last line" 2 "pass --ack 11"
setup; add_review 11 coderabbitai Bot COMMENTED "x"; add_comment 1 me $'some note\n<!-- pr-head-ready acked: 11 -->'
run check o/r 5; expect "marker on a comment that isn't a head-ready line" 2 "pass --ack 11"
setup; add_review 11 coderabbitai Bot COMMENTED "x"; add_comment 1 me $'\nhead `abc1234` ready: x\n<!-- pr-head-ready acked: 11 -->'
run check o/r 5; expect "head-ready line not on the first line" 2 "pass --ack 11"
setup; add_review 11 coderabbitai Bot COMMENTED "x"; add_comment 1 me $'head `abc1234` ready: x\n<!-- pr-head-ready acked: 11,x -->'
run check o/r 5; expect "malformed marker" 2 "pass --ack 11"
setup; add_review 11 coderabbitai Bot COMMENTED "x"; add_comment 1 me $'head `abc1234` ready: x\r\n\r\n<!-- pr-head-ready acked: 11 -->  \r\n'
run check o/r 5; expect "CRLF and trailing spaces" 0 "clean"

# 5b. check --line: only reviews, threads and markers at or before that comment count.
setup; add_comment 1 me $'head `abc1234` ready: x' 2026-12-13T21:00:00Z
add_review 11 coderabbitai Bot COMMENTED "early" 2026-12-13T20:00:00Z; run check o/r 5 --line 1; expect "--line: earlier review counts" 2 "pass --ack 11"
setup; add_comment 1 me $'head `abc1234` ready: x' 2026-12-13T21:00:00Z
add_review 12 coderabbitai Bot COMMENTED "late" 2026-12-13T22:00:00Z; run check o/r 5 --line 1; expect "--line: later review left out" 0 "clean"
run check o/r 5; expect "without --line the later review counts" 2 "pass --ack 12"
add_review 13 coderabbitai Bot COMMENTED "same second" 2026-12-13T21:00:00Z; run check o/r 5 --line 1; expect "--line: same-second review counts" 2 "pass --ack 13" "pass --ack 12"
setup; add_comment 1 me $'head `abc1234` ready: x' 2026-12-13T21:00:00Z
threads_page first "[$(TAT=2026-12-13T20:00:00Z thread T1 false Bot),$(TAT=2026-12-13T22:00:00Z thread T2 false Bot)]" false ""
run check o/r 5 --line 1; expect "--line: only threads opened before" 2 "discussion_rT10" "discussion_rT20"
setup; add_comment 1 me $'head `abc1234` ready: x' 2026-12-13T21:00:00Z
threads_page first "[$(TAT=2026-12-13T20:00:00Z TPUB=2026-12-13T22:00:00Z thread T1 false Bot)]" false ""
run check o/r 5 --line 1; expect "--line: a thread drafted before but published after the line" 0 "clean"
setup; add_review 11 coderabbitai Bot COMMENTED "x" 2026-12-13T20:00:00Z
add_comment 1 me $'head `abc1234` ready: x\n\n<!-- pr-head-ready acked: 11 -->' 2026-12-13T21:00:00Z
run check o/r 5 --line 1; expect "--line: the line's own marker acks" 0 "clean"
setup; add_review 11 coderabbitai Bot COMMENTED "x" 2026-12-13T20:00:00Z
add_comment 1 me $'head `abc1234` ready: x' 2026-12-13T21:00:00Z
add_comment 2 me $'head `abc1234` ready: y\n\n<!-- pr-head-ready acked: 11 -->' 2026-12-13T22:00:00Z
run check o/r 5 --line 1; expect "--line: a later marker doesn't ack" 2 "pass --ack 11"
run check o/r 5 --line 2; expect "--line on the later line" 0 "clean"
setup; run check o/r 5 --line 77; expect "--line: unknown comment" 1 "no \"head ready\" comment"
setup; add_comment 1 other $'head `abc1234` ready: x'; run check o/r 5 --line 1; expect "--line: another account's line" 1 "no \"head ready\" comment"
setup; add_comment 1 me $'just a note'; run check o/r 5 --line 1; expect "--line: not a head-ready line" 1 "no \"head ready\" comment"
setup; add_comment 1 me $'head `abc1234` ready: x'; run check o/r 5 --line 0001; expect "--line: leading zeros" 0 "clean"
setup; run check o/r 5 --line x1; expect "--line: non-numeric" 1 "numeric id"
setup; run check o/r 5 --line; expect "--line without a value" 1 "needs a comment id"

# 6. BODY_FILE.
setup; printf 'x\n<!-- pr-head-ready acked: 1 -->\n' > "$tmp/m.md"; run post o/r 5 "$tmp/m.md"; expect "body with marker" 1 "contains the pr-head-ready marker"; not_posted "body with marker"
setup; printf 'x <!-- pr-head-ready\n' > "$tmp/m.md"; run post o/r 5 "$tmp/m.md"; expect "body with marker prefix" 1 "marker"; not_posted "marker prefix"
setup; printf ' \n\n' > "$tmp/e.md"; run post o/r 5 "$tmp/e.md"; expect "blank body" 1 "empty"; not_posted "blank body"
setup; run post o/r 5 "$tmp/none.md"; expect "missing body" 1 "no such file"
setup; cp "$tmp/body.md" "$tmp/-x.md"; run post o/r 5 "$tmp/-x.md"; expect "absolute path with - inside" 0 "posted:"
setup; (cd "$tmp" && "$hr" post o/r 5 -x.md >/dev/null 2>&1); [ $? = 1 ] && ok || no "-x.md without -- is an unknown option"
setup; out=$(cd "$tmp" && "$hr" post o/r 5 -- -x.md 2>&1); rc=$?; expect "-- then a body starting with -" 0 "posted:"
setup; run post o/r 5 -- "$tmp/body.md" "$tmp/body.md"; expect "two bodies after --" 1 "one BODY_FILE"
setup; run post o/r 5; expect "no body" 1 "BODY_FILE missing"

# 7. Failed reads and a closed PR.
for f in user.json repos_o_r_pulls_5.json repos_o_r_issues_5_comments.json repos_o_r_pulls_5_reviews.json threads-first.json; do
  setup; rm "$FIX/$f"; run post o/r 5 "$tmp/body.md"; expect "failed read $f" 1 "pr-head-ready:"; not_posted "failed read $f"
  setup; rm "$FIX/$f"; run check o/r 5; expect "failed read $f (check)" 1 "pr-head-ready:"
done
setup; echo '{"data":{"repository":{"pullRequest":null}}}' > "$FIX/threads-first.json"; run check o/r 5; expect "null PR in GraphQL" 1 "review threads"
setup; echo '{"state":"closed","head":{"sha":"'$H'"}}' > "$FIX/repos_o_r_pulls_5.json"; run post o/r 5 "$tmp/body.md"; expect "closed PR" 1 "not an open PR"; not_posted "closed PR"
setup; rm "$FIX/post.json"; run post o/r 5 "$tmp/body.md"; expect "post call fails" 1 "posting failed"

# 8. Paging.
setup; threads_page first "[$(thread T1 false Bot User)]" true C1; threads_page C1 "[$(thread T2 false Bot)]" false ""
run check o/r 5; expect "second thread page read" 2 "discussion_rT20" "discussion_rT10"
setup; threads_page first "[$(thread T1 false Bot)]" true C1; rm -f "$FIX/threads-C1.json"; run check o/r 5; expect "failed second page" 1 "review threads"
setup; t=$(thread T1 false Bot Bot | jq -c '.comments.pageInfo = {hasNextPage:true, endCursor:"K1"}'); threads_page first "[$t]" false ""
echo '{"data":{"node":{"comments":{"pageInfo":{"hasNextPage":false,"endCursor":null},"nodes":[{"author":{"__typename":"User"}}]}}}}' > "$FIX/node-T1-K1.json"
run check o/r 5; expect "answer past the first 100 comments" 0 "clean"
echo '{"data":{"node":{"comments":{"pageInfo":{"hasNextPage":false,"endCursor":null},"nodes":[{"author":{"__typename":"Bot"}}]}}}}' > "$FIX/node-T1-K1.json"
run check o/r 5; expect "no answer in later comments" 2 "open thread"
rm "$FIX/node-T1-K1.json"; run check o/r 5; expect "failed thread-comments page" 1 "review threads"

# --head: the PR's head must be the commit named.
setup; run post o/r 5 --head abcdef1 "$tmp/body.md"; expect "--head matches" 0 "posted:"
setup; run post o/r 5 --head ABCDEF1234 "$tmp/body.md"; expect "--head matches, upper case" 0 "posted:"
setup; run post o/r 5 --head 1234567 "$tmp/body.md"; expect "--head differs" 1 "not 1234567"; not_posted "--head differs"
setup; run post o/r 5 --head xyz "$tmp/body.md"; expect "--head not hex" 1 "7-40 hex"; not_posted "--head not hex"
setup; run post o/r 5 --head 1234567 --head abcdef1 "$tmp/body.md"; expect "--head given twice" 1 "given twice"; not_posted "--head given twice"

# 9. Dry run.
setup; run post o/r 5 --dry-run "$tmp/body.md"; expect "dry run" 0 'head `abcdef1` ready: fixed'; not_posted "dry run"

# 10. #405 replay. 21:57: maintainer review 1 and CodeRabbit's review, five maintainer threads answered, five
# CodeRabbit threads with only CodeRabbit's comment, no marker yet.
r405() {
  setup
  add_review 6321928078 me User COMMENTED "Maintainer review 1"
  add_review 6321958059 coderabbitai Bot CHANGES_REQUESTED "5 actionable comments inline"
  for i in 1 2 3 4 5; do add_review $((6321960000 + i)) me User COMMENTED ""; done
  add_comment 7681164141 me $'head `06ce4c6` ready: fixed all of review 1' 2026-12-13T21:57:43Z
}
r405
n="[$(thread M1 false User User),$(thread M2 false User User),$(thread M3 false User User),$(thread M4 false User User),$(thread M5 false User User)"
threads_page first "$n,$(thread C1 false Bot),$(thread C2 false Bot),$(thread C3 false Bot),$(thread C4 false Bot),$(thread C5 false Bot)]" false ""
run check o/r 5 --line 7681164141; expect "#405: the intake's check of the hand-written 21:57 line" 2 "pass --ack 6321958059"
run post o/r 5 --ack 6321928078 "$tmp/body.md"
expect "#405 at 21:57 refused" 2 "pass --ack 6321958059"; not_posted "#405 21:57"
[ "$(printf '%s\n' "$out" | grep -c '^open thread:')" = 5 ] && ok || no "#405 at 21:57: five open threads"
# 22:07: the author replied on CodeRabbit's threads; intake review 2 is in; CodeRabbit confirmed on two threads.
add_review 6322467370 me User COMMENTED "Intake review 2" 2026-12-13T22:02:37Z
threads_page first "$n,$(thread C1 false Bot User Bot),$(thread C2 false Bot User),$(thread C3 false Bot User Bot),$(thread C4 false Bot User),$(thread C5 false Bot User)]" false ""
run post o/r 5 --ack 6321928078 "$tmp/body.md"; expect "#405 at 22:07 needs the other acks" 2 "pass --ack 6322467370"
run post o/r 5 --ack 6321928078 --ack 6321958059 --ack 6322467370 "$tmp/body.md"; expect "#405 at 22:07 posts" 0 "posted:"
posted | tail -1 | grep -qx '<!-- pr-head-ready acked: 6321928078,6321958059,6322467370 -->' && ok || no "#405 marker: $(posted | tail -1)"

# Usage.
run; expect "no command" 1 ""
run frob o/r 5; expect "unknown command" 1 "unknown command"
run check o/r; expect "missing number" 1 "usage"
run check 'o/r;x' 5; expect "bad repo" 1 "OWNER/REPO"
run check o/r 5x; expect "bad number" 1 "NUMBER"
run check "$(printf 'o/r\n../../x')" 5; expect "repo spanning lines" 1 "OWNER/REPO"
run check ../.. 5; expect "dot-dot repo" 1 "OWNER/REPO"
run check o/. 5; expect "dot repo name" 1 "OWNER/REPO"
run check o.x/r.y 5; [ "$rc" != 1 ] || ! printf '%s' "$out" | grep -q 'OWNER/REPO' && ok || no "dotted names accepted"
setup; printf '{"state":"open","head":{"sha":"%s\\nzz"}}' "$H" > "$FIX/repos_o_r_pulls_5.json"; run check o/r 5; expect "head spanning lines" 1 "can't read the head"
run check o/r 5 extra; expect "check extra args" 1 "only"
run --help; expect "help" 0 "pr-head-ready check OWNER/REPO NUMBER"

# The author identity (mnemcik/consigliere#456): --author and --owner.
who=(--author 'au-app[bot]' --owner me)
app() { jq -c --arg l "$2" --arg t "$3" '.comments.nodes[1].author = {__typename: $t, login: $l}' <<< "$(thread "$1" false User User)"; }   # a thread whose reply is by LOGIN, a TYPE
viewer() { rm -f "$FIX/user.json"; echo "{\"data\":{\"viewer\":{\"login\":\"$1\"}}}" > "$FIX/viewer.json"; }   # gh api user fails for an App
setup; viewer 'au-app[bot]'; threads_page first "[$(app T1 au-app Bot)]" false ""; run check o/r 5 "${who[@]}"; expect "the App's reply answers" 0 "clean"
run check o/r 5 --author 'AU-App[bot]' --owner ME; expect "in another case" 0 "clean"
run post o/r 5 "${who[@]}" "$tmp/body.md"; expect "the App posts" 0 "posted: "
setup; viewer 'au-app[bot]'; threads_page first "[$(app T1 other-app Bot)]" false ""; run check o/r 5 "${who[@]}"; expect "another App's reply doesn't" 2 "open thread"
setup; threads_page first "[$(app T1 au-app Bot)]" false ""; run check o/r 5; expect "without the options no App's does" 2 "open thread"
run check o/r 5 --author '' --owner ''; expect "two empty values are none" 2 "open thread"
setup; threads_page first "[$(jq -c 'del(.comments.nodes[1].author.login)' <<< "$(app T1 au-app Bot)")]" false ""; run check o/r 5 "${who[@]}"; expect "a bot without a login doesn't" 2 "open thread"
setup; t1=$(thread T1 false User | jq -c '.comments.pageInfo = {hasNextPage: true, endCursor: "C1"}'); threads_page first "[$t1]" false ""
echo '{"data":{"node":{"comments":{"pageInfo":{"hasNextPage":false,"endCursor":null},"nodes":[{"author":{"__typename":"Bot","login":"au-app"}}]}}}}' > "$FIX/node-T1-C1.json"
run check o/r 5 "${who[@]}"; expect "the App's reply on a later page" 0 "clean"; run check o/r 5; expect "and without the options" 2 "open thread"
L='head `abcdef1` ready: x

<!-- pr-head-ready acked: 7 -->'
for u in 'au-app[bot]' me; do
  setup; viewer 'au-app[bot]'; add_review 7 me User APPROVED "The session approves"; add_comment 50 "$u" "$L"; run check o/r 5 "${who[@]}"; expect "a mark by $u counts" 0 "clean"
  run check o/r 5 --line 50 "${who[@]}"; expect "a line by $u counts" 0 "clean"
done
for u in someone au-app 'other[bot]'; do
  setup; viewer me; add_review 7 me User APPROVED "The session approves"; add_comment 50 "$u" "$L"; run check o/r 5 "${who[@]}"; expect "a mark by $u doesn't" 2 "review needs an answer"
  run check o/r 5 --line 50 "${who[@]}"; expect "a line by $u doesn't" 1 'no "head ready" comment by me or au-app[bot]'
done
setup; viewer 'au-app[bot]'; add_review 7 me User APPROVED "The session approves"; run post o/r 5 "${who[@]}" "$tmp/body.md"; expect "the approval's text needs an ack (B13)" 2 "pass --ack 7"
run post o/r 5 --ack 7 "${who[@]}" "$tmp/body.md"; expect "and takes one" 0 "posted: "
for u in someone 'pu-app[bot]' au-app; do setup; viewer "$u"; run post o/r 5 "${who[@]}" "$tmp/body.md"; expect "gh works as $u" 1 "gh works as $u here"; not_posted "as $u"; done
setup; run post o/r 5 "${who[@]}" "$tmp/body.md"; expect "no viewer" 1 "can't read the authenticated login"; not_posted "no viewer"
for a in "--author au-app[bot]" "--owner me" "--author au-app --owner me" "--author x[bot] --owner me[bot]" "--author Me[bot] --owner me" "--author"; do setup; run check o/r 5 $a; expect "bad: $a" 1 "--"; done

echo "pr-head-ready: $pass passed, $fail failed"
[ "$fail" = 0 ]

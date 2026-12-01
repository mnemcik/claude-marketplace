#!/bin/bash
# Offline tests for bin/pr-owner-post. Run: bash plugins/pr-workflow/tests/test-pr-owner-post.sh
set -u
here=$(cd "$(dirname "$0")/.." && pwd)
op="$here/bin/pr-owner-post"
tmp=$(mktemp -d)
trap 'rm -rf "$tmp"' EXIT

# Stub gh: `gh api <path>` prints $FIX/<path with / as _>.json through --jq; graphql prints
# $FIX/graphql.json; a POST saves its input to $FIX/posted.json. A missing fixture fails.
mkdir -p "$tmp/bin"
cat > "$tmp/bin/gh" <<'EOF'
#!/bin/bash
[ "$1" = api ] || exit 1; shift
path="" jqf="" method=GET
while [ $# -gt 0 ]; do
  case "$1" in
    --jq) jqf=$2; shift 2 ;;
    --method) method=$2; shift 2 ;;
    -f|-F) shift 2 ;;
    --input) shift 2 ;;
    --paginate) shift ;;
    *) path=$1; shift ;;
  esac
done
echo "$method $path" >> "$FIX/calls"
case "$*$path" in *labels*) echo "LABEL CALL" >> "$FIX/calls" ;; esac
if [ "$method" = POST ]; then cat > "$FIX/posted.json"; f="$FIX/post.json"
elif [ "$path" = graphql ]; then f="$FIX/graphql.json"
else f="$FIX/$(printf '%s' "$path" | tr / _).json"; fi
[ -f "$f" ] || exit 1
if [ -n "$jqf" ]; then jq -r "$jqf" "$f"; else cat "$f"; fi
EOF
chmod +x "$tmp/bin/gh"
export PATH="$tmp/bin:$PATH" FIX="$tmp/fix"

U=https://github.com/o/r
setup() { # $1 = pr? (true|false)
  rm -rf "$FIX"; mkdir -p "$FIX"
  echo '{"login":"owner"}' > "$FIX/user.json"
  jq -n --argjson pr "$1" '{title:"T", html_url:"'$U'/issues/5", body:"item body", created_at:"2026-11-30T08:00:00Z", updated_at:"2026-11-30T09:00:00Z", node_id:"I_5", user:{login:"owner"}} + (if $pr then {pull_request:{}} else {} end)' > "$FIX/repos_o_r_issues_5.json"
  echo '{"html_url":"'$U'/issues/5#issuecomment-10","issue_url":"https://api.github.com/repos/o/r/issues/5","body":"Question for the owner: ok at `abc1234`?","created_at":"2026-11-30T10:00:00Z","node_id":"C_10","user":{"login":"owner"}}' > "$FIX/repos_o_r_issues_comments_10.json"
  echo '[{"id":10,"html_url":"'$U'/issues/5#issuecomment-10","body":"q","created_at":"2026-11-30T09:59:59Z","node_id":"C_10","user":{"login":"owner","type":"User"}}]' > "$FIX/repos_o_r_issues_5_comments.json"
  echo '[]' > "$FIX/repos_o_r_pulls_5_reviews.json"; echo '[]' > "$FIX/repos_o_r_pulls_5_comments.json"
  echo '{"data":{"nodes":[{"id":"I_5","lastEditedAt":null},{"id":"C_10","lastEditedAt":null}]}}' > "$FIX/graphql.json"
  echo '{"html_url":"'$U'/issues/5#issuecomment-99"}' > "$FIX/post.json"
}
add_comment() { # id user type created body
  jq --argjson id "$1" --arg u "$2" --arg t "$3" --arg c "$4" --arg b "$5" '. + [{id:$id, html_url:("'$U'/issues/5#issuecomment-\($id)"), body:$b, created_at:$c, node_id:"C_\($id)", user:{login:$u, type:$t}}]' "$FIX/repos_o_r_issues_5_comments.json" > "$FIX/x" && mv "$FIX/x" "$FIX/repos_o_r_issues_5_comments.json"
  set_edited "C_$1" null
}
set_edited() { # node_id time|null
  jq --arg id "$1" --arg t "$2" '.data.nodes = ([.data.nodes[] | select(.id != $id)] + [{id:$id, lastEditedAt:(if $t == "null" then null else $t end)}])' "$FIX/graphql.json" > "$FIX/x" && mv "$FIX/x" "$FIX/graphql.json"
}
TOK="o/r#5:comment:10@2026-11-30T11:00:00Z"
printf 'Yes, agreed at `abc1234`.\n' > "$tmp/ans.md"

pass=0; fail=0
check() { # name expected-exit actual-exit output [grep]
  if [ "$2" = "$3" ] && { [ -z "${5:-}" ] || printf '%s' "$4" | grep -qF -- "$5"; }; then pass=$((pass+1))
  else fail=$((fail+1)); echo "FAIL: $1 (exit $3, want $2): $4"; fi
}
post() { "$BASH" "$op" post "$@" 2>&1; }

setup false
out=$("$BASH" "$op" show o/r 5 comment:10 2>&1); rc=$?
check "show prints the text" 0 $rc "$out" "Question for the owner: ok"
check "show prints a token" 0 $rc "$out" "token: o/r#5:comment:10@"
out=$("$BASH" "$op" show o/r 5 "$U/issues/5#issuecomment-10" 2>&1); rc=$?
check "show takes a question URL" 0 $rc "$out" "token: o/r#5:comment:10@"
out=$("$BASH" "$op" show o/r 5 "$U/pull/5#issuecomment-10" 2>&1); rc=$?
check "/pull/ and /issues/ are the same item" 0 $rc "$out" "token: o/r#5:comment:10@"
out=$("$BASH" "$op" show o/r 5 "$U/issues/5" 2>&1); rc=$?
check "URL without anchor is the body" 0 $rc "$out" "token: o/r#5:body@"

out=$(post --token "$TOK" --agreed "$tmp/ans.md"); rc=$?
check "posts when nothing changed" 0 $rc "$out" "posted: $U/issues/5#issuecomment-99"
check "prints updatedAt" 0 $rc "$out" "updatedAt: 2026-11-30T09:00:00Z"
check "Answers line appended" 0 0 "$(jq -r .body "$FIX/posted.json" | tail -2 | head -1)" "Answers: $U/issues/5#issuecomment-10"
check "marker is the last line" 0 0 "$(jq -r .body "$FIX/posted.json" | tail -1)" "Posted for the owner; agreed in session."
check "never touches labels" 0 0 "$(grep -c 'LABEL' "$FIX/calls")" "0"
setup false
out=$(post --token "$TOK" --said --dry-run "$tmp/ans.md"); rc=$?
check "dry run posts nothing" 0 $rc "$(test -f "$FIX/posted.json" && echo posted || echo none)" "none"
check "said marker" 0 $rc "$out" "Posted for the owner; said in session."

setup false; add_comment 11 owner User 2026-11-30T10:30:00Z "a revised proposal"
out=$(post --token "$TOK" --agreed "$tmp/ans.md"); rc=$?
check "refuses a newer comment" 2 $rc "$out" "newer comment by owner"
setup false; add_comment 11 coderabbitai[bot] Bot 2026-11-30T10:30:00Z "bot noise"
out=$(post --token "$TOK" --agreed "$tmp/ans.md"); rc=$?
check "ignores bot comments" 0 $rc "$out" "posted:"
setup false; set_edited C_10 2026-11-30T11:30:00Z
out=$(post --token "$TOK" --agreed "$tmp/ans.md"); rc=$?
check "refuses an edit of the shown text" 2 $rc "$out" "shown text was edited"
setup false; set_edited I_5 2026-11-30T11:30:00Z
out=$(post --token "$TOK" --agreed "$tmp/ans.md"); rc=$?
check "refuses a body edit" 2 $rc "$out" "item's body was edited"
setup false; set_edited C_10 2026-11-30T10:30:00Z
out=$(post --token "$TOK" --agreed "$tmp/ans.md"); rc=$?
check "an edit before the show is fine" 0 $rc "$out" "posted:"
setup false; printf 'Agreed at `def5678`.\n' > "$tmp/bad.md"
out=$(post --token "$TOK" --agreed "$tmp/bad.md"); rc=$?
check "refuses an unknown commit" 2 $rc "$out" "names def5678"
setup false; printf 'Agreed on 20261130 as discussed.\n' > "$tmp/date.md"
out=$(post --token "$TOK" --agreed "$tmp/date.md"); rc=$?
check "an all-digit word is no commit" 0 $rc "$out" "posted:"
setup false; printf 'ok\n\nAnswers: %s/issues/5#issuecomment-3\n' "$U" > "$tmp/dup.md"
out=$(post --token "$TOK" --agreed "$tmp/dup.md"); rc=$?
check "refuses a body with an Answers line" 2 $rc "$out" "already has an Answers"
setup false; printf 'ok\nPosted for the owner; said in session.\n' > "$tmp/dup2.md"
out=$(post --token "$TOK" --agreed "$tmp/dup2.md"); rc=$?
check "refuses a body with a marker" 2 $rc "$out" "already has an Answers"

# --ack
OWNERPOST=$(printf 'earlier answer\r\n\r\nAnswers: %s/issues/5#issuecomment-7\r\nPosted for the owner; said in session.\r\n\r\n' "$U")
setup false; add_comment 11 owner User 2026-11-30T10:30:00Z "$OWNERPOST"
out=$(post --token "$TOK" --agreed --ack comment:11 "$tmp/ans.md"); rc=$?
check "ack accepts a post for the owner (CRLF, trailing blank lines)" 0 $rc "$out" "acknowledged: $U/issues/5#issuecomment-11"
setup false; add_comment 11 owner User 2026-11-30T10:30:00Z "$OWNERPOST"; add_comment 12 owner User 2026-11-30T10:40:00Z "other"
out=$(post --token "$TOK" --agreed --ack 11 "$tmp/ans.md"); rc=$?
check "ack covers only the named comment" 2 $rc "$out" "issuecomment-12"
setup false; add_comment 11 owner User 2026-11-30T10:30:00Z "$(printf '> %s\n' "Answers: $U/issues/5#issuecomment-7" "Posted for the owner; said in session.")"
out=$(post --token "$TOK" --agreed --ack 11 "$tmp/ans.md"); rc=$?
check "ack refuses a quoted marker" 2 $rc "$out" "not a post for the owner"
setup false; add_comment 11 someone User 2026-11-30T10:30:00Z "$OWNERPOST"
out=$(post --token "$TOK" --agreed --ack 11 "$tmp/ans.md"); rc=$?
check "ack refuses another account" 2 $rc "$out" "not a post for the owner"
setup false; add_comment 11 owner User 2026-11-30T10:30:00Z "$OWNERPOST"; set_edited C_11 2026-11-30T10:35:00Z
out=$(post --token "$TOK" --agreed --ack 11 "$tmp/ans.md"); rc=$?
check "ack refuses an edited post" 2 $rc "$out" "not a post for the owner"

# PRs: reviews and review comments count; each shown kind.
setup true
echo '[{"id":20,"html_url":"'$U'/pull/5#pullrequestreview-20","body":"lgtm","submitted_at":"2026-11-30T10:30:00Z","node_id":"R_20","user":{"login":"owner","type":"User"}}]' > "$FIX/repos_o_r_pulls_5_reviews.json"
out=$(post --token "$TOK" --agreed "$tmp/ans.md"); rc=$?
check "refuses a newer review on a PR" 2 $rc "$out" "newer review by owner"
setup true
echo '[{"id":30,"html_url":"'$U'/pull/5#discussion_r30","body":"nit","created_at":"2026-11-30T10:30:00Z","node_id":"RC_30","user":{"login":"owner","type":"User"}}]' > "$FIX/repos_o_r_pulls_5_comments.json"
out=$(post --token "$TOK" --agreed "$tmp/ans.md"); rc=$?
check "refuses a newer review comment on a PR" 2 $rc "$out" "newer review-comment by owner"
setup true
echo '{"html_url":"'$U'/pull/5#pullrequestreview-20","pull_request_url":"https://api.github.com/repos/o/r/pulls/5","body":"Question for the owner: `abc1234`?","submitted_at":"2026-11-30T10:00:00Z","node_id":"R_20","user":{"login":"owner"}}' > "$FIX/repos_o_r_pulls_5_reviews_20.json"
echo '{"data":{"nodes":[{"id":"I_5","lastEditedAt":null},{"id":"R_20","lastEditedAt":null}]}}' > "$FIX/graphql.json"
out=$(post --token "o/r#5:review:20@2026-11-30T11:00:00Z" --agreed "$tmp/ans.md"); rc=$?
check "shown review kind" 0 $rc "$(jq -r .body "$FIX/posted.json" | tail -2 | head -1)" "Answers: $U/pull/5#pullrequestreview-20"
out=$("$BASH" "$op" show o/r 5 "$U/pull/5#pullrequestreview-20" 2>&1); rc=$?
check "show takes a review question URL" 0 $rc "$out" "token: o/r#5:review:20@"
setup true
echo '{"html_url":"'$U'/pull/5#discussion_r30","pull_request_url":"https://api.github.com/repos/o/r/pulls/5","pull_request_review_id":21,"body":"Question for the owner: `abc1234`?","created_at":"2026-11-30T10:00:00Z","node_id":"RC_30","user":{"login":"owner"}}' > "$FIX/repos_o_r_pulls_comments_30.json"
echo '[{"id":21,"html_url":"'$U'/pull/5#pullrequestreview-21","body":"","state":"COMMENTED","submitted_at":"2026-11-30T10:05:00Z","node_id":"R_21","user":{"login":"owner","type":"User"}}]' > "$FIX/repos_o_r_pulls_5_reviews.json"
out=$(post --token "o/r#5:review-comment:30@2026-11-30T11:00:00Z" --agreed "$tmp/ans.md"); rc=$?
check "shown review-comment kind (its own review, submitted later, isn't newer)" 0 $rc "$(jq -r .body "$FIX/posted.json" | tail -2 | head -1)" "Answers: $U/pull/5#discussion_r30"
echo '{"id":21,"state":"COMMENTED","submitted_at":"2026-11-30T10:05:00Z","body":"the review summary"}' > "$FIX/repos_o_r_pulls_5_reviews_21.json"
out=$("$BASH" "$op" show o/r 5 "$U/pull/5#discussion_r30" 2>&1); rc=$?
check "show takes a review-comment question URL" 0 $rc "$out" "token: o/r#5:review-comment:30@"
out=$("$BASH" "$op" show o/r 5 review-comment:30 2>&1); rc=$?
check "show prints the review comment's own review" 0 $rc "$out" "its review: COMMENTED, submitted 2026-11-30T10:05:00Z"
check "show prints that review's body" 0 $rc "$out" "the review summary"
sed -i.bak 's/"state":"COMMENTED"/"state":"APPROVED"/' "$FIX/repos_o_r_pulls_5_reviews.json"
out=$(post --token "o/r#5:review-comment:30@2026-11-30T11:00:00Z" --agreed "$tmp/ans.md"); rc=$?
check "its own review with an approval counts as newer, even with an empty body and before the show (W4)" 2 $rc "$out" "newer review by owner"
setup false; add_comment 11 owner User 2026-11-30T10:30:00Z "x"
out=$(post --token "o/r#5:body@2026-11-30T11:00:00Z" --said "$tmp/date.md"); rc=$?
check "shown body: comments before the show don't count" 0 $rc "$(jq -r .body "$FIX/posted.json" | tail -2 | head -1)" "Answers: $U/issues/5"

# ... but its own review with a body counts (W4).
setup true
echo '{"html_url":"'$U'/pull/5#discussion_r30","pull_request_url":"https://api.github.com/repos/o/r/pulls/5","pull_request_review_id":21,"body":"Question for the owner: `abc1234`?","created_at":"2026-11-30T10:00:00Z","node_id":"RC_30","user":{"login":"owner"}}' > "$FIX/repos_o_r_pulls_comments_30.json"
echo '[{"id":21,"html_url":"'$U'/pull/5#pullrequestreview-21","body":"Actually, do not merge: new concerns","submitted_at":"2026-11-30T11:30:00Z","node_id":"R_21","user":{"login":"owner","type":"User"}}]' > "$FIX/repos_o_r_pulls_5_reviews.json"
out=$(post --token "o/r#5:review-comment:30@2026-11-30T11:00:00Z" --agreed "$tmp/ans.md"); rc=$?
check "a review comment's own review with a body counts as newer" 2 $rc "$out" "newer review by owner"

# Same-second times count; the shown review comment's own review counts unless it is an empty COMMENTED review (W4).
setup false; add_comment 11 owner User 2026-11-30T10:00:00Z "same second as the question"
out=$(post --token "$TOK" --agreed "$tmp/ans.md"); rc=$?
check "a comment in the question's second is newer" 2 $rc "$out" "issuecomment-11"
setup false; set_edited C_10 2026-11-30T11:00:00Z
out=$(post --token "$TOK" --agreed "$tmp/ans.md"); rc=$?
check "an edit in the show's second counts" 2 $rc "$out" "shown text was edited"
setup true
echo '{"html_url":"'$U'/pull/5#discussion_r30","pull_request_url":"https://api.github.com/repos/o/r/pulls/5","pull_request_review_id":21,"body":"Question for the owner: `abc1234`?","created_at":"2026-11-30T10:00:00Z","node_id":"RC_30","user":{"login":"owner"}}' > "$FIX/repos_o_r_pulls_comments_30.json"
echo '[{"id":21,"html_url":"'$U'/pull/5#pullrequestreview-21","body":"summary written with the question","state":"COMMENTED","submitted_at":"2026-11-30T10:05:00Z","node_id":"R_21","user":{"login":"owner","type":"User"}}]' > "$FIX/repos_o_r_pulls_5_reviews.json"
out=$(post --token "o/r#5:review-comment:30@2026-11-30T11:00:00Z" --agreed "$tmp/ans.md"); rc=$?
check "its own review with a body counts as newer, even if submitted before the show (W4)" 2 $rc "$out" "newer review by owner"

# Siblings: the other inline comments of the shown comment's review.
sib_setup() { # $1 = sibling created_at
  setup true
  echo '{"html_url":"'$U'/pull/5#discussion_r30","pull_request_url":"https://api.github.com/repos/o/r/pulls/5","pull_request_review_id":21,"body":"Question for the owner: `abc1234`?","created_at":"2026-11-30T10:00:00Z","node_id":"RC_30","user":{"login":"owner"}}' > "$FIX/repos_o_r_pulls_comments_30.json"
  echo '[{"id":21,"html_url":"'$U'/pull/5#pullrequestreview-21","body":"","state":"COMMENTED","submitted_at":"2026-11-30T10:00:00Z","node_id":"R_21","user":{"login":"owner","type":"User"}}]' > "$FIX/repos_o_r_pulls_5_reviews.json"
  echo '{"id":21,"state":"COMMENTED","submitted_at":"2026-11-30T10:00:00Z","body":""}' > "$FIX/repos_o_r_pulls_5_reviews_21.json"
  echo '[{"id":30,"html_url":"'$U'/pull/5#discussion_r30","body":"Question for the owner: `abc1234`?","created_at":"2026-11-30T10:00:00Z","node_id":"RC_30","pull_request_review_id":21,"user":{"login":"owner","type":"User"}},{"id":31,"html_url":"'$U'/pull/5#discussion_r31","body":"a sibling nit","created_at":"'$1'","node_id":"RC_31","pull_request_review_id":21,"user":{"login":"owner","type":"User"}}]' > "$FIX/repos_o_r_pulls_5_comments.json"
  echo '{"data":{"nodes":[{"id":"I_5","lastEditedAt":null},{"id":"RC_30","lastEditedAt":null},{"id":"RC_31","lastEditedAt":null}]}}' > "$FIX/graphql.json"
}
ST="o/r#5:review-comment:30@2026-11-30T11:00:00Z"
sib_setup 2026-11-30T10:00:00Z
out=$("$BASH" "$op" show o/r 5 review-comment:30 2>&1); rc=$?
check "show prints the review's other comments" 0 $rc "$out" "same review: $U/pull/5#discussion_r31"
out=$(post --token "$ST" --agreed "$tmp/ans.md"); rc=$?
check "a sibling that existed at the show isn't newer" 0 $rc "$out" "posted:"
sib_setup 2026-11-30T11:30:00Z
out=$(post --token "$ST" --agreed "$tmp/ans.md"); rc=$?
check "a sibling added after the show is newer" 2 $rc "$out" "discussion_r31"
sib_setup 2026-11-30T10:00:00Z; set_edited RC_31 2026-11-30T11:10:00Z
out=$(post --token "$ST" --agreed "$tmp/ans.md"); rc=$?
check "a sibling edited after the show counts" 2 $rc "$out" "a comment of the same review was edited"
sib_setup 2026-11-30T10:00:00Z
echo '{"html_url":"'$U'/pull/5#pullrequestreview-21","pull_request_url":"https://api.github.com/repos/o/r/pulls/5","body":"Question for the owner: `abc1234`?","submitted_at":"2026-11-30T10:00:00Z","node_id":"R_21","user":{"login":"owner"}}' > "$FIX/repos_o_r_pulls_5_reviews_21.json"
echo '{"data":{"nodes":[{"id":"I_5","lastEditedAt":null},{"id":"R_21","lastEditedAt":null},{"id":"RC_30","lastEditedAt":null},{"id":"RC_31","lastEditedAt":null}]}}' > "$FIX/graphql.json"
out=$(post --token "o/r#5:review:21@2026-11-30T11:00:00Z" --agreed "$tmp/ans.md"); rc=$?
check "a shown review's own inline comments aren't newer" 0 $rc "$out" "posted:"
sib_setup 2026-11-30T10:00:00Z
sed -i.bak 's/"state":"COMMENTED"/"state":"CHANGES_REQUESTED"/' "$FIX/repos_o_r_pulls_5_reviews.json"
out=$(post --token "$ST" --agreed "$tmp/ans.md"); rc=$?
check "its own review requesting changes counts as newer (W4)" 2 $rc "$out" "newer review by owner"
check "show refuses a control character" 1 "$("$BASH" "$op" show "$(printf 'o/r\nx')" 5 body >/dev/null 2>&1; echo $?)" ""

# Token and show checks.
setup false
check "a token time in the future" 1 "$(post --token 'o/r#5:comment:10@2099-01-01T00:00:00Z' --agreed "$tmp/ans.md" >/dev/null; echo $?)" ""
check "a token with a newline" 1 "$(post --token "$(printf 'o/r#5:comment:10@2026-11-30T11:00:00Z\nx')" --agreed "$tmp/ans.md" >/dev/null; echo $?)" ""
setup true
echo '{"html_url":"'$U'/pull/5#pullrequestreview-22","pull_request_url":"https://api.github.com/repos/o/r/pulls/5","body":"","submitted_at":null,"node_id":"R_22","user":{"login":"owner"}}' > "$FIX/repos_o_r_pulls_5_reviews_22.json"
echo '{"data":{"nodes":[{"id":"R_22","lastEditedAt":null}]}}' > "$FIX/graphql.json"
out=$("$BASH" "$op" show o/r 5 review:22 2>&1); rc=$?
check "show fails on a pending review (no token)" 1 $rc "$(printf '%s' "$out" | grep -c '^token:')" "0"

# The shown comment must be on the item.
setup false
echo '{"html_url":"'$U'/issues/7#issuecomment-70","issue_url":"https://api.github.com/repos/o/r/issues/7","body":"q","created_at":"2026-11-30T10:00:00Z","node_id":"C_70","user":{"login":"owner"}}' > "$FIX/repos_o_r_issues_comments_70.json"
out=$("$BASH" "$op" show o/r 5 comment:70 2>&1); rc=$?
check "show refuses a comment on another item" 1 $rc "$out" "is on #7, not on #5"
out=$(post --token "o/r#5:comment:70@2026-11-30T11:00:00Z" --agreed "$tmp/ans.md"); rc=$?
check "post refuses a comment on another item" 1 $rc "$out" "is on #7, not on #5"
setup false
out=$(post --token "$TOK" --agreed --ack 42 "$tmp/ans.md"); rc=$?
check "an --ack naming no newer comment is refused" 2 $rc "$out" "names no newer comment"
check "bad id in the token" 1 "$(post --token 'o/r#5:comment:10/../x@2026-11-30T11:00:00Z' --agreed "$tmp/ans.md" >/dev/null; echo $?)" ""
check "bad repo in the token" 1 "$(post --token 'o/r/x#5:comment:10@2026-11-30T11:00:00Z' --agreed "$tmp/ans.md" >/dev/null; echo $?)" ""

# Errors.
setup false; rm "$FIX/repos_o_r_issues_5_comments.json"
out=$(post --token "$TOK" --agreed "$tmp/ans.md"); rc=$?
check "a failed gh call exits 1" 1 $rc "$out" "can't list comments"
check "bad token" 1 "$(post --token 'nonsense' --agreed "$tmp/ans.md" >/dev/null; echo $?)" ""
check "needs a marker flag" 1 "$(post --token "$TOK" "$tmp/ans.md" >/dev/null; echo $?)" ""

echo "pr-owner-post tests: $pass passed, $fail failed"
[ "$fail" = 0 ]

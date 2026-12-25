# owner-questions.sh — what counts as a post for the owner, and which marked questions are open.
# Sourced by bin/pr-owner-post and bin/pr-status (skill pr-workflow:pr-orchestrator, section 2). Not a command.
# shellcheck shell=bash disable=SC2034,SC2016

M_AGREED='Posted for the owner; agreed in session.'
M_SAID='Posted for the owner; said in session.'

# jq definitions. An entry is {kind: body|comment|review|review-comment, url, body, login, bot, created, edited};
# times are ISO 8601 in UTC, so they compare as strings.
OWNER_JQ='
  def m_agreed: "Posted for the owner; agreed in session.";
  def m_said: "Posted for the owner; said in session.";
  # The last line that is not blank and the one right before it (CR and trailing white space dropped).
  def last2: (. // "") | gsub("\r"; "") | split("\n") | map(sub("[ \t\u000b\f]+$"; "")) as $l
    | ([range(0; $l | length) | select($l[.] != "")] | last) as $i
    | if $i == null then ["", ""] elif $i == 0 then ["", $l[0]] else [$l[$i - 1], $l[$i]] end;
  # The question a post for the owner answers, or null when the entry is no such post.
  def answers($owner): . as $e | (.body | last2) as $t
    | if $e.login == $owner and $e.edited == null and ($t[1] == m_agreed or $t[1] == m_said)
         and ($t[0] | test("^Answers: https://github\\.com/[^ \t\u000b\f]+$"))
      then ($t[0] | ltrimstr("Answers: ")) else null end;
  def first_line: (.body // "") | split("\n")[0] // "" | sub("\r$"; "");
  def is_question($owner): .login == $owner and (first_line | test("^Question for the owner( \\(intake\\))?:"));
  def is_switchover: first_line | test("^Question for the owner \\(intake\\): *triage switch-over"; "i");
  def is_triage: (first_line | test("^Question for the owner \\(intake\\): *triage\\b"; "i")) and (is_switchover | not);
  # The questions among an item'"'"'s entries, each with `answered` (the last answering post, or null), `agreed` (one of them is an agreement) and `open`.
  # $events: [{type: labeled|reopened, label, login, at}].
  def questions($owner; $events): . as $all
    | [ .[] | select(is_question($owner)) | . as $q
        | ([ $all[] | select(.created >= $q.created and (answers($owner) | . != null and ascii_downcase == ($q.url | ascii_downcase)))
             | select($q.edited == null or $q.edited <= .created) ]) as $posts | ($posts | last) as $post
        | ($q | is_triage) as $tr
        | ($tr and any($events[]; .at >= $q.created
             and ((.type == "labeled" and (.label | ascii_downcase) == "triaged") or (.type == "reopened" and .login == $owner)))) as $done
        | $q + {answered: $post, agreed: any($posts[]; .body | last2[1] == m_agreed), open: ($post == null and ($done | not)), switchover: ($q | is_switchover)} ];
'

# is_owner_post BODY AUTHOR OWNER LAST_EDITED_AT ("null" for never): true for a post for the owner.
is_owner_post() {
  # The body goes through a file: a long one doesn't fit in an argument.
  jq -ne --rawfile b <(printf '%s' "$1") --arg a "$2" --arg o "$3" --arg e "$4" \
    "$OWNER_JQ"' {body: $b, login: $a, edited: (if $e == "null" then null else $e end)} | answers($o) != null' >/dev/null
}

# status.jq — the rows, what waits on the owner, and the message of bin/pr-status. OWNER_JQ comes before this text.
# Input: the facts bin/pr-status gathered (its comment "The facts" lists them). Output: {out, record, json}.

def epoch: fromdateiso8601;
def ago($now): ($now - epoch) as $s
  | if $s < 3600 then "\([$s / 60 | floor, 0] | max) min ago" elif $s < 172800 then "\($s / 3600 | floor) h ago" else "\($s / 86400 | floor) days ago" end;
def clock($now): (. | epoch) as $t
  | if ($t | strftime("%F")) == ($now | strftime("%F")) then ($t | strftime("%H:%M")) else ($t | strftime("%Y-%m-%d %H:%M")) end;
def safe_name: gsub("[^A-Za-z0-9._-]"; "?");
def safe_login: (. // "ghost") | gsub("[^A-Za-z0-9\\[\\]-]"; "?");
# A name from the repo's settings (an issue type, a field's value).
def plain: if . == null then null else tostring | gsub("[^A-Za-z0-9 ._-]"; "?") | .[:40] end;
def lc: ascii_downcase;

. as $F | $F.owner as $owner | $F.now as $now | ($F.now | todate) as $nowz
# One key for an issue or PR, whichever of its two URLs names it.
| def key: lc | sub("/(issues|pull)/(?<n>[0-9]+)$"; "/n/\(.n)");
  ($F.items | map({key: (.url | key), value: .}) | from_entries) as $items
| def item($u): if $u == null then null else $items[$u | key] end;
  # A session's item and every PR of its branches, as keys.
  def its: [([.item, .pr] + (.prs // []))[] | select(. != null) | key];
  # When an item counts as closed since, or null while its questions count. An open one never is. A merged or closed PR goes
  # by the issues it implements, $by (those of its sessions) and the ones it closes; with none known, its questions count.
  def closed_at($it; $by):
    if $it.state == "OPEN" then null
    elif $it.is_pr | not then ($it.closed // "")
    else ([$by[] | select(.is_pr != true)] + $it.closing) as $issues
      | if ($issues | length) == 0 or any($issues[]; .state == "OPEN") then null else ([$issues[].closed // ""] | max) end end;
  # An author's own posts: under the owner's account, or by the App of the author identity.
  def by_an_author: .login == $owner or .by_author == true;
  def entries_of($it): [{kind: "body", url: $it.url, body: $it.body, login: $it.login, bot: $it.bot, by_author: $it.by_author, created: $it.created, edited: $it.edited}] + $it.entries;
  def open_questions($it; $by):
    if ($F.tracker // "") != "" and ($it.url | lc) == ($F.tracker | lc) then
      [$it.entries | questions($owner; $it.events)[] | select(.open)]
    else [entries_of($it) | questions($owner; $it.events)[] | select(.open)] end
    | closed_at($it; $by) as $c
    | map(select($c == null or .switchover or .created > $c));

  # --- the sessions -------------------------------------------------------------------------------------------------
  def checks($pr):
    [$pr.checks[] | select(.name != $F.gate)] | group_by([.workflow, .name]) | map(max_by(.at // "9999")) as $c
    | {failed: any($c[]; .state | IN("FAILURE", "ERROR", "TIMED_OUT", "STARTUP_FAILURE")),
       running: any($c[]; .state | IN("SUCCESS", "NEUTRAL", "SKIPPED", "STALE", "CANCELLED", "FAILURE", "ERROR", "TIMED_OUT", "STARTUP_FAILURE") | not),
       cancelled: any($c[]; .state == "CANCELLED")};
  # The hand-over that covers the PR's head: its time, or null. A `not ready:` of the maintainer side takes back every
  # hand-over before it, also that of the head the PR was opened with.
  def handed_over($pr):
    if $pr.draft then null else
      ([$pr.entries[] | select(.kind == "comment" and by_an_author) | . + {sha: (first_line | capture("^head `(?<s>[0-9a-f]{7,40})` ready").s // null)}
        | select(.sha != null)] | sort_by(.created) | last) as $h
      | (if $h == null then (if $pr.last_commit <= $pr.created then $pr.created else null end)
         elif ($pr.head | startswith($h.sha) | not) then null
         else $h.created end) as $at
      | if $at != null and any($pr.entries[]; .login == $owner and .created > $at and (first_line | test("^not ready:"))) then null else $at end
    end;
  # The maintainer's newest result since the hand-over: "not clean" of any head, since the author has to answer it, or
  # "clean" of this one.
  def review_result($pr; $since):
    [$pr.entries[] | select(.kind == "review" and .login == $owner and .created >= $since)
     | . + (first_line | capture("^\\**Review [0-9]+ \\(maintainer side\\) at `(?<sha>[0-9a-f]{7,40})`: \\**(?<r>not clean|clean)\\b") // {})
     | select(.r == "not clean" or (.r == "clean" and (.sha as $s | $pr.head | startswith($s))))] | sort_by(.created) | last | .r // null;

  def session_row($s; $needs):
    item($s.item) as $it | item($s.pr) as $pr | $s.start as $start
    | ($s.unread or $it == null or ($s.pr != null and $pr == null)) as $unread
    | if $unread then {finished: false, stage: ($s.stop | if . == "analysis" or . == "spec" then . else "implementation" end), next: null, unread: true}
      else
        ($it.state != "OPEN") as $closed
        | [entries_of($it) | questions($owner; $it.events)[]] as $q
        | (any($q[]; .answered != null and (.created >= $start or $s.continue) and (first_line | test("^Question for the owner: *proposed agreement"))
              and .agreed)) as $agreed
        | (if $pr != null and ($pr.state == "OPEN" or ($pr.state == "MERGED" and $closed)) then "pull request"
           elif $s.stop == "analysis" or $s.stop == "spec" then $s.stop
           elif $s.stop == "spec-implementation" and ($agreed | not) then "spec"
           else "implementation" end) as $stage
        | (if $closed then true
           elif $s.stop == "analysis" then any($q[]; .created >= $start and (first_line | test("^Question for the owner: *proposed analysis")))
           elif $s.stop == "spec" then any($q[]; .created >= $start and (first_line | test("^Question for the owner: *proposed agreement")))
           else ($pr != null and $pr.state == "MERGED" and $pr.merged >= $start
             and (any($it.entries[]; by_an_author and first_line == "Author status" and .created > $pr.merged) | not)) end) as $finished
        | {finished: $finished, stage: $stage, unread: false, closed: $closed, merged: ($pr != null and $pr.state == "MERGED")}
          + (if $pr == null or $pr.state != "OPEN" then {next: "author"}
             else handed_over($pr) as $h | checks($pr) as $c
               | if $h == null or ($pr.merge | IN("DIRTY", "BEHIND")) or $c.failed then {next: "author"}
                 else review_result($pr; $h) as $r
                   | if $r == "not clean" then {next: "author"}
                     elif $r == "clean" and $c.running then {next: "CI"}
                     elif $r == "clean" and $c.cancelled then {next: "CI", cancelled: true}
                     else {next: "intake"} end
                 end
             end)
      end
    | . as $g
    | ([$needs[] | select((.window != null and .window == $s.window)
         or (.window == null and .item != null and ((.item | key) as $k | any($s | its[]; . == $k))))]) as $mine
    | ([$mine[] | select(.kind == "question")] | length > 0) as $asked
    | (if $s.gone then (if $g.unread then ["⚠️", "couldn't be read"] else ["⚠️", "closed before its work was finished"] end)
       elif any($mine[]; .kind == "dialog") then ["🔴", "waits for you at a prompt in its window"]
       elif any($mine[]; .kind == "push") then ["🔴", "waits for you to unlock the SSH agent"]
       elif $asked then ["🔴", "waits for your answer"]
       elif any($mine[]; .kind == "labelled") then ["🔴", "waits for you, no marked question"]
       elif $g.unread or ($s.session == "unknown" and ($F.manual | not)) then ["⚠️", "couldn't be read"]
       elif $g.finished and $s.session == "ended" then ["🟢", "finished, its window is still open"]
       elif $s.session == "ended" then ["⚠️", "ended before its work was finished"]
       elif $g.closed then [(if $s.session == "working" then "🔵" else "🟡" end), (if $g.merged then "merged" else "item closed" end) + ", the session is closing"]
       elif $s.session == "working" then ["🔵", "working"]
       elif $g.next == "intake" then ["🟡", "waits for the intake"]
       elif $g.next == "CI" then ["🟡", "waits for CI" + (if $g.cancelled then ", a check was cancelled" else "" end)]
       elif $F.manual then ["🟡", "its own step is next"]
       else ["🟡", "at its prompt, its own step is next"] end) as [$mark, $words]
    | (if $s.gone or $s.session == "working" or $s.unpushed == null or $s.unpushed == "0" then ""
       elif $s.unpushed == "none" then ", branch not pushed" else ", \($s.unpushed) commit\(if $s.unpushed == "1" then "" else "s" end) not pushed" end) as $push
    | {window: ($s.window | safe_name), mark: $mark, item: ($s.pr // $s.item), state: "\($g.stage): \($words)\($push)",
       unread: $g.unread, stage: $g.stage, next: (if $mark == "🔴" then "owner" else $g.next end), session: $s.session, finished: $g.finished, src: $s};

  # --- what waits on the owner --------------------------------------------------------------------------------------
  # The issues each PR of a session's branches implements: every one of them, not only the session's current PR.
  (reduce ($F.sessions[] | .item as $i | select($i != null) | ([.pr] + (.prs // []))[] | select(. != null) | {k: key, i: $i}) as $x ({}; .[$x.k] += [$x.i])) as $by
  | ($F.sessions | map(select(.gone | not) | its[])) as $live
  | [ ($F.sessions[] | select(.gone | not) | . as $s
        | (select(.session == "dialog") | {kind: "dialog", key: "dialog:\($s.window)", window: $s.window, screen: $s.screen}),
          (select(.push and .session != "working") | {kind: "push", key: "push:\($s.window)", window: $s.window})),
      ($F.intakes[] | select(.session == "dialog") | {kind: "dialog", key: "dialog:\(.window)", window, screen}),
      (if $F.opt.now == "step" then {kind: "session-step", key: "step"} else empty end) ] as $steps
  | [ $items[] | . as $it | [($by[.url | key] // [] | unique)[] | item(.) | select(. != null)] as $b
      | (open_questions($it; $b)) as $oq
      | ($oq[] | {kind: "question", key: .url, url, item: $it.url, at: .created, edited}),
        (select($it.labels | any(lc == "needs-owner")) | select(($oq | length) == 0 and closed_at($it; $b) == null)
          | {kind: "labelled", key: $it.url, url: $it.url, item: $it.url, at: $it.created}) ] as $asks
  | [ $F.advisories[] | . as $adv | .entries | questions($owner; [])[] | select(.open) | {kind: "question", key: .url, url, item: $adv.url, at: .created, edited} ] as $advq
  | (($asks + $advq) | unique_by(.key)
      | map(. + {rank: (if (.item | key) as $u | $live | index($u) then 0 else 1 end)}) | sort_by([.rank, .at])) as $qs
  | ($steps + $qs) as $needs0
  | (($F.prev // {}) | if $F.opt.redo then (.before // {}) else . end) as $P
  # A --now that names nothing open leaves the earlier pick as it is.
  | (if $F.opt.now != null and any($needs0[]; .key | lc == ($F.opt.now | lc)) then $F.opt.now else $P.now end) as $pick
  | ([$needs0[] | select(.key | lc == ($pick // "" | lc))] | first) as $picked
  | (if $picked == null then $needs0 else [$picked] + [$needs0[] | select(.key != $picked.key)] end) as $needs
  | (if $F.opt.now != null and (any($needs0[]; .key | lc == ($F.opt.now | lc)) | not) then ["--now \($F.opt.now | gsub("[^A-Za-z0-9:/._#-]"; "?"))"] else [] end) as $badpick

  # --- the table ----------------------------------------------------------------------------------------------------
  | [$F.sessions[] | session_row(.; $needs)] as $every | [$every[] | select(($F.manual and .finished) | not)] as $all
  # The record holds more than the table: a row that isn't shown, and what this run couldn't see, count again next time.
  | ([$every[] | select($F.manual and .finished) | .src | select(.wid != null)] + $F.kept.sessions) as $unseen
  | ([$all[] | select(.src.gone | not) | .src.item // "" | key]) as $openitems
  | def leaves: if .src.gone | not then null elif .finished then "its work is finished" elif .src.item == null then "it is closed, and its item was never known"
        elif (.src.item | key) as $i | $openitems | index($i) != null then "another session has its item" else null end;
    [$all[] | leaves as $why | select($why != null) | {window, why: $why, unknown: ((.finished | not) and .src.item == null)}] as $left
  | ([$all[] | select(.src.gone | not)] + [$all[] | select(.src.gone and leaves == null)]) as $authors
  | [if ($F.intakes | length) == 0 then {mark: "⚠️", state: "not running", window: "intake", none: true}
       else $F.intakes[] | {window: (.window | safe_name), session} + (.session
         | if . == "dialog" then {mark: "🔴", state: "waits for you at a prompt in its window"} elif . == "working" then {mark: "🔵", state: "working"}
           elif . == "ended" then {mark: "⚠️", state: "ended"} elif . == "at prompt" then {mark: "🟡", state: "idle, watching"}
           else {mark: (if $F.manual then "🟡" else "⚠️" end), state: "couldn't be read"} end) end | . + {item: null}] as $ins
  | ($authors + $ins) as $rows
  | ($P.rows // null) as $old
  | [$rows[] | . as $r | . + {changed: ($old != null and ([$old[] | select(.window == $r.window and .item == $r.item and .state == $r.state and .mark == $r.mark)] | length == 0))}] as $rows
  | ($old != null and all($rows[]; .changed | not) and ($rows | length) == ($old | length)) as $same_table

  # --- what else is listed ------------------------------------------------------------------------------------------
  | [$F.applied[] | {url, type: (.type | plain), priority: (.priority | plain), size: (.size | plain)}] as $triage
  | [$F.decided[] as $u | item($u) as $it | select($it != null)
      | {url: $it.url, decisions: [ ([$it] + [$it.prs[] | item(.) | select(. != null)])[] | .entries[]
          | select((.login == $owner and (first_line | startswith("Decision within the agreement")))
              or (.by_author == true and (first_line | startswith("Decision within the agreement (author,")))) | .url ] | unique}] as $decided
  | ([$F.failed[] | {what, why, needs: (.needs // false)}] + [$badpick[] | {what: ., why: "nothing open has that URL", needs: false}]
      + [$rows[] | select(.session == "unknown" and ($F.manual | not) and (.src.gone // false | not)) | "window \(.window)" as $w
          | select(any($F.failed[]; .what == $w and (.why | startswith("several panes") or startswith("its start folder"))) | not) | {what: $w, why: "its screen shows nothing this script knows, or it has no start folder", needs: true}]
      + [$left[] | select(.unknown) | {what: "window \(.window)", why: "it closed, and what waited there was never known", needs: true}]
      | unique_by([.what, .why])) as $failed
  # The one rule for "nothing": every failed read hides something, unless only a list to check hangs on it, and so does
  # every row that couldn't be read, also when no read of it reported a failure.
  | ($failed + [$rows[] | select(.unread == true and (any($failed[]; .needs) | not)) | {what: "window \(.window)", why: "its item or its pull request couldn't be read", needs: true}]) as $failed
  | any($failed[]; .needs) as $hidden

  # --- full, or one line --------------------------------------------------------------------------------------------
  | {rows: [$rows[] | {window, item, state, mark}], needs: [$needs[] | [.key, .edited // .screen]], triage: $triage, decided: $decided, failed: [$failed[] | [.what, .why]]} as $sig
  | ($F.opt.full or $F.opt.version != null or $F.opt.redo) as $forced
  | ($F.opt.explain or $forced) as $explain
  | def news($e; $since): item($e.item) as $it
      | (if $it != null then $it.entries else ([$F.advisories[] | select(.url == $e.item) | .entries[]]) end)
      | [.[] | select((.bot | not) or .by_author == true) | select(.url != $e.key) | select(.kind != "review" or (.body | test("\\S")))
          | select(.created > $since or (.edited != null and .edited > $since))
          | {url, login: (.login | safe_login), what: (if .created > $since then "new" else "edited" end), at: (if .created > $since then .created else .edited end)}];
    ($needs[0]) as $top
  | (if $top == null or $top.at == null then null else ($P.explained // {})[$top.key] end) as $told
  | (if $top == null or $top.at == null then [] else news($top; $told // $top.at) end) as $news
  | ($top != null and ($explain or $top.at == null or $told == null or ($top.edited != null and $top.edited > $told) or ($news | length) > 0)) as $explained_now
  # A prompt or a refused push that was shown before is no news; a step the session guides through is always shown.
  | (if $top != null and $top.at == null then ($explain or $top.kind == "session-step") else $explained_now end) as $must
  | (($P.sig // null) == $sig and ($must | not) and ($forced | not) and $F.opt.record) as $quiet

  # --- the text -----------------------------------------------------------------------------------------------------
  | ($needs | length) as $n
  | (if $n == 0 then (if $hidden then "⚠️ Needs you: unknown" else "✅ Needs you: nothing" end)
     else "👉 Needs you: one \(if $top.at == null then "step" else "decision" end) (1 of \($n)\(if $hidden then ", more may be hidden" else "" end))" end) as $head
  | def where($e): if $e.kind == "dialog" then "window \($e.window | safe_name): a prompt waits for you there"
        elif $e.kind == "push" then "window \($e.window | safe_name): its push was refused, unlock the SSH agent"
        elif $e.kind == "session-step" then "a step this session guides you through"
        elif $e.kind == "labelled" then "\($e.url) (labelled `needs-owner`, no marked question)"
        else "\($e.url) (asked \($e.at | ago($now)))" end;
    (if $top == null then []
     elif $top.at == null then ["", "<<the step, in full>>"] + (if $top.kind == "session-step" then [] else ["In \(where($top))"] end)
     elif $explained_now then ["", "<<the question, as one full sentence in bold>>", $top.url,
         "<<what the item is about and why it matters, for someone who hasn't opened it>>", "<<the options, each with its catch>>", "<<My recommendation: the choice and its reason>>"]
       + (if ($news | length) > 0 then ["", "New or edited since \(if $told == null then "the question was asked" else "it was last explained" end):"]
            + [$news[] | "- \(.url) (by \(.login), \(.what), \(.at | ago($now)))"] else [] end)
     else ["", "Still open: \($top.url) (asked \($top.at | ago($now)), explained at \($told | clock($now)) UTC)"] end) as $first
  | (if $n > 1 then ["", "Also waiting, in this order:"] + [$needs[1:][] | "- " + where(.)] else [] end) as $rest
  | (if $same_table and ($forced | not) and $F.opt.record then ["", "Sessions: unchanged since \($P.time | clock($now)) UTC (\([$rows[] | select((.src.gone // false) | not)] | length - ([$rows[] | select(.none)] | length)) open)."]
     else ["", "## Sessions (\($now | strftime("%H:%M")) UTC)", "", "| | Window | Item | State |", "|---|---|---|---|"]
       + [$rows[] | "| \(.mark) | \(.window)\(if .changed then " *" else "" end) | \(.item // "–") | \(.state) |"]
       + ["", "🔵 working · 🟡 waiting, not on you · 🔴 waiting on you · 🟢 finished · ⚠️ problem · * changed"] end
     + (if $F.opt.version != null then ["pr-workflow \($F.opt.version)"] else [] end)) as $table
  | ([$left[] | "- Left the table: \(.window) (\(.why))"]
     + (if ($F.others | length) > 0 then ["- Not part of this run, as far as the script can tell: \([$F.others[] | safe_name] | join(", "))"] else [] end)
     + [$triage[] | "- Triage applied, to check: \(.url) (\([.type // "no type", .priority // "no priority", .size | select(. != null)] | join(", ")))"]
     + [$decided[] | if (.decisions | length) == 0 then "- Decision applied, to check: \(.url) (no decision comment found)" else (.decisions[] | "- Decision applied, to check: \(.)") end]
     + [$failed[] | "- Couldn't read: \(.what) (\(.why))"]
     + ["<<a short bullet only the session knows, such as free author slots; or nothing>>"]) as $bullets
  | (if $quiet then ["Nothing new since \($P.time | clock($now)) UTC. \($head | sub("^[^A-Za-z]*"; ""))."]
     else ["<<what just happened: one or two sentences, the outcome first>>", "", "## \($head)"] + $first + $rest + $table + [""] + $bullets
       + (if $n > 0 then ["", "<<the question again, in bold, answerable in a word>>"] else [] end) end) as $lines
  | (($P.explained // {}) | with_entries(select(.key as $k | $hidden or ($needs | any(.key == $k))))) as $keep
  | {out: ($lines | join("\n")),
     json: {time: $nowz, needs: [$needs[] | {kind, url: (.url // null), window: (.window // null), item: (.item // null), asked: (.at // null)}], more_may_be_hidden: $hidden,
            sessions: [$rows[] | {window, item, mark, state, stage: (.stage // null), next: (.next // null), session: (.session // null), open: ((.src.gone // false) | not), changed}],
            left: [$left[] | {window, why}], others: [$F.others[] | safe_name], triage_applied: $triage, decision_applied: $decided, failed: $failed},
     record: ({v: 1, time: (if $quiet then $P.time else $nowz end), sig: $sig, rows: $sig.rows,
         intakes: ([$F.intakes[] | {window, wid}] + $F.kept.intakes),
         sessions: ([$rows[] | select(.src != null) | .src | {window, wid, item, stop, continue, start, repo, branches, pr, takeover}] + [$unseen[] | {window, wid, item, stop, continue, start, repo, branches, pr, takeover}]),
         now: (if $F.opt.now == "step" or ($picked == null and $hidden) then $P.now elif $picked != null then $picked.key else null end),
         explained: ($keep + (if $explained_now and $top.at != null then {($top.key): ($now - 1 | todate)} else {} end)),
         listed: {triage: [$triage[].url], decided: $decided}}
       | . + {before: (if $quiet then ($P.before // null) else ($P | if . == {} then null else del(.before) end) end)})}

# windows.jq: the one place that decides which session each tmux window is, and which session of the last message is closed.
# Input: {seen, manual, name, windows, sessions, intakes, old: {sessions, intakes}}.
# Output: {sessions, intakes, others, kept: {sessions, intakes}}.
# Each window comes with one kind: "self", "author" or "intake" (each has a row in .sessions or .intakes), "orchestrator",
# "foreign" (another profile's), "none" (no start folder) or "unclear" (its start folder can't be used).
#
# No session or intake of the last message gets lost. Each one is, the first that holds:
# - the same as one of this run's rows (mates);
# - kept for the next message, when this one is written without tmux, which knows its window's id;
# - "unknown", a failed read, while a window can still be its own: one with its id, whatever that window is called now, or
#   one with its name that nobody can tell the session of; and always when the windows couldn't all be read;
# - closed.
# A window's id tells more than its name. It holds the tmux server's process id too: a new server gives the same ids again.
. as $F | $F.windows as $w | $F.old as $old
| def listed: . as $id | ($F.seen | not) or any($w[]; .id == $id);
  def nameless: .kind == "none" or .kind == "unclear";
  def maybe($o): [$w[] | select(($o.wid != null and .id == $o.wid) or (nameless and .name == $o.window))];
  def an_intake: . == $F.name or (startswith($F.name + "-") and (.[($F.name | length) + 1:] | test("^[0-9]+$")));
  def one_id($o; $c): $o.wid != null and $o.wid == $c.wid;
  # With the same name, but not the same id: only when one of the ids isn't known, or the earlier window is gone.
  def one_name($o; $c): $o.window == $c.window and ($o.wid == null or $c.wid == null or ($o.wid | listed | not));
  # The entries of $olds that $c is. One without an id is only one of them.
  def mates($c; $olds; same): [$olds[] | select(same)] | if $c.wid == null then .[:1] else . end;
  def of_session($c): mates($c; $old.sessions; (one_id(.; $c) and .window == $c.window) or (one_name(.; $c) and .item == $c.item));
  def of_intake($c): mates($c; $old.intakes; one_id(.; $c) or one_name(.; $c));
  (if $F.manual then [{window: $F.name, session: "unknown"}] else $F.intakes end) as $intakes
| ($old.sessions - [$F.sessions[] | of_session(.)[]]) as $s_left | ($old.intakes - [$intakes[] | of_intake(.)[]]) as $i_left
| {sessions: (
     [$F.sessions[] | . as $s | of_session($s) as $m
       # An id stays with the session it was recorded for.
       | .wid = ((if any($old.sessions[]; one_id(.; $s) and .window != $s.window) then null else .wid end) // $m[0].wid)
       | .branches = (reduce (.branches[], ($m[] | select(.item == $s.item) | .branches[])) as $x ([]; if index($x) then . else . + [$x] end))]
     + (if $F.manual then [] else
         [$s_left[] | . as $o | . + {push: false, unpushed: null, unread: false}
           + (if $F.seen and (maybe($o) | length) == 0 then {gone: true, session: "gone"} else {gone: false, session: "unknown"} end)] end)),
   intakes: (
     [$intakes[] | . as $i | .wid = (.wid // of_intake($i)[0].wid)]
     + (if $F.manual then [] else
         ([$i_left[] | . as $o | maybe($o) as $m | select(($F.seen | not) or ($m | length) > 0)
             | {window, wid: (if .wid != null and (.wid | listed) then .wid else $m[0].id end), session: "unknown"}]
          + [$w[] | select(nameless and (.name | an_intake)) | {window: .name, wid: .id, session: "unknown"}]) | unique_by(.wid // .window) end)   # one row for each window
     | if length == 0 and ($F.seen | not) then [{window: $F.name, wid: null, session: "unknown"}] else . end),
   others: [$w[] | select(nameless and (.name | an_intake | not)) | .name],
   kept: (if $F.manual then {sessions: [$s_left[] | select(.wid != null)], intakes: [$i_left[] | select(.wid != null)]} else {sessions: [], intakes: []} end)}

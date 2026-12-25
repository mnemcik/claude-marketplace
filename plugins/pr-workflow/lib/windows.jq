# windows.jq: the one place that decides which session each tmux window is, and which session of the last message is closed.
# Input: {seen, manual, name, windows, sessions, intakes, old: {sessions, intakes}}. Output: {sessions, intakes, others}.
# Each window comes with one kind: "self", "author" or "intake" (each has a row in .sessions or .intakes), "orchestrator",
# "foreign" (another profile's), "none" (no start folder) or "unclear" (its start folder can't be used).
# A window's id tells more than its name. So a session of the last message is closed only when no window has its id,
# whatever that window is called now, and none that nobody can tell the session of has its name. In any other case it is
# "unknown", which is a failed read. The id holds the tmux server's process id too: a new server gives the same ids again.
. as $F | $F.windows as $w | $F.old as $old
| def nameless: .kind == "none" or .kind == "unclear";
  def maybe($o): [$w[] | select(($o.wid != null and .id == $o.wid) or (nameless and .name == $o.window))];
  def an_intake: . == $F.name or (startswith($F.name + "-") and (.[($F.name | length) + 1:] | test("^[0-9]+$")));
  def before($s): [$old.sessions[] | select(.window == $s.window and .item == $s.item)];
  {sessions: (
     [$F.sessions[] | . as $s | before($s) as $b
       # An id stays with the session it was recorded for.
       | .wid = ((if any($old.sessions[]; .wid != null and .wid == $s.wid and .window != $s.window) then null else .wid end) // $b[0].wid)
       | .branches = (reduce (.branches[], $b[].branches[]) as $x ([]; if index($x) then . else . + [$x] end))]
     + (if $F.manual then [] else
         [$old.sessions[] | . as $o | select(any($F.sessions[]; .window == $o.window and .item == $o.item) | not) | maybe($o) as $m
           # The same window with a corrected item has its row already.
           | select(any($m[]; .kind == "author" and .name == $o.window) | not)
           | . + {push: false, unpushed: null, unread: false}
             + (if $F.seen and ($m | length) == 0 then {gone: true, session: "gone"} else {gone: false, session: "unknown"} end)] end)),
   intakes: (
     [$F.intakes[] | . as $i | .wid = (.wid // [$old.intakes[] | select(.window == $i.window) | .wid][0])]
     + (if $F.manual or ($F.seen | not) then [] else
         ([$old.intakes[] | . as $o | select(any($F.intakes[]; .window == $o.window) | not) | maybe($o) as $m
            | select(($m | length) > 0 and (any($m[]; .kind == "intake") | not)) | {window, wid: (.wid // $m[0].id), session: "unknown"}]
          + [$w[] | select(nameless and (.name | an_intake)) | {window: .name, wid: .id, session: "unknown"}]) | unique_by(.window) end)),
   others: [$w[] | select(nameless and (.name | an_intake | not)) | .name]}

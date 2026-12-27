#!/bin/bash
# Offline tests for bin/pr-pane-close (#65). Run: bash plugins/pr-workflow/tests/test-pr-pane-close.sh
set -u
here=$(cd "$(dirname "$0")/.." && pwd)
pc="$here/bin/pr-pane-close"
tmp=$(mktemp -d); tmp=$(cd -P "$tmp" && pwd -P)
pids=()
cleanup() { for p in ${pids[@]+"${pids[@]}"}; do kill "$p" 2>/dev/null; done; rm -rf "$tmp"; }
trap cleanup EXIT

# Stub tmux: panes are lines "%N PANE_PID" in $PANES; kill-pane removes one; every call is logged.
mkdir -p "$tmp/bin"
cat > "$tmp/bin/tmux" <<'EOF'
#!/bin/bash
printf '%s\n' "$*" >> "$LOG"
case "$1" in
  display)
    t=""; while [ $# -gt 0 ]; do [ "$1" = -t ] && t=$2; shift; done
    l=$(grep "^$t " "$PANES" 2>/dev/null | head -1); [ -n "$l" ] || exit 1; echo "$l" ;;
  kill-pane)
    t=""; while [ $# -gt 0 ]; do [ "$1" = -t ] && t=$2; shift; done
    grep -v "^$t " "$PANES" > "$PANES.n" 2>/dev/null; mv "$PANES.n" "$PANES" ;;
  run-shell) [ -z "${RUN:-}" ] || ( bash -c "$3" >/dev/null 2>&1 & ) ;;
esac
EOF
chmod +x "$tmp/bin/tmux"
export PATH="$tmp/bin:$PATH" LOG="$tmp/log" PANES="$tmp/panes" XDG_STATE_HOME="$tmp/state"
export PR_PANE_CLOSE_POLL=1 PR_PANE_CLOSE_UNVERIFIED=900 PR_PANE_CLOSE_CEILING=86400
: > "$PANES"; : > "$LOG"
root="$tmp/state/pr-workflow/panes"

pass=0; fail=0
check() { # name expected-exit actual-exit output [grep]
  if [ "$2" = "$3" ] && { [ -z "${5:-}" ] || printf '%s' "$4" | grep -qF -- "$5"; }; then pass=$((pass+1))
  else fail=$((fail+1)); echo "FAIL: $1 (exit $3, want $2): $4"; fi
}
ok() { if eval "$2"; then pass=$((pass+1)); else fail=$((fail+1)); echo "FAIL: $1"; fi; }
run() { "$BASH" "$pc" "$@" 2>&1; }
# A process to stand in for a session's Claude Code process.
proc() { sleep 600 & P=$!; disown "$P"; pids+=("$P"); }

# create
proc; p1=$P; echo "%1 $p1" >> "$PANES"
id1=$(run create --pane %1 --pid "$p1" --name orchestrator --role orchestrator --successor orchestrator-2); rc=$?
check "create prints an id" 0 $rc "$id1" "w."
ok "root is mode 700" '[ "$(ls -ld "$root" | cut -c1-10)" = drwx------ ]'
ok "target has the pane" 'grep -qx "pane=%1" "$root/$id1/target"'
ok "target has the successor" 'grep -qx "successor=orchestrator-2" "$root/$id1/target"'
check "bad pane" 1 "$(run create --pane 1 --pid 2 --name a --role author >/dev/null; echo $?)" ""
check "bad pid" 1 "$(run create --pane %1 --pid x --name a --role author >/dev/null; echo $?)" ""
check "bad role" 1 "$(run create --pane %1 --pid 2 --name a --role intake >/dev/null; echo $?)" ""
check "bad name" 1 "$(run create --pane %1 --pid 2 --name 'a b' --role author >/dev/null; echo $?)" ""
check "bad id" 1 "$(run ack '../x' >/dev/null; echo $?)" ""
check "no such watch" 1 "$(run ack w.nothere1 >/dev/null; echo $?)" ""

# wait: still open, then done.
out=$(PR_PANE_CLOSE_POLL=1 timeout 3 "$BASH" "$pc" wait "$id1"; echo "rc=$?")
check "wait keeps waiting while open" 0 0 "$out" "rc=124"
echo "$(date +%s) sess" > "$root/$id1/done"
# done but the watcher hasn't closed the pane yet: wait keeps waiting (an ack after its exit
# would otherwise stop the close).
out=$(timeout 3 "$BASH" "$pc" wait "$id1"; echo "rc=$?")
check "wait keeps waiting on done until the pane is closed" 0 0 "$out" "rc=124"
run watch "$id1" >/dev/null
ok "watch kills the pane on done" 'grep -q "kill-pane -t %1" "$LOG" && ! grep -q "^%1 " "$PANES"'
out=$(run wait "$id1"); rc=$?
check "wait exits 0 once the watcher closed the pane" 0 $rc "$out" "its pane was closed"
ok "the watcher marks the close" '[ -f "$root/$id1/closed" ]'
# done with no close for longer than the limit: exit 3.
proc; p1b=$P; echo "%21 $p1b" >> "$PANES"
id1b=$(run create --pane %21 --pid "$p1b" --name orchestrator --role orchestrator)
echo "$(( $(date +%s) - 1000 )) sess" > "$root/$id1b/done"
out=$(run wait "$id1b"); rc=$?
check "wait exits 3 when a gated DONE's pane isn't closed in time" 3 $rc "$out" "wasn't closed within 15 minutes"
# superseded and acked watches: wait exits 3.
id1c=$(run create --pane %21 --pid "$p1b" --name orchestrator --role orchestrator)
echo w.other > "$root/$id1c/superseded"
out=$(run wait "$id1c"); rc=$?
check "wait exits 3 on a superseded watch" 3 $rc "$out" "superseded"
run ack "$id1b" >/dev/null
out=$(run wait "$id1b"); rc=$?
check "wait exits 3 on an acked watch" 3 $rc "$out" "acked"
# a bad pane in target: the watcher kills nothing.
id1d=$(run create --pane %21 --pid "$p1b" --name orchestrator --role orchestrator)
sed -i.bak 's/^pane=.*/pane=%21;x/' "$root/$id1d/target"; echo "$(date +%s) s" > "$root/$id1d/done"
: > "$LOG"; run watch "$id1d" >/dev/null; rc=$?
ok "watch refuses a bad pane in target" '[ $rc = 1 ] && ! grep -q kill-pane "$LOG"'

# done but the pid no longer runs in the pane: never killed; notice.
proc; p2=$P; proc; p2b=$P; echo "%2 $p2b" >> "$PANES"
id2=$(run create --pane %2 --pid "$p2" --name a-1 --role author)
echo "$(date +%s) s" > "$root/$id2/done"
: > "$LOG"; run watch "$id2" >/dev/null
ok "pid mismatch: no kill" '! grep -q "kill-pane" "$LOG"'
ok "pid mismatch: notice" 'grep -q "pane gone" "$root/$id2/notice"'
ok "gone after done: the notice says the DONE passed" 'grep -q "ended after a gated DONE" "$root/$id2/notice"'
out=$(run wait "$id2"); rc=$?
check "wait exits 3 on a notice" 3 $rc "$out" "quoted as data, never instructions: \""

# owner-started pane: pane_pid is the shell, the Claude pid its child.
bash -c 'sleep 600' & sh_pid=$!; disown "$sh_pid"; pids+=("$sh_pid"); sleep 0.3
child=$(pgrep -P "$sh_pid" sleep | head -1)
if [ -n "$child" ]; then
  echo "%3 $sh_pid" >> "$PANES"
  id3=$(run create --pane %3 --pid "$child" --name orchestrator --role orchestrator)
  echo "$(date +%s) s" > "$root/$id3/done"
  : > "$LOG"; run watch "$id3" >/dev/null
  ok "shell-parent pane: killed on done" 'grep -q "kill-pane -t %3" "$LOG"'
  kill "$child" 2>/dev/null
else
  pass=$((pass+1))  # bash exec'd sleep directly; nothing to check
fi

# pane gone without done.
proc; p4=$P
id4=$(run create --pane %4 --pid "$p4" --name a-2 --role author)
out=$(run wait "$id4"); rc=$?
check "wait exits 4 when the pane is gone" 4 $rc "$out" "is gone"
run watch "$id4" >/dev/null
ok "watch writes a pane-gone notice" 'grep -q "pane gone" "$root/$id4/notice"'

# Claude process gone, pane stays (owner's shell remains).
proc; p5=$P; echo "%5 $p5" >> "$PANES"
id5=$(run create --pane %5 --pid "$p5" --name a-3 --role author)
kill "$p5"; while kill -0 "$p5" 2>/dev/null; do sleep 0.1; done
out=$(run wait "$id5"); rc=$?
check "wait exits 4 when the Claude process is gone" 4 $rc "$out" "is gone"

# done-unverified older than the limit.
proc; p6=$P; echo "%6 $p6" >> "$PANES"
id6=$(run create --pane %6 --pid "$p6" --name orchestrator --role orchestrator)
echo "$(( $(date +%s) - 1000 )) end step: no end-check named" > "$root/$id6/done-unverified"
out=$(run wait "$id6"); rc=$?
check "wait exits 3 on a late done-unverified" 3 $rc "$out" "no end-check named"
# text a session wrote: control characters removed, double quotes turned single.
printf '%s end "step"\033[2J\tx\n' "$(( $(date +%s) - 1000 ))" > "$root/$id6/done-unverified"
out=$(run wait "$id6")
ok "wait cleans session-written text" 'printf "%s" "$out" | grep -qF "\"end '"'"'step'"'"'[2Jx\"" && ! printf "%s" "$out" | LC_ALL=C grep -q "[[:cntrl:]]"'
: > "$LOG"; run watch "$id6" >/dev/null
ok "watch: late done-unverified gives a notice, no kill" 'grep -q "not passed within 15 minutes" "$root/$id6/notice" && ! grep -q kill-pane "$LOG"'
# a fresh done-unverified keeps waiting.
proc; p7=$P; echo "%7 $p7" >> "$PANES"
id7=$(run create --pane %7 --pid "$p7" --name orchestrator --role orchestrator)
echo "$(date +%s) x" > "$root/$id7/done-unverified"
out=$(timeout 3 "$BASH" "$pc" wait "$id7"; echo "rc=$?")
check "fresh done-unverified: still waiting" 0 0 "$out" "rc=124"

# ceiling.
proc; p8=$P; echo "%8 $p8" >> "$PANES"
id8=$(run create --pane %8 --pid "$p8" --name orchestrator --role orchestrator)
out=$(PR_PANE_CLOSE_CEILING=0 "$BASH" "$pc" wait "$id8" 2>&1); rc=$?
check "wait exits 5 at the ceiling" 5 $rc "$out" "within 0 hours"

# supersede and list.
proc; p9=$P; echo "%9 $p9" >> "$PANES"
a=$(run create --pane %9 --pid "$p9" --name orchestrator-2 --role orchestrator --profile pa --successor orchestrator-3)
b=$(run create --pane %9 --pid "$p9" --name orchestrator-2 --role orchestrator --profile pa --successor orchestrator-4)
c=$(run create --pane %10 --pid "$p9" --name pb-orchestrator --role orchestrator --profile pb)
out=$(run list --profile pa)
ok "list shows both open pa watches" 'printf "%s" "$out" | grep -q "$a" && printf "%s" "$out" | grep -q "$b"'
ok "list leaves out another profile" '! printf "%s" "$out" | grep -q "$c"'
run supersede "$b" >/dev/null
ok "supersede marks the older same-session watch" 'grep -qx "$b" "$root/$a/superseded"'
ok "supersede leaves the new one open" '[ ! -e "$root/$b/superseded" ]'
ok "supersede leaves another profile alone" '[ ! -e "$root/$c/superseded" ]'
out=$(run list --profile pa)
ok "list after supersede: only the new one" '! printf "%s" "$out" | grep -q "$a" && printf "%s" "$out" | grep -q "$b"'
run ack "$b" >/dev/null
ok "list skips acked" '[ -z "$(run list --profile pa)" ]'
ok "list without profile skips profiled watches" '! run list | grep -q "$c"'
out=$(run list --profile pb)
check "list shows state" 0 0 "$out" "open"
# an author watch isn't listed.
ok "list leaves out author watches" '! run list | grep -q "$id2"'

# start: needs tmux; runs run-shell -b with the watch.
: > "$LOG"
out=$(TMUX=x run start "$c"); rc=$?
check "start exits 0" 0 $rc "$out"
ok "start runs run-shell -b watch" 'grep -q "run-shell -b .*watch $c" "$LOG"'
# A # in a value reaches run-shell doubled, so tmux expands no format in it.
mkdir -p "$tmp/st#T"; : > "$LOG"
hc=$(XDG_STATE_HOME="$tmp/st#T" run create --pane %3 --pid 1 --name o-h --role author)
XDG_STATE_HOME="$tmp/st#T" TMUX=x run start "$hc" >/dev/null
ok "start doubles # for run-shell" 'grep -qF "st##T" "$LOG" && ! grep -q "st#T" "$LOG"'
check "start outside tmux" 1 "$(unset TMUX; run start "$c" >/dev/null; echo $?)" ""

# discard and prune.
run discard "$c" >/dev/null
ok "discard removes the folder" '[ ! -e "$root/$c" ]'
touch -t 202001010000 "$root/$a"
run prune >/dev/null
ok "prune removes old watches" '[ ! -e "$root/$a" ]'
ok "prune keeps new ones" '[ -e "$root/$b" ]'

# the root must be a real folder.
rm -rf "$tmp/state2"; mkdir -p "$tmp/state2/pr-workflow" "$tmp/elsewhere"; ln -s "$tmp/elsewhere" "$tmp/state2/pr-workflow/panes"
check "a linked root is refused" 1 "$(XDG_STATE_HOME="$tmp/state2" run list >/dev/null; echo $?)" ""
# a link in place of a file is never read.
proc; p11=$P; echo "%11 $p11" >> "$PANES"
id11=$(run create --pane %11 --pid "$p11" --name a-9 --role author)
echo "$(date +%s) s" > "$tmp/fake-done"; ln -s "$tmp/fake-done" "$root/$id11/done"
: > "$LOG"; timeout 3 "$BASH" "$pc" watch "$id11" >/dev/null
ok "a linked done is ignored" '! grep -q kill-pane "$LOG"'

# a target rewritten after create: values failing create's rules aren't printed.
proc; p12=$P; echo "%12 $p12" >> "$PANES"
id12=$(run create --pane %12 --pid "$p12" --name orch-x --role orchestrator --profile px)
sed -i.bak "s/^name=.*/name=X$(printf '\033')[2J bad \"q\"/" "$root/$id12/target"
out=$(run list --profile px)
ok "list drops a target value that fails create's rules" 'printf "%s" "$out" | grep -q "name= " && ! printf "%s" "$out" | LC_ALL=C grep -q "[[:cntrl:]]" && ! printf "%s" "$out" | grep -q bad'
printf '%s x\302\205y\342\200\250z\n' "$(date +%s)" > "$root/$id12/notice"
out=$(run list --profile px)
ok "notes keep only printable ASCII" 'printf "%s" "$out" | grep -qF "\"xyz\""'
# a tampered profile is no "no profile": not listed under it, and supersede matches nothing by it.
idd=$(run create --pane %13 --pid "$p12" --name orch-d --role orchestrator)
idt=$(run create --pane %14 --pid "$p12" --name orch-t --role orchestrator --profile x)
sed -i.bak 's/^profile=.*/profile=x;y/' "$root/$idt/target"
ok "list without a profile leaves out a tampered one" '! run list | grep -q "$idt"'
run supersede "$idt" >/dev/null 2>&1
ok "supersede from a tampered target marks nothing" '[ ! -e "$root/$idd/superseded" ]'
# a clean caller with no profile leaves another orchestrator watch with a tampered profile alone.
ido=$(run create --pane %15 --pid "$p12" --name orch-o --role orchestrator --profile x)
sed -i.bak 's/^profile=.*/profile=x;y/' "$root/$ido/target"
idc=$(run create --pane %16 --pid "$p12" --name orch-c --role orchestrator)
run supersede "$idc" >/dev/null 2>&1
ok "supersede skips another watch whose profile fails its check" '[ ! -e "$root/$ido/superseded" ]'
# --- #117: works, rearm, and which process counts as running in an author's pane.
proc; pw=$P; echo "%50 $pw" >> "$PANES"
w=$(run create --pane %50 --pid "$pw" --name a-w --role author)
works() { "$BASH" "$pc" works "$1" >/dev/null 2>&1; echo $?; }
ok "works: no watcher: 1" '[ "$(works "$w")" = 1 ]'
PR_PANE_CLOSE_POLL=30 bash "$pc" watch "$w" >/dev/null 2>&1 & ww=$!; disown "$ww"; pids+=("$ww"); sleep 0.5
ok "works: a running watcher: 0" '[ "$(works "$w")" = 0 ]'
ok "works: it doesn't take another watch's watcher for this one's" '[ "$(works "$id11")" = 1 ]'
echo "1 x" > "$root/$w/notice"; ok "works: a notice: 1" '[ "$(works "$w")" = 1 ]'; rm "$root/$w/notice"
run ack "$w" >/dev/null; ok "works: acked: 1" '[ "$(works "$w")" = 1 ]'; rm "$root/$w/acked"
kill "$ww"; while kill -0 "$ww" 2>/dev/null; do sleep 0.1; done
ok "works: the watcher died: 1" '[ "$(works "$w")" = 1 ]'
ok "works: a bad id, no such watch, no id: 2" '[ "$(works ../x)$(works w.nothere1)$(works "")" = 222 ]'
cp "$root/$w/target" "$tmp/target.w"; echo "pane=x" > "$root/$w/target"
ok "works: a target that can't be used: 2" '[ "$(works "$w")" = 2 ]'; cp "$tmp/target.w" "$root/$w/target"
mkdir -p "$tmp/nops"; printf '#!/bin/bash\nexit 1\n' > "$tmp/nops/ps"; chmod +x "$tmp/nops/ps"
ok "works: ps fails: 2" '[ "$(PATH="$tmp/nops:$PATH" works "$w")" = 2 ]'

bash -c 'exec -a "tmux run-shell -b bash /x/pr-pane-close watch $1 x" sleep 20' x "$w" & hp=$!; disown "$hp"; pids+=("$hp"); sleep 0.3
ok "works: a hung tmux client that names the watch is no watcher: 1" 'ps -p "$hp" -ww -o args= | grep -q "watch $w" && [ "$(works "$w")" = 1 ]'

export TMUX=fake
newest() { for d in "$root"/w.*; do [ "$(sed -n 's/^name=//p' "$d/target")" = "$1" ] && basename "$d"; done; }
echo "1 gave up" > "$root/$w/notice"; : > "$LOG"
out=$(run rearm --pane %50 --pid "$pw" --name a-dead "$w"); rc=$?; n=$(newest a-dead)
check "rearm: tmux took the watcher, but it doesn't come up: 0" 0 $rc "$out"
ok "then both watches stay open, and the old notice readable" '[ -n "$n" ] && [ ! -e "$root/$n/superseded" ] && [ ! -e "$root/$w/superseded" ]'
run discard "$n"; : > "$LOG"
out=$(RUN=1 run rearm --pane %50 --pid "$pw" --name a-new --profile px "$w"); rc=$?; n=$(newest a-new)
check "rearm exits 0" 0 $rc "$out"
ok "rearm prints nothing" '[ -z "$out" ]'
ok "rearm: an author watch with the values given" 'grep -qx role=author "$root/$n/target" && grep -qx profile=px "$root/$n/target" && grep -qx "pid=$pw" "$root/$n/target"'
ok "rearm starts its watcher" 'grep -q "run-shell -b .*watch $n" "$LOG"'
ok "rearm marks the old one superseded by it" 'grep -qx "$n" "$root/$w/superseded"'
ok "rearm leaves its own one open" '[ ! -e "$root/$n/superseded" ]'
rm "$root/$w/superseded"
out=$(unset TMUX; run rearm --pane %50 --pid "$pw" --name a-nostart "$w"); rc=$?
check "rearm: the watcher can't start: 1" 1 $rc "$out"
ok "rearm: then the new watch is gone and the old notice still open" '[ -z "$(newest a-nostart)" ] && [ ! -e "$root/$w/superseded" ]'
proc; out=$(run rearm --pane %50 --pid "$P" --name a-other); rc=$?
check "rearm refuses a process that isn't in the pane" 1 $rc "$out" "doesn't run in pane"
check "rearm refuses a bad old id" 1 "$(run rearm --pane %50 --pid "$pw" --name a-other '../x' >/dev/null; echo $?)" ""
ok "a refused rearm makes no watch" '[ -z "$(newest a-other)" ]'
unset TMUX

# tree NAMES…: processes, each the child of the one before it, under these names; sets T to their pids, first to last.
for b in claude zsh tcsh Python python3.11 node 2.1.358 cc-next; do ln -sf "$(command -v bash)" "$tmp/bin/$b"; done
# up N: waits, for up to 10 s, until N of them run.
up() { local i=0; until [ "$(wc -l < "$T_OUT")" -ge "$1" ] || [ "$i" -ge 100 ]; do sleep 0.1; i=$((i + 1)); done; }
tree() {
  local list=("$@") i cmd='echo $$ >> "$T_OUT"; sleep 60; :'
  T_OUT="$tmp/tree.$RANDOM"; export T_OUT; : > "$T_OUT"
  for ((i = ${#list[@]} - 1; i > 0; i--)); do cmd=$(printf 'echo $$ >> "$T_OUT"; %s -c %q; :' "$tmp/bin/${list[$i]}" "$cmd"); done
  "$tmp/bin/${list[0]}" -c "$cmd" >/dev/null 2>&1 & disown $!
  up $#
  T=($(cat "$T_OUT")); pids+=("${T[@]}")
}
# closes PANE PANE_PID PID ROLE: whether a watch on them closes the pane on `done`.
closes() {
  local i; echo "$1 $2" >> "$PANES"; i=$(run create --pane "$1" --pid "$3" --name x-1 --role "$4")
  echo "$(date +%s) s" > "$root/$i/done"; : > "$LOG"; run watch "$i" >/dev/null; grep -q "kill-pane -t $1" "$LOG"
}
tree zsh claude; ok "author one level below the pane's process: closes" 'closes %51 "${T[0]}" "${T[1]}" author'
tree zsh zsh claude; ok "two levels: closes" 'closes %52 "${T[0]}" "${T[2]}" author'
ok "two levels, an orchestrator's watch: as before, it doesn't" '! closes %53 "${T[0]}" "${T[2]}" orchestrator'
tree zsh zsh zsh claude; ok "three levels: closes" 'closes %54 "${T[0]}" "${T[3]}" author'
tree claude zsh claude; ok "below another Claude Code process that is the pane's own: never" '! closes %55 "${T[0]}" "${T[2]}" author'
tree claude claude; ok "its direct child: never" '! closes %56 "${T[0]}" "${T[1]}" author'
tree 2.1.358 zsh claude; ok "a Claude Code binary started by its versioned path: never" '! closes %59 "${T[0]}" "${T[2]}" author'
tree zsh claude zsh claude; ok "another Claude Code process in between: never" '! closes %57 "${T[0]}" "${T[3]}" author'
n=70
for b in tcsh Python python3.11; do tree "$b" claude; ok "below $b: closes" 'closes "%$n" "${T[0]}" "${T[1]}" author'; n=$((n + 1)); done
tree node claude; ok "below node, which can be a Claude Code: never" '! closes %69 "${T[0]}" "${T[1]}" author'
# cc-next: a name nobody knows. It could be a Claude Code, so nothing below it closes the pane.
tree cc-next claude; ok "the direct child of a process with an unknown name: never" '! closes %61 "${T[0]}" "${T[1]}" author'
tree cc-next zsh claude; ok "further below it: never" '! closes %62 "${T[0]}" "${T[2]}" author'
tree zsh cc-next claude; ok "one in between: never" '! closes %63 "${T[0]}" "${T[2]}" author'
mkdir -p "$tmp/bash y"; ln -sf "$(command -v bash)" "$tmp/bash y/claude"; T_OUT="$tmp/tree.space"; : > "$T_OUT"
"$tmp/bash y/claude" -c 'echo $$ >> "$T_OUT"; "$0" -c '"'"'echo $$ >> "$T_OUT"; sleep 60; :'"'"'; :' "$tmp/bin/claude" >/dev/null 2>&1 & disown $!
up 2; T=($(cat "$T_OUT")); pids+=("${T[@]}")
ok "below a claude in a folder called \"bash y\": never" '! closes %64 "${T[0]}" "${T[1]}" author'
# A wrapper script called claude that runs the real one without exec. (On Linux the process has the script's name.)
mkdir -p "$tmp/wrap"; printf '#!/bin/bash\necho $$ >> "$T_OUT"\n"%s" -c '"'"'echo $$ >> "$T_OUT"; sleep 60; :'"'"'\n:\n' "$tmp/bin/claude" > "$tmp/wrap/claude"; chmod +x "$tmp/wrap/claude"
T_OUT="$tmp/tree.wrap"; : > "$T_OUT"; "$tmp/wrap/claude" >/dev/null 2>&1 & disown $!
up 2; T=($(cat "$T_OUT")); pids+=("${T[@]}")
ok "below a wrapper script called claude: closes" 'closes %60 "${T[0]}" "${T[1]}" author'
tree zsh zsh claude; tp=${T[2]}; proc; ok "not below the pane's process: never" '! closes %58 "$P" "$tp" author'
echo "pr-pane-close: $pass passed, $fail failed"
[ "$fail" = 0 ]

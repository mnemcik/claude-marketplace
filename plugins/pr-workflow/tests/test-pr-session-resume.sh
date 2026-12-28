#!/bin/bash
# Offline tests for pr-session --list and --resume (#117), with stand-ins for tmux and claude; the running sessions are
# real processes with a session's command line. Run: bash plugins/pr-workflow/tests/test-pr-session-resume.sh
set -u
umask 022
here=$(cd "$(dirname "$0")/.." && pwd)
ps="$here/bin/pr-session"
tmp=$(mktemp -d); tmp=$(cd -P "$tmp" && pwd -P)
pids=()
trap '[ ${#pids[@]} = 0 ] || kill "${pids[@]}" 2>/dev/null; { wait; } 2>/dev/null; rm -rf "$tmp"' EXIT
mkdir -p "$tmp/bin" "$tmp/ws/.claude/pr-workflow" "$tmp/co" "$tmp/extra" "$tmp/cc" "$tmp/xdg"
echo "Workspace preamble line." > "$tmp/ws/.claude/pr-workflow/preamble.md"
# tmux: logs its calls with the $TMUX they had; the window @9 is there unless FAKE_GONE; new-window waits for $HOLD to go.
cat > "$tmp/bin/tmux" <<'E'
#!/bin/bash
echo "[${TMUX:-}] $*" >> "$LOG"
[ "$1" = -S ] && shift 2
case "$1" in
  display) case "$*" in *socket_path*) [ -z "${NO_SESSION:-}" ] || { echo '/sock/x,77,'; exit; }; echo '/sock/x,77,$3' ;; *pane_id*) echo "%7 4242" ;; *) echo sess ;; esac ;;
  list-windows) case "$*" in *window_name*) printf '%s\n' ${FAKE_WINDOWS:-} ;; *" -a "*) [ -z "${NO_LIST:-}" ] || exit 1; [ -n "${FAKE_GONE:-}" ] || echo '@9' ;; esac ;;
  list-panes) printf '%s\n' "${FAKE_PANES:-}" ;;
  new-window) [ -z "${NO_WINDOW:-}" ] || exit 1; while [ -n "${HOLD:-}" ] && [ -e "$HOLD" ]; do sleep 0.1; done; echo '@9' ;;
  capture-pane) printf '%s\n' "${FAKE_PANE:-}" ;;
esac
E
# claude: `agents --json` prints $AGENTS (a file), and the start in $FINISH gets done meanwhile; anything else notes its arguments and the variables that count.
cat > "$tmp/bin/claude-stub" <<'E'
#!/bin/bash
if [ "$1" = agents ]; then [ -z "${AGENTS_FAIL:-}" ] || exit 1; cat "$AGENTS"
  [ -z "${FINISH:-}" ] || { mv "$FINISH/later" "$FINISH/session"; rm "$FINISH/opened"; }; exit 0; fi
printf '%s\0' "$@" > "$ARGS"
echo "${HOME-unset}|${CLAUDE_CONFIG_DIR-unset}|${XDG_CONFIG_HOME-unset}|${PR_WORKFLOW_PROFILE-unset}|$PWD" > "$ARGS.env"
E
# ps: of all processes only this test's own, so that the machine's real sessions, or another run of this test, don't count.
cat > "$tmp/bin/ps" <<E
#!/bin/bash
case "\$*" in *-U*) set -o pipefail; "$(command -v ps)" "\$@" | awk -v t="$tmp" 'index(\$0, t)' ;; *) exec "$(command -v ps)" "\$@" ;; esac
E
ln -s "$(command -v bash)" "$tmp/bin/claude"
chmod +x "$tmp/bin/tmux" "$tmp/bin/claude-stub" "$tmp/bin/ps"
export PATH="$tmp/bin:$PATH" LOG="$tmp/log" AGENTS="$tmp/agents" ARGS="$tmp/args" PR_SESSION_WAIT=0 PR_SESSION_CLAUDE="$tmp/bin/claude-stub"
export XDG_CONFIG_HOME="$tmp/xdg" CLAUDE_CONFIG_DIR="$tmp/cc" XDG_STATE_HOME="$tmp/xs" TMUX=fake
unset PR_WORKFLOW_PROFILE TMUX_PANE
# The switches of this file: none may come from the caller's environment.
unset O PRE BY HOLD FINISH NO_LIST NO_SESSION NO_WINDOW LATE_FAIL AGENTS_FAIL FAKE_GONE FAKE_PANE FAKE_PANES FAKE_WINDOWS PR_SESSION_CLAUDE_PID
echo '[]' > "$AGENTS"; : > "$LOG"
st="$tmp/state"; I=https://github.com/o/r/issues/
pass=0 fail=0
ok() { local n=$1; shift; if "$@"; then pass=$((pass+1)); else fail=$((fail+1)); echo "FAIL: $n"; fi; }
no() { local n=$1; shift; if "$@"; then fail=$((fail+1)); echo "FAIL: $n"; else pass=$((pass+1)); fi; }
is() { if [ "$2" = "$3" ]; then pass=$((pass+1)); else fail=$((fail+1)); echo "FAIL: $1: got '$3', want '$2'"; fi; }
P() { "$BASH" "$ps" --state-dir "$st" "$@" 2>&1; }
# start ROLE WINDOW [more]: a start; sets D (its folder) and S (its ID).
start() { local r=$1 w=$2 o; shift 2; o=$(P --role "$r" --window "$w" --dir "$tmp/ws" --orchestrator "${O:-o}" "$@") || { fail=$((fail+1)); echo "FAIL: start $w: $o"; }
  D=$(ls -td "$st/prompts/$w".?????? | head -1); S=$(sed -n 's/^id=//p' "$D/session"); }
au() { local w=$1 n=$2; shift 2; start author "$w" --item "$I$n" --stop spec "$@"; }
# live [words before] -- ID WINDOW [--settings {}]: a process with a session's command line; sets PID.
live() { local id=$1 w=$2; shift 2; "$tmp/bin/claude" -c 'while :; do sleep 1; done' ${PRE:-claude} --agent pr-workflow:pr-author --name "$w" "$@" --session-id "$id" -- text & PID=$!; pids+=("$PID"); }
# helper ID WINDOW [more]: the same as `pr-identity run` has it, beside a session.
printf '%s\n' '#!/bin/bash' 'while :; do sleep 1; done' > "$tmp/bin/pr-identity"
helper() { local id=$1 w=$2; shift 2; ${BY:-bash} "$tmp/bin/pr-identity" run -- claude --agent pr-workflow:pr-author --name "$w" "$@" --session-id "$id" -- text & PID=$!; pids+=("$PID"); }
# ref NAME WANT-EXIT WANT-TEXT ARGS…: a refusal: the exit, the text, no window, and the folder as it was.
state() { (cd "$st/prompts" && find . -exec ls -ld {} + | awk '{print $1, $NF}' | sort; ls -l ./*/prompt.md ./*/launcher.sh; find . -type f -exec cksum {} + | sort) | cksum; }
ref() { local n=$1 want=$2 text=$3 b o rc; shift 3; b=$(state); : > "$LOG"
  o=$(P --resume "$@"); rc=$?; is "$n: exit" "$want" $rc; ok "$n: says why ($o)" grep -qF -- "$text" <<< "$o"
  no "$n: no window" grep -q new-window "$LOG"; is "$n: nothing changed" "$b" "$(state)"; }

# --- What a start records, and a resume of each role: the same command as the start's but for the ID option and the message.
same() { # NAME PROFILE-ARGS…: runs both launchers and compares; D, S and W are set
  local n=$1 o rc; shift
  cp "$D/launcher.sh" "$tmp/first.sh"; cp "$D/prompt.md" "$tmp/first.md"
  bash "$tmp/first.sh" </dev/null >/dev/null 2>&1; mv "$ARGS" "$tmp/a1"; mv "$ARGS.env" "$tmp/e1"
  : > "$LOG"; o=$(P --resume "$W" "$@"); rc=$?; is "$n: resumed ($o)" 0 $rc
  is "$n: one window of that name" 1 "$(grep -c "new-window.* -n $W " "$LOG")"
  bash "$D/launcher.sh" </dev/null >/dev/null 2>&1
  ok "$n: the same environment and folder" cmp -s "$tmp/e1" "$ARGS.env"
  is "$n: the same arguments" "$(tr '\0' '\n' < "$tmp/a1" | sed '/^--$/,$d; s/^--session-id$/--resume/')" "$(tr '\0' '\n' < "$ARGS" | sed '/^--$/,$d')"
  ok "$n: goes on with its ID" grep -qx -- "$S" <(tr '\0' '\n' < "$ARGS")
  ok "$n: the message says that it was cut off" grep -q 'was cut off' "$ARGS"
  ok "$n: prompt.md is the start's" cmp -s "$tmp/first.md" "$D/prompt.md"
  is "$n: the ID file is back" "id=$S" "$(head -1 "$D/session")"
  is "$n: no other file is left" "launcher.sh prompt.md resume.md session start " "$(ls -A "$D" | tr '\n' ' ')"
}
au a-1 1 --checkout "$tmp/co" --add-dir "$tmp/extra" --branch b/x --stop implementation --contract "${I}1#issuecomment-1"; W=a-1
is "the record: folder" "dir=$tmp/ws" "$(grep '^dir=' "$D/start")"
is "the record: config folder" "config-dir=$tmp/cc" "$(grep '^config-dir=' "$D/start")"
is "the record: added folder" "add-dir=$tmp/extra" "$(grep '^add-dir=' "$D/start")"
same "author" --orchestrator o-9
ok "author: the new orchestrator's name" grep -qx 'orchestrator: o-9' "$D/resume.md"
ok "author: after a compaction" grep -q 'After a compaction' "$D/resume.md"
ok "author: a watch on its new pane" grep -q '^name=a-1$' "$tmp"/xs/pr-workflow/panes/w.*/target
rm -rf "$tmp/xs"
start intake t-in; W=t-in; same "intake"
start orchestrator t-orch; W=t-orch; same "orchestrator"
ok "orchestrator: its cold start" grep -q 'cold start again, from step 2' "$D/resume.md"
no "orchestrator: no watch" ls "$tmp"/xs/pr-workflow/panes/w.* 2>/dev/null
au a-full 2 --full-start; W=a-full; same "full start" --full-start
mkdir -p "$tmp/xdg/pr-workflow/profiles"
echo '{"author_repos":"o/z","intake_repos":"o/z","gate_status":"","standing_merge":false,"standing_triage":false,"bot_logins":"","tracker_repo":"o/zt"}' > "$tmp/xdg/pr-workflow/profiles/pz.json"
O=pz-o au pz-a 3 --profile pz --plugin-id pr-workflow@m; W=pz-a; same "with a profile"
ok "another profile: named once" grep -q 'was started with profile pz$' <<< "$(P --resume pz-a --profile other)"
ref "another profile" 1 "was started with profile pz" pz-a --profile other
ref "an inherited profile" 1 "" a-1 --profile pz
is "a missing profile file refuses" 1 "$(mv "$tmp/xdg/pr-workflow/profiles/pz.json" "$tmp/pz"; P --resume pz-a >/dev/null; echo $?; mv "$tmp/pz" "$tmp/xdg/pr-workflow/profiles/pz.json")"
rm -rf "$tmp/xdg/pr-workflow"
# By ID, at a trust prompt, and a window that closes.
au a-2 4
is "by ID" 0 "$(P --resume "$S" >/dev/null; echo $?)"
is "trust prompt" 5 "$(FAKE_PANE='Trust this folder?' P --resume a-2 >/dev/null; echo $?)"
o=$(FAKE_GONE=1 P --resume a-2); is "closes at once" 6 $?; ok "closes at once: names the conversation" grep -q 'conversation gone' <<< "$o"
is "tmux doesn't answer" 1 "$(NO_LIST=1 P --resume a-2 >/dev/null; echo $?)"
# The session runs although its window can't be found: never exit 6. It appears once the window was asked for.
cat > "$tmp/bin/late" <<'E'
#!/bin/bash
[ "$1" = agents ] || exit 0
if grep -q new-window "$LOG"; then [ -z "${LATE_FAIL:-}" ] || exit 1; echo "[{\"sessionId\":\"$LATE\",\"pid\":5}]"; else echo '[]'; fi
E
chmod +x "$tmp/bin/late"
: > "$LOG"; o=$(LATE=$S FAKE_GONE=1 PR_SESSION_CLAUDE="$tmp/bin/late" P --resume a-2); is "its window is gone, but it runs" 1 $?; ok "and says so" grep -q 'but its session runs' <<< "$o"
: > "$LOG"; is "its window is gone, and nobody can tell" 1 "$(LATE_FAIL=1 FAKE_GONE=1 PR_SESSION_CLAUDE="$tmp/bin/late" P --resume a-2 >/dev/null; echo $?)"
is "the file is back after each" "id=$S" "$(head -1 "$D/session")"

# --- Refusals, in the order of the table.
U=11111111-2222-4333-a444-555555555555
ref "unknown ID" 3 "no session $U" $U; ref "unknown name" 3 "no session nobody" nobody
ref "neither" 1 "needs a session ID" 'a b'
au a-old 5; mv "$D/start" "$tmp/kept"; ref "an older version's" 3 "older version" a-old
echo x > "$tmp/not-json"
AGENTS_FAIL=1 ref "claude agents fails" 1 "can't tell" a-old
AGENTS="$tmp/not-json" ref "claude agents says something else" 1 "can't tell" $U
mkdir "$tmp/nops"; printf '#!/bin/bash\nexit 1\n' > "$tmp/nops/ps"; chmod +x "$tmp/nops/ps"
PATH="$tmp/nops:$PATH" ref "ps fails" 1 "can't tell" a-2
FAKE_WINDOWS="x a-old" ref "a window of that name" 1 "already exists" a-old
FAKE_WINDOWS=nobody ref "a window with an unknown name" 1 "already exists" nobody
# Running: listed by Claude Code, or only by its command line; it comes before every other ground.
echo "[{\"sessionId\":\"$S\",\"pid\":$$,\"name\":\"zz\",\"status\":\"idle\"},{\"sessionId\":\"$U\",\"pid\":1,\"name\":\"nobody\"}]" > "$AGENTS"
FAKE_WINDOWS=a-old ref "runs, and an older version's" 4 "runs already" a-old
ref "runs, without a folder" 4 "runs already" $U
ref "an unknown name that a session has" 1 "has the name nobody" nobody
echo '[{"sessionId":7,"pid":5}]' > "$AGENTS"; ref "a list of another shape" 1 "can't tell" a-old
echo '[{"sessionId":"x","pid":null}]' > "$AGENTS"; ref "a session without a process is passed over" 3 "older version" a-old
for x in "\"$S 1 busy\"" "\"$S\\n$U\"" "\"x\""; do echo "[{\"sessionId\":$x,\"pid\":5}]" > "$AGENTS"; ref "an ID of another shape" 1 "can't tell" a-old; done
for x in 0 -4 1.5; do echo "[{\"sessionId\":\"$U\",\"pid\":$x}]" > "$AGENTS"; ref "a process number like $x" 1 "can't tell" a-old; done
up() { printf '%s' "$1" | tr a-f A-F; }
echo "[{\"sessionId\":\"$S\",\"pid\":5}]" > "$AGENTS"; ref "its ID in upper case" 4 "runs already" "$(up "$S")"
echo "[{\"sessionId\":\"$(up "$S")\",\"pid\":5}]" > "$AGENTS"; ref "listed in upper case" 4 "runs already" "$S"
echo '[]' > "$AGENTS"
mv "$tmp/kept" "$D/start"; touch "$D/done"; live "$S" a-old --settings '{}'; LP=$PID; sleep 0.3
ref "runs at a dialog, and its DONE passed" 4 "starting" a-old
is "--check passes over running" 7 "$(P --resume a-old --check >/dev/null; echo $?)"
rm "$D/done"; is "--check of a running one" 0 "$(FAKE_WINDOWS=a-old P --resume a-old --check >/dev/null; echo $?)"
kill "$LP"; wait "$LP" 2>/dev/null
# The options in any order and form, and settings and messages that hold such words: the session is always found.
raw() { "$tmp/bin/claude" -c 'while :; do sleep 1; done' claude "$@" & PID=$!; pids+=("$PID"); sleep 0.3; }
other="99999999-2222-4333-a444-555555555555"; n=0
while IFS= read -r x; do
  n=$((n + 1)); eval "raw $x"; ref "found: $x" 4 "runs already" a-old; kill "$PID"; wait "$PID" 2>/dev/null
done <<'FORMS'
--resume "$S" --agent pr-workflow:pr-author
--agent=pr-workflow:pr-author --resume="$S"
--session-id="$S" --agent pr-workflow:pr-author -- x
-r "$S" --agent pr-workflow:pr-author
-r"$S" --agent pr-workflow:pr-author
--agent pr-workflow:pr-author --name w --settings '{"end_check":"x --resume '"$other"' -- --agent pr-workflow:pr-intake y"}' --session-id "$S" -- text
--agent pr-workflow:pr-author --settings '{"end_check":"x --session-id y -- z"}' --resume "$S" -- text
FORMS
is "all forms were tried" 7 "$n"
helper "$S" a-old; sleep 0.3
is "the identity's helper alone isn't the session" 0 "$(P --resume a-old >/dev/null; echo $?)"; kill "$PID"; wait "$PID" 2>/dev/null
BY="$tmp/bin/claude" helper "$S" a-old; sleep 0.3; ref "the helper's words, but not run by bash" 4 "runs already" a-old; kill "$PID"; wait "$PID" 2>/dev/null
bash -c 'while :; do sleep 1; done' "$tmp/x/pr-identity" run -- claude --agent pr-workflow:pr-author --session-id "$S" & PID=$!; pids+=("$PID"); sleep 0.3
ref "the helper's words after an option" 4 "runs already" a-old; kill "$PID"; wait "$PID" 2>/dev/null
# Not now.
grounds() { # OPTION…: the refusals that --check gives too
  touch -t 203001010000 "$D/prompt.md"; ref "a newer start for the item $*" 1 "newer start replaced a-3: a-4" a-3 "$@"; touch -t 200001010000 "$D/prompt.md"
  cp -Rp "$A" "$st/prompts/a-3.zzzzzz"; ref "two folders $*" 1 "2 start folders" "$S3" "$@"; rm -rf "$st/prompts/a-3.zzzzzz"
  ref "full start wrongly given $*" 1 "leave out --full-start" a-3 --full-start "$@"
  ref "full start missing $*" 1 "add --full-start" a-full "$@"
  CLAUDE_CONFIG_DIR="$tmp" ref "another config folder $*" 1 "CLAUDE_CONFIG_DIR $tmp/cc" a-3 "$@"
  XDG_CONFIG_HOME="" ref "another XDG_CONFIG_HOME $*" 1 "XDG_CONFIG_HOME $tmp/xdg" a-3 "$@"
  HOME="$tmp" ref "another HOME $*" 1 "with HOME" a-3 "$@"
  rec stop=nonsense stop=spec; ref "a value that a start refuses $*" 1 "unknown --stop" a-3 "$@"; rec stop=spec stop=nonsense
  rec "checkout=/" "checkout="; ref "a too wide folder $*" 1 "too wide" a-3 "$@"; rec "checkout=" "checkout=/"
  echo "stop=spec" >> "$A/start"; ref "a key twice $*" 1 "stop is there twice" a-3 "$@"; sed -i.b '$d' "$A/start"; echo "x" >> "$A/start"; ref "a line of its own $*" 1 "a line that a start doesn't write" a-3 "$@"; sed -i.b '$d' "$A/start"
  sed -i.b '/^tracker=/d' "$A/start"; ref "a key is missing $*" 1 "a value is missing" a-3 "$@"; echo "tracker=" >> "$A/start"; rm "$A/start.b"
  mkdir "${A%/prompts/*}/real"; ln -s "${A%/prompts/*}/real" "${A%/prompts/*}/link"; rec "checkout=${A%/prompts/*}/link" "checkout="; ref "a folder that leads elsewhere now $*" 1 "leads to another folder now" a-3 "$@"; rec "checkout=" "checkout=${A%/prompts/*}/link"; rm -r "${A%/prompts/*}/link" "${A%/prompts/*}/real"
  rec "dir=ws" "dir=$tmp/ws"; (cd "$tmp" && ref "a relative start folder $*" 1 "no absolute path" a-3 "$@"; echo "$pass $fail" > "$A/../../n"); read -r pass fail < "$A/../../n"; rm "$A/../../n"; rec "dir=$tmp/ws" "dir=ws"
  rec "window=a-9" "window=a-3"; ref "a record of another window $*" 1 "names another window" a-3 "$@"; rec "window=a-3" "window=a-9"
  rec "orchestrator=--x" "orchestrator=o"; ref "a value that starts with -- $*" 1 "starts with --" a-3 "$@"; rec "orchestrator=o" "orchestrator=--x"
  rec "checkout=/no"$'\033'"x" "checkout="; ref "a control character $*" 1 "control character" a-3 "$@"; rec "checkout=" "checkout=/no"$'\033'"x"
  chmod 720 "$A"; ref "others can write to its folder $*" 1 "others can write" a-3 "$@"; chmod 700 "$A"
  touch "$A/done"; ref "its DONE passed $*" 7 "DONE passed" a-3 "$@"
  rec stop=nonsense stop=spec; ref "DONE passed and a bad value: the earlier ground $*" 1 "unknown --stop" a-3 "$@"; rec stop=spec stop=nonsense; rm "$A/done"
  rec "checkout=$tmp/none" "checkout="; ref "its checkout is gone $*" 7 "checkout $tmp/none is gone" a-3 "$@"; rec "checkout=" "checkout=$tmp/none"
  echo "add-dir=$tmp/none" >> "$A/start"; ref "an added folder is gone $*" 7 "folder $tmp/none is gone" a-3 "$@"; sed -i.b '/^add-dir=/d' "$A/start"; rm "$A/start.b"
  rec "dir=$tmp/none" "dir=$tmp/ws"; ref "its start folder is gone $*" 7 "start folder $tmp/none is gone" a-3 "$@"; rec "dir=$tmp/ws" "dir=$tmp/none"
}
rec() { sed -i.b "s|^$2\$|$1|" "$A/start"; rm "$A/start.b"; } # NEW OLD
au a-3 6; A=$D S3=$S; au a-4 6
# The two at the same time, the second with folders and a log of its own.
cp -Rp "$st" "$tmp/state2"
(st="$tmp/state2" LOG="$tmp/log2" D="$tmp/state2/prompts/${D##*/}" A="$tmp/state2/prompts/${A##*/}" pass=0 fail=0; grounds --check; echo "$pass $fail" > "$tmp/part2") & part=$!
grounds; wait "$part"; read -r p2 f2 < "$tmp/part2"; pass=$((pass + p2)) fail=$((fail + f2))
is "--check: it would work" 0 "$(P --resume a-3 --check >/dev/null; echo $?)"
b=$(state); P --resume a-3 --check >/dev/null; is "--check changes nothing" "$b" "$(state)"
au a-5 7; touch -t 203001010000 "$D/prompt.md"; is "a newer start for another item doesn't count" 0 "$(P --resume a-3 >/dev/null; echo $?)"
start intake t-in2; touch -t 203001010000 "$D/prompt.md"; ref "a newer intake" 1 "newer start replaced t-in: t-in2" t-in
rm "$D/session"; is "one that opened no window doesn't count" 0 "$(P --resume t-in >/dev/null; echo $?)"
# An ID file in upper case isn't one of ours. A window name that starts with a dash is still compared.
mkdir -m 700 "$st/prompts/zz.abcdef"; echo "role: author" > "$st/prompts/zz.abcdef/prompt.md"; echo "id=$(up "$U")" > "$st/prompts/zz.abcdef/session"; ref "an ID file in upper case" 3 "no session" zz; rm -r "$st/prompts/zz.abcdef"
FAKE_WINDOWS="-e" ref "a name with a dash" 1 "already exists" -e
# A newer start counts from its window on: while its call still watches it, and when that call was killed then.
# Started without P, so that $late is pr-session itself and the signal below reaches it.
: > "$tmp/hold"; : > "$LOG"
HOLD="$tmp/hold" "$BASH" "$ps" --state-dir "$st" --role author --window a-6 --dir "$tmp/ws" --orchestrator o --item "${I}6" --stop spec > /dev/null 2>&1 & late=$!; pids+=("$late")
for ((i = 0; i < 100; i++)); do grep -q new-window "$LOG" && break; sleep 0.1; done; D=$(ls -d "$st"/prompts/a-6.*); touch -t 203001010000 "$D/prompt.md"
no "a newer start under way has no ID yet" [ -e "$D/session" ]; o=$(P --resume a-3); is "a newer start under way" 1 $?; ok "a newer start under way: says which" grep -q "replaced a-3: a-6" <<< "$o"
kill "$late"; rm "$tmp/hold"; wait "$late" 2>/dev/null; is "ended by a signal while tmux opens the window" 143 $?; no "it has no ID" [ -e "$D/session" ]; ok "it still counts" [ -f "$D/opened" ]; rm -r "$D"
P --role author --window a-6 --dir "$tmp/ws" --orchestrator o --item "${I}6" --stop spec > /dev/null; D=$(ls -d "$st"/prompts/a-6.*); no "started: opened is gone" [ -e "$D/opened" ]; ok "started: its ID is there" [ -f "$D/session" ]
rm "$D/session"; : > "$D/opened"; is "a newer start that was killed" 1 "$(P --resume a-3 >/dev/null; echo $?)"; rm -r "$D"
o=$(FAKE_GONE=1 P --role author --window a-7 --dir "$tmp/ws" --orchestrator o --item "${I}6" --stop spec); is "a start whose window closed" 6 $?; no "it doesn't count" ls "$st"/prompts/a-7.*/opened 2>/dev/null
o=$(NO_WINDOW=1 P --role author --window a-8 --dir "$tmp/ws" --orchestrator o --item "${I}6" --stop spec); is "a start without a window" 1 $?; no "it doesn't count either" ls "$st"/prompts/a-8.*/opened 2>/dev/null
o=$(NO_LIST=1 P --role author --window a-9 --dir "$tmp/ws" --orchestrator o --item "${I}6" --stop spec); is "a start while tmux doesn't answer" 6 $?; ok "tmux didn't answer: it still counts" [ -f "$(ls -d "$st"/prompts/a-9.*)/opened" ]; rm -r "$st"/prompts/a-9.*
# A newer start that gets done while the call looks what runs.
au a-10 6; touch -t 203001010000 "$D/prompt.md"; mv "$D/session" "$D/later"; : > "$D/opened"
o=$(FINISH="$D" P --resume a-3); is "a newer start gets done meanwhile" 1 $?; ok "a newer start gets done meanwhile: says which" grep -q "replaced a-3: a-10" <<< "$o"
ok "it did get done meanwhile" [ -f "$D/session" ]
# A folder with a control character anywhere in its name isn't one of ours, and nothing prints that name.
e=$'\033'; Q=$D
for x in "a-1${e}0.zzzzzz" "a-10.zz${e}zzz"; do mv "$Q" "$st/prompts/$x"; Q="$st/prompts/$x"; : > "$Q/opened"; chmod 000 "$Q/start" "$Q/prompt.md"
  o=$(P --resume a-3 --check); is "a newer start with a control character in its name isn't counted" 0 $?; is "nothing else is printed" 1 "$(wc -l <<< "$o" | tr -d ' ')"; no "nor its name" grep -qF "$e" <<< "$o"; chmod 600 "$Q/start" "$Q/prompt.md"; done; rm -r "$Q"
# What a message prints of a folder that a link leads to holds no control character.
mkdir "$tmp/e${e}x"; ln -s "$tmp/e${e}x" "$tmp/el"; rec "checkout=$tmp/el" "checkout="; o=$(P --resume a-3); is "a folder that leads to a name with a control character" 1 $?
no "it isn't printed" grep -qF "$e" <<< "$o"; rec "checkout=" "checkout=$tmp/el"; rm "$tmp/el"; rmdir "$tmp/e${e}x"
# A relative state folder: the window opens in /, so the launcher and the message are named by their full paths.
for x in "--role author --window r-1 --dir ws --orchestrator o --item ${I}51 --stop spec" "--resume r-1"; do
  : > "$LOG"; rm -f "$ARGS"; o=$(cd "$tmp" && "$BASH" "$ps" --state-dir relstate $x 2>&1); is "a relative state folder: ${x%% *} ($o)" 0 $?
  L=$(sed -n 's/.* bash \(.*launcher\.sh\)$/\1/p' "$LOG"); (cd / && bash "$L" </dev/null >/dev/null 2>&1); ok "a relative state folder: ${x%% *}: it starts from /, with its message" grep -q 'pr-session opened it again\|item: ' "$ARGS"
done
# A start folder whose name looks like an option of cd.
mkdir -p "$tmp/-P/.claude/pr-workflow"; echo "The preamble of -P." > "$tmp/-P/.claude/pr-workflow/preamble.md"; : > "$LOG"; o=$(cd "$tmp" && P --role author --window o-1 --dir -P --orchestrator o --item "${I}52" --stop spec); is "a start folder named -P ($o)" 0 $?
is "it is the one that is used" "dir=$tmp/-P" "$(grep '^dir=' "$st"/prompts/o-1.*/start)"; ok "with its preamble" grep -q "The preamble of -P" "$st"/prompts/o-1.*/prompt.md
o=$(unset TMUX; cd "$tmp" && P --role author --window o-2 --dir -P --orchestrator o --item "${I}52" --stop spec); ok "in the printed command too" grep -qF "cd $tmp/-P &&" <<< "$o"
# A `..` after a link: the folder that the system finds is the one that is checked, read and used.
mkdir -p "$tmp/deep/in" "$tmp/deep/w/.claude/pr-workflow" "$tmp/w"; ln -s "$tmp/deep/in" "$tmp/up"; echo "The right preamble." > "$tmp/deep/w/.claude/pr-workflow/preamble.md"
rm -f "$ARGS.env"; o=$(P --role author --window o-5 --dir "$tmp/up/../w" --orchestrator o --item "${I}55" --stop spec); is "a .. after a link ($o)" 0 $?; D=$(ls -d "$st"/prompts/o-5.*)
is "it is recorded as what it is" "dir=$tmp/deep/w" "$(grep '^dir=' "$D/start")"; ok "its preamble is read" grep -q "The right preamble" "$D/prompt.md"
bash "$D/launcher.sh" </dev/null >/dev/null 2>&1; is "the session runs there" "$tmp/deep/w" "$(sed 's/.*|//' "$ARGS.env")"
o=$(unset TMUX; P --role author --window o-6 --dir "$tmp/up/../w" --orchestrator o --item "${I}55" --stop spec); ok "the printed command goes there" grep -qF "cd $tmp/deep/w &&" <<< "$o"
# A start of that name that isn't done yet, in another tmux session: never "no record".
au u-1 61; mv "$D/session" "$D/later"; : > "$D/opened"; for x in "" --check; do ref "a start of that name under way $x" 1 "a start of u-1 is under way" u-1 $x; done
o=$(FINISH="$D" P --resume u-1); is "one that gets done meanwhile" 1 $?; is "then it can be resumed" 0 "$(P --resume u-1 >/dev/null; echo $?)"
A2=$D; au u-1 62; mv "$D/session" "$D/later"; : > "$D/opened"; touch -t 203001010000 "$D/prompt.md"; ref "a later start of that name, for another item" 1 "a start of u-1 is under way" u-1
touch -t 200001010000 "$D/prompt.md"; is "an earlier one doesn't count" 0 "$(P --resume u-1 >/dev/null; echo $?)"
touch "$A2/done"; ref "but it does before exit 7" 1 "a start of u-1 is under way" u-1; rm "$A2/done"; mv "$A2/start" "$A2/kept"; ref "and before exit 3" 1 "a start of u-1 is under way" u-1; mv "$A2/kept" "$A2/start"; rm -r "$D"
touch "$A2/done"; : > "$A2/opened"; is "its own file doesn't" 7 "$(P --resume u-1 >/dev/null; echo $?)"; rm -r "$A2"
# One that gets its ID while the resume looks, beside an older record of that name: neither exit 3 nor the older session.
au u-3 64; A2=$D; au u-3 65; mv "$D/session" "$D/later"; : > "$D/opened"; o=$(FINISH="$D" P --resume u-3); is "it gets its ID, beside an older session ($o)" 1 $?
mv "$D/session" "$D/later"; : > "$D/opened"; rm "$A2/start"; o=$(FINISH="$D" P --resume u-3); is "beside one of an older version ($o)" 1 $?; rm -r "$D" "$A2"
# By its ID: a start that was ended right after its window opened is no "no record", nor one that records its ID meanwhile.
: > "$tmp/hold"; : > "$LOG"; HOLD="$tmp/hold" "$BASH" "$ps" --state-dir "$st" --role author --window u-5 --dir "$tmp/ws" --orchestrator o --item "${I}67" --stop spec > /dev/null 2>&1 & x=$!; pids+=("$x")
for ((i = 0; i < 100; i++)); do grep -q new-window "$LOG" && break; sleep 0.1; done; D=$(ls -d "$st"/prompts/u-5.*); S=$(sed -n 's/^id=//p' "$D/opened"); kill "$x"; rm -f "$tmp/hold"; wait "$x" 2>/dev/null
ok "opened holds the ID that the launcher has" grep -qF -- "--session-id $S" "$D/launcher.sh"; for x in "" --check; do ref "an ended start by its ID $x" 1 "a start of $S is under way" "$S" $x; ref "and by its name $x" 1 "right after its window opened: $D" u-5 $x; done
mkdir "$st/prompts/zz.zzzzzz"; cp "$D/prompt.md" "$st/prompts/zz.zzzzzz/"; printf 'id=%s\nprofile=\n' "$S" > "$st/prompts/zz.zzzzzz/session"; ref "another folder that holds its ID doesn't hide it" 1 "right after its window opened: $D" "$S"; rm -r "$st/prompts/zz.zzzzzz"
is "a tool's own error about a record isn't printed" "" "$(. "$here/lib/session-state.sh"; . "$here/lib/run-sessions.sh"; sed() { echo "sed: $2" >&2; }; rs_newer "$st/prompts" "$A" x author x 2>&1)"
is "another ID is still no record" 3 "$(P --resume 12345678-8888-4111-a111-111111111111 >/dev/null; echo $?)"; printf 'id=%s\nprofile=\n' "$S" > "$D/later"; o=$(FINISH="$D" P --resume "$S"); is "one that records its ID meanwhile ($o)" 1 $?; rm -r "$D"
# A resume under way is hidden by no folder that looks newer.
au u-4 66; A2=$D; "$BASH" -c 'while :; do sleep 1; done' pr-session > /dev/null 2>&1 & x=$!; pids+=("$x"); mv "$A2/session" "$A2/session.resuming.$x"; mkdir "$st/prompts/u-4.zzzzzz"; D="$st/prompts/u-4.zzzzzz"; cp "$A2/prompt.md" "$D/"; touch -t 203001010000 "$D/prompt.md"
printf 'id=%s\nprofile=\n' 12345678-9999-4111-a111-111111111111 > "$D/session"; ref "another call resumes it" 1 "a start of u-4 is under way" u-4
cp "$A2/session.resuming.$x" "$D/session"; ref "the same ID twice, one without a record" 1 "2 start folders hold" "$S"; kill "$x"; rm -r "$D" "$A2"
# A window name with a dot in front: its folder is a hidden one.
au .u-2 63; A2=$S; is "a name with a dot in front" 0 "$(P --resume .u-2 >/dev/null; echo $?)"; au .u-2 63; ref "a newer start of it" 1 "a newer start replaced" "$A2"
mv "$D/session" "$D/later"; : > "$D/opened"; ref "one under way" 1 "a start of .u-2 is under way" .u-2; rm -r "$D"
# One that the shell's own pwd spells in another way than the system's.
rm -f "$ARGS"; o=$(P --role author --window o-3 --dir "/$tmp/ws" --orchestrator o --item "${I}53" --stop spec); is "a start folder with two slashes" 0 $?
bash "$st"/prompts/o-3.*/launcher.sh </dev/null >/dev/null 2>&1; ok "its launcher starts the session" [ -f "$ARGS" ]
# No message holds a control character, whatever it names: C0, C1, and the line separators.
o=$(P --role author --window o-4 --dir "/no"$'\033\n\xc2\x85\xe2\x80\xa8'"x" --orchestrator o --item "${I}54" --stop spec); is "a message without control characters" "pr-session: --dir /no????x is not a directory" "$o"
# A start folder given through a link: the real one is recorded, so the link may change. The real one may not become a link.
mkdir "$tmp/r1" "$tmp/r2"; ln -s "$tmp/r1" "$tmp/rl"; o=$(P --role author --window a-l --dir "$tmp/rl" --orchestrator o --item "${I}41" --stop spec); D=$(ls -d "$st"/prompts/a-l.*)
is "a start folder that is a link" "dir=$tmp/r1" "$(grep '^dir=' "$D/start")"; rm "$tmp/rl"; ln -s "$tmp/r2" "$tmp/rl"; is "the link leads elsewhere now" 0 "$(P --resume a-l >/dev/null; echo $?)"
rm -f "$ARGS.env"; bash "$D/launcher.sh" </dev/null >/dev/null 2>&1; is "it goes on where it was" "$tmp/r1" "$(sed 's/.*|//' "$ARGS.env")"
rmdir "$tmp/r1"; ln -s "$tmp/r2" "$tmp/r1"; for x in "" --check; do ref "the folder itself is a link now $x" 1 "leads to another folder now" a-l $x; done
rm -f "$ARGS"; o=$(bash "$D/launcher.sh" 2>&1 </dev/null); is "it is a link when the launcher runs" 1 $?; ok "the launcher says why" grep -q "no longer the one that was checked" <<< "$o"; no "nothing starts there" [ -e "$ARGS" ]
touch "$D/done"; ref "it is a link now, and its DONE passed" 1 "leads to another folder now" a-l; rm "$D/done"
# Folders and files that aren't the session's own are passed over.
mv "$A" "$tmp/away"; ln -s "$tmp/away" "$A"; ref "a folder that is a link" 3 "no session" a-3; rm "$A"; mv "$tmp/away" "$A"
mv "$A/session" "$tmp/s"; ln -s "$tmp/s" "$A/session"; ref "an ID file that is a link" 3 "no session" a-3; rm "$A/session"; mv "$tmp/s" "$A/session"
mv "$A/start" "$tmp/s"; ln -s "$tmp/s" "$A/start"; ref "a record that is a link" 3 "older version" a-3; rm "$A/start"; mv "$tmp/s" "$A/start"
# Options.
for x in "--role intake" "--dir /" "--item ${I}1" --continue --print; do ref "refused: $x" 1 "--resume doesn't take ${x%% *}" a-3 $x; done
ref "socket without a session" 1 "needs --tmux-session" a-3 --tmux-socket /s
is "--check without --resume" 1 "$(P --role intake --window i --dir "$tmp/ws" --orchestrator o --check >/dev/null; echo $?)"

# --- One at a time.
: > "$tmp/hold"; : > "$LOG"; HOLD="$tmp/hold" P --resume a-3 > "$tmp/one" & one=$!; pids+=("$one")
for ((i = 0; i < 100; i++)); do grep -q new-window "$LOG" && break; sleep 0.1; done
o=$(P --resume a-3); is "a second call" 4 $?; ok "a second call: says so" grep -q 'resumed by another call' <<< "$o"
is "a second call: by ID with --check too" 4 "$(P --resume "$S3" --check >/dev/null; echo $?)"
is "listed as resuming" "window=a-3 role=author session=$S3 pid=- pane=- status=resuming settings=- item=${I}6" "$(P --list)"
rm "$tmp/hold"; wait "$one"; is "the first call" 0 $?; is "one window" 1 "$(grep -c new-window "$LOG")"
for n in 1 2 3; do
  : > "$LOG"; : > "$tmp/hold"; c=()
  for k in 1 2 3 4; do { HOLD="$tmp/hold" P --resume a-3 >/dev/null; echo $? >> "$tmp/rc.$n"; } & c+=($!); done
  for ((i = 0; i < 100; i++)); do [ "$(cat "$tmp/rc.$n" 2>/dev/null | wc -l | tr -d ' ')" = 3 ] && break; sleep 0.1; done
  rm "$tmp/hold"; wait "${c[@]}"
  is "four at once: one window" "1 0 4 4 4 " "$(grep -c new-window "$LOG") $(sort "$tmp/rc.$n" | tr '\n' ' ')"
  ok "four at once: the file is back" [ -f "$A/session" ]
done
# A killed call: its file is taken over.
mv "$A/session" "$A/session.resuming.999999"; is "after a killed call" 0 "$(P --resume a-3 >/dev/null; echo $?)"; ok "after a killed call: the file is back" [ -f "$A/session" ]
mv "$A/session" "$A/session.resuming.999999"; live "$S3" a-3 --settings '{}'; sleep 0.3
o=$(P --resume a-3); is "killed after it opened the window" 4 $?; ok "and the ID is still recorded" [ -n "$(ls "$A"/session* 2>/dev/null)" ]
kill "$PID"; wait "$PID" 2>/dev/null
o=$(NO_WINDOW=1 P --resume a-3); is "no window" 1 $?; is "no window: a later call works" 0 "$(P --resume a-3 >/dev/null; echo $?)"

# --- Outside tmux.
o=$(unset TMUX; P --resume a-3); is "outside tmux" 1 $?; ok "outside tmux: says what to add" grep -q -- '--tmux-session' <<< "$o"
is "outside tmux: --check works" 0 "$(unset TMUX; P --resume a-3 --check >/dev/null; echo $?)"
rm -rf "$tmp/xs"; : > "$LOG"; o=$(unset TMUX; P --resume a-3 --tmux-session run --tmux-socket /sock/x); is "outside tmux with a session ($o)" 0 $?
ok "the server is asked for the session" grep -qF -- "-S /sock/x display -p -t =run:" "$LOG"
ok "the window opens in it" grep -qF '[/sock/x,77,3] new-window -d -P -F #{window_id} -t =run: -n a-3' "$LOG"
ok "the watch runs there" grep -q '^\[/sock/x,77,3\] .*run-shell' "$LOG"
NO_SESSION=1 ref "a tmux session that isn't there" 1 "no tmux session run" a-3 --tmux-session run
# The start folders behind a link, or behind a folder that can't be searched: never "no record" or "nothing runs".
mv "$st/prompts" "$tmp/pr"; ln -s "$tmp/pr" "$st/prompts"
for x in "--list" "--resume a-3" "--resume $U"; do o=$(P $x); is "linked start folders: $x" 1 $?; ok "linked start folders: $x: says why" grep -q "can't read the start folders" <<< "$o"; done
rm "$st/prompts"; mv "$tmp/pr" "$st/prompts"
if [ "$(id -u)" != 0 ]; then chmod 000 "$st"; for x in "--list" "--resume a-3"; do is "a state folder that can't be searched: $x" 1 "$(P $x >/dev/null; echo $?)"; done; chmod 700 "$st"; fi
# The file is renamed just after the look for its name, twice: the session is still not "no record".
(. "$here/lib/run-sessions.sh"; k=0
  rs_mine() { case "$k $1" in "0 $A/session") k=1; mv "$1" "$1.resuming.999999" ;; "1 $A/session") k=2; mv "$1.resuming.999999" "$1" ;; "2 $A/session") k=3; mv "$1" "$1.resuming.999999" ;; esac; [ -f "$1" ] && [ ! -L "$1" ] && [ -O "$1" ]; }
  rs_records "$st/prompts"; printf '%s\n' "${RS_ID[@]}" | grep -cx "$S3") > "$tmp/found"; is "a file that is being renamed is found" 1 "$(cat "$tmp/found")"
mv "$A"/session.resuming.999999 "$A/session" 2>/dev/null
if [ "$(id -u)" != 0 ]; then chmod 500 "$A"; o=$(P --resume a-3); is "its folder can't be written" 1 $?; ok "and says so" grep -q "can't rename" <<< "$o"; chmod 700 "$A"; fi

# --- The list.
rm -rf "$st"; is "nothing recorded" "" "$(P --list)"
au l-1 1; S1=$S D1=$D; au l-2 2; S2=$S; au l-3 3; S3=$S; au l-4 4; S4=$S; start intake l-in; S5=$S
live "$S1" l-1 --settings '{}'; P1=$PID; live "$S2" l-2; P2=$PID; live "$S3" l-3 --settings '{}'; P3=$PID; live $U l-4 --settings '{}'; helper "$S4" l-4 --settings '{}'
echo "[{\"sessionId\":\"$S1\",\"pid\":$P1,\"name\":\"l-1\",\"status\":\"busy\"},{\"sessionId\":\"$S2\",\"pid\":$P2,\"name\":\"l-2\",\"status\":\"idle now\"},{\"sessionId\":\"$U\",\"pid\":$P3,\"name\":\"other\",\"status\":\"idle\"},{\"sessionId\":\"$S5\",\"pid\":null}]" > "$AGENTS"
sleep 0.3; o=$(FAKE_PANES="%1 $P1"$'\n'"%2 $$" "$BASH" "$ps" --state-dir "$st" --list 2>"$tmp/err"); is "list: exit" 0 $?
is "list" "$(printf '%s\n' "window=l-1 role=author session=$S1 pid=$P1 pane=%1 status=busy settings=yes item=${I}1" "window=l-2 role=author session=$S2 pid=$P2 pane=%2 status=idlenow settings=no item=${I}2" "window=l-3 role=author session=$S3 pid=$P3 pane=%2 status=idle settings=yes item=${I}3")" "$o"
is "list: nothing on standard error" "" "$(cat "$tmp/err")"
is "list: of a profile" "" "$(P --list --profile pq)"
is "list: another profile's session" 1 "$(PR_WORKFLOW_PROFILE=pq P --list >/dev/null; echo $?)"
kill "$P3"; wait "$P3" 2>/dev/null; raw --agent pr-workflow:pr-author --name l-3 --settings '{"end_check":"x --resume 1 -- y"}' --resume "$S3" -- text
ok "list: settings that hold such words" grep -q "session=$S3 pid=$PID pane=- status=starting settings=yes" <(P --list)
kill "$PID"; wait "$PID" 2>/dev/null; raw --agent pr-workflow:pr-author --resume "$S3" -- 'a message with --settings in it'
ok "list: a message that names --settings" grep -q "session=$S3 pid=$PID .* settings=no" <(P --list)
sed -i.b "s|^config-dir=.*|config-dir=/else|" "$D1/start"
o=$("$BASH" "$ps" --state-dir "$st" --list 2>"$tmp/err"); is "list: another config folder isn't looked at" 2 "$(wc -l <<< "$o" | tr -d ' ')"; ok "list: but counted" grep -q '1 session(s).*/else' "$tmp/err"
for x in "AGENTS_FAIL=1" "AGENTS=$tmp/not-json" "AGENTS=/dev/null" "PATH=$tmp/nops:$PATH"; do
  o=$(env "$x" "$BASH" "$ps" --state-dir "$st" --list 2>/dev/null); is "list: ${x%%=*} fails" "1 " "$? $o"; done
is "list takes no --window" 1 "$(P --list --window x >/dev/null; echo $?)"

echo "pr-session-resume tests: $pass passed, $fail failed"
[ "$fail" = 0 ]

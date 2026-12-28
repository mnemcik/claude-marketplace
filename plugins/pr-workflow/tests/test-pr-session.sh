#!/bin/bash
# Offline tests for bin/pr-session. Run: bash plugins/pr-workflow/tests/test-pr-session.sh
set -u
umask 022  # the profile checks refuse group-writable folders; don't inherit a umask 002
here=$(cd "$(dirname "$0")/.." && pwd)
ps="$here/bin/pr-session"
tmp=$(mktemp -d); tmp=$(cd -P "$tmp" && pwd -P)  # resolved: pr-session grants resolved paths
trap 'rm -rf "$tmp"' EXIT

# Stub tmux: logs each call; windows listed from $FAKE_WINDOWS; the pane shows $FAKE_PANE;
# FAKE_GONE=1 makes the new window vanish.
mkdir -p "$tmp/bin" "$tmp/ws/.claude/pr-workflow" "$tmp/bare"
cat > "$tmp/bin/tmux" <<'EOF'
#!/bin/bash
printf '%s\n' "$*" >> "$LOG"
case "$1" in
  display) case "$*" in *pane_id*) echo "%7 ${FAKE_PANE_PID:-4242}" ;; *) echo "${FAKE_SESSION:-sess}" ;; esac ;;
  list-windows)
    case "$*" in
      *window_name*) printf '%s\n' ${FAKE_WINDOWS:-} ;;
      *window_id*) [ -n "${FAKE_GONE:-}" ] || echo '@9' ;;
    esac ;;
  new-window) echo '@9' ;;
  capture-pane) printf '%s\n' "${FAKE_PANE:-}" ;;
esac
EOF
chmod +x "$tmp/bin/tmux"
export PATH="$tmp/bin:$PATH" LOG="$tmp/log" PR_SESSION_WAIT=0
# Never the real profiles or user settings (#74).
export XDG_CONFIG_HOME="$tmp/xdg" CLAUDE_CONFIG_DIR="$tmp/claude-config"; unset PR_WORKFLOW_PROFILE
# Never the real pane watches (#65).
export XDG_STATE_HOME="$tmp/xdg-state"; unset TMUX_PANE PR_SESSION_CLAUDE PR_SESSION_CLAUDE_PID FAKE_GONE FAKE_PANE FAKE_PANE_PID FAKE_SESSION FAKE_WINDOWS
watches="$tmp/xdg-state/pr-workflow/panes"
echo "Workspace preamble line." > "$tmp/ws/.claude/pr-workflow/preamble.md"
st="$tmp/state"
I=https://github.com/o/r/issues/5

pass=0; fail=0
check() { # name expected-exit actual-exit output [grep]
  if [ "$2" = "$3" ] && { [ -z "${5:-}" ] || printf '%s' "$4" | grep -qF -- "$5"; }; then pass=$((pass+1))
  else fail=$((fail+1)); echo "FAIL: $1 (exit $3, want $2): $4"; fi
}
run() { "$BASH" "$ps" --state-dir "$st" "$@" 2>&1; }
# Each start writes into a folder of its own (#33); find it from the start's own output:
# pm OUTPUT gives the prompt a manual-mode start printed; pl the launcher of the last
# full-mode start (from the tmux stub's log); none() counts the folders for a window.
pm() { printf '%s\n' "$1" | sed -n 's/.*"\$(cat \([^)]*\))")\{0,1\}$/\1/p' | tail -1; }
pl() { sed -n 's/.* bash \(.*launcher\.sh\)$/\1/p' "$LOG" | tail -1; }
plp() { printf '%s/prompt.md' "$(dirname "$(pl)")"; }
none() { ls -d "$st/prompts/$1".* 2>/dev/null | wc -l | tr -d ' '; }

# Manual mode (no TMUX): prints the command, exit 2.
out=$(unset TMUX; run --role author --window a-1 --dir "$tmp/ws" --orchestrator orchestrator --item "$I" --stop spec); rc=$?
check "manual mode exits 2" 2 $rc "$out" "--agent pr-workflow:pr-author"
check "manual mode names the session" 2 $rc "$out" "--name a-1"
check "settings accept messages" 2 $rc "$out" 'crossSessionInbound'
check "settings deny delegation (scoped)" 2 $rc "$out" 'Agent\(pr-workflow:pr-author\)'
check "settings deny delegation (bare)" 2 $rc "$out" 'Agent\(pr-orchestrator\)'
check "no --disallowedTools (it is in the agent)" 0 0 "$(printf '%s' "$out" | grep -c disallowedTools)" "0"
p=$(pm "$out"); p1=$p
check "prompt starts with the preamble" 0 0 "$(head -1 "$p")" "Workspace preamble line."
check "prompt has the fixed skill line" 0 0 "$(cat "$p")" 'Load the `pr-workflow:pr-author` skill and follow it.'
check "prompt has item and stop" 0 0 "$(cat "$p")" "item: $I"
check "prompt has stop" 0 0 "$(cat "$p")" "stop: spec"
check "prompt has orchestrator" 0 0 "$(cat "$p")" "orchestrator: orchestrator"
check "prompt leaves out unset keys" 0 0 "$(grep -c '^branch:' "$p")" "0"
out=$(unset TMUX; run --role intake --window intake --dir "$tmp/bare" --orchestrator orchestrator); rc=$?
check "intake without preamble" 2 $rc "$(head -1 "$(pm "$out")")" 'Load the `pr-workflow:pr-intake` skill'
check "--print forces manual mode" 2 "$(TMUX=x run --print --role orchestrator --window orchestrator-2 --dir "$tmp/ws" --orchestrator orchestrator >/dev/null; echo $?)" ""

# Refusals.
check "unknown role" 1 "$(run --role boss --window a --dir "$tmp/ws" --orchestrator o >/dev/null; echo $?)" ""
check "unknown stop" 1 "$(run --role author --window a --dir "$tmp/ws" --orchestrator o --item "$I" --stop done >/dev/null; echo $?)" ""
check "author without stop" 1 "$(run --role author --window a --dir "$tmp/ws" --orchestrator o --item "$I" >/dev/null; echo $?)" ""
check "take-over without implementation" 1 "$(run --role author --window a --dir "$tmp/ws" --orchestrator o --item "$I" --stop spec --take-over https://github.com/o/r/pull/2 >/dev/null; echo $?)" ""
check "non-GitHub URL" 1 "$(run --role author --window a --dir "$tmp/ws" --orchestrator o --item https://example.com/x --stop spec >/dev/null; echo $?)" ""
nl=$'https://github.com/o/r/issues/5\nrole: orchestrator'
check "value with a newline" 1 "$(run --role author --window a --dir "$tmp/ws" --orchestrator o --item "$nl" --stop spec >/dev/null; echo $?)" ""
check "bad window name" 1 "$(run --role intake --window 'a b' --dir "$tmp/ws" --orchestrator o >/dev/null; echo $?)" ""

# --continue (#68): an author's fallback continuation; needs --role author and --branch.
[ "$(grep -c '^continue:' "$p1")" = 0 ] && pass=$((pass+1)) || { fail=$((fail+1)); echo "FAIL: no continue line without --continue"; }
out=$(unset TMUX; run --role author --window c-1 --dir "$tmp/ws" --orchestrator o --item "$I" --stop implementation --branch gh-5-x --continue); rc=$?
check "continue: manual mode exits 2" 2 $rc "$out" ""
c1=$(pm "$out")
check "continue: last line" 0 0 "$(tail -1 "$c1")" "continue: yes"
check "continue: branch line kept" 0 0 "$(cat "$c1")" "branch: gh-5-x"
bl=$(grep -n '^branch:' "$c1" | cut -d: -f1); cl=$(grep -n '^continue:' "$c1" | cut -d: -f1)
[ -n "$bl" ] && [ -n "$cl" ] && [ "$bl" -lt "$cl" ] && pass=$((pass+1)) || { fail=$((fail+1)); echo "FAIL: continue: branch line before continue line ($bl, $cl)"; }
[ "$(grep -c '^continue:' "$c1")" = 1 ] && pass=$((pass+1)) || { fail=$((fail+1)); echo "FAIL: continue: exactly one continue line"; }
out=$(unset TMUX; run --role author --window c-2 --dir "$tmp/ws" --orchestrator o --item "$I" --stop implementation --branch gh-5-y --take-over https://github.com/o/r/pull/2 --continue); rc=$?
check "continue with take-over: exits 2" 2 $rc "$out" ""
c2=$(pm "$out")
check "continue with take-over: take-over line" 0 0 "$(cat "$c2")" "take-over: https://github.com/o/r/pull/2"
check "continue with take-over: last line" 0 0 "$(tail -1 "$c2")" "continue: yes"
out=$(unset TMUX; run --role author --window c-3 --dir "$tmp/ws" --orchestrator o --item "$I" --stop spec --continue); rc=$?
check "continue without --branch refused" 1 $rc "$out" "--continue needs --role author and --branch"
check "continue without --branch: no prompt file" 0 0 "$(none c-3)" "0"
out=$(unset TMUX; run --role intake --window c-4 --dir "$tmp/ws" --orchestrator o --branch gh-5-x --continue); rc=$?
check "continue with role intake refused" 1 $rc "$out" "--continue needs --role author and --branch"
check "continue with role intake: no prompt file" 0 0 "$(none c-4)" "0"
out=$(unset TMUX; run --role author --window c-5 --dir "$tmp/ws" --orchestrator o --item "$I" --stop analysis --branch gh-5-z --continue); rc=$?
check "continue with any stop" 2 $rc "$(tail -1 "$(pm "$out")")" "continue: yes"

# --branch must be a branch name git accepts, never option-like (#68 review).
for b in -x a..b a//b a/ /a a. .a a/.b a.lock a.lock/b HEAD; do
  out=$(unset TMUX; run --role author --window bb --dir "$tmp/ws" --orchestrator o --item "$I" --stop spec --branch "$b"); rc=$?
  check "bad --branch $b refused" 1 $rc "$out" "bad --branch"
done
out=$(unset TMUX; run --role author --window bb --dir "$tmp/ws" --orchestrator o --item "$I" --stop spec --branch --x); rc=$?
check "--branch --x refused as a missing value" 1 $rc "$out" "--branch needs a value"
for b in gh-5-x feat/a.b v1.2 a_b; do
  out=$(unset TMUX; run --role author --window bg --dir "$tmp/ws" --orchestrator o --item "$I" --stop spec --branch "$b"); rc=$?
  check "good --branch $b accepted" 2 $rc "$out" ""
done
# A flag is never taken as the previous flag's value.
out=$(unset TMUX; run --role author --window bf --dir "$tmp/ws" --orchestrator o --item "$I" --stop implementation --branch --continue); rc=$?
check "--branch --continue refused" 1 $rc "$out" "--branch needs a value"
out=$(unset TMUX; run --role author --window --continue --dir "$tmp/ws" --orchestrator o --item "$I" --stop spec); rc=$?
check "--window --continue refused" 1 $rc "$out" "--window needs a value"
out=$(unset TMUX; run --role author --window bo --dir "$tmp/ws" --orchestrator --continue --item "$I" --stop spec); rc=$?
check "--orchestrator --continue refused" 1 $rc "$out" "--orchestrator needs a value"

# Folders (--checkout, --add-dir): absolute, existing, no control characters.
mkdir -p "$tmp/co" "$tmp/A" "$tmp/B" "$tmp/q\"u\\o te"; : > "$tmp/afile"
au() { run --role author --window a-5 --dir "$tmp/ws" --orchestrator o --item "$I" --stop spec "$@"; }
out=$(au --checkout "$tmp/missing"); check "missing checkout refused" 1 $? "$out" "$tmp/missing"
out=$(au --checkout co); check "relative checkout refused" 1 $? "$out" "not an absolute path: co"
out=$(au --checkout "$tmp/co" --add-dir "$tmp/missing"); check "missing --add-dir refused" 1 $? "$out" "$tmp/missing"
out=$(au --add-dir A); check "relative --add-dir refused" 1 $? "$out" "not an absolute path: A"
out=$(au --checkout "$tmp/afile"); check "file as checkout refused" 1 $? "$out" "not a directory: $tmp/afile"
out=$(au --add-dir "$tmp/afile"); check "file as --add-dir refused" 1 $? "$out" "not a directory: $tmp/afile"
out=$(au --add-dir "$tmp/A"$'\n'"x"); check "--add-dir with a newline refused" 1 $? "$out" "control character"
out=$(au --checkout "$tmp/co"$'\n'"x"); check "checkout with a newline refused" 1 $? "$out" "control character"
check "a refusal starts nothing" 0 0 "$(ls "$st/prompts" | grep -c '^a-5')" "0"
# A folder name that isn't valid UTF-8 (only where the filesystem allows one; APFS doesn't).
if mkdir "$tmp/bad"$'\xff' 2>/dev/null; then
  out=$(au --add-dir "$tmp/bad"$'\xff'); check "non-UTF-8 folder refused" 1 $? "$out" "isn't valid UTF-8"
  ln -s "$tmp/bad"$'\xff' "$tmp/badlink"
  out=$(au --add-dir "$tmp/badlink"); check "link to a non-UTF-8 folder refused" 1 $? "$out" "isn't valid UTF-8"
  check "non-UTF-8 refusal writes no prompt" 0 0 "$(ls "$st/prompts" | grep -c '^a-5')" "0"
else
  echo "skip: this filesystem refuses a non-UTF-8 folder name"
fi
mkdir -p "$tmp/badjq"; printf '#!/bin/sh\nexit 1\n' > "$tmp/badjq/jq"; chmod +x "$tmp/badjq/jq"
out=$(PATH="$tmp/badjq:$PATH" au --checkout "$tmp/co"); check "jq failure refused" 1 $? "$out" "can't build the settings"
check "jq failure writes no prompt" 0 0 "$(ls "$st/prompts" | grep -c '^a-5')" "0"

# The settings the session really gets: a stub claude writes its arguments, one per line;
# the launcher (full mode) or the printed command (manual mode) is run to call it.
cat > "$tmp/bin/claude-stub" <<'EOF2'
#!/bin/bash
printf '%s\n' "$@" > "$ARGS_OUT"
EOF2
chmod +x "$tmp/bin/claude-stub"
export PR_SESSION_CLAUDE="$tmp/bin/claude-stub"
setting() { awk 'p{print; exit} $0=="--settings"{p=1}' "$1"; }
today='{"crossSessionInbound":"accept","permissions":{"deny":["Agent(pr-workflow:pr-author)","Agent(pr-workflow:pr-intake)","Agent(pr-workflow:pr-orchestrator)","Agent(pr-author)","Agent(pr-intake)","Agent(pr-orchestrator)"]}}'
# The lean set (#89), written out here on its own: a change of the set must change this too.
lean=$(jq -nc --argjson t "$today" '$t | .permissions.deny += ["ScheduleWakeup","ReportFindings","ShareOnboardingGuide"]
  | . + {disableClaudeAiConnectors: true, enableArtifact: false, disableWorkflows: true, skillListingMaxDescChars: 100, skillOverrides:
    (["dataviz","claude-api","update-config","keybindings-help","loop","schedule","run","eval-builder","plugin-authoring",
      "fewer-permission-prompts","claude-approvals","claude-in-chrome","ship-local","steward","init","workflow-authoring"]
     | map({(.): "off"}) | add)}')
# same_settings ARGS-FILE EXPECTED-JSON: equal as JSON, keys in any order.
same_settings() { [ -s "$1" ] && [ "$(setting "$1" | jq -cS .)" = "$(printf '%s' "$2" | jq -cS .)" ]; }
ok() { if "${@:2}"; then pass=$((pass+1)); else fail=$((fail+1)); echo "FAIL: $1"; fi; }
no() { if "${@:2}"; then fail=$((fail+1)); echo "FAIL: $1"; else pass=$((pass+1)); fi; }
launch() { # window; runs the written launcher (the stub tmux runs nothing)
  ARGS_OUT="$tmp/args-$1" bash "$(pl)" </dev/null >/dev/null 2>&1
}
printed() { # window, manual-mode output; runs the printed command
  ( ARGS_OUT="$tmp/args-$1-manual"; export ARGS_OUT; eval "$2" ) </dev/null >/dev/null 2>&1
}

# Full mode.
export TMUX=fake
: > "$LOG"
out=$(FAKE_WINDOWS="intake other" run --role intake --window intake --dir "$tmp/ws" --orchestrator o); rc=$?
check "existing window refused" 1 $rc "$out" "already exists"
: > "$LOG"
out=$(run --role author --window a-2 --dir "$tmp/ws" --orchestrator o --item "$I" --stop implementation --take-over https://github.com/o/r/pull/2); rc=$?
check "full mode starts" 0 $rc "$out" "started @9 a-2"
check "window in the current session, detached" 0 0 "$(cat "$LOG")" "new-window -d -P -F #{window_id} -t sess: -n a-2 -c /"
check "never new-session" 0 0 "$(grep -c new-session "$LOG")" "0"
check "launcher runs the agent" 0 0 "$(cat "$(pl)")" "--agent pr-workflow:pr-author"
out=$(FAKE_PANE='Quick safety check: Is this a project you created or one you trust?' run --role author --window a-3 --dir "$tmp/ws" --orchestrator o --item "$I" --stop spec); rc=$?
check "trust prompt exits 5" 5 $rc "$out" "TRUST PROMPT in window a-3 (@9): the owner must answer it there (an added-folder prompt can follow)"
out=$(FAKE_GONE=1 run --role author --window a-4 --dir "$tmp/ws" --orchestrator o --item "$I" --stop spec); rc=$?
check "window gone exits 6" 6 $rc "$out" "closed"

# Folders in full mode (criterion 1, 3, 5, 8) and the same settings in manual mode.
out=$(run --role author --window a-6 --dir "$tmp/ws" --orchestrator o --item "$I" --stop spec --checkout "$tmp/co"); rc=$?
check "checkout: full mode starts" 0 $rc "$out" "started @9 a-6"
launch a-6; s=$(setting "$tmp/args-a-6")
check "checkout: additionalDirectories" 0 0 "$(printf '%s' "$s" | jq -c '.permissions.additionalDirectories')" "[\"$tmp/co\"]"
check "checkout: keeps the deny list" 0 0 "$(printf '%s' "$s" | jq -c '.permissions.deny' )" "$(printf '%s' "$lean" | jq -c '.permissions.deny')"
check "checkout: keeps crossSessionInbound" 0 0 "$(printf '%s' "$s" | jq -r '.crossSessionInbound')" "accept"
check "checkout: prompt keeps checkout line" 0 0 "$(cat "$(plp)")" "checkout: $tmp/co"
check "checkout: agent still passed" 0 0 "$(sed -n 2p "$tmp/args-a-6")" "pr-workflow:pr-author"
check "checkout: first message after '--'" 0 0 "$(awk 'p{print} $0=="--"{p=1}' "$tmp/args-a-6")" "checkout: $tmp/co"
out=$(run --role author --window a-7 --dir "$tmp/ws" --orchestrator o --item "$I" --stop spec --checkout "$tmp/co" --add-dir "$tmp/A" --add-dir "$tmp/B"); rc=$?
check "folders: full mode starts" 0 $rc "$out" "started @9 a-7"
launch a-7
check "folders: checkout first, then in order" 0 0 "$(setting "$tmp/args-a-7" | jq -c '.permissions.additionalDirectories')" "[\"$tmp/co\",\"$tmp/A\",\"$tmp/B\"]"
check "folders: --add-dir not in the first message" 0 0 "$(grep -cE "$tmp/(A|B)" "$(plp)")" "0"
out=$(unset TMUX; run --role author --window a-7m --dir "$tmp/ws" --orchestrator o --item "$I" --stop spec --checkout "$tmp/co" --add-dir "$tmp/A" --add-dir "$tmp/B"); rc=$?
printed a-7m "$out"
m=$(setting "$tmp/args-a-7m-manual" 2>/dev/null); f=$(setting "$tmp/args-a-7" 2>/dev/null)
[ -n "$m" ] && [ "$m" = "$f" ] && pass=$((pass+1)) || { fail=$((fail+1)); echo "FAIL: manual mode settings differ: $m vs $f"; }
odd="$tmp/q\"u\\o te"
out=$(run --role author --window a-8 --dir "$tmp/ws" --orchestrator o --item "$I" --stop spec --add-dir "$odd"); rc=$?
launch a-8
check "odd path: JSON holds it unchanged" 0 0 "$(setting "$tmp/args-a-8" | jq -r '.permissions.additionalDirectories[0]')" "$odd"
[ "$(setting "$tmp/args-a-8" | jq -r '.permissions.additionalDirectories[0]')" = "$odd" ] && pass=$((pass+1)) || { fail=$((fail+1)); echo "FAIL: odd path not exact"; }
# Amendment 1: resolved once (criterion 12), too wide refused (13), resolved value checks (14).
ln -s "$tmp/co" "$tmp/colink"
out=$(run --role author --window a-13 --dir "$tmp/ws" --orchestrator o --item "$I" --stop spec --checkout "$tmp/colink" --add-dir "$tmp/A/../B"); launch a-13
check "link and .. resolved in the settings" 0 0 "$(setting "$tmp/args-a-13" | jq -c '.permissions.additionalDirectories')" "[\"$tmp/co\",\"$tmp/B\"]"
check "checkout line holds the resolved path" 0 0 "$(grep '^checkout:' "$(plp)")" "checkout: $tmp/co"
[ "$(grep -c colink "$(plp)")" = 0 ] && pass=$((pass+1)) || { fail=$((fail+1)); echo "FAIL: link name left in the first message"; }
wide() { # expected-substring, then pr-session folder args; HOME and --dir set by the caller's env
  out=$(run --role author --window a-14 --dir "$tmp/ws" --orchestrator o --item "$I" --stop spec "${@:2}"); rc=$?
  check "too wide: ${*:2}" 1 $rc "$out" "$1"
  [ "$(none a-14)" = 0 ] && pass=$((pass+1)) || { fail=$((fail+1)); echo "FAIL: too-wide refusal wrote a prompt"; rm -rf "$st/prompts/a-14".*; }
}
mkdir -p "$tmp/hh/home" "$tmp/ws/inside"
wide "too wide to grant: /" --add-dir /
HOME="$tmp/hh/home" wide "too wide" --add-dir "$tmp/hh/home"
HOME="$tmp/hh/home" wide "too wide" --checkout "$tmp/hh"
HOME="$tmp/hh/home" wide "too wide" --add-dir "$tmp/hh/home/.."
wide "too wide to grant: //" --add-dir //
wide "too wide" --add-dir "/$tmp"   # //<tmp>: an ancestor of --dir
up=$(printf '%s' "$tmp/hh/home" | tr a-z A-Z)
if [ -d "$up" ]; then HOME="$tmp/hh/home" wide "too wide" --add-dir "$up"; else echo "skip: case-sensitive filesystem"; fi
mkdir -p "$tmp/cdp/ws" "$tmp/x/ws"   # a relative --dir is resolved where pr-session runs, never through CDPATH
out=$(cd "$tmp/x" && CDPATH="$tmp/cdp" "$BASH" "$ps" --state-dir "$st" --role author --window a-14 --dir ws --orchestrator o --item "$I" --stop spec --add-dir "$tmp/x" 2>&1); rc=$?
check "CDPATH doesn't change the resolved --dir" 1 $rc "$out" "too wide"
mkdir "$tmp/noenter"; chmod 000 "$tmp/noenter"
if ! ( cd "$tmp/noenter" ) 2>/dev/null; then
  out=$(au --add-dir "$tmp/noenter"); check "folder that can't be entered refused" 1 $? "$out" "can't resolve folder"
else echo "skip: running as a user who can enter a mode-000 folder"; fi
out=$(HOME="$tmp/missinghome" au --add-dir "$tmp/A"); check "missing home folder refused" 1 $? "$out" "can't resolve the home folder"
if ! ( cd "$tmp/noenter" ) 2>/dev/null; then
  out=$(HOME="$tmp/noenter" au --add-dir "$tmp/A"); check "home folder that can't be entered refused" 1 $? "$out" "can't resolve the home folder"
fi
chmod 700 "$tmp/noenter"
out=$(HOME="$tmp/missinghome" run --role intake --window intake-h --dir "$tmp/ws" --orchestrator o --print); check "no folders: an unresolvable home doesn't matter" 2 $? "$out" "pr-workflow:pr-intake"
mkdir -p "$tmp/norp"; for c in bash jq grep sed cat mkdir mktemp tr env pwd; do ln -sf "$(command -v $c)" "$tmp/norp/$c"; done
out=$(PATH="$tmp/norp" au --add-dir "$tmp/A"); check "folders without realpath refused" 1 $? "$out" "realpath not found"
out=$(PATH="$tmp/norp" run --role intake --window intake-r --dir "$tmp/ws" --orchestrator o --print); check "no folders: realpath not needed" 2 $? "$out" "pr-workflow:pr-intake"
# A realpath that keeps a leading // (as busybox does for some paths): still folded.
mkdir -p "$tmp/rp2"; printf '#!/bin/bash\nr=$(command -p realpath "$1") || exit 1\nprintf "/%%s\\n" "$r"\n' > "$tmp/rp2/realpath"; chmod +x "$tmp/rp2/realpath"
PATH="$tmp/rp2:$PATH" wide "too wide to grant: /" --add-dir /
PATH="$tmp/rp2:$PATH" wide "too wide" --add-dir "$tmp"
# Only the home folder or only --dir comes back with //: the folders around them are still too wide.
mkdir -p "$tmp/rp3"; printf '#!/bin/bash\nr=$(command -p realpath "$1") || exit 1\nif [ "$r" = "$(command -p realpath "$RP_TARGET")" ]; then r=/$r; fi\nprintf "%%s\\n" "$r"\n' > "$tmp/rp3/realpath"; chmod +x "$tmp/rp3/realpath"
RP_TARGET="$tmp/hh/home" PATH="$tmp/rp3:$PATH" HOME="$tmp/hh/home" wide "too wide" --checkout "$tmp/hh"
RP_TARGET="$tmp/ws" PATH="$tmp/rp3:$PATH" HOME="" wide "too wide" --add-dir "$tmp"
out=$(PATH="$tmp/rp2:$PATH" run --role author --window a-16 --dir "$tmp/ws" --orchestrator o --item "$I" --stop spec --add-dir "$tmp/A"); launch a-16
check "leading // folded in the grant" 0 0 "$(setting "$tmp/args-a-16" | jq -c '.permissions.additionalDirectories')" "[\"$tmp/A\"]"
# C1 controls and U+2028 are control characters too.
mkdir -p "$tmp/c1"$'\xc2\x85' "$tmp/ls"$'\xe2\x80\xa8' 2>/dev/null
if [ -d "$tmp/c1"$'\xc2\x85' ]; then
  out=$(au --add-dir "$tmp/c1"$'\xc2\x85'); check "C1 control refused" 1 $? "$out" "control character"
  out=$(au --add-dir "$tmp/ls"$'\xe2\x80\xa8'); check "U+2028 refused" 1 $? "$out" "control character"
  ln -s "$tmp/c1"$'\xc2\x85' "$tmp/toc1"
  out=$(au --add-dir "$tmp/toc1"); check "link resolving to a C1 name refused" 1 $? "$out" "control character"
else echo "skip: this filesystem refuses the C1/U+2028 names"; fi
mkdir -p "$tmp/ok"$'\xc5\xbe'; out=$(au --add-dir "$tmp/ok"$'\xc5\xbe' --print); check "other non-ASCII still accepted" 2 $? "$out" "pr-workflow:pr-author"
ln -s / "$tmp/rootlink"; wide "too wide to grant: $tmp/rootlink (/)" --add-dir "$tmp/rootlink"
HOME="" wide "too wide" --add-dir "$tmp"  # an ancestor of --dir; an empty HOME skips the home check
out=$(HOME="$tmp/hh/home" run --role author --window a-15 --dir "$tmp/ws" --orchestrator o --item "$I" --stop spec --add-dir "$tmp/ws" --add-dir "$tmp/ws/inside" --add-dir "$tmp/A"); launch a-15
check "--dir itself, inside and beside it are allowed" 0 0 "$(setting "$tmp/args-a-15" | jq -c '.permissions.additionalDirectories')" "[\"$tmp/ws\",\"$tmp/ws/inside\",\"$tmp/A\"]"
mkdir "$tmp/n"$'\n'"l" && ln -s "$tmp/n"$'\n'"l" "$tmp/nllink"
out=$(au --add-dir "$tmp/nllink"); check "resolved path with a control character refused" 1 $? "$out" "control character"
uni="$tmp/žlté ú"; mkdir -p "$uni"
out=$(run --role author --window a-12 --dir "$tmp/ws" --orchestrator o --item "$I" --stop spec --add-dir "$uni"); launch a-12
[ "$(setting "$tmp/args-a-12" | jq -r '.permissions.additionalDirectories[0]')" = "$uni" ] && pass=$((pass+1)) || { fail=$((fail+1)); echo "FAIL: valid non-ASCII folder not kept unchanged"; }
out=$(run --role intake --window intake-x --dir "$tmp/ws" --orchestrator o); launch intake-x
same_settings "$tmp/args-intake-x" "$lean" && pass=$((pass+1)) || { fail=$((fail+1)); echo "FAIL: intake settings changed: $(setting "$tmp/args-intake-x")"; }
out=$(run --role orchestrator --window orchestrator-9 --dir "$tmp/ws" --orchestrator o --tracker "$I"); launch orchestrator-9
same_settings "$tmp/args-orchestrator-9" "$lean" && pass=$((pass+1)) || { fail=$((fail+1)); echo "FAIL: successor settings changed"; }
out=$(run --role author --window a-10 --dir "$tmp/ws" --orchestrator o --item "$I" --stop spec); launch a-10
same_settings "$tmp/args-a-10" "$lean" && pass=$((pass+1)) || { fail=$((fail+1)); echo "FAIL: author without folders: settings changed"; }

# Lean and full starts (#89): every role, with folders, in manual mode.
for r in intake orchestrator author; do
  extra=(); [ "$r" = author ] && extra=(--item "$I" --stop spec)
  out=$(run --role "$r" --window "l-$r" --dir "$tmp/ws" --orchestrator o ${extra[@]+"${extra[@]}"}); launch "l-$r"
  ok "[89] $r: lean settings" same_settings "$tmp/args-l-$r" "$lean"
  ok "[89] $r: --no-chrome" grep -qx -- --no-chrome "$tmp/args-l-$r"
  check "[89] $r: start line" 0 0 "$(grep '^start:' "$(plp)")" "start: lean"
  out=$(run --role "$r" --window "f-$r" --dir "$tmp/ws" --orchestrator o --full-start ${extra[@]+"${extra[@]}"}); launch "f-$r"
  [ "$(setting "$tmp/args-f-$r")" = "$today" ]; ok "[89] $r: a full start has today's settings, byte for byte" [ $? = 0 ]
  no "[89] $r: a full start has no --no-chrome" grep -qx -- --no-chrome "$tmp/args-f-$r"
  check "[89] $r: full start line" 0 0 "$(grep '^start:' "$(plp)")" "start: full"
done
out=$(run --role author --window f-co --dir "$tmp/ws" --orchestrator o --item "$I" --stop spec --checkout "$tmp/co" --full-start); launch f-co
ok "[89] full start with a folder: today's settings plus the folder" same_settings "$tmp/args-f-co" \
  "$(printf '%s' "$today" | jq -c --arg c "$tmp/co" '.permissions.additionalDirectories = [$c]')"
out=$(run --role author --window l-co --dir "$tmp/ws" --orchestrator o --item "$I" --stop spec --checkout "$tmp/co"); launch l-co
ok "[89] lean start with a folder: the lean set plus the folder" same_settings "$tmp/args-l-co" \
  "$(printf '%s' "$lean" | jq -c --arg c "$tmp/co" '.permissions.additionalDirectories = [$c]')"
out=$(unset TMUX; run --role intake --window l-m --dir "$tmp/ws" --orchestrator o); printed l-m "$out"
ok "[89] manual mode: lean settings" same_settings "$tmp/args-l-m-manual" "$lean"
ok "[89] manual mode: --no-chrome" grep -qx -- --no-chrome "$tmp/args-l-m-manual"
out=$(unset TMUX; run --role intake --window f-m --dir "$tmp/ws" --orchestrator o --full-start); printed f-m "$out"
ok "[89] manual full start: today's settings" same_settings "$tmp/args-f-m-manual" "$today"
no "[89] manual full start: no --no-chrome" grep -qx -- --no-chrome "$tmp/args-f-m-manual"
# The first orchestrator, as the README starts it (criterion 5).
out=$(run --role orchestrator --window orchestrator --orchestrator orchestrator --dir "$tmp/ws"); launch orchestrator
ok "[89] first orchestrator: lean settings" same_settings "$tmp/args-orchestrator" "$lean"
no "[89] no settings file written" [ -e "$CLAUDE_CONFIG_DIR/settings.json" ]
# A preamble with a start: line of its own: the last line is this start's.
mkdir -p "$tmp/wsp/.claude/pr-workflow"; echo "start: full" > "$tmp/wsp/.claude/pr-workflow/preamble.md"
out=$(run --role intake --window l-p --dir "$tmp/wsp" --orchestrator o)
[ "$(grep '^start:' "$(plp)" | tail -1)" = "start: lean" ]; ok "[89] the last start: line is this start's" [ $? = 0 ]

# The added-folder trust prompt (criterion 6), as Claude Code 2.1.336 shows it.
added='Adding a new directory: /x/wt. This directory is part of the repository at /x/main. Trusting it trusts that whole repository ...
Is this a directory you created or one you trust?'
out=$(FAKE_PANE="$added" run --role author --window a-11 --dir "$tmp/ws" --orchestrator o --item "$I" --stop spec --checkout "$tmp/co"); rc=$?
check "added-folder prompt exits 5" 5 $rc "$out" 'TRUST PROMPT in window a-11 (@9): an added folder isn'"'"'t trusted; the owner must answer it there (README "Trust")'
unset PR_SESSION_CLAUDE

# Every pr-session command the orchestrator skill gives is accepted (placeholders filled in).
unset TMUX
cmds=$(grep -o '`pr-session --role [^`]*`' "$here/skills/pr-orchestrator/SKILL.md" | tr -d '`' | grep -- --window | sort -u)
[ "$(printf '%s\n' "$cmds" | grep -c .)" -ge 3 ] && pass=$((pass+1)) || { fail=$((fail+1)); echo "FAIL: expected the author, intake and successor commands in the skill"; }
printf '%s\n' "$cmds" | while IFS= read -r c; do
  c=${c//<workspace>/$tmp/ws}; c=${c//<this session\'s name>/orchestrator}; c=${c//<your name>/orchestrator}
  c=${c//<name>/a-9}; c=${c//<issue-url>/$I}; c=${c//<stop>/spec}; c=${c//<url>/$I}; c=${c//orchestrator-<n>/orchestrator-2}
  c=$(printf '%s' "$c" | sed -E 's/ \[[^]]*\]//g')
  case "$c" in *'<'*) echo "FAIL: unfilled placeholder in skill command: $c"; exit 1 ;; esac
  eval "\"\$BASH\" \"\$ps\" --state-dir \"\$st\" ${c#pr-session }" >/dev/null 2>&1; rc=$?
  [ "$rc" = 2 ] || { echo "FAIL: skill command refused (exit $rc): $c"; exit 1; }
done && pass=$((pass+1)) || fail=$((fail+1))
# Second pass: every optional group kept, its placeholders filled.
printf '%s\n' "$cmds" | while IFS= read -r c; do
  c=${c//<workspace>/$tmp/ws}; c=${c//<this session\'s name>/orchestrator}; c=${c//<your name>/orchestrator}
  c=${c//<comment-url>/https://github.com/o/r/issues/5#issuecomment-1}; c=${c//<pr-url>/https://github.com/o/r/pull/2}
  c=${c//<dir>/$tmp/co}; c=${c//<name>/a-9}; c=${c//<issue-url>/$I}; c=${c//<stop>/implementation}; c=${c//<url>/$I}
  c=${c//orchestrator-<n>/orchestrator-2}
  c=$(printf '%s' "$c" | sed -E 's/\[([^]]*)\]/\1/g')
  case "$c" in *'<'*|*'['*) echo "FAIL: unfilled placeholder in skill command: $c"; exit 1 ;; esac
  eval "\"\$BASH\" \"\$ps\" --state-dir \"\$st\" ${c#pr-session }" >/dev/null 2>&1; rc=$?
  [ "$rc" = 2 ] || { echo "FAIL: skill command (groups kept) refused (exit $rc): $c"; exit 1; }
done && pass=$((pass+1)) || fail=$((fail+1))
printf '%s\n' "$cmds" | grep -q -- '--add-dir <dir>' && pass=$((pass+1)) || { fail=$((fail+1)); echo "FAIL: the skill's author command lacks [--add-dir <dir>]"; }

# Profiles (#74). Spec criteria numbers in brackets.
P="$XDG_CONFIG_HOME/pr-workflow/profiles"; mkdir -p "$P" "$CLAUDE_CONFIG_DIR"; chmod 700 "$P"
mkprof() { printf '%s\n' "$2" > "${P:?}/$1.json"; chmod 600 "${P:?}/$1.json"; }
A='{"author_repos":"o/a1","intake_repos":"o/a1, o/a2","gate_status":"ga","standing_merge":true,"standing_triage":true,"bot_logins":"ba[bot]","tracker_repo":"o/at"}'
B='{"author_repos":"o/b1","intake_repos":"o/b1","gate_status":"gb","standing_merge":false,"standing_triage":false,"bot_logins":"bb[bot]","tracker_repo":""}'
mkprof a "$A"; mkprof b "$B"
echo '{"pluginConfigs":{"pr-workflow@m":{"options":{"intake_repos":"o/u1","tracker_repo":"o/ut","standing_merge":true}}}}' > "$CLAUDE_CONFIG_DIR/settings.json"
pid=(--plugin-id pr-workflow@m)
pa() { run --role author --item "$I" --stop spec --dir "$tmp/ws" "$@"; }
cat > "$tmp/bin/claude-stub" <<'EOF2'
#!/bin/bash
printf '%s\n' "$@" > "$ARGS_OUT"
printf '%s' "${PR_WORKFLOW_PROFILE-unset}" > "$ARGS_OUT.env"
EOF2
export PR_SESSION_CLAUDE="$tmp/bin/claude-stub"
pres=$(cd -P "$P" && pwd); sres=$(cd -P "$st" && pwd)

# [1] full mode: pluginConfigs, deny rules, the variable, the profile line.
export TMUX=fake; : > "$LOG"
out=$(pa --profile a "${pid[@]}" --window a-w1 --orchestrator a-orchestrator); rc=$?
check "[1] profiled full start" 0 $rc "$out" "started @9 a-w1"
launch a-w1; s=$(setting "$tmp/args-a-w1")
check "[1] pluginConfigs = a's values + the default budget + an empty end check + profile" 0 0 "$(printf '%s' "$s" | jq -c '.pluginConfigs["pr-workflow@m"].options')" "$(printf '%s' "$A" | jq -c '. + {standing_decisions:false, context_budget_tokens:400000, end_check:"", gate_app_client_id:"", gate_app_key_file:"", author_login:"", author_app_client_id:"", author_app_key_file:"", push_app_client_id:"", push_app_key_file:"", fork_owner:"", owner_login:"", author_sandbox:"", profile:"a"}')"
check "[1] only the plugin's key" 0 0 "$(printf '%s' "$s" | jq -c '.pluginConfigs | keys')" '["pr-workflow@m"]'
check "[1] deny on the profiles folder" 0 0 "$(printf '%s' "$s" | jq -r '.permissions.deny[]')" "Edit(/$pres/**)"
check "[1] deny on the state folder" 0 0 "$(printf '%s' "$s" | jq -r '.permissions.deny[]')" "Edit(/$sres/**)"
check "[1] a profiled start is lean too (#89)" 0 0 "$(printf '%s' "$s" | jq -c '[.disableClaudeAiConnectors, .enableArtifact, .disableWorkflows, .skillListingMaxDescChars, (.skillOverrides | length), (.permissions.deny | index("ScheduleWakeup") != null)]')" "[true,false,true,100,16,true]"
check "[1] deny keeps the agent rules" 0 0 "$(printf '%s' "$s" | jq -r '.permissions.deny[0]')" "Agent(pr-workflow:pr-author)"
check "[1] launcher exports the variable" 0 0 "$(cat "$(pl)")" "export PR_WORKFLOW_PROFILE=a"
check "[1] the session gets the variable" 0 0 "$(cat "$tmp/args-a-w1.env")" "a"
check "[1] profile line after orchestrator" 0 0 "$(grep -A1 '^orchestrator:' "$(plp)")" "profile: a"
# A profiled start's launcher cleans PATH too (#132; the other cases are at the end).
cat > "$tmp/bin/path-stub" <<'EOF2'
#!/bin/bash
printf '%s' "$PATH" > "$PATH_OUT"
EOF2
chmod +x "$tmp/bin/path-stub"
out=$(PR_SESSION_CLAUDE="$tmp/bin/path-stub" pa --profile a "${pid[@]}" --window a-path --orchestrator a-orchestrator); check "[132] profiled start" 0 $? "$out" "started @9 a-path"
base="$tmp/bin:/usr/bin:/bin:/usr/sbin:/sbin"   # not this shell's PATH: in a session it may hold plugin folders itself
PATH_OUT="$tmp/path-a" PATH="$base:/c/plugins/cache/m/pr-workflow/0.21.0/bin" bash "$(pl)" </dev/null >/dev/null 2>&1
ok "[132] profiled: the plugin folder is gone, the rest is the same" [ "$(cat "$tmp/path-a")" = "$base" ]
check "[1] no tmux set-environment" 0 0 "$(grep -c set-environment "$LOG")" "0"
# [2] manual mode.
unset TMUX
out=$(pa --profile a "${pid[@]}" --window a-m1 --orchestrator a-orchestrator); rc=$?
check "[2] manual mode sets the variable" 2 $rc "$out" "PR_WORKFLOW_PROFILE=a "
case "$(pm "$out")" in "$st"/prompts/a-m1.??????/prompt.md) pass=$((pass+1)) ;; *) fail=$((fail+1)); echo "FAIL: [2] manual prompt not in its own folder: $(pm "$out")" ;; esac
printed a-m1 "$out"
check "[2] the printed command passes the variable" 0 0 "$(cat "$tmp/args-a-m1-manual.env")" "a"
check "[2] same pluginConfigs as full mode" 0 0 "$(setting "$tmp/args-a-m1-manual" | jq -c .pluginConfigs)" "$(printf '%s' "$s" | jq -c .pluginConfigs)"
# The context budget (#81): optional in a profile, passed when present.
mkprof a "$(printf '%s' "$A" | jq -c '. + {context_budget_tokens:300000}')"
export TMUX=fake
out=$(pa --profile a "${pid[@]}" --window a-w2 --orchestrator a-orchestrator); rc=$?
check "[81] profile with a budget starts" 0 $rc "$out" "started @9 a-w2"
launch a-w2
check "[81] the profile's budget is passed" 0 0 "$(setting "$tmp/args-a-w2" | jq -c '.pluginConfigs["pr-workflow@m"].options.context_budget_tokens')" "300000"
# The end check (#65): optional in a profile, passed when present.
mkprof a "$(printf '%s' "$A" | jq -c '. + {end_check:"test -f .done"}')"
out=$(pa --profile a "${pid[@]}" --window a-w3 --orchestrator a-orchestrator); rc=$?
check "#65 profile with an end check starts" 0 $rc "$out" "started @9 a-w3"
launch a-w3
check "#65 the profile's end check is passed" 0 0 "$(setting "$tmp/args-a-w3" | jq -r '.pluginConfigs["pr-workflow@m"].options.end_check')" "test -f .done"
# standing_decisions (#54): optional, passed as given, and false (never the user settings' value) when absent.
cp "$CLAUDE_CONFIG_DIR/settings.json" "$tmp/us-sd.json"
jq -c '.pluginConfigs["pr-workflow@m"].options += {standing_decisions:true}' "$tmp/us-sd.json" > "$CLAUDE_CONFIG_DIR/settings.json"
si=0
for v in '{standing_decisions:true}=true' '{standing_decisions:false}=false' '{}=false'; do
  si=$((si+1)); mkprof a "$(printf '%s' "$A" | jq -c ". + ${v%%=*}")"
  out=$(pa --profile a "${pid[@]}" --window a-s$si --orchestrator a-orchestrator); rc=$?
  check "#54 profile ${v%%=*} starts" 0 $rc "$out" "started @9 a-s$si"
  launch a-s$si
  check "#54 profile ${v%%=*} passes ${v#*=}" 0 0 "=$(setting "$tmp/args-a-s$si" | jq -c '.pluginConfigs["pr-workflow@m"].options.standing_decisions')=" "=${v#*=}="
done
mv "$tmp/us-sd.json" "$CLAUDE_CONFIG_DIR/settings.json"
# The gate App: both options or neither; a profile without them never gets the user settings' App.
app_opts() { setting "$tmp/args-$1" | jq -c '.pluginConfigs["pr-workflow@m"].options | [.gate_app_client_id, .gate_app_key_file]'; }
cp "$CLAUDE_CONFIG_DIR/settings.json" "$tmp/us-gate.json"
jq -c '.pluginConfigs["pr-workflow@m"].options += {gate_app_client_id:"Iv1.user", gate_app_key_file:"/user/key.pem"}' "$tmp/us-gate.json" > "$CLAUDE_CONFIG_DIR/settings.json"
gi=0
for v in '{gate_app_client_id:"Iv1.a", gate_app_key_file:"/k/a b.pem"}=["Iv1.a","/k/a b.pem"]' '{gate_app_client_id:"", gate_app_key_file:""}=["",""]' '{gate_app_client_id:""}=["",""]' '{}=["",""]'; do
  gi=$((gi+1)); mkprof a "$(printf '%s' "$A" | jq -c ". + ${v%%=*}")"
  out=$(pa --profile a "${pid[@]}" --window a-g$gi --orchestrator a-orchestrator); rc=$?
  check "gate App ${v%%=*} starts" 0 $rc "$out" "started @9 a-g$gi"
  launch a-g$gi; check "gate App ${v%%=*} is passed" 0 0 "$(app_opts a-g$gi)" "${v#*=}"
done
cp "$tmp/us-gate.json" "$CLAUDE_CONFIG_DIR/settings.json"
unset TMUX; mkprof a "$A"
# [3] bad profiles: nothing written.
bad() { # label expected-substring
  out=$(pa --profile z "${pid[@]}" --window z-x --orchestrator z-o); rc=$?
  check "[3] $1" 1 $rc "$out" "$2"
  [ "$(none z-x)" = 0 ] && pass=$((pass+1)) || { fail=$((fail+1)); echo "FAIL: [3] $1 wrote a prompt"; }
  rm -f "${P:?}/z.json"
}
bad "missing profile" "no file"
mkprof z "$A"; mv "$P/z.json" "$tmp/zreal.json"; ln -s "$tmp/zreal.json" "$P/z.json"; bad "link" "is a link"
mkprof z "$A"; chmod 620 "$P/z.json"; bad "group-writable" "writable by group or others; fix: chmod go-w '$P/z.json'"
mkprof z "$A"; chmod 602 "$P/z.json"; bad "world-writable" "writable by group or others; fix: chmod go-w '$P/z.json'"
mkprof z "$A"; chmod 770 "$P"; bad "group-writable folder" "writable by group or others; fix: chmod go-w '$P'"; chmod 700 "$P"
mkprof z 'not json'; bad "not JSON" "isn't valid JSON"
mkprof z '[1]'; bad "not an object" "not a JSON object"
mkprof z "$A$B"; bad "two JSON values" "not one JSON object"
mkprof z "$(printf '%s' "$A" | jq -c '.gate_status = "g\u2028x"')"; bad "U+2028 in a value" "gate_status has a control character"
mkprof z ''; bad "empty file" "not one JSON object"
mkprof z "$(printf '%s' "$A" | jq -c 'del(.bot_logins)')"; bad "missing key" "missing key bot_logins"
mkprof z "$(printf '%s' "$A" | jq -c '. + {profile:"z"}')"; bad "extra key" "unknown key profile"
mkprof z "$(printf '%s' "$A" | jq -c '.standing_merge = "true"')"; bad "wrong type" "standing_merge must be true or false"
for v in '"300000"' 50000 300000.5 1e12 null; do
  mkprof z "$(printf '%s' "$A" | jq -c ".context_budget_tokens = $v")"; bad "budget $v" "context_budget_tokens must be a whole number from 100000 to below 1e12"
done
for v in '"true"' 1 null; do
  mkprof z "$(printf '%s' "$A" | jq -c ".standing_decisions = $v")"; bad "standing_decisions $v" "standing_decisions must be true or false"
done
mkprof z "$(printf '%s' "$A" | jq -c '.end_check = 7')"; bad "end check not a string" "end_check must be a string without control characters"
mkprof z "$(printf '%s' "$A" | jq -c '.end_check = "a\nb"')"; bad "end check with a newline" "end_check must be a string without control characters"
for v in '{gate_app_client_id:"x"}' '{gate_app_key_file:"/k"}' '{gate_app_client_id:"x", gate_app_key_file:""}' '{gate_app_client_id:"", gate_app_key_file:"/k"}'; do
  mkprof z "$(printf '%s' "$A" | jq -c ". + $v")"; bad "gate App $v" "go together"
done
for v in '"a\nb"' '"a\u2028b"' '"a'"'"'b"' 7 null; do
  mkprof z "$(printf '%s' "$A" | jq -c --argjson v "$v" '. + {gate_app_client_id:$v, gate_app_key_file:"/k"}')"; bad "gate App client ID $v" "gate_app_client_id must be a string without control characters or a single quote"
done
for v in '"/a\nb"' '"/a'"'"'b"' false; do
  mkprof z "$(printf '%s' "$A" | jq -c --argjson v "$v" '. + {gate_app_client_id:"x", gate_app_key_file:$v}')"; bad "gate App key file $v" "gate_app_key_file must be a string without control characters or a single quote"
done
mkprof z "$(printf '%s' "$A" | jq -c '. + {gate_app_client_id:"Iv1.a ", gate_app_key_file:"/k"}')"; bad "gate App client ID pr-gate refuses" "gate_app_client_id may hold only"
mkprof z "$(printf '%s' "$A" | jq -c '. + {gate_app_client_id:"x", gate_app_key_file:"k.pem"}')"; bad "gate App relative key path" "gate_app_key_file must be an absolute path"
mkprof z "$(printf '%s' "$A" | jq -c '.intake_repos = 7')"; bad "repo list not a string" "intake_repos must be a string"
mkprof z "$(printf '%s' "$A" | jq -c '.intake_repos = "o/z1, not a repo"')"; bad "bad repo entry" "bad repo not a repo"
mkprof z "$(printf '%s' "$A" | jq -c '.tracker_repo = "x"')"; bad "bad tracker" "bad tracker_repo x"
mkprof z "$(printf '%s' "$A" | jq -c '.gate_status = "a\nb"')"; bad "control character" "gate_status has a control character"
mkprof z "$(printf '%s' "$A" | jq -c '.gate_status = "owner\u0027s"')"; bad "single quote in the gate" "gate_status has a single quote"
mkprof z '{"author_repos":"","intake_repos":"","gate_status":"","standing_merge":false,"standing_triage":false,"bot_logins":"","tracker_repo":""}'; bad "empty tracker" "no tracker"
for n in a-b a.b; do
  out=$(pa --profile "$n" "${pid[@]}" --window "$n-x" --orchestrator "$n-o"); check "[3] profile name $n refused" 1 $? "$out" "--profile must match"
done
# The folders above the profiles: owned by the user or root, not writable by others
# unless sticky; a linked profiles folder is checked where it points.
chmod 777 "$XDG_CONFIG_HOME"
out=$(pa --profile a "${pid[@]}" --window a-x --orchestrator a-o); check "[3] writable folder above the profiles" 1 $? "$out" "a folder above the profiles"
chmod 1777 "$XDG_CONFIG_HOME"
out=$(pa --profile a "${pid[@]}" --window a-x --orchestrator a-o); check "[3] sticky folder above is fine" 2 $? "$out" ""
chmod 775 "$XDG_CONFIG_HOME"
out=$(pa --profile a "${pid[@]}" --window a-x --orchestrator a-o); check "[3] group-writable folder above (umask 002)" 1 $? "$out" "fix: chmod go-w '$XDG_CONFIG_HOME'"
chmod 755 "$XDG_CONFIG_HOME"
mkdir -p "$tmp/xdg2/pr-workflow" "$tmp/realprof"; chmod 700 "$tmp/realprof"; cp -p "$P/a.json" "$P/b.json" "$tmp/realprof/"
ln -s "$tmp/realprof" "$tmp/xdg2/pr-workflow/profiles"
out=$(XDG_CONFIG_HOME="$tmp/xdg2" pa --profile a "${pid[@]}" --window a-x --orchestrator a-o); check "[3] linked profiles folder: its target is checked" 2 $? "$out" "$(cd -P "$tmp/realprof" && pwd)/"
chmod 777 "$tmp/realprof"
out=$(XDG_CONFIG_HOME="$tmp/xdg2" pa --profile a "${pid[@]}" --window a-x --orchestrator a-o); check "[3] linked to a writable folder" 1 $? "$out" "the profiles folder"
chmod 700 "$tmp/realprof"
out=$(pa --profile a "${pid[@]}" --state-dir "$tmp/sd"$'\n'"b" --window a-x --orchestrator a-o); check "[3] state folder with a control character" 1 $? "$out" "control character"
[ ! -e "$tmp/sd"$'\n'"b" ] && pass=$((pass+1)) || { fail=$((fail+1)); echo "FAIL: [3] refused start created the state folder"; }
out=$(pa --profile A "${pid[@]}" --window A-x --orchestrator A-o); check "[3] a name differing only in case is no profile" 1 $? "$out" "no profile A"
ln -s "$P/a.json" "$P/sl.json"
out=$(pa --profile a "${pid[@]}" --window a-x --orchestrator a-o); check "[3] a link to the own profile is refused" 1 $? "$out" "is a link"
rm -f "${P:?}/sl.json"
if [ "$(id -u)" != 0 ]; then
  chmod 600 "$XDG_CONFIG_HOME/pr-workflow"
  out=$(run --role intake --window intake --dir "$tmp/ws" --orchestrator o "${pid[@]}" --print); check "[3] a folder above the profiles can't be searched" 1 $? "$out" "can't tell whether"
  chmod 700 "$XDG_CONFIG_HOME/pr-workflow"
  chmod 600 "$CLAUDE_CONFIG_DIR"
  out=$(pa --profile a "${pid[@]}" --window a-x --orchestrator a-o); check "[3] the user settings folder can't be searched" 1 $? "$out" "can't tell whether $CLAUDE_CONFIG_DIR/settings.json"
  chmod 700 "$CLAUDE_CONFIG_DIR"
  chmod 000 "$P"
  out=$(run --role intake --window intake --dir "$tmp/ws" --orchestrator o "${pid[@]}" --print); check "[3] a profiles folder that can't be listed" 1 $? "$out" "isn't a folder you can list"
  chmod 700 "$P"
else echo "skip: root can list any folder"; fi
# [4] names must start with the profile.
out=$(pa --profile a "${pid[@]}" --window w1 --orchestrator a-o); check "[4] window prefix" 1 $? "$out" "--window must start with a-"
out=$(pa --profile a "${pid[@]}" --window a-w --orchestrator orchestrator); check "[4] orchestrator prefix" 1 $? "$out" "--orchestrator must start with a-"
out=$(pa --profile a "${pid[@]}" --window a- --orchestrator a-o); check "[4] bare prefix" 1 $? "$out" "--window must start with a-"
# [5] overlap with other sources.
mkprof c "$(printf '%s' "$B" | jq -c '.intake_repos = "O/A2"')"
out=$(pa --profile a "${pid[@]}" --window a-x --orchestrator a-o); check "[5] intake shared with a profile" 1 $? "$out" "intake repo o/a2 is also in profile c"
mkprof c "$(printf '%s' "$B" | jq -c '.intake_repos = "o/c1" | .tracker_repo = "o/AT"')"
out=$(pa --profile a "${pid[@]}" --window a-x --orchestrator a-o); check "[5] tracker shared with a profile" 1 $? "$out" "tracker repo o/at is also profile c's tracker"
mkprof c "$(printf '%s' "$B" | jq -c '.intake_repos = "" | .tracker_repo = "o/c1" | .author_repos = "o/a1"')"
out=$(pa --profile a "${pid[@]}" --window a-x --orchestrator a-o); check "[5] author_repos may overlap" 2 $? "$out" ""
rm -f "${P:?}/c.json"
cp "$CLAUDE_CONFIG_DIR/settings.json" "$tmp/us.json"
echo '{"pluginConfigs":{"pr-workflow@m":{"options":{"intake_repos":"o/x, o/a1"}}}}' > "$CLAUDE_CONFIG_DIR/settings.json"
out=$(pa --profile a "${pid[@]}" --window a-x --orchestrator a-o); check "[5] intake shared with user settings" 1 $? "$out" "intake repo o/a1 is also in user settings"
echo '{"pluginConfigs":{"pr-workflow@m":{"options":{"intake_repos":"o/x","tracker_repo":"o/at"}}}}' > "$CLAUDE_CONFIG_DIR/settings.json"
out=$(pa --profile a "${pid[@]}" --window a-x --orchestrator a-o); check "[5] tracker shared with user settings" 1 $? "$out" "tracker repo o/at is also user settings (pr-workflow@m)'s tracker"
echo '{"pluginConfigs":{"pr-workflow@other":{"options":{"intake_repos":"o/a1"}}}}' > "$CLAUDE_CONFIG_DIR/settings.json"
out=$(pa --profile a "${pid[@]}" --window a-x --orchestrator a-o); check "[5] another pr-workflow id's values count too" 1 $? "$out" "intake repo o/a1 is also in user settings (pr-workflow@other)"
printf '%s\n' '{"pluginConfigs":{"pr-workflow@x\to/zz":{"options":{"intake_repos":"o/x"}}}}' > "$CLAUDE_CONFIG_DIR/settings.json"
out=$(pa --profile a "${pid[@]}" --window a-x --orchestrator a-o); check "[5] a malformed pr-workflow key refuses" 1 $? "$out" "a pluginConfigs key that isn't pr-workflow@<marketplace>"
printf '%s\n' '{"pluginConfigs":{"pr-workflow@m\n":{"options":{"intake_repos":"o/a1"}}}}' > "$CLAUDE_CONFIG_DIR/settings.json"
out=$(pa --profile a "${pid[@]}" --window a-x --orchestrator a-o); check "[5] a key ending in a newline refuses" 1 $? "$out" "a pluginConfigs key that isn't"
# A dangling link at the user settings file, or above the profiles folder: can't tell, so refused.
mv "$CLAUDE_CONFIG_DIR/settings.json" "$tmp/us2.json"; ln -s "$tmp/nowhere/settings.json" "$CLAUDE_CONFIG_DIR/settings.json"
out=$(pa --profile a "${pid[@]}" --window a-x --orchestrator a-o); check "[5] a dangling link at the user settings" 1 $? "$out" "can't tell whether"
rm -f "$CLAUDE_CONFIG_DIR/settings.json"; mv "$tmp/us2.json" "$CLAUDE_CONFIG_DIR/settings.json"
out=$(XDG_CONFIG_HOME="$tmp/dangling/cfg" run --role intake --window intake --dir "$tmp/ws" --orchestrator o --print); check "[3/hidden] no profiles anywhere still starts" 2 $? "$out" "--name intake"
: > "$tmp/afile"
out=$(XDG_CONFIG_HOME="$tmp/afile/cfg" run --role intake --window intake --dir "$tmp/ws" --orchestrator o --print); check "[3/hidden] a file above the profiles path: no profiles, starts" 2 $? "$out" "--name intake"
ln -s "$tmp/nowhere" "$tmp/dl"
out=$(XDG_CONFIG_HOME="$tmp/dl/cfg" run --role intake --window intake --dir "$tmp/ws" --orchestrator o --print); check "[3/hidden] a dangling link above the profiles" 1 $? "$out" "can't tell whether"
rm -f "$tmp/dl"
echo '{"pluginConfigs":{"other-plugin@m":{"options":{"intake_repos":"o/a1"}}}}' > "$CLAUDE_CONFIG_DIR/settings.json"
out=$(pa --profile a "${pid[@]}" --window a-x --orchestrator a-o); check "[5] another plugin's values don't count" 2 $? "$out" ""
# An unprofiled start with a wrong --plugin-id still sees the real entry's values.
echo '{"pluginConfigs":{"pr-workflow@m":{"options":{"intake_repos":"o/a1"}}}}' > "$CLAUDE_CONFIG_DIR/settings.json"
out=$(run --role intake --window intake --dir "$tmp/ws" --orchestrator o --plugin-id pr-workflow@wrong --print); check "[5] unprofiled, wrong --plugin-id: still refused" 1 $? "$out" "intake repo o/a1 is also in profile a"
echo '{"pluginConfigs":{"pr-workflow@m":{"options":{"standing_merge":"true","gate_status":7,"intake_repos":"o/x"}}}}' > "$CLAUDE_CONFIG_DIR/settings.json"
out=$(pa --profile a "${pid[@]}" --window a-x --orchestrator a-o); check "[5] user scope: only repo values are checked" 2 $? "$out" ""
echo '{"pluginConfigs":7}' > "$CLAUDE_CONFIG_DIR/settings.json"
out=$(pa --profile a "${pid[@]}" --window a-x --orchestrator a-o); check "[5] user settings of another shape" 1 $? "$out" "user settings: pluginConfigs isn't an object"
echo '{"pluginConfigs":{"pr-workflow@m":{"options":7}}}' > "$CLAUDE_CONFIG_DIR/settings.json"
out=$(pa --profile a "${pid[@]}" --window a-x --orchestrator a-o); check "[5] user options of another shape" 1 $? "$out" "user settings (pr-workflow@m): not a JSON object"
: > "$CLAUDE_CONFIG_DIR/settings.json"
out=$(pa --profile a "${pid[@]}" --window a-x --orchestrator a-o); check "[5] an empty user settings file is no values" 2 $? "$out" ""
ln "$P/a.json" "$P/hl.json"
out=$(pa --profile a "${pid[@]}" --window a-x --orchestrator a-o); check "[5] a hard-linked copy is another profile, so it overlaps" 1 $? "$out" "is also in profile hl"
rm -f "${P:?}/hl.json"
echo '{"pluginConfigs":' > "$CLAUDE_CONFIG_DIR/settings.json"
out=$(pa --profile a "${pid[@]}" --window a-x --orchestrator a-o); check "[5] unparsable user settings" 1 $? "$out" "user settings:"
echo '{"pluginConfigs":{"pr-workflow@m":{"options":{"intake_repos":"bad"}}}}' > "$CLAUDE_CONFIG_DIR/settings.json"
out=$(pa --profile a "${pid[@]}" --window a-x --orchestrator a-o); check "[5] bad user-scope repo" 1 $? "$out" "user settings (pr-workflow@m): bad repo bad"
rm -f "$CLAUDE_CONFIG_DIR/settings.json"
out=$(pa --profile b "${pid[@]}" --window b-x --orchestrator b-o); check "[5] no user settings file" 2 $? "$out" ""
cp "$tmp/us.json" "$CLAUDE_CONFIG_DIR/settings.json"
mkprof c "$(printf '%s' "$B" | jq -c '.intake_repos = "o/c1, , o/c2," | .tracker_repo = ""')"
out=$(pa --profile c "${pid[@]}" --window c-x --orchestrator c-o); check "[5] empty entries skipped; tracker = first non-empty" 2 $? "$out" ""
rm -f "${P:?}/c.json"
mkprof f '{"author_repos":"","intake_repos":"","gate_status":"","standing_merge":false,"standing_triage":false,"bot_logins":"","tracker_repo":""}'
echo '{}' > "$CLAUDE_CONFIG_DIR/settings.json"
out=$(run --role intake --window intake --dir "$tmp/ws" --orchestrator o "${pid[@]}" --print); check "[5] two empty trackers don't clash" 2 $? "$out" ""
rm -f "${P:?}/f.json"
# [6] an unprofiled start while a profile exists.
echo '{"pluginConfigs":{"pr-workflow@m":{"options":{"intake_repos":"o/b1"}}}}' > "$CLAUDE_CONFIG_DIR/settings.json"
out=$(run --role intake --window intake --dir "$tmp/ws" --orchestrator o "${pid[@]}"); check "[6] unprofiled overlap refused" 1 $? "$out" "intake repo o/b1 is also in profile b"
cp "$tmp/us.json" "$CLAUDE_CONFIG_DIR/settings.json"
export TMUX=fake; : > "$LOG"
out=$(run --role intake --window intake --dir "$tmp/ws" --orchestrator o "${pid[@]}"); check "[6] unprofiled start, no overlap" 0 $? "$out" "started @9 intake"
launch intake; s=$(setting "$tmp/args-intake")
check "[6] unprofiled: no pluginConfigs" 0 0 "$(printf '%s' "$s" | jq -c '.pluginConfigs')" "null"
check "[6] unprofiled: deny rules" 0 0 "$(printf '%s' "$s" | jq -r '.permissions.deny[]')" "Edit(/$pres/**)"
check "[6] unprofiled: no variable" 0 0 "$(cat "$tmp/args-intake.env")" "unset"
check "[6] unprofiled: no profile line" 0 0 "$(grep -c '^profile:' "$(plp)")" "0"
unset TMUX
out=$(run --role intake --window intake --dir "$tmp/ws" --orchestrator o); check "[6] unprofiled, profiles, no plugin id" 1 $? "$out" "pass --plugin-id"
# [7] an author-only profile.
mkprof e '{"author_repos":"o/e1","intake_repos":"","gate_status":"","standing_merge":false,"standing_triage":false,"bot_logins":"","tracker_repo":"o/et"}'
out=$(pa --profile e "${pid[@]}" --window e-x --orchestrator e-o); check "[7] author-only profile starts" 2 $? "$out" ""
rm -f "${P:?}/e.json"
# [8] an inherited profile.
out=$(PR_WORKFLOW_PROFILE=a pa --profile b "${pid[@]}" --window b-x --orchestrator b-o); check "[8] another profile refused" 1 $? "$out" "this session runs profile a"
out=$(PR_WORKFLOW_PROFILE=a run --role intake --window intake --dir "$tmp/ws" --orchestrator o "${pid[@]}"); check "[8] no profile refused" 1 $? "$out" "start children with --profile a"
mkdir -p "$tmp/cache/mk/pr-workflow/0.13.0/bin"; cp "$ps" "$tmp/cache/mk/pr-workflow/0.13.0/bin/pr-session"; cp -R "$here/lib" "$tmp/cache/mk/pr-workflow/0.13.0/"
cps() { "$BASH" "$tmp/cache/mk/pr-workflow/0.13.0/bin/pr-session" --state-dir "$st" --role author --item "$I" --stop spec --dir "$tmp/ws" "$@" 2>&1; }
out=$(PR_WORKFLOW_PROFILE=a cps --profile a --window a-x --orchestrator a-o); check "[8] the same profile passes" 2 $? "$out" ""
out=$(PR_WORKFLOW_PROFILE=a pa --profile a "${pid[@]}" --window a-x --orchestrator a-o); check "[8] a profiled session outside the plugin cache" 1 $? "$out" "plugin cache only"
out=$(PR_WORKFLOW_PROFILE=a pa --profile a --window a-x --orchestrator a-o); check "[8] the same, without --plugin-id" 1 $? "$out" "plugin cache only"
out=$(PR_WORKFLOW_PROFILE=a cps --profile a --plugin-id pr-workflow@elsewhere --window a-x --orchestrator a-o); check "[8] a profiled session can't choose the plugin id" 1 $? "$out" "can't choose --plugin-id"
out=$(PR_WORKFLOW_PROFILE=a cps --profile a --plugin-id pr-workflow@mk --window a-x --orchestrator a-o); check "[8] the derived id given again passes" 2 $? "$out" ""
# [9] the plugin id.
out=$(pa --profile a --window a-x --orchestrator a-o); check "[9] no id from a checkout" 1 $? "$out" "pass --plugin-id"
out=$(pa --profile a --plugin-id other --window a-x --orchestrator a-o); check "[9] bad --plugin-id" 1 $? "$out" "--plugin-id must be"
out=$("$BASH" "$tmp/cache/mk/pr-workflow/0.13.0/bin/pr-session" --state-dir "$st" --role author --item "$I" --stop spec --dir "$tmp/ws" --profile a --window a-x --orchestrator a-o 2>&1); rc=$?
check "[9] derived id starts" 2 $rc "$out" ""
printed a-xd "$out"
check "[9] derived id pr-workflow@mk" 0 0 "$(setting "$tmp/args-a-xd-manual" | jq -c '.pluginConfigs | keys')" '["pr-workflow@mk"]'
# [10] the same window name twice (#33).
out1=$(pa --window same --orchestrator o --item https://github.com/o/r/issues/1 "${pid[@]}")
out2=$(pa --window same --orchestrator o --item https://github.com/o/r/issues/2 "${pid[@]}")
p1=$(pm "$out1"); p2=$(pm "$out2")
[ -n "$p1" ] && [ "$p1" != "$p2" ] && pass=$((pass+1)) || { fail=$((fail+1)); echo "FAIL: [10] manual starts share a prompt ($p1, $p2)"; }
check "[10] the first printed command keeps its message" 0 0 "$(cat "$p1")" "item: https://github.com/o/r/issues/1"
export TMUX=fake; : > "$LOG"
FAKE_SESSION=s1 pa --window same2 --orchestrator o "${pid[@]}" >/dev/null; l1=$(pl)
FAKE_SESSION=s2 pa --window same2 --orchestrator o "${pid[@]}" >/dev/null; l2=$(pl)
[ -n "$l1" ] && [ "$l1" != "$l2" ] && [ -f "$l1" ] && [ -f "$l2" ] && pass=$((pass+1)) || { fail=$((fail+1)); echo "FAIL: [10] full starts share a launcher ($l1, $l2)"; }
n=$(none same2)
out=$(FAKE_WINDOWS=same2 pa --window same2 --orchestrator o "${pid[@]}"); check "[10] duplicate refused" 1 $? "$out" "already exists"
check "[10] a refused duplicate writes no folder" 0 0 "$(none same2)" "$n"
unset TMUX
# [14] a preamble's own profile line comes first; the last one is pr-session's.
mkdir -p "$tmp/ws2/.claude/pr-workflow"; printf 'profile: x\n' > "$tmp/ws2/.claude/pr-workflow/preamble.md"
out=$(run --role author --item "$I" --stop spec --dir "$tmp/ws2" --profile a "${pid[@]}" --window a-p --orchestrator a-o)
check "[14] last profile line is pr-session's" 0 0 "$(grep '^profile:' "$(pm "$out")" | tail -1)" "profile: a"
printed a-p "$out"
check "[14] the preamble doesn't change the settings" 0 0 "$(setting "$tmp/args-a-p-manual" | jq -r '.pluginConfigs["pr-workflow@m"].options.profile')" "a"
# [11] no profile: the user settings file isn't read, the settings are 0.12.0's.
rm -f "${P:?}"/*.json; echo 'not json' > "$CLAUDE_CONFIG_DIR/settings.json"
export TMUX=fake; : > "$LOG"
out=$(run --role intake --window intake-n --dir "$tmp/ws" --orchestrator o); check "[11] no profile, broken user settings: starts" 0 $? "$out" "started @9 intake-n"
launch intake-n
same_settings "$tmp/args-intake-n" "$lean" && pass=$((pass+1)) || { fail=$((fail+1)); echo "FAIL: [11] settings differ from 0.12.0: $(setting "$tmp/args-intake-n")"; }
check "[11] no variable in the launcher" 0 0 "$(grep -c PR_WORKFLOW_PROFILE "$(pl)")" "0"
unset TMUX PR_SESSION_CLAUDE
rm "$CLAUDE_CONFIG_DIR/settings.json"   # an author isn't started on settings that can't be read (test-pr-identity.sh)

# Pane close-out (#65).
nw() { ls -d "$watches"/w.* 2>/dev/null | wc -l | tr -d ' '; }
ln -sf "$(command -v bash)" "$tmp/bin/claude"   # a fake Claude Code process named claude; pr-session runs in a shell below it, as from the Bash tool
export PR_SESSION_CLAUDE="$tmp/bin/claude-stub"
rm -rf "$watches"
out=$(unset TMUX; run --role orchestrator --window orchestrator-2 --dir "$tmp/ws" --orchestrator orchestrator); rc=$?
check "#65 manual mode: no watch" 2 $rc "$(nw)" "0"
check "#65 manual mode: no predecessor line" 0 0 "$(grep -c '^predecessor-watch:' "$(pm "$out")")" "0"
export TMUX=fake
: > "$LOG"
out=$(TMUX_PANE=%3 "$tmp/bin/claude" -c 'bash "$@"; exit $?' claude "$ps" --state-dir "$st" --role orchestrator --window orchestrator-2 --dir "$tmp/ws" --orchestrator orchestrator 2>&1); rc=$?
check "#65 successor starts" 0 $rc "$out" "started @9 orchestrator-2"
w=$(ls -d "$watches"/w.* 2>/dev/null | head -1)
check "#65 successor: one watch" 0 0 "$(nw)" "1"
check "#65 watch on the calling pane" 0 0 "$(cat "$w/target" 2>/dev/null)" "pane=%3"
check "#65 watch names the predecessor" 0 0 "$(cat "$w/target" 2>/dev/null)" "name=orchestrator"
check "#65 watch names the successor" 0 0 "$(cat "$w/target" 2>/dev/null)" "successor=orchestrator-2"
check "#65 watch has the Claude pid" 0 0 "$(grep -c '^pid=[0-9][0-9]*$' "$w/target" 2>/dev/null)" "1"
check "#65 first message has the watch" 0 0 "$(cat "$(plp)")" "predecessor-watch: $(basename "$w")"
check "#65 watcher started" 0 0 "$(cat "$LOG")" "run-shell -b"
rm -rf "$watches"
out=$(TMUX_PANE=%3 PR_SESSION_CLAUDE_PID=none run --role orchestrator --window orchestrator-3 --dir "$tmp/ws" --orchestrator orchestrator); rc=$?
check "#65 no Claude ancestor: starts anyway" 0 $rc "$out" "no pane watch for orchestrator"
check "#65 no Claude ancestor: no watch" 0 0 "$(nw)" "0"
rm -rf "$watches"
out=$(TMUX_PANE=%3 "$tmp/bin/claude" -c 'bash "$@"; exit $?' claude "$ps" --state-dir "$st" --role orchestrator --window orchestrator --dir "$tmp/ws" --orchestrator orchestrator 2>&1); rc=$?
check "#65 first orchestrator: no watch" 0 $rc "$(nw)" "0"
: > "$LOG"
out=$(run --role author --window a-w1 --dir "$tmp/ws" --orchestrator o --item "$I" --stop spec); rc=$?
w=$(ls -d "$watches"/w.* 2>/dev/null | head -1)
check "#65 author: watch on its new pane" 0 $rc "$(cat "$w/target" 2>/dev/null)" "pane=%7"
check "#65 author: pane pid" 0 0 "$(cat "$w/target" 2>/dev/null)" "pid=4242"
check "#65 author: role" 0 0 "$(cat "$w/target" 2>/dev/null)" "role=author"
check "#65 author: no predecessor line" 0 0 "$(grep -c '^predecessor-watch:' "$(plp)")" "0"
check "#65 author: watcher started" 0 0 "$(cat "$LOG")" "watch $(basename "$w")"
rm -rf "$watches"
out=$(FAKE_GONE=1 run --role author --window a-w2 --dir "$tmp/ws" --orchestrator o --item "$I" --stop spec); rc=$?
check "#65 window gone: exit 6" 6 $rc "$out" "closed"
check "#65 window gone: watch discarded" 0 0 "$(nw)" "0"
out=$(FAKE_PANE='Quick safety check: Is this a project you created or one you trust?' run --role author --window a-w3 --dir "$tmp/ws" --orchestrator o --item "$I" --stop spec); rc=$?
check "#65 trust prompt: exit 5" 5 $rc "$out" "TRUST PROMPT"
check "#65 trust prompt: watch kept" 0 0 "$(nw)" "1"
rm -rf "$watches"
out=$(TMUX_PANE=%3 FAKE_WINDOWS="orchestrator-4" "$tmp/bin/claude" -c 'bash "$@"; exit $?' claude "$ps" --state-dir "$st" --role orchestrator --window orchestrator-4 --dir "$tmp/ws" --orchestrator orchestrator 2>&1); rc=$?
check "#65 refused start: no watch" 1 $rc "$(nw)" "0"
unset TMUX PR_SESSION_CLAUDE

# --- #117: the session's ID, in the command and in the start folder.
export TMUX=fake; unset PR_WORKFLOW_PROFILE
sidof() { sed -n 's/.* --session-id \([^ ]*\) .*/\1/p' "$(pl)"; }
sfile() { printf '%s/session' "$(dirname "$(pl)")"; }
uuid='^[0-9a-f]{8}-[0-9a-f]{4}-4[0-9a-f]{3}-[89ab][0-9a-f]{3}-[0-9a-f]{12}$'
sids=""
for r in author intake orchestrator; do
  x=(); [ $r = author ] && x=(--item "$I" --stop spec); : > "$LOG"
  out=$(run --role $r --window s-$r --dir "$tmp/ws" --orchestrator s-$r ${x[@]+"${x[@]}"}); check "[117] $r starts" 0 $? "$out"
  s=$(sidof); sids="$sids$s "
  printf '%s' "$s" | grep -Eq "$uuid"; ok "[117] $r: the command has a version 4 UUID" [ $? = 0 ]
  ok "[117] $r: the start folder holds the same ID, and no profile" [ "$(cat "$(sfile)")" = "id=$s"$'\n'"profile=" ]
done
ok "[117] every start has an ID of its own" [ "$(printf '%s' "$sids" | tr ' ' '\n' | sort -u | grep -c .)" = 3 ]
au117() { : > "$LOG"; run --role author --window "$1" --dir "$tmp/ws" --orchestrator o --item "$I" --stop spec; }
out=$(FAKE_PANE='Quick safety check' au117 s-trust); check "[117] trust prompt" 5 $? "$out"
ok "[117] at a trust prompt the ID is recorded too" [ "$(head -1 "$(sfile)")" = "id=$(sidof)" ]
out=$(FAKE_GONE=1 au117 s-gone); check "[117] the window closes at once" 6 $? "$out"
no "[117] then no ID is recorded" [ -e "$(sfile)" ]
# While the screen is watched there is none yet: the stub looks when it is asked for the screen.
sed 's/^  capture-pane)/  capture-pane) ls "$(dirname "$(sed -n "s,.* bash \\(.*launcher.sh\\)$,\\1,p" "$LOG" | tail -1)")" >> "$SEEN";/' "$tmp/bin/tmux" > "$tmp/tmux.look"
mkdir -p "$tmp/look" "$tmp/nowin"; mv "$tmp/tmux.look" "$tmp/look/tmux"; chmod +x "$tmp/look/tmux"; : > "$tmp/seen"
out=$(SEEN="$tmp/seen" PATH="$tmp/look:$PATH" au117 s-look); check "[117] start with a look at the folder" 0 $? "$out"
ok "[117] while the screen is watched: the folder is there" grep -qx launcher.sh "$tmp/seen"
no "[117] while the screen is watched: no ID yet" grep -qx session "$tmp/seen"
ok "[117] afterwards there is one" [ -f "$(sfile)" ]
sed 's/^  new-window).*/  new-window) exit 1 ;;/' "$tmp/bin/tmux" > "$tmp/nowin/tmux"; chmod +x "$tmp/nowin/tmux"
out=$(PATH="$tmp/nowin:$PATH" au117 s-nowin); check "[117] new-window fails" 1 $? "$out" "new-window failed"
no "[117] then no ID is recorded" [ -e "$(sfile)" ]
# The watch can't be made, or its watcher can't start: recorded all the same, and the messages stay.
mkdir -p "$tmp/nopane" "$tmp/norun"
sed 's/^  display).*/  display) case "$*" in *pane_id*) exit 1 ;; *) echo sess ;; esac ;;/' "$tmp/bin/tmux" > "$tmp/nopane/tmux"
awk '/^  new-window[)]/ {print "  run-shell) exit 1 ;;"} {print}' "$tmp/bin/tmux" > "$tmp/norun/tmux"; chmod +x "$tmp/nopane/tmux" "$tmp/norun/tmux"
out=$(PATH="$tmp/nopane:$PATH" au117 s-nopane); check "[117] no watch" 0 $? "$out" "no pane watch for s-nopane (its pane couldn't be read); the owner closes its window"
ok "[117] no watch: the ID is recorded" [ "$(head -1 "$(sfile)")" = "id=$(sidof)" ]
out=$(PATH="$tmp/norun:$PATH" au117 s-norun); check "[117] no watcher" 0 $? "$out" "didn't start; the owner closes that window"
ok "[117] no watcher: the ID is recorded" [ "$(head -1 "$(sfile)")" = "id=$(sidof)" ]
chmod 775 "$st/prompts"; out=$(au117 s-mode); check "[117] start with a group-writable prompts folder" 0 $? "$out"
ok "[117] the prompts folder is private afterwards" [ -n "$(find "$st/prompts" -prune -perm 700)" ]
# With a profile, the file names it.
xdg0=$XDG_CONFIG_HOME; export XDG_CONFIG_HOME="$tmp/xdg117"; mkdir -p "$XDG_CONFIG_HOME/pr-workflow/profiles"
echo '{"author_repos":"o/z1","intake_repos":"o/z1","gate_status":"","standing_merge":false,"standing_triage":false,"bot_logins":"","tracker_repo":"o/zt"}' > "$XDG_CONFIG_HOME/pr-workflow/profiles/pz.json"
: > "$LOG"; out=$(run --role author --window pz-a --dir "$tmp/ws" --orchestrator pz-o --item "$I" --stop spec --profile pz --plugin-id pr-workflow@m)
check "[117] a start with a profile" 0 $? "$out"; ok "[117] the profile is recorded" grep -qx profile=pz "$(sfile)"
export XDG_CONFIG_HOME=$xdg0
# The file can't be written: the start still counts.
mkdir -p "$tmp/nomv"; printf '#!/bin/bash\ncase "$*" in */session) exit 1 ;; esac\nexec %s "$@"\n' "$(command -v mv)" > "$tmp/nomv/mv"; chmod +x "$tmp/nomv/mv"
out=$(PATH="$tmp/nomv:$PATH" au117 s-nomv); check "[117] the ID can't be recorded" 0 $? "$out" "can't record the session ID of s-nomv; if its pane watch is lost, the owner closes its window"
ok "[117] and nothing is left behind" [ "$(ls -A "$(dirname "$(pl)")" | tr '\n' ' ')" = "launcher.sh opened prompt.md start " ]
# No random bytes: no start.
mkdir -p "$tmp/nood"; printf '#!/bin/bash\nexit 1\n' > "$tmp/nood/od"; chmod +x "$tmp/nood/od"
out=$(PATH="$tmp/nood:$PATH" au117 s-nood); check "[117] no ID can be made" 1 $? "$out" "can't make a session ID"
no "[117] then no window opens" grep -q new-window "$LOG"
# Manual mode and --print: the command as before, no file.
for m in tmux print; do
  if [ $m = tmux ]; then out=$(unset TMUX; au117 s-m1); else out=$(run --role author --window s-m2 --dir "$tmp/ws" --orchestrator o --item "$I" --stop spec --print); fi
  check "[117] manual ($m)" 2 $? "$out"
  no "[117] manual ($m): no session ID in the command" grep -q -- --session-id <<< "$out"
  no "[117] manual ($m): no ID recorded" [ -e "$(dirname "$(pm "$out")")/session" ]
done

# The launcher removes the plugin folders that the caller's PATH hands on (#132).
c=/c/plugins/cache
# through ROLE PATH: the PATH that the command of a new full-mode start gets when its window has PATH.
through() {
  local more=() o
  [ "$1" = author ] && more=(--item "$I" --stop spec)
  o=$(PR_SESSION_CLAUDE="$tmp/bin/path-stub" run --role "$1" --window "s-path-$1" --dir "$tmp/ws" --orchestrator o ${more[@]+"${more[@]}"}) || { echo "no start: $o"; return; }
  rm -f "$tmp/path"
  PATH_OUT="$tmp/path" PATH="$2" bash "$(pl)" </dev/null >/dev/null 2>&1
  cat "$tmp/path" 2>/dev/null || echo "not run"
}
export TMUX=fake
for r in author intake orchestrator; do
  got=$(through $r "$c/m/pr-workflow/0.21.0/bin:$base:$c/m/pr-workflow/0.22.0/bin:/last:$c/m/other/1.0.0/bin/:$c/m/pr-workflow/0.29.0/bin")
  ok "[132] $r: every plugin's folders go, the rest stays in order" [ "$got" = "$base:/last" ]
done
like="$base:$c/x/bin:$c/m/p/1/bin/more:$c/m/p/1/x/bin:$c/m/p/1:/a folder/bin:/my/bin:/last"
ok "[132] similar entries stay" [ "$(through intake "$like")" = "$like" ]
ok "[132] a plugin folder below a path with a space goes" [ "$(through intake "$base:/a b/plugins/cache/m/p/1/bin:/last")" = "$base:/last" ]
ok "[132] nothing to remove: unchanged, empty entries too" [ "$(through intake ":$base::/last:")" = ":$base::/last:" ]
cat > "$tmp/bin/env-stub" <<'EOF2'
#!/bin/bash
printf '%s,%s,%s,%s' "$re" "$rest" "$kept" "$entry" > "$PATH_OUT"
EOF2
chmod +x "$tmp/bin/env-stub"
out=$(PR_SESSION_CLAUDE="$tmp/bin/env-stub" run --role intake --window s-env --dir "$tmp/ws" --orchestrator o); check "[132] start for the variables" 0 $? "$out"
re=1 rest=2 kept=3 entry=4 PATH_OUT="$tmp/vars" PATH="$base:$c/m/p/1/bin" bash "$(pl)" </dev/null >/dev/null 2>&1
ok "[132] the session's own variables stay as they were" [ "$(cat "$tmp/vars" 2>/dev/null)" = "1,2,3,4" ]
b=$(command -v bash); out=$(PATH="$c/m/p/1/bin" "$b" "$(pl)" 2>&1 </dev/null); check "[132] nothing but plugin folders: no start with an empty PATH" 1 $? "$out" "nothing but plugin folders"
out=$(PATH=":$c/m/p/1/bin::" "$b" "$(pl)" 2>&1 </dev/null); check "[145] plugin folders and empty entries: no start with an empty PATH" 1 $? "$out" "nothing but plugin folders"
u=$(locale -a 2>/dev/null | grep -Ei -m1 '^(en_US|C)\.utf-?8$')
if [ -n "$u" ]; then
  export LC_ALL=$u; got=$(through intake "$base:$c/m/p"$'\xff'"/1/bin:/last"); unset LC_ALL
  ok "[145] a plugin folder with invalid UTF-8 goes ($u)" [ "$got" = "$base:/last" ]
fi
# The start folder is passed on exactly as it is, also with odd characters in its name (#117).
odd="$tmp/odd #{q:x} #S \$(x) 'y"; mkdir "$odd"; : > "$LOG"
out=$(PR_SESSION_CLAUDE="$tmp/bin/pwd-stub" run --role intake --window s-odd --dir "$odd" --orchestrator o); check "[117] an odd start folder" 0 $? "$out"
printf '#!/bin/bash\npwd > "$PATH_OUT"\n' > "$tmp/bin/pwd-stub"; chmod +x "$tmp/bin/pwd-stub"
no "[117] the folder is only in the launcher" grep -qF "odd #" <(grep new-window "$LOG"); ok "[117] the window opens in /" grep -q -- ' -c / bash ' "$LOG"
(cd / && PATH_OUT="$tmp/pwd" bash "$(pl)" </dev/null >/dev/null 2>&1); ok "[117] the session runs in it" [ "$(cat "$tmp/pwd")" = "$odd" ]
rmdir "$odd"; rm "$tmp/pwd"; (cd / && PATH_OUT="$tmp/pwd" bash "$(pl)" </dev/null >/dev/null 2>&1); no "[117] gone: nothing starts elsewhere" [ -e "$tmp/pwd" ]
for v in HOME CLAUDE_CONFIG_DIR XDG_CONFIG_HOME; do
  out=$(export "$v=$tmp/x"$'\n'"role=intake"; run --role intake --window s-nl --dir "$tmp/ws" --orchestrator o --state-dir "$tmp/nl"); check "[117] a line break in $v" 1 $? "$out" "holds a control character"
done
out=$(CLAUDE_CONFIG_DIR="$tmp/x"$'\n' run --role intake --window s-nl --dir "$tmp/ws" --orchestrator o --state-dir "$tmp/nl"); check "[117] a line break at the end" 1 $? "$out" "holds a control character"
mkdir "$tmp/n"$'\n'"l"; out=$(cd "$tmp/n"$'\n'"l" && run --role intake --window s-nl --dir . --orchestrator o); check "[117] a line break in the folder that --dir . means" 1 $? "$out" "control character"
# The launcher writes down the folders that decide which settings are read, for every role (#117).
cat > "$tmp/bin/dirs-stub" <<'EOF2'
#!/bin/bash
printf '%s,%s,%s' "$HOME" "${CLAUDE_CONFIG_DIR-unset}" "${XDG_CONFIG_HOME-unset}" > "$PATH_OUT"
EOF2
chmod +x "$tmp/bin/dirs-stub"
for r in author intake orchestrator; do
  more=(); [ $r = author ] && more=(--item "$I" --stop spec)
  out=$(cd "$tmp" && unset XDG_CONFIG_HOME; CLAUDE_CONFIG_DIR=cc-rel PR_SESSION_CLAUDE="$tmp/bin/dirs-stub" run --role $r --window "s-dirs-$r" --dir "$tmp/ws" --orchestrator o ${more[@]+"${more[@]}"})
  check "[117] $r: start with a relative config folder" 0 $? "$out"
  HOME=/other CLAUDE_CONFIG_DIR=/other XDG_CONFIG_HOME=/other PATH_OUT="$tmp/dirs" bash "$(pl)" </dev/null >/dev/null 2>&1
  is_="$HOME,$tmp/cc-rel,unset"; ok "[117] $r: the caller's folders, not tmux's" [ "$(cat "$tmp/dirs")" = "$is_" ]
  ok "[117] $r: recorded as absolute" grep -qx "config-dir=$tmp/cc-rel" "$(dirname "$(pl)")/start"
done
out=$(FAKE_PANE=' Trust this folder?' au117 s-newtrust); check "[117] the newer trust prompt" 5 $? "$out" "TRUST PROMPT"
# Manual mode prints the same command whatever PATH holds (only the start's own folder differs).
m1=$(unset TMUX; run --role intake --window s-pm --dir "$tmp/ws" --orchestrator o)
m2=$(unset TMUX; PATH="$PATH:$c/m/pr-workflow/0.21.0/bin" run --role intake --window s-pm --dir "$tmp/ws" --orchestrator o)
plain() { printf '%s' "$1" | sed 's/s-pm\.[A-Za-z0-9]*/s-pm.X/g'; }
ok "[132] manual mode: the command doesn't depend on PATH" [ "$(plain "$m1")" = "$(plain "$m2")" ]
no "[132] manual mode: the command doesn't touch PATH" grep -Eq '(^|[^_A-Z])PATH=|plugins/cache' <<< "$m2"

echo "pr-session tests: $pass passed, $fail failed"
[ "$fail" = 0 ]

#!/bin/bash
# Offline tests for bin/pr-session. Run: bash plugins/pr-workflow/tests/test-pr-session.sh
set -u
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
  display) echo sess ;;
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
echo "Workspace preamble line." > "$tmp/ws/.claude/pr-workflow/preamble.md"
st="$tmp/state"
I=https://github.com/o/r/issues/5

pass=0; fail=0
check() { # name expected-exit actual-exit output [grep]
  if [ "$2" = "$3" ] && { [ -z "${5:-}" ] || printf '%s' "$4" | grep -qF -- "$5"; }; then pass=$((pass+1))
  else fail=$((fail+1)); echo "FAIL: $1 (exit $3, want $2): $4"; fi
}
run() { "$BASH" "$ps" --state-dir "$st" "$@" 2>&1; }

# Manual mode (no TMUX): prints the command, exit 2.
out=$(unset TMUX; run --role author --window a-1 --dir "$tmp/ws" --orchestrator orchestrator --item "$I" --stop spec); rc=$?
check "manual mode exits 2" 2 $rc "$out" "--agent pr-workflow:pr-author"
check "manual mode names the session" 2 $rc "$out" "--name a-1"
check "settings accept messages" 2 $rc "$out" 'crossSessionInbound'
check "settings deny delegation (scoped)" 2 $rc "$out" 'Agent\(pr-workflow:pr-author\)'
check "settings deny delegation (bare)" 2 $rc "$out" 'Agent\(pr-orchestrator\)'
check "no --disallowedTools (it is in the agent)" 0 0 "$(printf '%s' "$out" | grep -c disallowedTools)" "0"
p="$st/prompts/a-1.md"
check "prompt starts with the preamble" 0 0 "$(head -1 "$p")" "Workspace preamble line."
check "prompt has the fixed skill line" 0 0 "$(cat "$p")" 'Load the `pr-workflow:pr-author` skill and follow it.'
check "prompt has item and stop" 0 0 "$(cat "$p")" "item: $I"
check "prompt has stop" 0 0 "$(cat "$p")" "stop: spec"
check "prompt has orchestrator" 0 0 "$(cat "$p")" "orchestrator: orchestrator"
check "prompt leaves out unset keys" 0 0 "$(grep -c '^branch:' "$p")" "0"
out=$(unset TMUX; run --role intake --window intake --dir "$tmp/bare" --orchestrator orchestrator); rc=$?
check "intake without preamble" 2 $rc "$(head -1 "$st/prompts/intake.md")" 'Load the `pr-workflow:pr-intake` skill'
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
[ "$(grep -c '^continue:' "$st/prompts/a-1.md")" = 0 ] && pass=$((pass+1)) || { fail=$((fail+1)); echo "FAIL: no continue line without --continue"; }
out=$(unset TMUX; run --role author --window c-1 --dir "$tmp/ws" --orchestrator o --item "$I" --stop implementation --branch gh-5-x --continue); rc=$?
check "continue: manual mode exits 2" 2 $rc "$out" ""
check "continue: last line" 0 0 "$(tail -1 "$st/prompts/c-1.md")" "continue: yes"
check "continue: branch line kept" 0 0 "$(cat "$st/prompts/c-1.md")" "branch: gh-5-x"
bl=$(grep -n '^branch:' "$st/prompts/c-1.md" | cut -d: -f1); cl=$(grep -n '^continue:' "$st/prompts/c-1.md" | cut -d: -f1)
[ -n "$bl" ] && [ -n "$cl" ] && [ "$bl" -lt "$cl" ] && pass=$((pass+1)) || { fail=$((fail+1)); echo "FAIL: continue: branch line before continue line ($bl, $cl)"; }
[ "$(grep -c '^continue:' "$st/prompts/c-1.md")" = 1 ] && pass=$((pass+1)) || { fail=$((fail+1)); echo "FAIL: continue: exactly one continue line"; }
out=$(unset TMUX; run --role author --window c-2 --dir "$tmp/ws" --orchestrator o --item "$I" --stop implementation --branch gh-5-y --take-over https://github.com/o/r/pull/2 --continue); rc=$?
check "continue with take-over: exits 2" 2 $rc "$out" ""
check "continue with take-over: take-over line" 0 0 "$(cat "$st/prompts/c-2.md")" "take-over: https://github.com/o/r/pull/2"
check "continue with take-over: last line" 0 0 "$(tail -1 "$st/prompts/c-2.md")" "continue: yes"
out=$(unset TMUX; run --role author --window c-3 --dir "$tmp/ws" --orchestrator o --item "$I" --stop spec --continue); rc=$?
check "continue without --branch refused" 1 $rc "$out" "--continue needs --role author and --branch"
check "continue without --branch: no prompt file" 0 0 "$(ls "$st/prompts/c-3.md" 2>/dev/null | wc -l | tr -d ' ')" "0"
out=$(unset TMUX; run --role intake --window c-4 --dir "$tmp/ws" --orchestrator o --branch gh-5-x --continue); rc=$?
check "continue with role intake refused" 1 $rc "$out" "--continue needs --role author and --branch"
check "continue with role intake: no prompt file" 0 0 "$(ls "$st/prompts/c-4.md" 2>/dev/null | wc -l | tr -d ' ')" "0"
out=$(unset TMUX; run --role author --window c-5 --dir "$tmp/ws" --orchestrator o --item "$I" --stop analysis --branch gh-5-z --continue); rc=$?
check "continue with any stop" 2 $rc "$(tail -1 "$st/prompts/c-5.md")" "continue: yes"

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
launch() { # window; runs the written launcher (the stub tmux runs nothing)
  ARGS_OUT="$tmp/args-$1" bash "$st/prompts/$1.sh" </dev/null >/dev/null 2>&1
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
check "window in the current session, detached" 0 0 "$(cat "$LOG")" "new-window -d -P -F #{window_id} -t sess: -n a-2 -c $tmp/ws"
check "never new-session" 0 0 "$(grep -c new-session "$LOG")" "0"
check "launcher runs the agent" 0 0 "$(cat "$st/prompts/a-2.sh")" "--agent pr-workflow:pr-author"
out=$(FAKE_PANE='Quick safety check: Is this a project you created or one you trust?' run --role author --window a-3 --dir "$tmp/ws" --orchestrator o --item "$I" --stop spec); rc=$?
check "trust prompt exits 5" 5 $rc "$out" "TRUST PROMPT in window a-3 (@9): the owner must answer it there (an added-folder prompt can follow)"
out=$(FAKE_GONE=1 run --role author --window a-4 --dir "$tmp/ws" --orchestrator o --item "$I" --stop spec); rc=$?
check "window gone exits 6" 6 $rc "$out" "closed"

# Folders in full mode (criterion 1, 3, 5, 8) and the same settings in manual mode.
out=$(run --role author --window a-6 --dir "$tmp/ws" --orchestrator o --item "$I" --stop spec --checkout "$tmp/co"); rc=$?
check "checkout: full mode starts" 0 $rc "$out" "started @9 a-6"
launch a-6; s=$(setting "$tmp/args-a-6")
check "checkout: additionalDirectories" 0 0 "$(printf '%s' "$s" | jq -c '.permissions.additionalDirectories')" "[\"$tmp/co\"]"
check "checkout: keeps the deny list" 0 0 "$(printf '%s' "$s" | jq -c '.permissions.deny' )" "$(printf '%s' "$today" | jq -c '.permissions.deny')"
check "checkout: keeps crossSessionInbound" 0 0 "$(printf '%s' "$s" | jq -r '.crossSessionInbound')" "accept"
check "checkout: prompt keeps checkout line" 0 0 "$(cat "$st/prompts/a-6.md")" "checkout: $tmp/co"
check "checkout: agent still passed" 0 0 "$(sed -n 2p "$tmp/args-a-6")" "pr-workflow:pr-author"
check "checkout: first message after '--'" 0 0 "$(awk 'p{print} $0=="--"{p=1}' "$tmp/args-a-6")" "checkout: $tmp/co"
out=$(run --role author --window a-7 --dir "$tmp/ws" --orchestrator o --item "$I" --stop spec --checkout "$tmp/co" --add-dir "$tmp/A" --add-dir "$tmp/B"); rc=$?
check "folders: full mode starts" 0 $rc "$out" "started @9 a-7"
launch a-7
check "folders: checkout first, then in order" 0 0 "$(setting "$tmp/args-a-7" | jq -c '.permissions.additionalDirectories')" "[\"$tmp/co\",\"$tmp/A\",\"$tmp/B\"]"
check "folders: --add-dir not in the first message" 0 0 "$(grep -cE "$tmp/(A|B)" "$st/prompts/a-7.md")" "0"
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
check "checkout line holds the resolved path" 0 0 "$(grep '^checkout:' "$st/prompts/a-13.md")" "checkout: $tmp/co"
[ "$(grep -c colink "$st/prompts/a-13.md")" = 0 ] && pass=$((pass+1)) || { fail=$((fail+1)); echo "FAIL: link name left in the first message"; }
wide() { # expected-substring, then pr-session folder args; HOME and --dir set by the caller's env
  out=$(run --role author --window a-14 --dir "$tmp/ws" --orchestrator o --item "$I" --stop spec "${@:2}"); rc=$?
  check "too wide: ${*:2}" 1 $rc "$out" "$1"
  [ ! -e "$st/prompts/a-14.md" ] && pass=$((pass+1)) || { fail=$((fail+1)); echo "FAIL: too-wide refusal wrote a prompt"; rm -f "$st/prompts/a-14.md"; }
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
mkdir -p "$tmp/norp"; for c in bash jq grep sed cat mkdir tr; do ln -sf "$(command -v $c)" "$tmp/norp/$c"; done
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
[ "$(setting "$tmp/args-intake-x")" = "$today" ] && pass=$((pass+1)) || { fail=$((fail+1)); echo "FAIL: intake settings changed: $(setting "$tmp/args-intake-x")"; }
out=$(run --role orchestrator --window orchestrator-9 --dir "$tmp/ws" --orchestrator o --tracker "$I"); launch orchestrator-9
[ "$(setting "$tmp/args-orchestrator-9")" = "$today" ] && pass=$((pass+1)) || { fail=$((fail+1)); echo "FAIL: successor settings changed"; }
out=$(run --role author --window a-10 --dir "$tmp/ws" --orchestrator o --item "$I" --stop spec); launch a-10
[ "$(setting "$tmp/args-a-10")" = "$today" ] && pass=$((pass+1)) || { fail=$((fail+1)); echo "FAIL: author without folders: settings changed"; }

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

echo "pr-session tests: $pass passed, $fail failed"
[ "$fail" = 0 ]

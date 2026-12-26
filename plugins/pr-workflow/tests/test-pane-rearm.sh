#!/bin/bash
# #117 with a real tmux, on a throwaway server of its own (never yours): pr-session starts an author, the server ends, the
# session comes back in a new window, and its `DONE` closes that window and no other. A script stands in for Claude Code.
# Run: bash plugins/pr-workflow/tests/test-pane-rearm.sh
set -u
command -v tmux >/dev/null 2>&1 || { echo "pane-rearm: skipped, no tmux here"; exit 0; }
here=$(cd "$(dirname "$0")/.." && pwd)
tmp=$(mktemp -d); tmp=$(cd -P "$tmp" && pwd -P)
sock="$tmp/s"
T() { env -u TMUX -u TMUX_PANE tmux -S "$sock" -f /dev/null "$@"; }
trap 'T kill-server 2>/dev/null; rm -rf "$tmp"' EXIT
pass=0 fail=0
ok() { if eval "$2"; then pass=$((pass+1)); else fail=$((fail+1)); echo "FAIL: $1"; fi; }

unset PR_WORKFLOW_PROFILE TMUX TMUX_PANE
export XDG_STATE_HOME="$tmp/state" XDG_CONFIG_HOME="$tmp/cfg" CLAUDE_CONFIG_DIR="$tmp/cc" CLAUDE_PLUGIN_DATA="$tmp/data"
export PR_PANE_CLOSE_POLL=1 PR_SESSION_WAIT=0 CLAUDE_PLUGIN_OPTION_END_CHECK="test -f '$tmp/ended'"
export GATE="$here/hooks/done-gate.sh" DIR="$tmp"
mkdir -p "$tmp/bin" "$tmp/ws"
ln -s "$(command -v bash)" "$tmp/bin/claude"
# The session: a process called claude. It notes the ID it was started or resumed with, then ends a turn with DONE for each
# file go.<window> it finds, by giving the gate the input Claude Code gives it.
cat > "$tmp/session.sh" <<'EOF'
id="" name=$PW
while [ $# -gt 0 ]; do case "$1" in --session-id|--resume) id=$2 ;; --name) name=$2 ;; esac; shift; done
hook() { jq -nc --arg e "$1" --arg s "$id" --arg c "$DIR/ws" --arg m "DONE $name" '{hook_event_name:$e, session_id:$s, cwd:$c, agent_type:"pr-workflow:pr-author", last_assistant_message:$m, stop_hook_active:true}' | bash "$GATE" >/dev/null 2>&1; }
hook SessionStart; echo "$id" > "$DIR/id.$name"
while :; do [ -e "$DIR/go.$name" ] && { rm "$DIR/go.$name"; hook Stop; : > "$DIR/went.$name"; }; sleep 0.2; done
EOF
printf '#!/bin/bash\nexec "%s" "%s" "$@"\n' "$tmp/bin/claude" "$tmp/session.sh" > "$tmp/start"
printf '#!/bin/bash\n"%s" "$@"\necho back\n' "$tmp/start" > "$tmp/wrapper"
chmod +x "$tmp/start" "$tmp/wrapper"
server() { T new-session -d -s run -n other 'sleep 600'; TM="$sock,$(T display -p '#{pid}'),0"; }
until_() { local i; for ((i = 0; i < 100; i++)); do eval "$1" && return 0; sleep 0.1; done; return 1; }
has() { T list-windows -t run -F '#{window_name}' | grep -qx "$1"; }
author() { TMUX=$TM PR_SESSION_CLAUDE="$tmp/start" bash "$here/bin/pr-session" --role author --window "$1" --dir "$tmp/ws" --orchestrator o --item https://github.com/o/r/issues/1 --stop spec; }
go() { rm -f "$tmp/went.$1"; : > "$tmp/go.$1"; until_ "[ -e '$tmp/went.$1' ]"; }
# Closed: within 10 s. Still open: 4 s (four polls of a watcher) after the gate ran.
closes() { go "$1"; until_ "! has '$1'"; }
stays() { go "$1"; sleep 4; has "$1"; }

server
for w in a-plain a-shell a-script a-refused; do author "$w" >/dev/null; ok "$w starts" 'until_ "[ -s \"$tmp/id.$w\" ]"'; done
ok "the recorded ID is the session's" 'grep -qx "id=$(cat "$tmp/id.a-plain")" "$tmp"/state/pr-workflow/sessions/prompts/a-plain.??????/session'
touch "$tmp/ended"; author a-first >/dev/null; until_ "[ -s '$tmp/id.a-first' ]"
ok "never interrupted: its window closes, as before" 'closes a-first'
rm "$tmp/ended"

T kill-server; until_ '! T list-windows >/dev/null 2>&1'; server
ok "after the restart none of them is there" '! has a-plain'
# Resumed as the window's own process, typed into a shell there, and through a script typed into a shell.
res() { echo "PW=$1 $2 --resume $(cat "$tmp/id.$1")"; }
T new-window -d -t run: -n a-plain "$(res a-plain "exec env PW=a-plain '$tmp/start'" | sed 's/^PW=[^ ]* //')"
for w in a-shell a-script a-refused; do T new-window -d -t run: -n "$w" 'bash --norc --noprofile'; done
T send-keys -t run:a-shell "$(res a-shell "'$tmp/start'")" Enter
T send-keys -t run:a-script "$(res a-script "'$tmp/wrapper'")" Enter
T send-keys -t run:a-refused "$(res a-refused "'$tmp/start'")" Enter
sleep 2
ok "a refused DONE: the window stays" 'stays a-refused'
touch "$tmp/ended"
ok "then it passes: the window closes" 'closes a-refused'
ok "resumed as the window's own process: closes" 'closes a-plain'
ok "resumed from a shell: closes" 'closes a-shell'
ok "resumed through a script: closes" 'closes a-script'
# An author nobody recorded, under a recorded one's name.
T new-window -d -t run: -n a-plain "exec env PW=a-plain '$tmp/start' --resume 99999999-1111-4111-a111-111111111111"; sleep 1
ok "an author without a recorded ID: stays" 'stays a-plain'
ok "the other window was never touched" 'has other'
echo "pane-rearm: $pass passed, $fail failed"
[ "$fail" = 0 ]

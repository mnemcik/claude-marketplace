#!/bin/bash
# pr-workflow DONE gate (#65): a role session's `DONE <window>` counts only once its
# checklist passes, checked here rather than remembered by the session.
#
# Events (hooks.json):
#   SessionStart       records the session's start time and folder (once per session id)
#   Stop               when the final message's last line is `DONE <name>`: the checklist;
#                      unticked items block the stop (once; with stop_hook_active the stop
#                      goes through) and start the pane watch's clock (`done-unverified`);
#                      all ticked writes `done` into the session's pane watch, and into its start
#                      folder when the name is its own (#117: it can't be resumed then)
#   PreToolUse         SendMessage whose first line is `DONE <name>`: denied while an item fails
#
# The checklist (orchestrator: all three; author: the end step only; an intake has none, its Stop only writes `done` into
# its start folder):
#   hand-over  a comment by the authenticated account whose first line is exactly
#              `Orchestrator hand-over`, on the one open `PR flow batch:` tracker, made at or
#              after this session's start
#   end step   the plugin setting end_check (CLAUDE_PLUGIN_OPTION_END_CHECK; never a file the
#              session can write) names a command, and it exits 0 within 60 s, run with
#              bash -c in the folder the session started in, with PR_WORKFLOW_ROLE set to author or
#              orchestrator
#   timers     the Stop input's background_tasks and session_crons are empty, and no
#              caffeinate or systemd-inhibit runs below a tool shell of this session (Claude
#              Code's own keep-awake, a direct child of its process, doesn't count)
# An author without a working watch (#117: resumed after a restart, or its watcher gave up or died) gets a
# new one at the Stop when bin/pr-session recorded this session's ID in a start folder
# (${XDG_STATE_HOME:-~/.local/state}/pr-workflow/sessions/prompts/<window>.XXXXXX/session).
# Pane watches are bin/pr-pane-close's folders under
# ${XDG_STATE_HOME:-~/.local/state}/pr-workflow/panes. Bad input or a missing jq allows.
export LC_ALL=C
input=$(cat) || exit 0
command -v jq >/dev/null 2>&1 || exit 0

j() { printf '%s' "$input" | jq -r "$1" 2>/dev/null; }
role=$(j 'if has("agent_id") then "" else (.agent_type // "") end') || exit 0
case "$role" in
  pr-workflow:pr-orchestrator|pr-orchestrator) role=orchestrator ;;
  pr-workflow:pr-author|pr-author) role=author ;;
  pr-workflow:pr-intake|pr-intake) role=intake ;;
  *) exit 0 ;;
esac
event=$(j '.hook_event_name // empty') || exit 0
session=$(j '.session_id // empty') || exit 0
[ "$role" != intake ] || [ "$event" = Stop ] || exit 0
data=${CLAUDE_PLUGIN_DATA:-}
if [ "$role" != intake ]; then
  [ -n "$session" ] && [ -n "$data" ] || exit 0
  safe_session=$(printf '%s' "$session" | tr -c 'A-Za-z0-9_-' '_')
  sdir="$data/sessions"
  mkdir -p "$sdir" 2>/dev/null || exit 0
  { [ -d "$sdir" ] && [ ! -L "$sdir" ]; } || exit 0
  sfile="$sdir/$safe_session"
fi
regular() { [ -f "$1" ] && [ ! -L "$1" ]; }
put() { # FILE LINE, through a temp file in the same folder
  local t; t=$(mktemp "$(dirname "$1")/.tmp.XXXXXX" 2>/dev/null) || return 0
  { printf '%s\n' "$2" > "$t" && mv -f "$t" "$1"; } 2>/dev/null || rm -f "$t"
}

if [ "$event" = SessionStart ]; then
  { [ -e "$sfile" ] || [ -L "$sfile" ]; } && exit 0
  # Checked in jq, before command substitution drops a trailing newline.
  cwd=$(j '(.cwd // "") | if type == "string" and (test("[[:cntrl:]]") | not) then . else "" end')
  # Only an absolute path without control characters is recorded (the record is one line,
  # split at a tab).
  case "$cwd" in /*) ;; *) cwd="" ;; esac
  case "$cwd" in *[[:cntrl:]]*) cwd="" ;; esac
  put "$sfile" "$(date +%s)"$'\t'"$cwd"
  find "$sdir" -maxdepth 1 -type f -mtime +30 -delete 2>/dev/null || true
  exit 0
fi

# The DONE line: the last non-blank line of the final message (Stop), the first line of the
# message (SendMessage).
done_re='^DONE [A-Za-z0-9._-]+$'
case "$event" in
  Stop) line=$(j '.last_assistant_message // ""' | sed 's/[[:space:]]*$//' | grep -v '^$' | tail -1) ;;
  PreToolUse)
    [ "$(j '.tool_name // empty')" = SendMessage ] || exit 0
    line=$(j '.tool_input.message // ""' | head -1 | sed 's/[[:space:]]*$//') ;;
  *) exit 0 ;;
esac
printf '%s' "$line" | grep -Eq "$done_re" || exit 0
done_name=${line#DONE }

# start_record: the start folder that holds this session's ID, into sfolder, sname (its window), sprofile and srec (the
# file with the ID: `session`, or `session.resuming.<pid>` while a call of pr-session --resume holds it). Exactly one
# has to; a folder with a value that isn't valid doesn't count. Values are only compared and passed on.
start_record() {
  local p="${XDG_STATE_HOME:-${HOME:-}/.local/state}/pr-workflow/sessions/prompts" d f n l i pr hits try
  printf '%s' "$session" | grep -Eq '^[0-9A-Fa-f]{8}(-[0-9A-Fa-f]{4}){3}-[0-9A-Fa-f]{12}$' || return 1
  [ -d "$p" ] && [ ! -L "$p" ] && [ -O "$p" ] || return 1
  for ((try = 0; try < 2; try++)); do # twice: the file can be renamed between the two names' turns
    hits=0
    for d in "$p"/* "$p"/.*.??????; do
      # Owned by the user too: where a group can write to $p, somebody else's folder must not count.
      [ -d "$d" ] && [ ! -L "$d" ] && [ -O "$d" ] || continue
      case "${d##*/}" in *[!A-Za-z0-9._-]*) continue ;; esac # the whole name, as pr-session does
      for f in "$d"/session "$d"/session.resuming.*; do
        regular "$f" && [ -O "$f" ] || continue
        i="" pr="-"
        # Two short lines; of a longer file only the beginning is read.
        while IFS= read -r l; do
          case "$l" in id=*) i=${l#id=} ;; profile=*) pr=${l#profile=} ;; esac
        done 2>/dev/null <<< "$(head -c 400 "$f" 2>/dev/null)"
        [ "$i" = "$session" ] || continue
        n=${d##*/}; n=${n%.??????}
        [ "$n" != "${d##*/}" ] || continue
        case "$n" in '') continue ;; esac
        case "$pr" in *[!A-Za-z0-9_]*|_*) continue ;; esac
        [ "${#pr}" -le 32 ] || continue
        hits=$((hits + 1)); sfolder=$d sname=$n sprofile=$pr srec=${f##*/}
        break
      done
    done
    [ "$hits" = 0 ] || break
  done
  [ "$hits" = 1 ]
}
# over: `done` in the session's start folder, when the DONE line has the session's own window name.
over() {
  local sfolder="" sname="" sprofile="" srec=""
  start_record && [ "$sname" = "$done_name" ] && put "$sfolder/done" "$(date +%s) $session"
  return 0
}
if [ "$role" = intake ]; then over; exit 0; fi

# tmo SECONDS CMD...: CMD with a time limit (a non-zero exit past it); without `timeout`, a background
# kill does the same, so a hanging check can't outlast the hook's own timeout.
tmo() {
  local s=$1; shift
  if command -v timeout >/dev/null 2>&1; then timeout "$s" "$@"; return; fi
  "$@" & local p=$! k
  ( trap 'kill "$sp" 2>/dev/null; exit 0' TERM
    sleep "$s" & sp=$!; wait "$sp"
    kill -TERM "$p" 2>/dev/null; sleep 2; kill -KILL "$p" 2>/dev/null ) </dev/null >/dev/null 2>&1 & k=$!
  wait "$p"; local rc=$?
  kill "$k" 2>/dev/null; wait "$k" 2>/dev/null
  return $rc
}

# As in bin/pr-pane-close. kind PID: 0: Claude Code, 1: surely a shell, or a script that an interpreter runs, 2: anything else, or nobody can tell.
# Claude Code's name (left in kname) is claude, or a version, the file name of the native install's binary; a script of
# that name is a wrapper. On Linux a script's process has the script's name, so the program is read from /proc, where it
# stands on its own; elsewhere the name is the program's.
kind() {
  local a=""
  kname=$(ps -o comm= -p "$1" 2>/dev/null); kname=${kname##*/}
  [ -n "$kname" ] || return 2
  { IFS= read -r -d '' a < "/proc/$1/cmdline"; } 2>/dev/null
  a=${a:-$kname}; a=${a##*/}
  case "${a#-}" in
    sh|bash|zsh|dash|ash|ksh|ksh93|mksh|csh|tcsh|fish|nu|elvish|pwsh) return 1 ;;
    [Pp]ython|[Pp]ython[0-9]*|perl|perl[0-9]*|ruby|ruby[0-9]*) return 1 ;;  # not node or bun: they can be Claude Code
  esac
  claude_name "$kname" || return 2
}
claude_name() { case "$1" in claude|[0-9]*.[0-9]*.[0-9]*) return 0 ;; esac; return 1; }
# claude_pid: this session's Claude Code process, the first such ancestor (for another role than an author a wrapper of
# that name counts too), and 1 when only shells and scripts stand between it and this hook. Else 0: the process next to
# the hook may be a Claude Code with an unknown name, and the one found another session's.
claude_pid() {
  local p=$$ i=0 k own=1
  while [ "$i" -lt 12 ]; do
    if [ "$p" != $$ ]; then
      kind "$p"; k=$?
      if [ "$k" = 0 ] || { [ "$role" != author ] && claude_name "$kname"; }; then echo "$p $own"; return 0; fi
      [ "$k" = 1 ] || own=0
    fi
    p=$(ps -o ppid= -p "$p" 2>/dev/null | tr -d ' ')
    case "$p" in ''|*[!0-9]*|0|1) return 1 ;; esac
    i=$((i + 1))
  done
  return 1
}
cpid="" own=0 cparent=""
c=$(claude_pid) && { cpid=${c% *}; own=${c#* }; }
[ -z "$cpid" ] || cparent=$(ps -o ppid= -p "$cpid" 2>/dev/null | tr -d ' ')
# The parent's watch is this author's only when the parent is surely a shell or a script (#117), not another session.
if [ -n "$cparent" ] && [ "$role" = author ]; then kind "$cparent"; [ $? = 1 ] || cparent=""; fi

start="" scwd=""
if regular "$sfile"; then IFS=$'\t' read -r start scwd < "$sfile" || true; fi
case "$start" in ''|*[!0-9]*) start="" ;; esac

items=()
# Hand-over (orchestrator).
if [ "$role" = orchestrator ]; then
  repo=$(printf '%s' "${CLAUDE_PLUGIN_OPTION_TRACKER_REPO:-}" | tr -d '[:space:]')
  if [ -z "$repo" ]; then
    repo=$(printf '%s' "${CLAUDE_PLUGIN_OPTION_INTAKE_REPOS:-}" | cut -d, -f1 | tr -d '[:space:]')
  fi
  if [ -z "$start" ]; then
    items+=("hand-over: this session's start time is unknown (it started before pr-workflow 0.17.0's hook ran), so a hand-over comment can't be dated after it")
  elif ! printf '%s' "$repo" | grep -Eq '^[A-Za-z0-9._-]+/[A-Za-z0-9._-]+$' \
       || printf '%s' "$repo" | grep -Eq '(^|/)\.{1,2}(/|$)'; then
    items+=("hand-over: no tracker repo is configured (tracker_repo or intake_repos)")
  else
    login=$(tmo 20 gh api user --jq .login 2>/dev/null) || login=""
    # gh's own exit status decides "didn't answer"; jq runs on its output afterwards.
    if raw=$(tmo 20 gh api --paginate "repos/$repo/issues?state=open&per_page=100" 2>/dev/null); then
      trackers=$(printf '%s' "$raw" | jq -r '.[]? | select(.pull_request == null) | select((.title // "") | startswith("PR flow batch:")) | .number' 2>/dev/null) || trackers="ERR"
    else trackers="ERR"; fi
    n=$(printf '%s\n' "$trackers" | grep -c '^[0-9][0-9]*$' || true)
    if [ -z "$login" ] || [ "$trackers" = ERR ]; then
      items+=("hand-over: GitHub didn't answer (gh api user / issues on $repo), so the hand-over comment can't be checked")
    elif [ "$n" != 1 ]; then
      items+=("hand-over: $n open \`PR flow batch:\` trackers in $repo (exactly one is needed)")
    else
      since=$(jq -nr --argjson e "$start" '$e | todate')
      if raw=$(tmo 20 gh api --paginate "repos/$repo/issues/$trackers/comments?since=$since&per_page=100" 2>/dev/null); then
        found=$(printf '%s' "$raw" | jq -r --arg l "$login" --argjson e "$start" \
          '.[]? | select(.user.login == $l) | select((.created_at | fromdate) >= $e) | select(((.body // "") | split("\n")[0] | sub("\r$"; "")) == "Orchestrator hand-over") | .id' 2>/dev/null) || found="ERR"
        [ "$found" = ERR ] || found=$(printf '%s\n' "$found" | head -1)
      else found="ERR"; fi
      if [ "$found" = ERR ]; then
        items+=("hand-over: GitHub didn't answer (comments on $repo#$trackers)")
      elif [ -z "$found" ]; then
        items+=("hand-over: no comment headed \`Orchestrator hand-over\` by $login on $repo#$trackers since this session started")
      fi
    fi
  fi
fi
# End step (both roles). The command comes from the owner's plugin setting, not from the
# workspace, so a session can't choose what this hook runs.
check=${CLAUDE_PLUGIN_OPTION_END_CHECK:-}
case "$check" in *[![:space:]]*) ;; *) check="" ;; esac
if [ -z "$check" ]; then
  items+=("end step: no end check is set: the owner sets the plugin setting \`end_check\` (a command that exits 0 once the workspace's end step has run); until then no DONE passes")
elif case "$scwd" in /*) false ;; *) true ;; esac || case "$scwd" in *[[:cntrl:]]*) true ;; *) false ;; esac || [ ! -d "$scwd" ]; then
  items+=("end step: the folder this session started in is unknown (it started before pr-workflow 0.17.0's hook ran, or the folder is gone)")
elif ! (cd "$scwd" && export PR_WORKFLOW_ROLE="$role" && tmo 60 bash -c "$check") </dev/null >/dev/null 2>&1; then
  items+=("end step: the end check failed (the \`end_check\` setting, run in $scwd): run the workspace's end step first")
fi
# Timers and keep-awake (orchestrator).
if [ "$role" = orchestrator ]; then
  if [ "$event" = Stop ]; then
    nb=$(j '((.background_tasks // []) | length) + ((.session_crons // []) | length)')
    case "$nb" in ''|*[!0-9]*) nb=0 ;; esac
    [ "$nb" -gt 0 ] && items+=("timers: $nb background task(s) or scheduled job(s) still run in this session; stop them")
  fi
  if [ -n "$cpid" ]; then
    left=$(ps -A -o pid=,ppid=,comm= 2>/dev/null | awk -v root="$cpid" '
      { pid[NR]=$1; ppid[NR]=$2; c=$3; sub(/.*\//, "", c); comm[NR]=c }
      END { d[root]=1; changed=1
        while (changed) { changed=0; for (i=1; i<=NR; i++) if (d[ppid[i]] && !d[pid[i]]) { d[pid[i]]=1; changed=1 } }
        for (i=1; i<=NR; i++) if (d[pid[i]] && ppid[i] != root && (comm[i]=="caffeinate" || comm[i]=="systemd-inhibit")) printf "%s %s\n", comm[i], pid[i] }')
    [ -n "$left" ] && items+=("timers: keep-awake still runs below this session ($(printf '%s' "$left" | tr '\n' ' ' | sed 's/ $//')); stop it")
  fi
fi

# The session's open pane watches: target pane = $TMUX_PANE and pid = this Claude pid.
root="${XDG_STATE_HOME:-${HOME:-}/.local/state}/pr-workflow/panes"
find_watches() {
  local d wpid
  watches=()
  # An author's window closes by itself, so only when the process found is surely this session's own.
  [ "$role" != author ] || [ "$own" = 1 ] || return 0
  { [ -n "${TMUX_PANE:-}" ] && [ -n "$cpid" ] && [ -d "$root" ] && [ ! -L "$root" ] && [ -O "$root" ]; } || return 0
  for d in "$root"/w.*; do
    [ -d "$d" ] && [ ! -L "$d" ] && regular "$d/target" || continue
    [ -e "$d/acked" ] || [ -e "$d/superseded" ] && continue
    [ "$(sed -n 's/^pane=//p' "$d/target" | head -1)" = "$TMUX_PANE" ] || continue
    wpid=$(sed -n 's/^pid=//p' "$d/target" | head -1)
    # The pane's pid: Claude itself, or the shell tmux started it under when that shell didn't exec.
    [ "$wpid" = "$cpid" ] || { [ -n "$cparent" ] && [ "$wpid" = "$cparent" ]; } || continue
    watches+=("$d")
  done
}
find_watches

# rearm: a new watch for an author whose own is lost. The record is looked up first: it is written after the
# watcher's start, so "doesn't work" can't mean "not started yet". 10 s for all calls, and no output waited for.
rearm() {
  local pc end=$((SECONDS + 10)) d old=() sfolder="" sname="" sprofile="" srec=""
  pc="$(cd -P "$(dirname "$0")/../bin" 2>/dev/null && pwd)/pr-pane-close"
  [ -f "$pc" ] && start_record && [ "$srec" = session ] || return 0
  for d in ${watches[@]+"${watches[@]}"}; do
    [ "$SECONDS" -lt "$end" ] || return 0
    tmo $((end - SECONDS)) bash "$pc" works "${d##*/}" </dev/null >/dev/null 2>&1
    [ $? = 1 ] || return 0  # it works, or nobody can tell
    old+=("${d##*/}")
  done
  [ "$SECONDS" -lt "$end" ] || return 0
  tmo $((end - SECONDS)) bash "$pc" rearm --pane "$TMUX_PANE" --pid "$cpid" --name "$sname" --profile "$sprofile" \
    ${old[@]+"${old[@]}"} </dev/null >/dev/null 2>&1
  find_watches
}
if [ "$event" = Stop ] && [ "$role" = author ] && [ -n "${TMUX_PANE:-}" ] && [ -n "$cpid" ] && [ "$own" = 1 ]; then rearm; fi

list=$(printf -- '- %s\n' ${items[@]+"${items[@]}"})
if [ ${#items[@]} -eq 0 ]; then
  if [ "$event" = Stop ]; then
    over # first: the watch's `done` closes the pane, and this hook with it
    for d in ${watches[@]+"${watches[@]}"}; do
      [ "$(sed -n 's/^name=//p' "$d/target" | head -1)" = "$done_name" ] && put "$d/done" "$(date +%s) $session"
    done
  fi
  exit 0
fi

msg="pr-workflow DONE gate: \`DONE $done_name\` doesn't count yet; unticked:
$list"
if [ "$event" = PreToolUse ]; then
  jq -nc --arg m "$msg
Deal with these, then send DONE again." '{hookSpecificOutput: {hookEventName: "PreToolUse", permissionDecision: "deny", permissionDecisionReason: $m}}'
  exit 0
fi
for d in ${watches[@]+"${watches[@]}"}; do
  { [ -e "$d/done-unverified" ] || [ -L "$d/done-unverified" ]; } || put "$d/done-unverified" "$(date +%s) $(printf '%s' "$list" | tr '\n' ' ')"
done
if [ "$(j '.stop_hook_active // false')" = true ]; then
  jq -nc --arg m "$msg
The stop goes through, but this pane stays open: the pane watcher reports it to the next orchestrator after 15 minutes." '{systemMessage: $m}'
else
  jq -nc --arg m "$msg
Deal with these, then end with the DONE line again." '{decision: "block", reason: $m}'
fi
exit 0

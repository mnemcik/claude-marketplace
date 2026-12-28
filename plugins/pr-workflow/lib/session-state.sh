# session-state.sh — which windows belong to the run, and what their screens show. Sourced by bin/pr-status.
# Reads tmux and pr-session's start folders; prints only checked values. Not a command.
# shellcheck shell=bash

# The texts on Claude Code's screen, and on a refused push. They can change between versions: only here.
PAT_WORKING='esc to interrupt'
PAT_CHOICE='^[[:space:]│]*❯ [0-9]+[.] '
PAT_CANCEL='esc to cancel'
PAT_TRUST='Quick safety check|Trust this folder\?|Adding a new directory|Is this a directory you created or one you trust'
PAT_INPUT='^[[:space:]│]*❯'
PAT_IDLE='⏵⏵|⏸ |\? for shortcuts'
PAT_PUSH='Permission denied \(publickey\)|agent refused operation'
# The timer line Claude Code closes each message of a session with, and the bullet a message starts with. Below the
# timer it can draw a recap and notices, which are not the session's words.
# The timer and the recap stand at the very left; what a message quotes is indented. The bullet differs between systems.
PAT_TIMER='^(✻|✽|✶|✳|✢) .* for [0-9]'
PAT_MESSAGE='^[[:space:]]*(⏺|●)'
PAT_RECAP='^※ '
PAT_CLAUDE='^(claude|node|[0-9]+[.][0-9]+[.][0-9]+.*)$'
PAT_SHELL='^-?(ba|z|da|fi)?sh$'

file_time() { stat -c %Y "$1" 2>/dev/null || stat -f %m "$1" 2>/dev/null; }

# start_field FILE KEY: a `key: value` line after the last "Load the … skill" line of a first message.
start_field() {
  awk -v k="$2: " '/^Load the `pr-workflow:pr-[a-z]+` skill and follow it\.$/ {on=1; v=""; next}
    on && index($0, k) == 1 {v = substr($0, length(k) + 1)} END {print v}' "$1"
}

# start_file PROMPTS WINDOW: the newest first message of that exact window name, or nothing.
start_file() {
  local f t best="" bt=0
  case "$2" in ''|*[!A-Za-z0-9._-]*) return 0 ;; esac
  for f in "$1/$2".??????/prompt.md; do
    [ -f "$f" ] && [ ! -L "$f" ] && [ -r "$f" ] || continue
    [ "$(start_field "$f" window)" = "$2" ] || continue
    t=$(file_time "$f"); case "$t" in ''|*[!0-9]*) continue ;; esac
    [ "$t" -ge "$bt" ] && { best=$f; bt=$t; }
  done
  [ -z "$best" ] || printf '%s\n' "$best"
}

# start_unclear PROMPTS WINDOW FILE: true when the start folders of that window name don't say clearly what runs in it: one
# can't be read, one without a usable first message is newer than FILE (the newest usable one, or empty), or FILE has no role.
start_unclear() {
  local d f
  case "$2" in ''|*[!A-Za-z0-9._-]*) return 1 ;; esac
  if [ -n "$3" ]; then case "$(start_field "$3" role)" in author|intake|orchestrator) ;; *) return 0 ;; esac; fi
  for d in "$1/$2".??????; do
    [ -d "$d" ] || [ -L "$d" ] || continue
    f=$d/prompt.md
    [ -x "$d" ] || return 0
    [ ! -e "$f" ] || [ -r "$f" ] || return 0
    [ -f "$f" ] && [ ! -L "$f" ] && [ "$(start_field "$f" window)" = "$2" ] && continue
    [ -n "$3" ] && [ ! "$d" -nt "$3" ] || return 0
  done
  return 1
}

# screen_state WINDOW COMMAND DEAD < the pane's visible text: dialog, working, ended, at prompt or unknown.
screen_state() {
  local text below above choice=0 footer
  text=$(grep -v '^[[:space:]]*$')
  # A cursor below the input box, or without one, is a dialog's, on a choice with a number or without: an input box is a
  # `❯` right under a rule, so a line
  # of a wrapped choice that starts with that character isn't one, and neither is a dialog a message above the box quotes.
  below=$(awk -v p="$PAT_INPUT" -v c="$PAT_CHOICE" '{l[NR]=$0; if ($0 ~ c) {cur=NR; typed=(l[NR-1] ~ /^─/)} else if ($0 ~ p) {any=NR; if (l[NR-1] ~ /^─/) {box=NR; open=1} else if (!open) {cur=NR; typed=0}} else if ($0 ~ /^─/) open=0}
    END {if (cur > box) {print typed ? "typed" : "choice"; any=cur} else print "box"; if (any) for (i = any + 1; i <= NR; i++) print l[i]}' <<< "$text")
  case "${below%%$'\n'*}" in choice) choice=1 ;; typed) choice=2 ;; esac
  case "$below" in *$'\n'*) below=${below#*$'\n'} ;; *) below="" ;; esac
  # The choices can quote any text, so Claude Code's own footer is only what stands below a rule under them. That is an input
  # box only when the cursor itself stands right under a rule too ("typed": a list typed into the box).
  footer=$below
  if [ "$choice" != 0 ]; then
    footer=$(awk 'on {print} /^─/ {on=1}' <<< "$below")
    if grep -qiF "$PAT_CANCEL" <<< "$below" || tail -20 <<< "$text" | grep -Eq "$PAT_TRUST"; then
      if grep -Eq "$PAT_IDLE|$PAT_WORKING" <<< "$footer"; then echo unknown; else echo dialog; fi
      return
    fi
  fi
  if [ "$3" = 1 ] || grep -Eq "$PAT_SHELL" <<< "$2"; then echo ended; return; fi
  # A list of choices with a footer this script doesn't know, and no input box.
  if [ "$choice" = 1 ] || { [ "$choice" = 2 ] && [ -z "$footer" ]; }; then echo unknown; return; fi
  if grep -qF "$PAT_WORKING" <<< "$footer
$([ "$choice" != 0 ] || tail -5 <<< "$text")"; then echo working; return; fi
  # The session's last printed line: the one above the last timer, or, when a message without a timer follows it, the
  # last line above the input box or the recap under it. Only what stands below the last thing typed counts.
  above=$(printf '%s\n' "$text" | awk -v p="$PAT_INPUT" -v t="$PAT_TIMER" -v m="$PAT_MESSAGE" -v r="$PAT_RECAP" '{l[NR]=$0; if ($0 ~ p) {prev=last; last=NR}}
    END {for (i = prev + 1; i < last; i++) {if (l[i] ~ t) {end = i; new = 0; rec = 0} else if (l[i] ~ m) {new = 1; rec = 0} else if (l[i] ~ r && !rec) rec = i}
      if (new || !end) {end = rec ? rec : last; while (end - 1 > prev && l[end - 1] ~ /^[[:space:]]*(─|✔ Update )/) end--}
      if (end - 1 > prev) print l[end - 1]}')
  if printf '%s\n' "$above" | sed 's/^[[:space:]]*//; s/^⏺[[:space:]]*//; s/^●[[:space:]]*//; s/[[:space:]]*$//' | grep -Fxq "DONE $1"; then echo ended; return; fi
  if [ -n "$footer" ] && grep -Eq "$PAT_IDLE" <<< "$footer"; then echo "at prompt"; return; fi
  echo unknown
}

# pick_pane < `<pane> <dead> <command>` lines of one window: the line of the pane Claude Code runs in, or nothing when a
# split window doesn't show which one that is.
pick_pane() { awk -v p="$PAT_CLAUDE" '{all++; one = $0; c = $3; if ($2 != 1 && c ~ p) {n++; hit = $0}} END {if (all == 1) print one; else if (n == 1) print hit}'; }

# dialog_sum: a checksum of the whole screen a dialog is on, so that the next one in the same window counts as new. What runs
# on while it is open doesn't change it: spinner lines, the countdown ("blocked in 1:24"), a running time in brackets or in a list of agents, a token count.
# The command itself, indented by three or more, stays as it is.
dialog_sum() {
  grep -v '^[[:space:]]*$' | grep -Ev '^(✻|✽|✶|✳|✢|·|\*) .*(…|\.\.\.)' \
    | sed -E -e '/^   /b' -e 's/blocked in [0-9]+:[0-9][0-9]([^0-9:]|$)/blocked in \1/g; /^ *(◯|⏺|●) /s/([0-9]+h )?([0-9]+m )?[0-9]+s( |$)//g; s/\(([0-9]+h )?([0-9]+m )?[0-9]+s( · [^)]*)?\)//g; s/(↑|↓) [0-9.]+k? tokens//g' | cksum | tr ' ' '-'
}

# repo_of DIR: owner/repo of the folder's origin on GitHub, or nothing.
repo_of() {
  local u; u=$(git -C "$1" remote get-url origin 2>/dev/null) || return 0
  u=${u%.git}; u=${u%/}
  printf '%s\n' "$u" | sed -nE 's#^.*[/:]([A-Za-z0-9_.-]+/[A-Za-z0-9_.-]+)$#\1#p'
}

# unpushed DIR: the number of commits the upstream lacks, "none" with no upstream, or nothing when it can't be read. In a
# clone that pushes to another remote (an author's, to the fork), it is the branch there that counts.
unpushed() {
  local up='@{u}' to from b
  git -C "$1" rev-parse --git-dir >/dev/null 2>&1 || return 0
  to=$(git -C "$1" config remote.pushDefault 2>/dev/null) || to=""
  b=$(git -C "$1" symbolic-ref -q --short HEAD 2>/dev/null) || b=""
  from=$(git -C "$1" config "branch.$b.remote" 2>/dev/null) || from=origin
  # With git's default push.default, @{push} doesn't resolve for such a clone: the branch of the same name is meant.
  if [ -n "$to" ] && [ "$to" != "$from" ]; then
    up='@{push}'; git -C "$1" rev-parse --verify -q "$up" >/dev/null 2>&1 || up="refs/remotes/$to/$b"
  fi
  if git -C "$1" rev-parse --verify -q "$up" >/dev/null 2>&1; then git -C "$1" rev-list --count "$up..HEAD" 2>/dev/null
  else echo none; fi
}

# session-state.sh — which windows belong to the run, and what their screens show. Sourced by bin/pr-status.
# Reads tmux and pr-session's start folders; prints only checked values. Not a command.
# shellcheck shell=bash

# The texts on Claude Code's screen, and on a refused push. They can change between versions: only here.
PAT_WORKING='esc to interrupt'
PAT_CHOICE='^[[:space:]│]*❯ [0-9]+\. '
PAT_CANCEL='esc to cancel'
PAT_TRUST='Quick safety check|Adding a new directory|Is this a directory you created or one you trust'
PAT_INPUT='^[[:space:]│]*❯'
PAT_IDLE='⏵⏵|⏸ |\? for shortcuts'
PAT_PUSH='Permission denied \(publickey\)|agent refused operation'
# What Claude Code draws between a session's last message and the input box: its timer, a notice, rules, and then
# sometimes a recap, which can wrap over several lines and is always the last.
PAT_CHROME='^[[:space:]]*(✻|✽|✶|✳|✢|─|✔ Update )'
PAT_RECAP='^[[:space:]]*※'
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
    [ -f "$f" ] && [ ! -L "$f" ] || continue
    [ "$(start_field "$f" window)" = "$2" ] || continue
    t=$(file_time "$f"); case "$t" in ''|*[!0-9]*) continue ;; esac
    [ "$t" -ge "$bt" ] && { best=$f; bt=$t; }
  done
  [ -z "$best" ] || printf '%s\n' "$best"
}

# screen_state WINDOW COMMAND DEAD < the pane's visible text: dialog, working, ended, at prompt or unknown.
screen_state() {
  local text below above
  text=$(grep -v '^[[:space:]]*$')
  # Below the input box: the status line, Claude Code's own footer, and a list of agents under it.
  below=$(printf '%s\n' "$text" | awk -v p="$PAT_INPUT" '$0 ~ p {b=""; on=1; next} on {b = b $0 "\n"} END {printf "%s", b}')
  # In a dialog the lowest `❯` stands on a choice, not in an input box: the same words in a session's output don't count.
  if printf '%s\n' "$text" | grep -E "$PAT_INPUT" | tail -1 | grep -Eq "$PAT_CHOICE" && ! grep -Eq "$PAT_IDLE|$PAT_WORKING" <<< "$below" \
     && { printf '%s\n' "$text" | tail -6 | grep -qiF "$PAT_CANCEL" || printf '%s\n' "$text" | tail -20 | grep -Eq "$PAT_TRUST"; }; then echo dialog; return; fi
  if [ "$3" = 1 ] || grep -Eq "$PAT_SHELL" <<< "$2"; then echo ended; return; fi
  if grep -qF "$PAT_WORKING" <<< "$below
$(tail -5 <<< "$text")"; then echo working; return; fi
  # The end of the session's last message: up to fifteen lines above the input box, after the last thing typed.
  above=$(printf '%s\n' "$text" | awk -v p="$PAT_INPUT" -v r="$PAT_RECAP" '{l[NR]=$0; if ($0 ~ p) {prev=last; last=NR}}
    END {for (i = (prev > last - 16 ? prev : last - 16) + 1; i < last; i++) {if (l[i] ~ r) exit; if (i > 0) print l[i]}}')
  if printf '%s\n' "$above" | grep -Ev "$PAT_CHROME" | tail -1 | sed 's/^[[:space:]]*//; s/^⏺[[:space:]]*//; s/[[:space:]]*$//' | grep -Fxq "DONE $1"; then echo ended; return; fi
  if [ -n "$below" ] && grep -Eq "$PAT_IDLE" <<< "$below"; then echo "at prompt"; return; fi
  echo unknown
}

# dialog_sum: a checksum of the dialog on the screen, so that the next one in the same window counts as new. A running
# countdown doesn't change it.
dialog_sum() { grep -v '^[[:space:]]*$' | tail -20 | sed -E 's/[0-9]+:[0-9][0-9]//g' | cksum | tr ' ' '-'; }

# repo_of DIR: owner/repo of the folder's origin on GitHub, or nothing.
repo_of() {
  local u; u=$(git -C "$1" remote get-url origin 2>/dev/null) || return 0
  u=${u%.git}; u=${u%/}
  printf '%s\n' "$u" | sed -nE 's#^.*[/:]([A-Za-z0-9_.-]+/[A-Za-z0-9_.-]+)$#\1#p'
}

# unpushed DIR: the number of commits the upstream lacks, "none" with no upstream, or nothing when it can't be read.
unpushed() {
  git -C "$1" rev-parse --git-dir >/dev/null 2>&1 || return 0
  if git -C "$1" rev-parse --verify -q '@{u}' >/dev/null 2>&1; then git -C "$1" rev-list --count '@{u}..HEAD' 2>/dev/null
  else echo none; fi
}

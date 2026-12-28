# run-sessions.sh — which sessions pr-session started, and which of them run (README, "After a restart").
# Sourced by bin/pr-session, for --list and --resume. Needs lib/session-state.sh. Not a command.
# Everything read from a start folder is only compared or checked again: a session can write there.
# shellcheck shell=bash disable=SC2034

# Compared as text, so in lower case everywhere, as Claude Code and a start write it.
RS_UUID='^[0-9a-f]{8}(-[0-9a-f]{4}){3}-[0-9a-f]{12}$'

rs_mine() { [ -f "$1" ] && [ ! -L "$1" ] && [ -O "$1" ]; }
# rs_folder PATH: true for a start folder of the user's own. By its whole name, also the ending: a tool's own error prints
# it as it is, and a session can make such a folder.
rs_folder() {
  case "${1##*/}" in *[!A-Za-z0-9._-]*) return 1 ;; esac
  [ -d "$1" ] && [ ! -L "$1" ] && [ -O "$1" ] && rs_mine "$1/prompt.md"
}

# rs_records PROMPTS: the start folders of sessions that got a window, into RS_DIR, RS_ID, RS_PROFILE and RS_FILE (the
# name of the file with the ID: `session`, or `session.resuming.<pid>` while a call of --resume holds it).
rs_records() {
  local d f l i p try seen
  RS_DIR=() RS_ID=() RS_PROFILE=() RS_FILE=()
  [ -d "$1" ] && [ ! -L "$1" ] && [ -O "$1" ] || return 0
  for d in "$1"/*.?????? "$1"/.*.??????; do
    rs_folder "$d" || continue
    # Again when there is no such file: it can be renamed between the look for the names and the look at the file. A
    # start that opened no window has none.
    for ((try = 0; try < 20; try++)); do seen=0; for f in "$d"/session "$d"/session.resuming.*; do
      rs_mine "$f" || continue
      seen=1 i="" p="-"
      { while IFS= read -r -n 200 l; do case "$l" in id=*) i=${l#id=} ;; profile=*) p=${l#profile=} ;; esac; done < "$f"; } 2>/dev/null || { seen=0; continue; }
      [[ $i =~ $RS_UUID ]] || continue
      case "$p" in *[!A-Za-z0-9_]*|_*) continue ;; esac
      RS_DIR+=("$d") RS_ID+=("$i") RS_PROFILE+=("$p") RS_FILE+=("${f##*/}")
      break
    done; [ "$seen" = 0 ] && [ -e "$d/start" ] || break; done
  done
}
rs_window() { local n=${1##*/}; printf '%s' "${n%.??????}"; } # the window name in a start folder's name

# rs_look CLAUDE: what runs now. RS_AGENTS: "<id> <pid> <status> <name>" of each session Claude Code lists with a process.
# RS_ARGS: "<id> <pid> <yes|no> <name>" of each process that has a role agent and a session ID in its command line; yes:
# with --settings. RS_PS: every process of the user. Returns 1, with the reason in RS_ERROR, when one can't be read.
rs_look() {
  local out
  RS_AGENTS="" RS_ARGS="" RS_PS="" RS_ERROR=""
  command -v jq >/dev/null 2>&1 || { RS_ERROR="jq not found"; return 1; }
  out=$(sb_limit 20 "$1" agents --json 2>/dev/null </dev/null) && [ -n "$out" ] && RS_AGENTS=$(printf '%s' "$out" | jq -r -s '
      if length != 1 or (.[0] | type) != "array" then error("shape") else .[0][] end
      | if type != "object" then error("shape") else select(.pid != null) end
      | if (.pid | type) == "number" and .pid > 0 and .pid == (.pid | floor) and .pid < 1e10 and (.sessionId | type) == "string"
          and (.sessionId | test("^[0-9A-Fa-f]{8}(-[0-9A-Fa-f]{4}){3}-[0-9A-Fa-f]{12}\\z")) then . else error("shape") end
      | "\(.sessionId | ascii_downcase) \(.pid) \(.status // "unknown" | tostring | gsub("[^A-Za-z0-9_-]"; "") | if . == "" then "unknown" else . end) \(.name // "" | tostring | gsub("[[:cntrl:]]"; " "))"' 2>/dev/null) \
    || { RS_ERROR="Claude Code doesn't say which sessions run (claude agents --json)"; return 1; }
  RS_PS=$(ps -U "$(id -u)" -ww -o pid=,ppid=,args= 2>/dev/null) && [ -n "$RS_PS" ] || { RS_ERROR="ps doesn't list the processes"; return 1; }
  # `pr-identity run` has the session's words too: as the helper beside it, or before it turns into the session. It is
  # known by its place, `bash <path>/pr-identity run` before any option, never by words that stand elsewhere.
  # An option can stand in any order, and the settings and the first message are free text that can hold such words too.
  # So every ID that follows an ID option anywhere counts: a wrong hit refuses a resume, a missed one opens a second session.
  RS_ARGS=$(printf '%s\n' "$RS_PS" | awk '
    $1 !~ /^[0-9]+$/ || $2 !~ /^[0-9]+$/ {next}
    { t = $0 " "; if (t !~ / --agent[ =]pr-workflow:pr-/) next
      i = index(t, "/pr-identity run "); if (i && i < index(t, " -") && $3 ~ /(^|\/)bash$/) next
      o = t; e = index(o, " -- "); if (e) o = substr(o, 1, e)
      name = "-"; if (match(o, / --name[ =][^ ]+/)) name = substr(o, RSTART + 8, RLENGTH - 8)
      split("", had)
      while (match(t, / ((--session-id|--resume|-r)[ =]|-r)[0-9A-Fa-f-]+ /)) {
        id = tolower(substr(t, RSTART + 1, RLENGTH - 2)); sub(/^(-r|[^ =]*[ =])[ =]?/, "", id); t = substr(t, RSTART + RLENGTH - 1)
        if (length(id) != 36 || id in had) continue
        had[id] = 1; print id " " $1 " " (o ~ / --settings[ =]/ ? "yes" : "no") " " name } }')
}
# rs_line LIST FIELD VALUE: the first line of LIST whose field 1 or 2 is VALUE.
rs_line() { printf '%s\n' "$1" | awk -v f="$2" -v v="$3" '$f == v {print; exit}'; }

# rs_runs ID: true when a session with that ID runs; sets RS_PID and RS_STATUS. One that Claude Code lists under another
# ID (after /clear) is found by its command line, and one it doesn't list yet (a dialog at its start) is "starting".
rs_runs() {
  local l
  RS_PID="" RS_STATUS=""
  l=$(rs_line "$RS_AGENTS" 1 "$1")
  if [ -z "$l" ]; then
    l=$(rs_line "$RS_ARGS" 1 "$1"); [ -n "$l" ] || return 1
    l=${l#* }; RS_PID=${l%% *}
    l=$(rs_line "$RS_AGENTS" 2 "$RS_PID"); [ -n "$l" ] || { RS_STATUS=starting; return 0; }
  fi
  l=${l#* }; RS_PID=${l%% *}; l=${l#* }; RS_STATUS=${l%% *}
}
rs_settings() { local l; l=$(rs_line "$RS_ARGS" 2 "$1"); case "$l" in *' yes '*) echo yes ;; *) echo no ;; esac; }
# rs_named NAME: true when a running session has that name.
rs_named() {
  { printf '%s\n' "$RS_AGENTS"; printf '%s\n' "$RS_ARGS"; } \
    | awk -v n="$1" '{sub(/^[^ ]+ [^ ]+ [^ ]+ /, "")} $0 == n {hit = 1} END {exit !hit}'
}
# rs_held FILE: true when that file name says that a call of --resume holds the session now.
rs_held() {
  local p=${1#session.resuming.}
  [ "$p" != "$1" ] || return 1
  case "$p" in ''|*[!0-9]*) return 1 ;; esac
  [ "$p" != $$ ] || return 1   # not this call's: it asks before it takes the file
  case "$(ps -ww -o args= -p "$p" 2>/dev/null)" in *pr-session*) return 0 ;; esac
  return 1
}
# rs_pane PID PANES: the pane ("<pane> <pid>" lines) whose process is PID or an ancestor of it, or "-".
rs_pane() {
  { printf '%s\n' "$2"; echo '='; printf '%s\n' "$RS_PS"; } | awk -v p="$1" '
    $0 == "=" {on = 1; next} !on {pane[$2] = $1; next} $1 ~ /^[0-9]+$/ {up[$1] = $2}
    END {for (i = 0; i < 30 && p > 1; i++) {if (p in pane) {print pane[p]; exit} p = up[p]} print "-"}'
}
# rs_newer PROMPTS FOLDER PROFILE ROLE ITEM: true when a later start replaced the one in FOLDER: for an author one for the
# same item, for the other roles one of that role. By the time of prompt.md, which a resume leaves alone. A start counts
# from the moment it opens its window (`opened`), also when it was killed before it wrote its ID. A start writes its ID
# before it removes `opened`, so `opened` is looked for first and the IDs are read again after it: none falls in between.
rs_newer() {
  local i d RS_DIR RS_ID RS_PROFILE RS_FILE
  for d in "$1"/*.?????? "$1"/.*.??????; do
    rs_folder "$d" && rs_mine "$d/opened" && rs_mine "$d/start" || continue
    [ "$(sed -n 's/^profile=//p' "$d/start" | head -1)" = "$3" ] && rs_later "$d" "$2" "$4" "$5" && return 0
  done
  rs_records "$1"
  for ((i = 0; i < ${#RS_DIR[@]}; i++)); do
    [ "${RS_PROFILE[$i]}" = "$3" ] && rs_later "${RS_DIR[$i]}" "$2" "$4" "$5" && return 0
  done
  return 1
} 2>/dev/null # a record that can't be read counts for nothing here, so no tool's own error about it either
rs_later() { # NEW OLD ROLE ITEM
  [ "$1" != "$2" ] && [ "$1/prompt.md" -nt "$2/prompt.md" ] && [ "$(start_field "$1/prompt.md" role)" = "$3" ] || return 1
  [ "$3" != author ] || [ "$(start_field "$1/prompt.md" item)" = "$4" ] || return 1
  RS_BY=$(rs_window "$1")
}
rs_resumed() { local f; for f in "$1"/session.resuming.*; do ! rs_mine "$f" || ! rs_held "${f##*/}" || return 0; done; return 1; }
# rs_opening PROMPTS NAME FOLDER later|any: true when another start of that name than the one in FOLDER has opened its window
# and has no ID yet, or is being resumed by another call (later: only one that is newer than FOLDER, if that isn't empty),
# or got its ID since rs_records read RS_DIR; RS_AT is its folder. `opened` first, then the IDs, as in rs_newer.
rs_opening() {
  local d i known=$'\n'
  for d in ${RS_DIR[@]+"${RS_DIR[@]}"}; do known="$known$d"$'\n'; done
  local RS_DIR RS_ID RS_PROFILE RS_FILE
  for d in "$1/$2".??????; do
    [ "$d" != "$3" ] && rs_folder "$d" && { rs_mine "$d/opened" || rs_resumed "$d"; } || continue
    if [ "$4" = any ] || [ -z "$3" ] || [ "$d/prompt.md" -nt "$3/prompt.md" ]; then RS_AT=$d; return 0; fi
  done
  rs_records "$1"
  for ((i = 0; i < ${#RS_DIR[@]}; i++)); do
    [ "$(rs_window "${RS_DIR[$i]}")" = "$2" ] || continue
    case "$known" in *$'\n'"${RS_DIR[$i]}"$'\n'*) ;; *) RS_AT=${RS_DIR[$i]}; return 0 ;; esac
  done
  return 1
}
# rs_opened PROMPTS ID: the same for an ID that no record had: true when a start with it has opened its window (its `opened`
# says which ID it will record), or has recorded it since. RS_AT is its folder.
rs_opened() {
  local d i l RS_DIR RS_ID RS_PROFILE RS_FILE
  for d in "$1"/*.?????? "$1"/.*.??????; do
    rs_folder "$d" && rs_mine "$d/opened" || continue
    l=""; { IFS= read -r -n 200 l < "$d/opened"; } 2>/dev/null
    [ "$l" != "id=$2" ] || { RS_AT=$d; return 0; }
  done
  rs_records "$1"
  for ((i = 0; i < ${#RS_DIR[@]}; i++)); do [ "${RS_ID[$i]}" != "$2" ] || { RS_AT=${RS_DIR[$i]}; return 0; }; done
  return 1
}

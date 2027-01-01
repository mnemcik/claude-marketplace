# author-sandbox.sh — what the author sandbox protects and allows (README, "The author sandbox").
# Sourced by bin/pr-session, which starts an author with it, and bin/pr-identity, whose whoami tries it from inside.
# Needs lib/identity-settings.sh. Not a command.
# shellcheck shell=bash

# The independent-review version whose container script takes options; an older one can't be called in the sandbox.
SB_REVIEW_MIN=0.7.0

# sb_under A B: true when the absolute path A is B, or lies in it, by name. The slash is part of the quoted text, because
# bash 5 matches nothing with an empty quoted text in front of a pattern, as `/` without its slash would be.
sb_under() { local b="${2%/}/"; case "${1%/}/" in "$b"*) return 0 ;; esac; return 1; }
# sb_split PATH: the nearest part that exists into SB_HAVE, and the missing rest into SB_REST.
sb_split() { SB_HAVE=$1 SB_REST=""; while [ ! -e "$SB_HAVE" ]; do SB_REST="/${SB_HAVE##*/}$SB_REST"; SB_HAVE=${SB_HAVE%/*}; [ -n "$SB_HAVE" ] || SB_HAVE=/; done; }
# sb_above A B: true when A, or a folder above it, is the same file as B on the disk. `-ef` compares device and inode
# and starts no process.
sb_above() { local p=$1; while :; do [ ! "$p" -ef "$2" ] || return 0; case "$p" in /|'') return 1 ;; esac; p=${p%/*}; p=${p:-/}; done; }
# sb_in A B: true when A is B, or lies in it, whatever the two are called: a folder can have many names, so it is the
# folder on the disk that counts, and the name only as one more reason. Both are absolute and without links (sb_real).
# What holds a Mac's data volume holds everything. Of two paths that aren't there yet, in the same folder, the rest is
# compared by name without letter case; with a letter outside ASCII the disk may see a name differently, so that counts
# as the same.
sb_in() {
  local LC_ALL=C a ar b br rc=1
  ! sb_under "$1" "$2" || return 0
  sb_split "$1"; a=$SB_HAVE ar=$SB_REST; sb_split "$2"; b=$SB_HAVE br=$SB_REST
  if [ -z "$br" ]; then
    sb_above "$a" "$b" || { [ -e /System/Volumes/Data ] && sb_above /System/Volumes/Data "$b"; }; return
  fi
  { [ -n "$ar" ] && [ "$a" -ef "$b" ]; } || return 1
  case "$ar$br" in *[![:ascii:]]*) return 0 ;; esac
  # In a subshell, so that the option doesn't stay on.
  ( shopt -s nocasematch; case "$ar/" in "$br/"*) exit 0 ;; esac; exit 1 ) && rc=0
  return $rc
}
# sb_near A B: true when one of the two is the other, or lies in it.
sb_near() { sb_in "$1" "$2" || sb_in "$2" "$1"; }
# sb_link PATH: where a link leads, as an absolute path, into SB_LINK. The dot keeps a line break at the end of a name,
# and -n is there because a Mac's readlink adds none of its own to such a name.
sb_link() {
  local t; t=$(readlink -n "$1" && echo .) || return 1
  t=${t%.}
  case "$t" in /*) SB_LINK=$t ;; *) SB_LINK="${1%/*}/$t" ;; esac
}
# sb_walk PATH: follows PATH from its start, one part at a time: the only place here that works out where a path leads.
# SB_END is where the way ends, without links, `.` or `..`; a part that isn't there counts as a plain folder, which may
# appear later. SB_TRAIL gets every folder where a change could lead the way elsewhere: that of each link, and each folder
# which `..` leaves again, with the one above it. The folder and not the link, because a test of a link looks at what it
# leads to. SB_LINKS gets the links themselves.
# Returns 1 with the reason in SB_STOP when the way has no end (SB_END is empty then) or a folder on it can't be opened,
# so that what follows only looks missing. It starts a process only per link, as there can be thousands of them.
sb_walk() {
  local todo=$1 cur="" c n=0 links=0
  SB_TRAIL=() SB_LINKS=() SB_END="" SB_STOP=""
  case "$todo" in /*) ;; *) todo="$PWD/$todo" ;; esac
  while [ -n "$todo" ]; do
    n=$((n + 1))
    { [ $n -le 400 ] && [ $links -le 40 ]; } || { SB_STOP="$1 has too many parts or links to follow, or links that go in a circle"; return 1; }
    todo=${todo#/}; c=${todo%%/*}
    case "$todo" in */*) todo="/${todo#*/}" ;; *) todo="" ;; esac
    case "$c" in
      ''|.) continue ;;
      ..) [ -z "$cur" ] || { SB_TRAIL+=("$cur"); cur=${cur%/*}; SB_TRAIL+=("${cur:-/}"); }; continue ;;
    esac
    [ -n "$SB_STOP" ] || [ ! -d "${cur:-/}" ] || [ -x "${cur:-/}" ] || SB_STOP="the folder ${cur:-/} can't be opened, so nobody can tell where $1 leads"
    if [ -L "$cur/$c" ] && sb_link "$cur/$c"; then links=$((links + 1)); SB_TRAIL+=("${cur:-/}"); SB_LINKS+=("$cur/$c"); todo="$SB_LINK$todo"; cur=""
    else [ ! -L "$cur/$c" ] || SB_STOP="the link $cur/$c can't be read"; cur="$cur/$c"; fi
  done
  SB_END=${cur:-/}
  [ -z "$SB_STOP" ]
}
# sb_real PATH: into SB_REAL where PATH leads, in the disk's own spelling as far as it exists. Returns 1 like sb_walk,
# with what could be found out; the launcher refuses then, and from inside the session it is expected.
sb_real() {
  local r rc=0
  sb_walk "$1" || rc=1
  [ -n "$SB_END" ] || { case "$1" in /*) SB_REAL=$1 ;; *) SB_REAL="$PWD/$1" ;; esac; return 1; }
  sb_split "$SB_END"
  # realpath only for the spelling, such as the letter case: there is no link left.
  r=$(realpath "$SB_HAVE" 2>/dev/null && echo .) && r=${r%.} && r=${r%$'\n'} && [ -n "$r" ] || { r=$SB_HAVE rc=1; SB_STOP=${SB_STOP:-"realpath can't look up $SB_HAVE"}; }
  # A Mac's data volume is a second name for most folders of the disk; what holds the volume counts as the whole disk.
  case "$r" in
    /System|/System/Volumes|/System/Volumes/Data) r=/ ;;
    /System/Volumes/Data/*) [ ! "${r#/System/Volumes/Data}" -ef "$r" ] || r=${r#/System/Volumes/Data} ;;
  esac
  SB_REAL="${r%/}$SB_REST"
  [ -n "$SB_REAL" ] || SB_REAL=/
  return $rc
}
# sb_swapped: after sb_walk, the first link on the way that isn't root's, into SB_LINK. A command in the sandbox can put a
# link in the place of a folder it may write to, and the next start would follow it. Root's (a Mac's /tmp) it can't make
# lead where it wants.
sb_swapped() { for SB_LINK in ${SB_LINKS[@]+"${SB_LINKS[@]}"}; do [ -n "$(find "$SB_LINK" -prune -user 0 -print 2>/dev/null)" ] || return 0; done; return 1; }
# sb_read PATH: the text of a file that an author could have changed, into SB_TEXT, for use outside the sandbox: only a
# regular file without a link on its way, or it could be any other file. PATH is a real path but for its end. The file is
# opened once, and what was opened is compared with what is at PATH, so a single swap in between shows. A folder above it
# that is swapped back and forth in step with this can still pass another file of the same name. A hard link isn't
# noticed. Returns 1 otherwise.
sb_read() {
  local id
  sb_id() { stat -c %d:%i "$@" 2>/dev/null || stat -f %d:%i "$@" 2>/dev/null; } # GNU's, else BSD's
  SB_TEXT=""
  { [ -f "$1" ] && [ ! -L "$1" ]; } || return 1
  exec 3< "$1" || return 1
  id=$(stat -L -c %d:%i - <&3 2>/dev/null || stat -f %d:%i <&3 2>/dev/null)
  if [ -n "$id" ] && sb_real "$1" && [ "$SB_REAL" = "$1" ] && [ "$(sb_id "$1")" = "$id" ]; then SB_TEXT=$(cat <&3; echo .) SB_TEXT=${SB_TEXT%.}; else id=""; fi
  exec 3<&-
  [ -n "$id" ]
}
# sb_dots PATH: true when a part of PATH is `..`.
sb_dots() { case "/$1/" in */../*) return 0 ;; esac; return 1; }
# sb_plain PATH: no control character, and none that a permission rule or a sandbox list reads as a pattern. Nor a hidden
# folder at the top of the disk: on a Mac, /.nofollow, /.resolve and /.vol are second names for every folder.
sb_plain() { case "$1" in /.*|*[[:cntrl:]]*|*[]*?{}\(\)!\\[]*) return 1 ;; esac; }

# sb_add PATH: a protected place, as written and by its real path. Returns 1 like sb_real.
sb_add() {
  local p x g=$1 rc=0
  case "$g" in /*) ;; *) g="$PWD/$g" ;; esac
  sb_real "$g" || rc=1
  for p in "$g" "$SB_REAL"; do
    for x in ${SB_PLACES[@]+"${SB_PLACES[@]}"}; do [ "$x" = "$p" ] && continue 2; done
    SB_PLACES+=("$p")
  done
  return $rc
}
# sb_keys: every key file that a pr-workflow setting names (`…_key_file`), of every profile and of the user settings,
# into SB_KEYS. Which of the two a file is follows from where it is looked for, never from its path: a config folder can
# have any name. The key files that the identity loaded have to be among them. Returns 1 with the reason in SB_ERROR.
sb_keys() {
  local f out k l pick user=1 x
  pick='to_entries[] | select(.key | endswith("_key_file")) | .key as $k | .value | select(. != null and . != "") | if type != "string" or test("[[:cntrl:]]") or (startswith("/") | not) then error("bad") else "\($k)\t\(.)" end'
  SB_KEYS=()
  for f in "${CLAUDE_CONFIG_DIR:-${HOME:-}/.claude}/settings.json" "${XDG_CONFIG_HOME:-${HOME:-}/.config}"/pr-workflow/profiles/*.json; do
    if [ "$user" = 1 ]; then l="(.pluginConfigs // {}) | to_entries[] | select(.key | startswith(\"pr-workflow@\")) | .value.options // {} | $pick"; else l=$pick; fi
    user=0 # the first one is the user settings
    [ -e "$f" ] || [ -L "$f" ] || continue
    out=$(jq -r "$l" "$f" 2>/dev/null) || { SB_ERROR="can't read which key files $f names"; return 1; }
    while IFS=$'\t' read -r k l; do
      [ -n "$l" ] || continue
      ! sb_dots "$l" || { SB_ERROR="the setting $k in $f holds \`..\`: $l"; return 1; }
      SB_KEYS+=("$l")
    done <<< "$out"
  done
  for k in ID_author_app_key_file ID_push_app_key_file; do
    l=${!k:-}; [ -n "$l" ] || continue
    for x in ${SB_KEYS[@]+"${SB_KEYS[@]}"}; do [ "$x" != "$l" ] || continue 2; done
    SB_ERROR="the identity uses the key file $l, but it isn't among the key files found in the settings, so it wouldn't be protected"; return 1
  done
}
# sb_places [strict]: the protected places, into SB_PLACES: the Mac's keychain, the keys, your own sign-ins, the
# key to Podman's virtual machine (it has your folders mounted, and a session with local_ports reaches its SSH port), and
# SB_PROTECT. "strict", from outside: a place that holds the home folder is an error, because the session works in there,
# and so is a protected folder that can't be searched for links, or a way that can't be followed to its end; from inside,
# none can be. SB_HOPS gets what sb_walk passes on the way out of a protected folder. Returns 1 with the reason in SB_ERROR.
sb_places() {
  local strict=0 p l i x h home c="${XDG_CONFIG_HOME:-${HOME:-}/.config}"
  SB_PLACES=() SB_HOPS=()
  add() { sb_add "$1" || [ "$strict" = 0 ] || { SB_ERROR="a protected place: $SB_STOP"; return 1; }; }
  [ "${1:-}" != strict ] || strict=1
  sb_keys || return 1
  [ "$(uname -s)" != Darwin ] || add "$HOME/Library/Keychains" || return 1
  for p in ${SB_KEYS[@]+"${SB_KEYS[@]}"} "$HOME/.config/gh" "$c/gh" "$HOME/.ssh" "$HOME/.netrc" "$HOME/.git-credentials" \
           "$HOME/.config/git/credentials" "$c/git/credentials" \
           "$HOME/.local/share/containers/podman/machine" "${XDG_DATA_HOME:-$HOME/.local/share}/containers/podman/machine" ${SB_PROTECT[@]+"${SB_PROTECT[@]}"}; do add "$p" || return 1; done
  # The owner's own gh folder, where they moved it. In a session of `pr-identity run` the variable names the App's.
  [ -z "${GH_CONFIG_DIR:-}" ] || { [ -n "${PR_IDENTITY_DIR:-}" ] && [ "$GH_CONFIG_DIR" = "$PR_IDENTITY_DIR/gh" ]; } || add "$GH_CONFIG_DIR" || return 1
  # A file that is only linked into a protected folder can be read by its real path too, and so on from there: the
  # list grows while it is gone through. Only what isn't in a place already is added, so it ends.
  i=0; sb_real "$HOME"; home=$SB_REAL
  while [ $i -lt ${#SB_PLACES[@]} ]; do
    p=${SB_PLACES[$i]}; i=$((i + 1))
    [ "$strict" = 0 ] || ! sb_in "$home" "$p" || { SB_ERROR="the protected place $p is too wide: it holds your home folder (it is a protect entry, or a link in a protected folder leads there)"; return 1; }
    { [ -d "$p" ] && [ ! -L "$p" ]; } || continue # a link's real folder is on the list too
    while IFS= read -r -d '' l; do
      case "$l" in
        /*) ;;
        0) break ;; # find's exit code, the last entry
        *) [ "$strict" = 1 ] || break; SB_ERROR="can't search the protected folder $p for links"; return 1 ;;
      esac
      sb_walk "$l" || [ "$strict" = 0 ] || { SB_ERROR="a link in the protected folder $p: $SB_STOP"; return 1; }
      for h in ${SB_TRAIL[@]+"${SB_TRAIL[@]}"}; do
        sb_under "$h" "$p" && continue
        for x in ${SB_HOPS[@]+"${SB_HOPS[@]}"}; do [ "$x" != "$h" ] || continue 2; done
        SB_HOPS+=("$h")
      done
      [ -z "$SB_END" ] || for x in "${SB_PLACES[@]}"; do ! sb_under "$SB_END" "$x" || continue 2; done
      sb_real "$l" || [ "$strict" = 0 ] || { SB_ERROR="a link in the protected folder $p: $SB_STOP"; return 1; }
      for x in "${SB_PLACES[@]}"; do ! sb_under "$SB_REAL" "$x" || continue 2; done
      [ ${#SB_PLACES[@]} -lt 300 ] || { SB_ERROR="more than 300 protected places: too many links lead out of the protected folders, the last one is $l"; return 1; }
      SB_PLACES+=("$SB_REAL")
    done < <(find "$p/" -type l -print0 2>/dev/null; printf '%s\0' $?)
  done
}

# sb_load FILE: the sandbox file, checked like a profile, into SB_HOSTS, SB_WRITE, SB_PROTECT, SB_PORTS and SB_PUSH_CHECK. Returns 1
# with the reason in SB_ERROR. SB_FILE is its path without links above it, which is the one that was checked.
sb_load() {
  local f=$1 out k v
  SB_ERROR="" SB_HOSTS=() SB_WRITE=() SB_PROTECT=() SB_PORTS=false SB_PUSH_CHECK=""
  sb_plain "$f" || { SB_ERROR="its path holds a character that a permission rule would read as a pattern"; return 1; }
  ! sb_dots "$f" || { SB_ERROR="the setting author_sandbox holds \`..\`"; return 1; }
  id_safe_dir "$(dirname "$f")" || { SB_ERROR=$ID_ERROR; return 1; }
  f="${ID_DIR%/}/$(basename "$f")"; SB_FILE=$f
  sb_plain "$f" || { SB_ERROR="its path holds a character that a permission rule would read as a pattern"; return 1; }
  { [ -f "$f" ] && [ ! -L "$f" ] && [ -O "$f" ] && [ -z "$(find "$f" -prune \( -perm -020 -o -perm -002 \) -print 2>&1)" ]; } \
    || { SB_ERROR="no such file, a link, not yours, or writable by others"; return 1; }
  # shellcheck disable=SC2016
  out=$(jq -r -s '
    def list($k): if has($k) | not then empty elif (.[$k] | type) != "array" then "error\t\($k) must be a list" else .[$k][] end;
    def path($k): list($k) | if type == "string" and startswith("error\t") then . elif type != "string" then "error\t\($k) holds something that is no text"
      elif test("[[:cntrl:]\u2028\u2029]") or (test("^(/|~/)") | not) then "error\t\($k): \(@json) isn'"'"'t a path that starts with / or ~/" else "\($k)\t\(.)" end;
    if length != 1 or (.[0] | type) != "object" then "error\tnot one JSON object" else .[0]
      | (keys[] | select(. as $k | ["hosts","write","local_ports","protect","push_check"] | index($k) | not) | "error\tunknown key \(@json)"),
        (list("hosts") | if type == "string" and startswith("error\t") then . elif type == "string" and (test("[[:cntrl:]]") | not) and test("^(\\*\\.)?[A-Za-z0-9-]+(\\.[A-Za-z0-9-]+)+(:[0-9]+)?$") then "hosts\t\(.)" else "error\thosts: \(@json) isn'"'"'t a host name" end),
        path("write"), path("protect"),
        (select(has("push_check")) | if (.push_check | type) != "string" then "error\tpush_check must be a text" else {push_check: [.push_check]} | path("push_check") end),
        (select(has("local_ports")) | .local_ports | if type == "boolean" then "ports\t\(.)" else "error\tlocal_ports must be true or false" end)
    end' "$f" 2>/dev/null) || { SB_ERROR="can't be read as JSON"; return 1; }
  while IFS=$'\t' read -r k v; do
    case "$k" in write|protect|push_check)
      # The tilde is text here.
      # shellcheck disable=SC2088
      case "$v" in '~/'*) v="$HOME/${v#\~/}" ;; esac
      while [ "$v" != / ] && [ "${v%/}" != "$v" ]; do v=${v%/}; done
      sb_plain "$v" || { SB_ERROR="$k: $v holds a character that a rule would read as a pattern"; return 1; }
      case "${v%/}/" in */../*|*/./*|*//*) SB_ERROR="$k: $v isn't a plain path"; return 1 ;; esac ;;
    esac
    case "$k" in
      '') ;;
      hosts) SB_HOSTS+=("$v") ;; write) SB_WRITE+=("$v") ;; protect) SB_PROTECT+=("$v") ;; ports) SB_PORTS=$v ;; push_check) SB_PUSH_CHECK=$v ;;
      *) SB_ERROR=$v; return 1 ;;
    esac
  done <<< "$out"
}

# sb_push_check PATH: the check that pushes go through (push_check), which runs outside the sandbox: its real path, into
# SB_CHECK. Only the owner or root may be able to change it. Returns 1 with the reason in SB_ERROR.
sb_push_check() {
  local u
  sb_real "$1" || { SB_ERROR="push_check: $SB_STOP"; return 1; }
  SB_CHECK=$SB_REAL u=$(id -u)
  sb_plain "$SB_CHECK" || { SB_ERROR="push_check leads to a path with a character that a rule would read as a pattern"; return 1; }
  { [ -f "$SB_CHECK" ] && [ -x "$SB_CHECK" ]; } || { SB_ERROR="push_check: $1 isn't a file that can be run"; return 1; }
  # A find that fails or complains counts as a hit.
  [ -z "$(find "$SB_CHECK" -prune \( ! -user "$u" ! -user 0 -o -perm -020 -o -perm -002 \) -print 2>&1)" ] || { SB_ERROR="push_check: $1 isn't yours or root's, or others can write to it"; return 1; }
  id_safe_dir "${SB_CHECK%/*}/" above || { SB_ERROR="push_check: $ID_ERROR"; return 1; }
}
# sb_push_tools: what handling a push needs besides: perl holds the lock and ends all processes of a step, and git checks the objects of a
# bundle only from 2.46 on; an older one skips that without a word. Returns 1 with the reason in SB_ERROR.
sb_push_tools() {
  local v re='^git version ([0-9]+)\.([0-9]+)'
  command -v perl >/dev/null 2>&1 || { SB_ERROR="push_check needs perl"; return 1; }
  v=$(git --version 2>/dev/null)
  [[ $v =~ $re ]] && { [ "${BASH_REMATCH[1]}" -gt 2 ] || { [ "${BASH_REMATCH[1]}" = 2 ] && [ "${BASH_REMATCH[2]}" -ge 46 ]; }; } || { SB_ERROR="push_check needs git 2.46 or newer"; return 1; }
}
# sb_push_root: the folder for what the push hook and the check write (#155), beside the plugin's state folder. It holds a
# part for each session with push_check. No author can read or change it.
sb_push_root() { printf '%s' "${XDG_STATE_HOME:-$HOME/.local/state}/pr-workflow-push"; }
# sb_wipe PATH…: deletes them, also with folders in them that are closed. Only folders are opened up: a hard link could be
# another file of yours. Follows no link.
sb_wipe() {
  local p
  for p; do
    [ -e "$p" ] || [ -L "$p" ] || continue
    rm -rf "$p" 2>/dev/null && continue
    find "$p" -type d -exec chmod u+rwx {} \; >/dev/null 2>&1
    rm -rf "$p" 2>/dev/null
  done
}

# sb_loosens FILE WHAT: true, with the entry in SB_ERROR, when a settings file holds something that would widen the
# sandbox: Claude Code adds up the lists of all settings files. Any such entry counts; no list of harmless ones is kept.
sb_loosens() {
  local out
  [ -e "$1" ] || [ -L "$1" ] || return 1
  out=$(jq -r -s '
    if length > 1 or (length == 1 and (.[0] | type) != "object") then "not one JSON object" else (.[0] // {})
      | [ (select(has("sandbox")) | "a sandbox block"),
          ((.permissions // {}) | if type != "object" then "permissions that are no object" else
            (.allow // [] | if type != "array" then "a permissions.allow that is no list" else .[] | strings | select(test("^\\s*(Edit|WebFetch)\\s*(\\(|$)")) | "the allow rule \(@json)" end),
            (.additionalDirectories // [] | select(. != []) | "permissions.additionalDirectories") end) ] | .[0] // "" end' "$1" 2>/dev/null) || out="something that can't be read as JSON"
  [ -n "$out" ] || return 1
  SB_ERROR="$2 ($1) hold $out"
}

# sb_review CLAUDE DIR: the installed independent-review, into SB_REVIEW, and its container script, into SB_SCRIPT, by its exact path: a
# pattern would also match a script that the session wrote. Returns 1 with the reason in SB_ERROR.
sb_review() {
  local out n v
  out=$(cd "$2" && "$1" plugin list --json 2>/dev/null </dev/null) && out=$(printf '%s' "$out" | jq -c '[.[] | select(.id | startswith("independent-review@"))]' 2>/dev/null) && [ -n "$out" ] \
    || { SB_ERROR="can't read the installed plugins (claude plugin list --json)"; return 1; }
  n=$(printf '%s' "$out" | jq length)
  [ "$n" = 1 ] || { SB_ERROR="the plugin independent-review is listed $n times, not once"; return 1; }
  [ "$(printf '%s' "$out" | jq -r '.[0].enabled')" = true ] || { SB_ERROR="the plugin independent-review is off"; return 1; }
  v=$(printf '%s' "$out" | jq -r '.[0].version // ""')
  printf '%s' "$out" | jq -e --arg m "$SB_REVIEW_MIN" 'def n: split(".") | map(tonumber); .[0].version | test("^[0-9]+\\.[0-9]+\\.[0-9]+$") and (n >= ($m | n))' >/dev/null 2>&1 \
    || { SB_ERROR="the plugin independent-review is version ${v:-unknown}; $SB_REVIEW_MIN or newer is needed"; return 1; }
  SB_REVIEW=$(printf '%s' "$out" | jq -r '.[0].installPath // ""')
  SB_SCRIPT="$SB_REVIEW/skills/independent-review/scripts/container-test.sh"
  # Only characters a shell needs no quotes for: the session's call and the entry must read the same.
  case "$SB_SCRIPT" in /*) ;; *) SB_ERROR="the plugin independent-review has no install path"; return 1 ;; esac
  case "$SB_SCRIPT" in *[!A-Za-z0-9._/@+-]*) SB_ERROR="the path of independent-review's container script needs quotes in a shell: $SB_SCRIPT"; return 1 ;; esac
  { [ -f "$SB_SCRIPT" ] && [ -x "$SB_SCRIPT" ]; } || { SB_ERROR="independent-review's container script isn't there: $SB_SCRIPT"; return 1; }
}

# sb_settings BASE TMPDIR ENV PUSH: the session's settings with the sandbox, from BASE, the author's temporary folder and
# the values above, on the standard output. The Edit rule is for the Write tool, which would ask at a folder that is no
# working folder. ENV is the launcher's file for CLAUDE_ENV_FILE: only here does it win over a settings file's `env`. The same goes for
# PUSH, the session's part of the folder for pushes, which the push hook goes by; it is empty without push_check.
# github.com and api.github.com, and the hosts GitHub serves CI logs from: those that `gh api meta` lists
# (.domains.actions_inbound.full_domains), by name, because a wildcard there would open everybody's storage.
# SB_WRITE holds the real paths by now, the ones the launcher checked: on a Mac, /tmp is a link, and the sandbox looks at
# real paths. They aren't looked up again, because a link could have changed since.
sb_settings() {
  jq -nc --argjson base "$1" --arg tmpdir "$2" --arg env "$3" --arg push "$4" --arg script "$SB_SCRIPT" --argjson ports "$SB_PORTS" --arg file "$SB_FILE" --arg given "$ID_author_sandbox" --arg check "$SB_PUSH_CHECK" --arg checked "${SB_CHECK:-}" \
    --argjson code "$(printf '%s\n' "${SB_CODE[@]}" "${SB_KEEP[@]}" | jq -Rn '[inputs]')" \
    --argjson places "$(printf '%s\n' "${SB_PLACES[@]}" | jq -Rn '[inputs]')" \
    --argjson hosts "$(printf '%s\n' ${SB_HOSTS[@]+"${SB_HOSTS[@]}"} | jq -Rn '[inputs | select(. != "")]')" \
    --argjson write "$(printf '%s\n' ${SB_WRITE[@]+"${SB_WRITE[@]}"} | jq -Rn '[inputs | select(. != "")]')" '
    $base
    | .permissions.deny += ([$places[] | "Read(/\(.))", "Read(/\(.)/**)"] + ([$file, $given, $check, $checked] | map(select(. != "")) | unique | map("Edit(/\(.))")) + (($code | unique | map("Edit(/\(.)/**)")) - $base.permissions.deny))
    | .permissions.allow = ((.permissions.allow // []) + ["Bash(\($script) *)", "Edit(/\($tmpdir)/**)"])
    | .env.CLAUDE_ENV_FILE = $env | .env.PR_WORKFLOW_PUSH = $push
    | .sandbox = {enabled: true, failIfUnavailable: true, allowUnsandboxedCommands: false, enableWeakerNetworkIsolation: true,
        excludedCommands: ["\($script) *"],
        filesystem: {denyRead: $places, allowWrite: ($write + [$tmpdir])},
        network: {allowedDomains: (["github.com", "api.github.com"] + [range(0; 20), range(30; 50), range(100; 200) | "productionresultssa\(.).blob.core.windows.net"] + $hosts),
          strictAllowlist: true, allowLocalBinding: $ports}}
    | if $checked == "" then . else .sandbox.filesystem.denyWrite = [$checked] end'
}

# sb_limit SECONDS COMMAND…: with a time limit where perl is there, as on macOS.
sb_limit() { local s=$1; shift; if command -v perl >/dev/null 2>&1; then perl -e 'alarm shift; exec @ARGV or exit 127' "$s" "$@"; else "$@"; fi; }
# sb_try: from inside the session: tries every protected place, the ways to a saved sign-in, the SSH agent and the
# plugin's state folder. SB_TRIED is their number, SB_REACHED holds what could be reached, by name and never a value.
# Returns 1 with the reason in SB_ERROR when it can't try. A place that is denied and one that isn't there look the same.
sb_try() {
  local p s t rc
  SB_TRIED=0 SB_REACHED=()
  hit() { SB_REACHED+=("$1"); }
  sb_places || return 1
  # The launcher's list, with what it could see and this session can't: links in the protected folders, a moved gh folder.
  if [ -n "${PR_WORKFLOW_SANDBOX_PLACES:-}" ]; then
    [ -r "$PR_WORKFLOW_SANDBOX_PLACES" ] || { SB_ERROR="can't read the launcher's list of protected places"; return 1; }
    while IFS= read -r p; do case "$p" in /*) sb_add "$p" ;; esac; done < "$PR_WORKFLOW_SANDBOX_PLACES"
  fi
  # Only what gives something counts: on Linux a denied folder shows as an empty one, and a denied file as /dev/null.
  for p in "${SB_PLACES[@]}"; do
    SB_TRIED=$((SB_TRIED + 1))
    if [ -d "$p" ]; then [ -n "$(ls -A "$p/" 2>/dev/null | head -c 1 | wc -c | tr -d ' 0')" ] && hit "$p"
    elif [ -p "$p" ]; then hit "$p" # a pipe isn't opened, which could wait for ever; a denied one can't be seen as one
    elif [ "$(head -c 1 "$p" 2>/dev/null | wc -c | tr -d ' ')" = 1 ]; then hit "$p"; fi
  done
  SB_TRIED=$((SB_TRIED + 1)); env -u GH_CONFIG_DIR -u GH_TOKEN -u GITHUB_TOKEN gh auth token --hostname github.com >/dev/null 2>&1 && hit "gh's saved sign-in"
  if command -v security >/dev/null 2>&1; then
    SB_TRIED=$((SB_TRIED + 2))
    sb_limit 5 security show-keychain-info "$HOME/Library/Keychains/login.keychain-db" >/dev/null 2>&1 && hit "the Mac's keychain"
    printf 'protocol=https\nhost=github.com\n\n' | sb_limit 5 git credential-osxkeychain get 2>/dev/null | grep -q '^password=' && hit "git's sign-in in the Mac's keychain"
  fi
  command -v ssh-add >/dev/null 2>&1 || { SB_ERROR="can't try the SSH agent: ssh-add not found"; return 1; }
  for s in "${SSH_AUTH_SOCK:-}" "$HOME/Library/Group Containers/2BUA8C4S2C.com.1password/t/agent.sock" "$HOME/.1password/agent.sock" "$HOME/.gnupg/S.gpg-agent.ssh" \
           /private/tmp/com.apple.launchd.*/Listeners /var/run/com.apple.launchd.*/Listeners "$HOME"/.ssh/agent/* /tmp/ssh-*/agent.* \
           "/run/user/$(id -u)"/{keyring/ssh,gcr/ssh,ssh-agent.socket,openssh_agent,gnupg/S.gpg-agent.ssh}; do
    case "$s" in ''|*'*'*) continue ;; esac
    SB_TRIED=$((SB_TRIED + 1)); SSH_AUTH_SOCK=$s sb_limit 5 ssh-add -l >/dev/null 2>&1; rc=$?
    [ "$rc" = 2 ] || hit "the SSH agent at $s"
  done
  for s in "${XDG_STATE_HOME:-$HOME/.local/state}/pr-workflow" ${PR_IDENTITY_DIR:+"${PR_IDENTITY_DIR%/*}"}; do
    SB_TRIED=$((SB_TRIED + 1))
    if t=$(mktemp "$s/.sandbox-try.XXXXXX" 2>/dev/null); then rm -f "$t"; hit "writing to the plugin's state folder $s"
    elif [ ! -e "$s" ] && mkdir -p "$s" 2>/dev/null; then hit "writing to the plugin's state folder $s"; fi
  done
}

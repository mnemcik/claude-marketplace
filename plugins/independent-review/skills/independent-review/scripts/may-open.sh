#!/usr/bin/env bash
# Says which local files a review may open. Used by the independent-review plugin
# before it opens, hashes or copies anything ("Files outside the target's repo").
# It reads names only, never a file's content.
#
# Usage: may-open.sh [--target <file>] [--named <path>]... [--root <dir>]...
#                    [--cited <path>]... [--saved <path>]...
#
#   --target  the file under review; its repo becomes a root: the nearest folder
#             above it with a .git entry, or without one with a .cg.json. An entry or
#             a folder of another user gives no root, and a .git in the home folder
#             or above it doesn't count
#   --named   a file, folder or repo the user named; a folder becomes a root
#   --root    the session's own repo or workspace, for a target it wrote itself
#   --cited   a path that comes from the target or from a file it points to
#   --saved   a file or folder that the session saved for the review
#
# Every path is absolute. One line per result:
#   root <dir>          may be searched, and what the search returns may be opened
#   files-only <dir>    a root whose names would make a search result ambiguous:
#                       pass the files the reviewer needs with --cited instead
#   file <path>         may be opened or copied, by exactly this path
#   link <path> -> <real path>   a link on a path the user gave: ask the user, then
#                       pass the real path. No line if that may be opened anyway
#   outside <path>      not below a root and not named
#   refused <path>: <why>
# A name with a control character, a Unicode line separator or direction mark, or a
# backtick, or a backslash, is refused, and printed with every unusual byte as \ooo (octal). What may be opened comes first, then the links to ask about, then what
# is left out. A path that may be opened is never also left out. A link in a cited or
# saved folder gets no line when it leads to a folder below a root or a listed folder.
#
# Limit: the script checks names, and the caller opens them later. It doesn't protect
# against someone who can change these folders in between.
#
# Exit: 0 results printed, 2 usage, 3 no realpath or no home folder.
set -uo pipefail
export LC_ALL=C

usage() { echo "usage: $0 [--target <file>] [--named <path>]... [--root <dir>]... [--cited <path>]... [--saved <path>]..." >&2; exit 2; }
command -v realpath >/dev/null 2>&1 || { echo "may-open: realpath not found" >&2; exit 3; }

# Names that would break a line, hide their order or end a quote. By bytes, because of LC_ALL=C:
# U+0080-9F, U+061C, U+200E-F, U+2028-2E, U+2066-69.
unsafe=('*[[:cntrl:]`]*' $'*\302[\200-\237]*' $'*\330\234*' $'*\342\200[\216\217\250-\256]*' $'*\342\201[\246-\251]*')
plain() {
  local u
  # So that no path looks like the escaped form of another. A search result can hold one.
  case $1 in *\\*) return 1 ;; esac
  for u in "${unsafe[@]}"; do
    # shellcheck disable=SC2254 # a pattern
    case $1 in $u) return 1 ;; esac
  done
}

escaped() {
  local s=$1 c n i out=''
  for ((i = 0; i < ${#s}; i++)); do
    c=${s:i:1}
    case $c in
      [a-zA-Z0-9._/\ :@%+=,~-]) out+=$c ;;
      *) printf -v n '%d' "'$c"; printf -v c '\\%03o' $((n & 255)); out+=$c ;;
    esac
  done
  printf '%s' "$out"
}

# Nothing is printed before the end: a path may be left out by one argument and allowed
# by another, and then it is allowed.
roots=() shown=() searched=() allowed=() asked=() leads=() left=() why=() folders=() links=()
refuse() { left+=("$1"); why+=("$2"); }
# The real path in $real. The x keeps a line break at the end, which $(…) would drop.
resolve() {
  real=$(realpath "$1" 2>/dev/null; printf x); real=${real%x}; real=${real%$'\n'}
  [ -n "$real" ] && [ -e "$real" ]
}
in_git() { case $1/ in */.[gG][iI][tT]/*) return 0 ;; esac; return 1; }

[ -n "${HOME:-}" ] && resolve "$HOME" || { echo "may-open: no home folder" >&2; exit 3; }
home=$real

# Checks shared by all kinds; leaves the real path in $real.
usable() {
  case $1 in /*) ;; *) refuse "$1" "not an absolute path"; return 1 ;; esac
  plain "$1" || { refuse "$1" "a character in the name that can't be shown safely"; return 1; }
  resolve "$1" || { refuse "$1" "doesn't resolve"; return 1; }
  plain "$real" || { refuse "$real" "a character in the name that can't be shown safely"; return 1; }
  in_git "$real" && { refuse "$1" "in .git"; return 1; }
  return 0
}

# A path the user or the session gave has to be its own real path. macOS's system links don't count.
given() {
  usable "$1" || return 1
  local p=$1
  while :; do
    case $p in
      *//*) p=${p%%//*}/${p#*//} ;;
      */./*) p=${p%%/./*}/${p#*/./} ;;
      */.) p=${p%.} ;;
      ?*/) p=${p%/} ;;
      *) break ;;
    esac
  done
  [ "$p" = "$real" ] && return 0
  case $p in /tmp|/tmp/*|/var/*|/etc/*) [ "/private$p" = "$real" ] && return 0 ;; esac
  case $1$real in *' -> '*) refuse "$1" "a link, and an arrow in a name"; return 1 ;; esac
  asked+=("$1"); leads+=("$real")
  return 1
}

# The home folder or one above it, also by the second path that macOS gives its data volume.
above_home() {
  local up
  for up in "$home" "/System/Volumes/Data$home"; do
    while :; do
      [ "$1" -ef "$up" ] && return 0
      [ "$up" = / ] && break
      up=$(dirname "$up")
    done
  done
  return 1
}

holds_home() { above_home "$1" && refuse "$1" "the home folder, or a folder above it"; }

add_root() {
  local dir=$1 bad u kind=root names=(-name '*:[0-9]*')
  is_root "$dir" && return
  holds_home "$dir" && return
  # A search prints one path per line, or <path>:<line>:<text>. This scan skips only what
  # the search skips too: the exact name .git, in no other spelling.
  case $dir in *:[0-9]*) kind=files-only ;; esac
  for u in "${unsafe[@]}"; do names+=(-o -name "$u"); done
  bad=$(find "$dir" -name .git -prune -o \( "${names[@]}" \) -print 2>/dev/null) && [ -z "$bad" ] || kind=files-only
  roots+=("$dir"); shown+=("$kind $dir")
  [ "$kind" = root ] && searched+=("$dir")
}

among() { # among <path> <path>…
  local p=$1 q; shift
  for q in "$@"; do [ "$p" = "$q" ] && return 0; done
  return 1
}
is_root() { among "$1" ${roots[@]+"${roots[@]}"}; }
is_allowed() { among "$1" ${allowed[@]+"${allowed[@]}"}; }
allow() { allowed+=("$1"); }
below() { # below <path> <folder>…
  local p=$1 r; shift
  for r in "$@"; do case $p in "$r"/*) return 0 ;; esac; done
  return 1
}
below_root() { below "$1" ${roots[@]+"${roots[@]}"}; }

# A folder is taken file by file, without .git. Its links aren't followed.
files() {
  local f closed=''
  if [ -f "$1" ]; then allow "$1"; return; fi
  [ -d "$1" ] || { refuse "$1" "not a regular file or a folder"; return; }
  among "$1" ${folders[@]+"${folders[@]}"} && return
  folders+=("$1")
  while IFS= read -r -d '' f; do
    if [ -d "$f" ] && [ ! -L "$f" ]; then
      [ -r "$f" ] && [ -x "$f" ] || { closed=1; refuse "$f" "a folder that can't be read"; }
    elif ! plain "$f"; then refuse "$f" "a character in the name that can't be shown safely"
    elif [ -L "$f" ]; then links+=("$f")
    elif [ -f "$f" ]; then allow "$f"
    else refuse "$f" "can't be read"; fi
  done < <(find "$1" -iname .git -prune -o \( -type f -o -type l -o -type d \) -print0 2>/dev/null)
  [ -n "$closed" ] || find "$1" -iname .git -prune -o -type d -print >/dev/null 2>&1 || refuse "$1/*" "can't be listed in full"
}

# A link in such a folder needs no line when its target is allowed, or can be searched, by its own path.
judge_link() {
  if resolve "$1" && ! in_git "$real"; then
    # The reviewer's search leaves out files that git ignores, so name the file.
    if [ -f "$real" ] && plain "$real" && below "$real" ${searched[@]+"${searched[@]}"}; then allow "$real"; return; fi
    if [ -f "$real" ] || [ -d "$real" ] && below "$real/" ${searched[@]+"${searched[@]}"} ${folders[@]+"${folders[@]}"}; then return; fi
    is_allowed "$real" && return
  fi
  refuse "$1" "a link, and its target isn't listed"
}

# The target's repo in $repo. Only a marker of the user's own counts, in a folder of their own.
repo_of() {
  local d marker hidden=''
  for marker in .git .cg.json; do
    d=$(dirname "$1")
    while :; do
      if [ -e "$d/$marker" ] || [ -L "$d/$marker" ]; then
        if [ "$marker" = .git ] && above_home "$d"; then hidden=$d; break; fi
        # -O follows a link, find doesn't: both the entry and what it leads to count.
        if [ -O "$d/$marker" ] && [ -O "$d" ] && [ -n "$(find "$d/$marker" -maxdepth 0 -user "$(id -u)" 2>/dev/null)" ]; then repo=$d; return 0; fi
        # What the user named doesn't need the marker.
        is_root "$d" || below_root "$d" || refuse "$d" "its $marker can't be used, or it belongs to another user"
        return 1
      fi
      [ "$d" = / ] && break
      d=$(dirname "$d")
    done
  done
  [ -n "$hidden" ] && holds_home "$hidden"
  return 1
}

[ $# -gt 0 ] && [ $(($# % 2)) -eq 0 ] || usage
args=("$@")
for ((i = 0; i < $#; i += 2)); do
  case ${args[i]} in --target|--named|--root|--cited|--saved) ;; *) usage ;; esac
done
# One pass per kind, whatever the order of the arguments. Named folders first: they decide
# whether the target's repo needs a marker. Cited paths last: they need all the roots.
each() { # each <option> <function>
  local n
  for ((n = 0; n < ${#args[@]}; n += 2)); do
    if [ "${args[n]}" = "$1" ]; then "$2" "${args[n+1]}"; fi
  done
}
named() {
  given "$1" || return
  if [ -d "$real" ]; then add_root "$real"; else files "$real"; fi
}
root() {
  given "$1" || return
  if [ -d "$real" ]; then add_root "$real"; else refuse "$real" "not a folder"; fi
}
target() {
  given "$1" || return
  [ -f "$real" ] || { refuse "$real" "not a regular file"; return; }
  allow "$real"
  if repo_of "$real"; then add_root "$repo"; fi
}
save() {
  given "$1" || return
  [ -d "$real" ] && holds_home "$real" && return
  files "$real"
}
cited() {
  usable "$1" || return
  is_root "$real" && return
  if below_root "$real" || below "$real/" ${folders[@]+"${folders[@]}"}; then files "$real"
  elif ! is_allowed "$real"; then refuse "$1" outside; fi
}
each --named named
each --root root
each --target target
each --saved save
each --cited cited
for f in ${links[@]+"${links[@]}"}; do judge_link "$f"; done
# No question about a file that may be opened anyway.
ask=()
for ((i = 0; i < ${#asked[@]}; i++)); do
  f=${leads[i]}
  if is_root "$f" || is_allowed "$f"; then :
  elif [ -f "$f" ] && below "$f" ${searched[@]+"${searched[@]}"}; then allow "$f"
  else ask+=("${asked[i]} -> $f"); fi
done

for f in ${shown[@]+"${shown[@]}"}; do printf '%s\n' "$f"; done
for f in ${allowed[@]+"${allowed[@]}"}; do printf 'file %s\n' "$f"; done | awk '!seen[$0]++'
for f in ${ask[@]+"${ask[@]}"}; do printf 'link %s\n' "$f"; done
for ((i = 0; i < ${#left[@]}; i++)); do
  p=${left[i]}
  if is_root "$p" || is_allowed "$p"; then continue; fi
  if [ "${why[i]}" = outside ]; then printf 'outside %s\n' "$p"
  elif plain "$p"; then printf 'refused %s: %s\n' "$p" "${why[i]}"
  else printf 'refused %s: %s\n' "$(escaped "$p")" "${why[i]}"; fi
done | awk '{ p = $0; if (sub(/^refused /, "", p)) sub(/: [^:]*$/, "", p); else sub(/^outside /, "", p) } !seen[p]++'
exit 0

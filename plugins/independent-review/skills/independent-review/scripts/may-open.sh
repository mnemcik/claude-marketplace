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
#             a folder of another user gives no root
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
#                       pass the real path
#   outside <path>      not below a root and not named
#   refused <path>: <why>
# A name with a control character or a backtick is refused, and printed in the shell's
# escaped form. A cited path that is a root, or a file already allowed, prints that
# line again, so no path is both allowed and outside.
#
# Exit: 0 results printed, 2 usage, 3 no realpath or no home folder.
set -uo pipefail
export LC_ALL=C

usage() { echo "usage: $0 [--target <file>] [--named <path>]... [--root <dir>]... [--cited <path>]... [--saved <path>]..." >&2; exit 2; }
command -v realpath >/dev/null 2>&1 || { echo "may-open: realpath not found" >&2; exit 3; }

plain() { case $1 in *[[:cntrl:]\`]*) return 1 ;; esac; }
refuse() { if plain "$1"; then printf 'refused %s: %s\n' "$1" "$2"; else printf 'refused %q: %s\n' "$1" "$2"; fi; }
# The real path in $real. The x keeps a line break at the end, which $(…) would drop.
resolve() {
  real=$(realpath "$1" 2>/dev/null; printf x); real=${real%x}; real=${real%$'\n'}
  [ -n "$real" ] && [ -e "$real" ]
}
in_git() { case $1/ in */.[gG][iI][tT]/*) return 0 ;; esac; return 1; }

[ -n "${HOME:-}" ] && resolve "$HOME" || { echo "may-open: no home folder" >&2; exit 3; }
home=$real
roots=() shown=() allowed=() saved=()

# Checks shared by all kinds; leaves the real path in $real.
usable() {
  case $1 in /*) ;; *) refuse "$1" "not an absolute path"; return 1 ;; esac
  plain "$1" || { refuse "$1" "control character or backtick in the name"; return 1; }
  resolve "$1" || { refuse "$1" "doesn't resolve"; return 1; }
  plain "$real" || { refuse "$real" "control character or backtick in the name"; return 1; }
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
  printf 'link %s -> %s\n' "$1" "$real"
  return 1
}

# The home folder or one above it, also by the second path that macOS gives its data volume.
holds_home() {
  local up
  for up in "$home" "/System/Volumes/Data$home"; do
    while :; do
      if [ "$1" -ef "$up" ]; then refuse "$1" "the home folder, or a folder above it"; return 0; fi
      [ "$up" = / ] && break
      up=$(dirname "$up")
    done
  done
  return 1
}

add_root() {
  local dir=$1 bad kind=root
  is_root "$dir" >/dev/null && return
  holds_home "$dir" && return
  # A search prints one path per line, or <path>:<line>:<text>.
  case $dir in *:[0-9]*:*) kind=files-only ;; esac
  bad=$(find "$dir" -iname .git -prune -o \( -name '*[[:cntrl:]`]*' -o -name '*:[0-9]*:*' \) -print 2>/dev/null) && [ -z "$bad" ] || kind=files-only
  roots+=("$dir"); shown+=("$kind $dir")
  printf '%s %s\n' "$kind" "$dir"
}

# Prints the line of the root that is exactly this path.
is_root() {
  local n
  for ((n = 0; n < ${#roots[@]}; n++)); do
    if [ "$1" = "${roots[n]}" ]; then printf '%s\n' "${shown[n]}"; return 0; fi
  done
  return 1
}

below() { # below <path> <folder>…
  local p=$1 r; shift
  for r in "$@"; do case $p in "$r"/*) return 0 ;; esac; done
  return 1
}
below_root() { below "$1" ${roots[@]+"${roots[@]}"}; }

allow() { allowed+=("$1"); printf 'file %s\n' "$1"; }
is_allowed() {
  local f
  for f in ${allowed[@]+"${allowed[@]}"}; do [ "$1" = "$f" ] && return 0; done
  return 1
}

# A folder is listed file by file, without .git. Its links aren't followed; one that
# leads out is refused, the target of any other is listed or searched by its own path.
files() {
  local f
  if [ -f "$1" ]; then allow "$1"; return; fi
  [ -d "$1" ] || { refuse "$1" "not a regular file or a folder"; return; }
  while IFS= read -r -d '' f; do
    if ! plain "$f"; then refuse "$f" "control character or backtick in the name"
    elif [ -L "$f" ]; then
      resolve "$f" && plain "$real" && ! in_git "$real" && { below_root "$real" || is_allowed "$real"; } || refuse "$f" "a link that leads out"
    else allow "$f"; fi
  done < <(find "$1" -iname .git -prune -o \( -type f -o -type l \) -print0 2>/dev/null)
  find "$1" -iname .git -prune -o -type d -print >/dev/null 2>&1 || refuse "$1" "a folder in it can't be read"
}

# The target's repo in $repo. Only a marker of the user's own counts, in a folder of their own.
repo_of() {
  local d marker
  for marker in .git .cg.json; do
    d=$(dirname "$1")
    while :; do
      if [ -e "$d/$marker" ] || [ -L "$d/$marker" ]; then
        if [ -O "$d/$marker" ] && [ -O "$d" ]; then repo=$d; return 0; fi
        # What the user named doesn't need the marker.
        is_root "$d" >/dev/null || below_root "$d" || refuse "$d" "its $marker can't be used, or it belongs to another user"
        return 1
      fi
      [ "$d" = / ] && break
      d=$(dirname "$d")
    done
  done
  return 1
}

[ $# -gt 0 ] && [ $(($# % 2)) -eq 0 ] || usage
args=("$@")
for ((i = 0; i < $#; i += 2)); do
  case ${args[i]} in --target|--named|--root|--cited|--saved) ;; *) usage ;; esac
done
# One pass per kind, whatever the order of the arguments: what the user named decides
# first, so that no later line contradicts it, and cited paths come last.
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
  if [ -d "$real" ]; then add_root "$real"; else refuse "$1" "not a folder"; fi
}
target() {
  given "$1" || return
  [ -f "$real" ] || { refuse "$1" "not a regular file"; return; }
  allow "$real"
  if repo_of "$real"; then add_root "$repo"; fi
}
save() {
  given "$1" || return
  if [ -d "$real" ]; then
    holds_home "$real" && return
    saved+=("$real")
  fi
  files "$real"
}
cited() {
  usable "$1" || return
  if is_allowed "$real"; then printf 'file %s\n' "$real"
  elif is_root "$real"; then :
  elif below_root "$real" || below "$real/" ${saved[@]+"${saved[@]}"}; then files "$real"
  else printf 'outside %s\n' "$1"; fi
}
each --named named
each --root root
each --target target
each --saved save
each --cited cited
exit 0

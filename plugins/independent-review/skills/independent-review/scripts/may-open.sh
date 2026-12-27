#!/usr/bin/env bash
# Says which local files a review may open. Used by the independent-review plugin
# before it opens, hashes or copies anything ("Files outside the target's repo").
# It reads names only, never a file's content.
#
# Usage: may-open.sh [--target <file>] [--named <path>]... [--root <dir>]...
#                    [--cited <path>]... [--saved <path>]...
#
#   --target  the file under review; its repo becomes a root: the nearest folder
#             above it with a .git entry, or without one with a .cg.json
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
# A path with a control character is printed in the shell's escaped form.
#
# Exit: 0 results printed, 2 usage, 3 no realpath or no home folder.
set -uo pipefail
export LC_ALL=C

usage() { echo "usage: $0 [--target <file>] [--named <path>]... [--root <dir>]... [--cited <path>]... [--saved <path>]..." >&2; exit 2; }
command -v realpath >/dev/null 2>&1 || { echo "may-open: realpath not found" >&2; exit 3; }

plain() { case $1 in *[[:cntrl:]]*) return 1 ;; esac; }
refuse() { if plain "$1"; then printf 'refused %s: %s\n' "$1" "$2"; else printf 'refused %q: %s\n' "$1" "$2"; fi; }
# The real path in $real. The x keeps a line break at the end, which $(…) would drop.
resolve() {
  real=$(realpath "$1" 2>/dev/null; printf x); real=${real%x}; real=${real%$'\n'}
  [ -n "$real" ] && [ -e "$real" ]
}
in_git() { case $1/ in */.git/*) return 0 ;; esac; return 1; }

[ -n "${HOME:-}" ] && resolve "$HOME" || { echo "may-open: no home folder" >&2; exit 3; }
home=$real
roots=()

# Checks shared by all kinds; leaves the real path in $real.
usable() {
  case $1 in /*) ;; *) refuse "$1" "not an absolute path"; return 1 ;; esac
  plain "$1" || { refuse "$1" "control character in the name"; return 1; }
  resolve "$1" || { refuse "$1" "doesn't resolve"; return 1; }
  plain "$real" || { refuse "$real" "control character in the name"; return 1; }
  in_git "$real" && { refuse "$1" "in .git"; return 1; }
  return 0
}

# A path the user gave has to be its own real path. macOS's system links don't count.
given() {
  usable "$1" || return 1
  local p=${1%/}; p=${p:-/}
  [ "$p" = "$real" ] && return 0
  case $p in /tmp|/tmp/*|/var/*|/etc/*) [ "/private$p" = "$real" ] && return 0 ;; esac
  printf 'link %s -> %s\n' "$1" "$real"
  return 1
}

add_root() {
  local dir=$1 up=$home bad
  while :; do
    [ "$dir" -ef "$up" ] && { refuse "$dir" "the home folder, or a folder above it"; return; }
    [ "$up" = / ] && break
    up=$(dirname "$up")
  done
  roots+=("$dir")
  # A search prints one path per line, or <path>:<line>:<text>.
  case $dir in *:[0-9]*:*) printf 'files-only %s\n' "$dir"; return ;; esac
  if bad=$(find "$dir" -name .git -prune -o \( -name '*[[:cntrl:]]*' -o -name '*:[0-9]*:*' \) -print 2>/dev/null) && [ -z "$bad" ]; then
    printf 'root %s\n' "$dir"
  else
    printf 'files-only %s\n' "$dir"
  fi
}

below_root() {
  local r
  for r in ${roots[@]+"${roots[@]}"}; do case $1 in "$r"/*) return 0 ;; esac; done
  return 1
}

# A folder is listed file by file, without its links and without .git.
files() {
  local f
  if [ -f "$1" ]; then printf 'file %s\n' "$1"; return; fi
  [ -d "$1" ] || { refuse "$1" "not a regular file or a folder"; return; }
  while IFS= read -r -d '' f; do
    if plain "$f"; then printf 'file %s\n' "$f"; else refuse "$f" "control character in the name"; fi
  done < <(find "$1" -name .git -prune -o -type f -print0 2>/dev/null)
}

repo_of() {
  local d marker
  for marker in .git .cg.json; do
    d=$(dirname "$1")
    while :; do
      if [ -e "$d/$marker" ] || [ -L "$d/$marker" ]; then printf '%s' "$d"; return; fi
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
# Roots first, so that the order of the arguments doesn't matter.
for ((i = 0; i < $#; i += 2)); do
  p=${args[i+1]}
  case ${args[i]} in
    --target)
      given "$p" || continue
      [ -f "$real" ] || { refuse "$p" "not a regular file"; continue; }
      t=$real; printf 'file %s\n' "$t"
      if d=$(repo_of "$t"); then add_root "$d"; fi ;;
    --named|--root)
      given "$p" || continue
      if [ -d "$real" ]; then add_root "$real"
      elif [ "${args[i]}" = --root ]; then refuse "$p" "not a folder"
      else files "$real"; fi ;;
  esac
done
for ((i = 0; i < $#; i += 2)); do
  p=${args[i+1]}
  case ${args[i]} in
    --cited)
      usable "$p" || continue
      if below_root "$real"; then files "$real"; else printf 'outside %s\n' "$p"; fi ;;
    --saved) usable "$p" && files "$real" ;;
  esac
done
exit 0

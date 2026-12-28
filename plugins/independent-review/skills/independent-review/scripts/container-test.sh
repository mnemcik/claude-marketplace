#!/usr/bin/env bash
# Run a checkout's tests in a throwaway container, so the code under review never
# runs on the host. Used by the independent-review skill with `--tests container`.
#
# Usage: container-test.sh [options] <checkout-dir> <image> <prepare-cmd> <test-cmd>
#        container-test.sh --clean-up ir-ct-<runid>-
#
#   checkout-dir  has a .git (folder or file) at its top. Its whole content is copied, so
#                a folder that isn't a checkout is refused.
#   prepare-cmd  runs WITH network and a writable dependency cache, to fetch
#                dependencies. It must not execute the project's code (Go:
#                `go mod download`; npm: `npm ci --ignore-scripts`). Use "true" if
#                there is nothing to fetch.
#   test-cmd     runs with --network=none and the cache mounted read-only. Linters
#                that load project config or plugins go here too.
#
# The container gets only a snapshot copy of the checkout (a fresh git repo, no .git
# from the source) and a dependency cache volume: no home directory, credentials, SSH
# agent or host paths. It is removed afterwards, also on timeout or interrupt.
#
# Options, before the four arguments. Each wins over its variable, which still works. With
# options the whole call is one plain command, which a sandbox's exclusion list can match;
# with a variable in front it can't.
#      --name-prefix <prefix>  (CT_NAME_PREFIX)  container name prefix (default ir-ct): the
#                container is named <prefix>-<pid>-<random>, so --clean-up finds every
#                container of one run
#      --scratch <dir>  (TMPDIR)  existing folder for the snapshot copy and the empty home
#      --cache-key <key>  (CT_CACHE_KEY)  extra cache key, e.g. owner/repo (default: none;
#                cache per image)
#      --timeout <seconds>  (CT_TIMEOUT)  per phase, at most 5 digits (default 300; the
#                skill's budget is 10 min total)
# Variables only:
#      CT_CACHE_DIR  cache path inside the container (default /cache)
#      CT_ENV  extra `-e` pairs, space-separated, no globbing
#
# --clean-up removes every container of one review run and prints each name. It takes only
# the complete prefix as the skill makes it: ir-ct-, the run id (14 digits and 4 hex
# digits) and a dash, so a short one can't reach another run's containers.
#
# No argument and no option's value may start with a dash: the runtime could take it for
# an option of its own.
set -euo pipefail
unset CDPATH # it could send a cd below to another folder than the one that was checked

die() { echo "container-test: $*" >&2; exit 2; }
usage() {
  echo "usage: $0 [--name-prefix <prefix>] [--scratch <dir>] [--cache-key <key>] [--timeout <seconds>] <checkout-dir> <image> <prepare-cmd> <test-cmd>" >&2
  echo "       $0 --clean-up ir-ct-<runid>-" >&2
  exit 2
}
# Only the absolute folders of PATH count: an empty or relative one would be looked up in the checkout, where the script
# stands while it copies, and the checkout's own program would run on the host.
path="" rest="$PATH:"
while [ -n "$rest" ]; do
  case $rest in /*) path="$path:${rest%%:*}" ;; esac
  rest=${rest#*:}
done
PATH=${path#:}
[ -n "$PATH" ] || die "PATH holds no absolute folder"

if command -v podman >/dev/null 2>&1; then rt=podman
elif command -v docker >/dev/null 2>&1; then rt=docker
else rt=""
fi
need_rt() { [ -n "$rt" ] || { echo "container-test: neither podman nor docker found" >&2; exit 3; }; }

clean_up() {
  local LC_ALL=C names n rc=0 re='^ir-ct-[0-9]{14}[0-9a-f]{4}-$'
  [[ $1 =~ $re ]] || die "--clean-up needs the complete prefix of one run: ir-ct-<14 digits and 4 hex digits>-"
  need_rt
  names=$("$rt" ps -a --format '{{.Names}}') || { echo "container-test: can't list the containers" >&2; exit 1; }
  while IFS= read -r n; do
    case $n in "$1"*) ;; *) continue ;; esac
    if "$rt" rm -f "$n" >/dev/null; then echo "removed $n"; else echo "container-test: can't remove $n" >&2; rc=1; fi
  done <<< "$names"
  exit $rc
}

while [ $# -gt 0 ]; do
  case $1 in
    --name-prefix|--scratch|--cache-key|--timeout|--clean-up)
      [ $# -ge 2 ] || usage
      case $2 in ''|-*) die "$1: the value is empty or starts with a dash" ;; esac ;;
  esac
  case $1 in
    --name-prefix) CT_NAME_PREFIX=$2 ;;
    --scratch) [ -d "$2" ] || die "--scratch: no such folder: $2"; TMPDIR=$2 ;;
    --cache-key) CT_CACHE_KEY=$2 ;;
    --timeout) CT_TIMEOUT=$2 ;;
    --clean-up) [ $# -eq 2 ] || usage; clean_up "$2" ;;
    -*) die "unknown option, or an argument that starts with a dash: $1" ;;
    *) break ;;
  esac
  shift 2
done
[ $# -eq 4 ] || usage
for a in "$@"; do case $a in -*) die "an argument starts with a dash: $a" ;; esac; done
src=$1 image=$2 prepare=$3 test=$4
# The image argument is checked before anything is created: [registry[:port]/]name[:tag][@digest],
# and not one of the runtime's names for another kind of source.
valid_image() {
  local LC_ALL=C part='[a-z0-9]+([._-]+[a-z0-9]+)*' re
  re="^([A-Za-z0-9][A-Za-z0-9.-]*(:[0-9]+)?/)?$part(/$part)*(:[A-Za-z0-9_][A-Za-z0-9_.-]*)?(@sha256:[0-9a-f]{64})?\$"
  [[ $1 =~ $re ]] || return 1
  case ${1%%:*} in
    *"$1"*) ;; # no colon
    atomic|containers-storage|dir|docker|docker-archive|docker-daemon|oci|oci-archive|ostree|sif|tarball) return 1 ;;
  esac
}
valid_image "$image" || { echo "container-test: not a plain image name: [registry[:port]/]name[:tag][@sha256:digest] (docker with a tag needs its registry: docker.io/library/docker:<tag>)" >&2; exit 2; }
timeout=${CT_TIMEOUT:-300}
# A value the shell can't compare as a number would switch the limit off.
case $timeout in *[!0123456789]*|??????*) die "the time limit (--timeout, CT_TIMEOUT) must be a number of seconds, at most 5 digits: $timeout" ;; esac
cache=${CT_CACHE_DIR:-/cache}

need_rt
[ -d "$src" ] || die "no such checkout: $src"
# The scratch folder by its real path. The dot keeps a line break at the end of a name, for the check after it.
TMPDIR=${TMPDIR:-/tmp}
case $TMPDIR in -*) die "the scratch folder starts with a dash: $TMPDIR" ;; esac
no_ctl() { case $1 in *[[:cntrl:]]*) die "a folder's path holds a control character" ;; esac; }
no_ctl "$src$TMPDIR"
TMPDIR=$(cd -P "$TMPDIR" && printf '%s.' "$PWD") || die "can't open the scratch folder"
TMPDIR=${TMPDIR%.}
# The checkout is entered once, tested from inside and copied from inside: a folder that takes its place on the disk
# meanwhile is never looked at.
cd -P "$src" || die "can't open the checkout"
no_ctl "$TMPDIR$PWD"
[ -d ./.git ] || [ -f ./.git ] || die "not a checkout (no .git at its top): $src"

hash() {
  if command -v shasum >/dev/null 2>&1; then shasum | cut -c1-12
  elif command -v sha1sum >/dev/null 2>&1; then sha1sum | cut -c1-12
  else cksum | cut -d' ' -f1
  fi
}

prefix=${CT_NAME_PREFIX:-ir-ct}
# Character sets spelled out, not ranges: a range like [A-Za-z] follows the locale's
# collation in some shells (bash 3.2), so it could let a non-ASCII letter through.
alnum=abcdefghijklmnopqrstuvwxyzABCDEFGHIJKLMNOPQRSTUVWXYZ0123456789
case $prefix in
  ["$alnum"]*) ;;
  *) echo "container-test: CT_NAME_PREFIX must start with an ASCII letter or digit" >&2; exit 2 ;;
esac
case $prefix in
  *[!"$alnum"_.-]*) echo "container-test: CT_NAME_PREFIX may hold only ASCII letters, digits, _ . -" >&2; exit 2 ;;
esac
name="$prefix-$$-$RANDOM"
work=$(mktemp -d "${TMPDIR:-/tmp}/ir-container-test.XXXXXX")
case $work in
  *,*) echo "container-test: TMPDIR must not contain a comma (it is part of a --mount option)" >&2; rm -rf "$work"; exit 2 ;;
esac
nohome="" # not one from the environment, which the clean-up would remove
cleanup() {
  "$rt" rm -f "$name" >/dev/null 2>&1 || true
  rm -rf "$work" ${nohome:+"$nohome"} || true
}
trap cleanup EXIT
trap 'exit 130' INT TERM

# A snapshot copy, so nothing the tests write lands in the reviewed checkout. Tests
# often call git, so the copy is a fresh repository. Host git runs with no global or
# system config (no filter drivers, signing or hooks the checkout's .gitattributes
# could reach), so none of the project's code runs on the host. Symlinks are copied
# as symlinks, not followed.
tar --exclude=./.git -cf - . | (cd "$work" && tar -xf -)
cd /
# The exclusion compares letters, the disk may not: with a folder named .Git, git would take over its settings. So the
# disk is asked.
{ [ ! -e "$work/.git" ] && [ ! -L "$work/.git" ]; } || die "the copy already holds a .git (is the checkout's spelled differently?), so git would read its settings: $src"
nohome=$(mktemp -d "${TMPDIR:-/tmp}/ir-container-nohome.XXXXXX")
hostgit() {
  # HOME and XDG_CONFIG_HOME too: git older than 2.32 ignores GIT_CONFIG_GLOBAL.
  HOME="$nohome" XDG_CONFIG_HOME="$nohome" \
    GIT_CONFIG_GLOBAL=/dev/null GIT_CONFIG_NOSYSTEM=1 git -C "$work" \
    -c core.hooksPath=/dev/null -c commit.gpgsign=false \
    -c user.name=snapshot -c user.email=snapshot@invalid "$@"
}
hostgit init -q
hostgit add -A
hostgit commit -q --no-verify -m snapshot

vol="ir-cache-$(printf '%s|%s' "$image" "${CT_CACHE_KEY:-}" | hash)"
"$rt" volume inspect "$vol" >/dev/null 2>&1 || "$rt" volume create "$vol" >/dev/null

common=(--rm --name "$name" --cap-drop=ALL --security-opt=no-new-privileges
  --pids-limit=1024 --memory=4g -w /src --mount "type=bind,source=$work,target=/src"
  -e HOME=/tmp -e GOMODCACHE="$cache/gomod" -e GOCACHE=/tmp/gocache
  -e GOFLAGS=-buildvcs=false -e GOTOOLCHAIN=local -e npm_config_cache="$cache/npm")
set -f
for kv in ${CT_ENV:-}; do common+=(-e "$kv"); done
set +f

# Runs one phase with a wall-clock limit enforced here (works for docker and podman):
# on timeout the container is removed, not just the client killed.
phase() {
  "$rt" run "$@" &
  local pid=$! waited=0
  while kill -0 "$pid" 2>/dev/null; do
    if [ "$waited" -ge "$timeout" ]; then
      echo "container-test: timed out after ${timeout}s" >&2
      # The container may not exist yet (slow pull or create): stop the client
      # too, then remove the container again in case it appeared meanwhile.
      "$rt" rm -f "$name" >/dev/null 2>&1 || true
      kill "$pid" 2>/dev/null || true
      wait "$pid" 2>/dev/null || true
      "$rt" rm -f "$name" >/dev/null 2>&1 || true
      return 124
    fi
    sleep 1
    waited=$((waited + 1))
  done
  wait "$pid"
}

echo "== prepare (network on, project code must not run): $prepare"
phase "${common[@]}" -v "$vol:$cache" "$image" sh -c "$prepare"

# The caller may have removed this run's scratch area (and with it the snapshot)
# while the prepare phase ran: start no further container then. This check is for
# the message; the guarantee is the --mount bind, which both runtimes refuse when
# its source is missing (-v would make docker recreate it as root).
[ -d "$work" ] || { echo "container-test: snapshot gone (run cleaned up); not starting the test phase" >&2; exit 2; }
echo "== test (network off, cache read-only): $test"
set +e
phase "${common[@]}" --network=none -v "$vol:$cache:ro" "$image" sh -c "$test"
status=$?
set -e
echo "== exit $status"
exit $status

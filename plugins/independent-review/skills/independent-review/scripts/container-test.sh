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
# The copy lies in a folder of the script's own, independent-review/snapshots below
# $XDG_STATE_HOME (an absolute path; default ~/.local/state), for every call. A folder
# that a killed run left there goes at a later run, once it is more than three days old.
# Python 3 makes the copy: without it the script exits 3, as without a runtime.
#
# Options, before the four arguments. Each wins over its variable, which still works. With
# options the whole call is one plain command, which a sandbox's exclusion list can match;
# with a variable in front it can't.
#      --name-prefix <prefix>  (CT_NAME_PREFIX)  container name prefix (default ir-ct): the
#                container is named <prefix>-<pid>-<random>, so --clean-up finds every
#                container of one run
#      --scratch <dir>  has no effect any more, and says so; accepted so that older calls run
#      --cache-key <key>  (CT_CACHE_KEY)  extra cache key, e.g. owner/repo (default: none;
#                cache per image)
#      --timeout <seconds>  (CT_TIMEOUT)  per phase, at most 5 digits (default 300; the
#                skill's budget is 10 min total)
# Variables only:
#      CT_CACHE_DIR  cache path inside the container (default /cache)
#      CT_ENV  extra `-e` pairs, space-separated, no globbing
#
# --clean-up removes every container of one review run, then the run's folders with the
# snapshot copies, and prints each name. It takes only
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

# The program for what the shell can't do safely with paths. "copy": the current folder into the one that is named. "drop":
# removes a folder. Both reach every entry through its opened parent folder and never through a link. "copy" makes every
# entry new, so two names that the disk takes for one stop it; it opens without waiting, so a pipe can't hold it, and goes
# by what was opened, not by what was listed. It stands in quotes, not in a here-document, which bash keeps in a temporary
# file. So: no single quote in it.
py='
import os, resource, stat, sys

READ = os.O_RDONLY | os.O_NOFOLLOW | os.O_NONBLOCK | os.O_CLOEXEC
NEW = os.O_WRONLY | os.O_CREAT | os.O_EXCL | os.O_NOFOLLOW | os.O_CLOEXEC

def copy(src, dst):
    for n in os.listdir(src):
        if n == ".git":
            continue
        # A clean-up renames the folder before it removes it: then nothing more is written there.
        if not os.path.samestat(os.stat(sys.argv[2], follow_symlinks=False), root):
            raise OSError("another folder is in the place of the copy")
        kind = stat.S_IFMT(os.lstat(n, dir_fd=src).st_mode)
        if kind == stat.S_IFLNK:
            os.symlink(os.readlink(n, dir_fd=src), n, dir_fd=dst)
        if kind not in (stat.S_IFDIR, stat.S_IFREG):
            continue
        s = os.open(n, READ, dir_fd=src)
        try:
            m = os.fstat(s)
            if stat.S_IFMT(m.st_mode) != kind:
                raise OSError("%r is another kind of file now" % n)
            if kind == stat.S_IFDIR:
                os.mkdir(n, 0o700, dir_fd=dst)
                d = os.open(n, READ | os.O_DIRECTORY, dir_fd=dst)
            else:
                d = os.open(n, NEW, 0o600, dir_fd=dst)
            try:
                if kind == stat.S_IFDIR:
                    copy(s, d)
                    if taken(".git", d):
                        raise OSError("%r holds a .git that is spelled differently" % n)
                else:
                    left = m.st_size # not to its end: a file that keeps growing has none
                    while left > 0:
                        b = os.read(s, min(left, 1 << 20))
                        if not b:
                            break
                        left -= len(b)
                        while b:
                            b = b[os.write(d, b):]
                os.fchmod(d, m.st_mode & 0o777)
                os.utime(d, ns=(m.st_atime_ns, m.st_mtime_ns))
            finally:
                os.close(d)
        finally:
            os.close(s)

def taken(n, d):
    try:
        os.lstat(n, dir_fd=d)
        return True
    except FileNotFoundError:
        return False

def allow(parent, n):
    # Lets the user into a folder that has no permissions, without following a link: Linux has no chmod for that.
    if os.chmod in os.supports_follow_symlinks:
        os.chmod(n, 0o700, dir_fd=parent, follow_symlinks=False)
        return
    d = os.open(n, os.O_PATH | os.O_NOFOLLOW | os.O_DIRECTORY | os.O_CLOEXEC, dir_fd=parent)
    try:
        os.chmod("/proc/self/fd/%d" % d, 0o700)
    finally:
        os.close(d)

def drop(parent, n):
    if not stat.S_ISDIR(os.lstat(n, dir_fd=parent).st_mode):
        os.unlink(n, dir_fd=parent)
        return
    try:
        d = os.open(n, READ | os.O_DIRECTORY, dir_fd=parent)
    except PermissionError:
        allow(parent, n)
        d = os.open(n, READ | os.O_DIRECTORY, dir_fd=parent)
    try:
        os.fchmod(d, 0o700)
        for e in os.listdir(d):
            drop(d, e)
    finally:
        os.close(d)
    os.rmdir(n, dir_fd=parent)

# Each level of folders takes up to two open files; the usual limit on a Mac is 256.
soft, hard = resource.getrlimit(resource.RLIMIT_NOFILE)
try:
    resource.setrlimit(resource.RLIMIT_NOFILE, (4096 if hard == resource.RLIM_INFINITY else max(soft, min(hard, 4096)), hard))
except (OSError, ValueError):
    pass

what = "copying the checkout failed (did it change meanwhile?)"
try:
    if sys.argv[1] == "copy":
        to = os.open(sys.argv[2], READ | os.O_DIRECTORY)
        root = os.fstat(to)
        copy(os.open(".", READ | os.O_DIRECTORY), to)
    else:
        what = "removing a snapshot copy failed"
        drop(os.open(os.path.dirname(sys.argv[2]), READ | os.O_DIRECTORY), os.path.basename(sys.argv[2]))
except FileExistsError as e:
    sys.exit("container-test: %s: the disk takes two of its names for one: %s" % (what, e))
except (OSError, RecursionError, NotImplementedError) as e:
    sys.exit("container-test: %s: %s" % (what, e))
'
# The interpreter by its full path, looked up from /: a version manager's python3 chooses one by files in the current folder,
# and the copy is made from inside the checkout.
python=""
find_py() {
  [ -z "$python" ] || return 0
  python=$(cd / && python3 -I -c 'import sys; print(sys.executable)' 2>/dev/null) || python=""
  case $python in /*) ;; *) python=""; echo "container-test: python3 not found, or it doesn't start; it copies the checkout" >&2; return 1 ;; esac
}
run_py() { find_py && "$python" -I -X utf8 -c "$py" "$@"; }

no_ctl() { case $1 in *[[:cntrl:]]*) die "a folder's path holds a control character" ;; esac; }
# Whether folder $1 is the current folder or lies in it. Compared as folders, not as text: a disk may take two spellings for one.
in_here() {
  local d=$1
  while :; do
    [ ! "$d" -ef . ] || return 0
    [ "$d" != / ] || return 1
    d=${d%/*}; d=${d:-/}
  done
}
# The real path of folder $1. The dot keeps a line break at the end of a name, for the checks after it.
real_path() { local r; r=$(cd -P "$1" && printf '%s.' "$PWD") || die "can't open the folder $1"; real=${r%.}; }
usable_path() {
  no_ctl "$1"
  case $1 in *[,\"]*) die "the path of the folder for the snapshot copy holds a comma or a quote (it is part of a --mount option): $1" ;; esac
}
# The script's own folder. Its real path goes to $own. With "make" it is made where it is missing, one level at a time, each
# checked before the next, and only outside the checkout, which is the current folder then.
own=""
own_folder() {
  local d p there open real
  case ${XDG_STATE_HOME:-} in /*) d=$XDG_STATE_HOME ;; *) d=${HOME:-}/.local/state ;; esac
  case $d in /.local/state|[!/]*) die "no folder for the snapshot copy: neither XDG_STATE_HOME nor HOME is an absolute path" ;; esac
  case $d/ in */../*) die "the path of the folder for the snapshot copy holds a ..: $d" ;; esac
  if [ "$1" = make ]; then
    there=$d
    while [ ! -d "$there" ]; do there=${there%/*}; there=${there:-/}; done
    real_path "$there"
    usable_path "$real${d#"$there"}"
    ! in_here "$real" || die "the folder for the snapshot copy lies in the checkout: $d"
    (umask 077 && mkdir -p "$d") || die "can't make the folder for the snapshot copy: $d"
  elif [ ! -d "$d/independent-review/snapshots" ]; then return 0
  fi
  for p in "$d/independent-review" "$d/independent-review/snapshots"; do
    # A run that starts at the same time may make it first.
    [ -e "$p" ] || [ -L "$p" ] || mkdir -m 700 "$p" 2>/dev/null || [ -d "$p" ] || die "can't make the folder for the snapshot copy: $p"
    { [ -d "$p" ] && [ ! -L "$p" ] && [ -O "$p" ]; } || die "not a folder of yours, or a link: $p"
    open=$(find "$p" -prune \( -perm -020 -o -perm -002 \)) || die "can't check who can write to the folder for the snapshot copy: $p"
    [ -z "$open" ] || die "others can write to the folder for the snapshot copy: $p"
    real_path "$p"
    usable_path "$real"
    [ "$1" != make ] || ! in_here "$real" || die "the folder for the snapshot copy lies in the checkout: $real"
  done
  own=$real
}
# A run's folder there: <container name>.<6 letters or digits>, a real folder. Nothing else is ever removed.
is_run() {
  local LC_ALL=C re='^[A-Za-z0-9][A-Za-z0-9_.-]*-[0-9]+-[0-9]+\.[A-Za-z0-9]{6}$'
  [[ ${1##*/} =~ $re ]] && [ "${1%/*}" = "$own" ] && [ -d "$1" ] && [ ! -L "$1" ]
}
# The one rule between a run and whoever removes its folder, without a lock: the folder is the run's only as long as it stands
# under its own name. So it is renamed first, in one step, and a run whose folder is gone ends with 2 (cleanup, below). The new
# name has the same form and prefix, with other numbers in place of the old ones, so it never grows; the 0 in front keeps it
# apart from a run's own name. When somebody else took the folder first, nothing is left to do. rm follows no link; what it
# can't remove (Go's module cache is read-only) goes with the program above. Tried again, because the run can still be writing.
drop_run() {
  local gone n err=""
  is_run "$1" || return 0
  gone=${1%.*}; gone=${gone%-*}; gone="${gone%-*}-$$-0$RANDOM.${1##*.}"
  if [ -e "$gone" ] || [ -L "$gone" ] || ! mv "$1" "$gone" 2>/dev/null; then
    [ -e "$1" ] || return 0
    echo "container-test: can't take away the snapshot copy $1" >&2; return 1
  fi
  for n in 1 2 3 4; do
    [ "$n" = 1 ] || sleep 1
    rm -rf "$gone" 2>/dev/null || true
    [ -d "$gone" ] || return 0
    if err=$(run_py drop "$gone" 2>&1); then return 0; fi
  done
  [ -d "$gone" ] || return 0
  echo "$err" >&2; return 1
}

clean_up() {
  local LC_ALL=C names n rc=0 re='^ir-ct-[0-9]{14}[0-9a-f]{4}-$'
  [[ $1 =~ $re ]] || die "--clean-up needs the complete prefix of one run: ir-ct-<14 digits and 4 hex digits>-"
  # Without the runtime, or when it doesn't answer, the copies go all the same.
  names=""
  if [ -z "$rt" ]; then echo "container-test: neither podman nor docker found" >&2; rc=3
  else names=$("$rt" ps -a --format '{{.Names}}') || { echo "container-test: can't list the containers" >&2; names="" rc=1; }
  fi
  while IFS= read -r n; do
    case $n in "$1"*) ;; *) continue ;; esac
    if "$rt" rm -f "$n" >/dev/null; then echo "removed $n"; else echo "container-test: can't remove $n" >&2; rc=1; fi
  done < <(printf '%s\n' "$names")
  own_folder find
  [ -n "$own" ] || exit $rc
  for n in "$own/$1"*; do
    is_run "$n" || continue
    if drop_run "$n"; then echo "removed $n"; else rc=1; fi
  done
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
    --scratch) echo "container-test: --scratch has no effect any more: the snapshot copy lies in the script's own folder" >&2 ;;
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
find_py || exit 3
no_ctl "$src"
# The checkout is entered once, tested from inside and copied from inside: a folder that takes its place on the disk
# meanwhile is never looked at.
cd -P "$src" || die "can't open the checkout"
no_ctl "$PWD"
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
[ ${#prefix} -le 100 ] || die "the name prefix is longer than 100 characters" # it is part of a folder's name, too
name="$prefix-$$-$RANDOM"
own_folder make
for d in "$own"/*; do
  if is_run "$d" && [ -n "$(find "$d" -prune -mtime +3)" ]; then drop_run "$d" || true; fi
done
work=$(mktemp -d "$own/$name.XXXXXX") || die "can't make a folder in $own"
snap=$work/src nohome=$work/home
# Every end of the run comes through here, wherever it stopped: without its folder, no result of it counts.
cleanup() {
  local rc=$?
  [ -d "$work" ] || { echo "container-test: snapshot gone (run cleaned up); the run doesn't count" >&2; rc=2; }
  "$rt" rm -f "$name" >/dev/null 2>&1 || true
  drop_run "$work" || true
  exit "$rc"
}
trap cleanup EXIT
trap 'exit 130' INT TERM

# A snapshot copy, so nothing the tests write lands in the reviewed checkout. Tests
# often call git, so the copy is a fresh repository, the only one in it: every .git of the checkout stays out. Host git runs with no global or
# system config (no filter drivers, signing or hooks the checkout's .gitattributes
# could reach), so none of the project's code runs on the host. Symlinks are copied
# as symlinks, not followed; sockets, pipes and devices are left out.
mkdir "$snap" "$nohome"
run_py copy "$snap" || exit 2
cd /
# The exclusion compares letters, the disk may not: with a folder named .Git, git would take over its settings. So the
# disk is asked.
{ [ ! -e "$snap/.git" ] && [ ! -L "$snap/.git" ]; } || die "the copy already holds a .git (is the checkout's spelled differently?), so git would read its settings: $src"
# These three git commands are the only ones that run in the copy on the host, and nothing of git's runs on once they have
# ended (gc, maintenance): from then on the copy is the container's.
hostgit() {
  # HOME and XDG_CONFIG_HOME too: git older than 2.32 ignores GIT_CONFIG_GLOBAL.
  HOME="$nohome" XDG_CONFIG_HOME="$nohome" \
    GIT_CONFIG_GLOBAL=/dev/null GIT_CONFIG_NOSYSTEM=1 git -C "$snap" \
    -c core.hooksPath=/dev/null -c commit.gpgsign=false -c gc.auto=0 -c maintenance.auto=false \
    -c user.name=snapshot -c user.email=snapshot@invalid "$@"
}
for v in "${!GIT_@}"; do unset "$v"; done # the caller's, a git hook's for one: they could name another repository
hostgit init -q
hostgit add -A
hostgit commit -q --no-verify -m snapshot

vol="ir-cache-$(printf '%s|%s' "$image" "${CT_CACHE_KEY:-}" | hash)"
"$rt" volume inspect "$vol" >/dev/null 2>&1 || "$rt" volume create "$vol" >/dev/null

common=(--rm --name "$name" --cap-drop=ALL --security-opt=no-new-privileges
  --pids-limit=1024 --memory=4g -w /src --mount "type=bind,source=$snap,target=/src"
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

# A --clean-up may have taken this run's folder while the prepare phase ran: start no further container then (cleanup says
# why). The guarantee is the --mount bind, which both runtimes refuse when its source is missing (-v would make docker
# recreate it as root).
[ -d "$work" ] || exit 2
echo "== test (network off, cache read-only): $test"
set +e
phase "${common[@]}" --network=none -v "$vol:$cache:ro" "$image" sh -c "$test"
status=$?
set -e
[ -d "$work" ] || exit 2 # before the result is printed
echo "== exit $status"
exit $status

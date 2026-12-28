#!/bin/bash
# container-test.sh names its container under CT_NAME_PREFIX, and checks its image argument, with a stub runtime (no real container runs).
# Run: bash plugins/independent-review/tests/test-container-prefix.sh
set -u
here=$(cd "$(dirname "$0")/.." && pwd)
script="$here/skills/independent-review/scripts/container-test.sh"
pass=0; fail=0
ok() { pass=$((pass+1)); }
no() { fail=$((fail+1)); echo "FAIL: $1"; }

t=$(mktemp -d "${TMPDIR:-/tmp}/ir-prefix-test.XXXXXX")
t=$(cd "$t" && pwd -P) # as the script prints it: no link, no double slash
trap 'rm -rf "$t"' EXIT
mkdir -p "$t/bin" "$t/src" "$t/tmp"
printf 'x\n' > "$t/src/file"; mkdir "$t/src/.git"
# Stub runtime: logs every call, succeeds.
cat > "$t/bin/podman" <<'STUB'
#!/bin/bash
printf '%s\n' "$*" >> "$STUB_LOG"
exit 0
STUB
chmod +x "$t/bin/podman"

run() { # run <log> [env…]
  local log=$1; shift
  : > "$log"
  env PATH="$t/bin:$PATH" STUB_LOG="$log" TMPDIR="$t/tmp" "$@" bash "$script" "$t/src" img true true >/dev/null 2>&1
}

# Default prefix: ir-ct-<pid>-<random>, unchanged behaviour.
run "$t/log1"; rc=$?
[ "$rc" = 0 ] && ok || no "default run exited $rc"
grep -Eq -- '--name ir-ct-[0-9]+-[0-9]+ ' "$t/log1" && ok || no "default container name is not ir-ct-<pid>-<random>"
[ "$(grep -c '^run ' "$t/log1")" = 2 ] && ok || no "expected two run phases"

# A prefix reaches the container name of both phases and its removal.
run "$t/log2" CT_NAME_PREFIX=ir-ct-202612011200007a3f-sec; rc=$?
[ "$rc" = 0 ] && ok || no "prefixed run exited $rc"
[ "$(grep -Ec -- '^run .*--name ir-ct-202612011200007a3f-sec-[0-9]+-[0-9]+ ' "$t/log2")" = 2 ] && ok || no "prefix didn't reach both phases' container name"
grep -Eq -- '^rm -f ir-ct-202612011200007a3f-sec-[0-9]+-[0-9]+$' "$t/log2" && ok || no "cleanup didn't remove the prefixed container"
grep -Eq -- '--name ir-ct-[0-9]+-[0-9]+ ' "$t/log2" && no "unprefixed name used despite CT_NAME_PREFIX" || ok

# The scratch area set by TMPDIR is used and left empty.
[ -z "$(ls -A "$t/tmp")" ] && ok || no "script left files in TMPDIR: $(ls -A "$t/tmp")"

# A prefix that isn't a valid container-name start, or holds other characters, is refused before anything runs.
for bad in '-x' '.x' '_x' 'a b' 'a/b' 'a;b' 'é' 'aé' 'a*' 'a[b'; do
  run "$t/log3" CT_NAME_PREFIX="$bad"; rc=$?
  [ "$rc" = 2 ] && ok || no "prefix '$bad' exited $rc, want 2"
  [ ! -s "$t/log3" ] && ok || no "prefix '$bad' still called the runtime"
done
# Non-ASCII letters under UTF-8 locales too: a bracket range follows the locale's
# collation in some shells (bash 3.2 on macOS), so the check must not depend on it.
# Only locales this machine has are tried; the regression shows only where the shell
# running the script is one whose ranges follow collation.
for loc in $(locale -a 2>/dev/null | grep -Ei '^(en_US|C)\.utf-?8$'); do
  for bad in 'é' 'aé' 'ä1'; do
    run "$t/log3" LC_ALL="$loc" CT_NAME_PREFIX="$bad"; rc=$?
    [ "$rc" = 2 ] && ok || no "prefix '$bad' under $loc exited $rc, want 2"
    [ ! -s "$t/log3" ] && ok || no "prefix '$bad' under $loc still called the runtime"
  done
done

# Only a plain image name is accepted; anything else is refused before anything is created.
sha=$(printf 'a%.0s' $(seq 64))
for good in img golang:1.26 library/golang docker.io/library/golang:1.26.12 localhost/pr-workflow-test:1 localhost:5000/x/y:t \
  "ghcr.io/o/n_a-me@sha256:$sha" "docker.io/library/golang:1.26@sha256:$sha" dir docker/x:1; do
  : > "$t/log6"
  env PATH="$t/bin:$PATH" STUB_LOG="$t/log6" TMPDIR="$t/tmp" bash "$script" "$t/src" "$good" true true >/dev/null 2>&1; rc=$?
  [ "$rc" = 0 ] && grep -qF -- " $good sh -c" "$t/log6" && ok || no "image '$good' exited $rc, want 0"
done
for bad in '' '-' '-x' '--privileged' ' img' 'a b' 'img:' 'img:a:b' 'img@sha256:12' 'Img' '/img' './img' '../img' 'a//b' 'a/../b' 'a,b' "img
x" 'dir:x' 'dir:12/x' 'dir:/x' 'oci:x' 'oci-archive:x' 'docker-archive:x' 'docker-daemon:x' 'docker-daemon:x:1' 'atomic:x' 'docker:x' 'containers-storage:x' 'docker://x' 'sif:x' 'tarball:x' 'ostree:x'; do
  : > "$t/log6"
  err=$(env PATH="$t/bin:$PATH" STUB_LOG="$t/log6" TMPDIR="$t/tmp" bash "$script" "$t/src" "$bad" true true 2>&1 >/dev/null); rc=$?
  [ "$rc" = 2 ] && ok || no "image '$bad' exited $rc, want 2"
  case $err in *'not a plain image name'*|*'starts with a dash: -'*) ok ;; *) no "image '$bad' isn't named as the reason: $err" ;; esac
  [ ! -s "$t/log6" ] && ok || no "image '$bad' still called the runtime"
  [ -z "$(ls -A "$t/tmp")" ] && ok || no "image '$bad' left files in TMPDIR"
done

# A scratch area removed during the prepare phase: the test phase never starts.
cat > "$t/bin2-podman" <<'STUB'
#!/bin/bash
printf '%s\n' "$*" >> "$STUB_LOG"
if [ "$1" = run ]; then
  # find the snapshot from the --mount type=bind,source=<work>,target=/src option and remove it, as the skill's cleanup does
  prev=""; for a in "$@"; do if [ "$prev" = --mount ]; then src=${a#*source=}; rm -rf "${src%%,*}"; fi; prev=$a; done
fi
exit 0
STUB
mkdir -p "$t/bin2"; mv "$t/bin2-podman" "$t/bin2/podman"; chmod +x "$t/bin2/podman"
: > "$t/log4"
env PATH="$t/bin2:$PATH" STUB_LOG="$t/log4" TMPDIR="$t/tmp" bash "$script" "$t/src" img true true >/dev/null 2>&1; rc=$?
[ "$rc" = 2 ] && ok || no "removed snapshot: exit $rc, want 2"
[ "$(grep -c '^run ' "$t/log4")" = 1 ] && ok || no "test phase started after the snapshot was removed"

# The snapshot is mounted with --mount type=bind (refused for a missing source), never -v.
grep -Eq -- '--mount type=bind,source=[^ ,]+,target=/src' "$t/log1" && ok || no "snapshot not mounted with --mount type=bind"
grep -Eq -- ' -v [^ ]+:/src' "$t/log1" && no "snapshot mounted with -v" || ok
# A TMPDIR with a comma would break the --mount option: refused before any container.
mkdir -p "$t/a,b"; : > "$t/log5"
env PATH="$t/bin:$PATH" STUB_LOG="$t/log5" TMPDIR="$t/a,b" bash "$script" "$t/src" img true true >/dev/null 2>&1; rc=$?
[ "$rc" = 2 ] && ok || no "comma in TMPDIR: exit $rc, want 2"
grep -q '^run ' "$t/log5" && no "comma in TMPDIR still ran a container" || ok
[ -z "$(ls -A "$t/a,b")" ] && ok || no "comma in TMPDIR left files"

# Options do what the variables do, and win over them.
opt() { # opt <log> <args…>: the script with these arguments, its output in $out
  local log=$1; shift
  : > "$log"
  out=$(env PATH="$t/bin:$PATH" STUB_LOG="$log" TMPDIR="$t/tmp" ${OPT_ENV:+"$OPT_ENV"} bash "$script" "$@" 2>&1); rc=$?
}
mkdir -p "$t/scratch"; run_id=202612281200007a3f
opt "$t/log7" --name-prefix "ir-ct-$run_id-sec" --scratch "$t/scratch" --cache-key o/r --timeout 60 "$t/src" img true 'a && b'
[ "$rc" = 0 ] && ok || no "options: exit $rc: $out"
[ "$(grep -Ec -- "^run .*--name ir-ct-$run_id-sec-[0-9]+-[0-9]+ " "$t/log7")" = 2 ] && ok || no "--name-prefix didn't reach both phases"
[ "$(grep -c -- "source=$t/scratch/ir-container-test" "$t/log7")" = 2 ] && ok || no "--scratch isn't where the snapshot goes"
[ -z "$(ls -A "$t/scratch")" ] && ok || no "options: files left in the scratch folder"
grep -qF -- 'sh -c a && b' "$t/log7" && ok || no "the test command changed on its way"
vol() { sed -n 's/^volume inspect //p' "$1"; }
v_opt=$(vol "$t/log7"); OPT_ENV="CT_CACHE_KEY=o/r" opt "$t/log7" "$t/src" img true true; v_env=$(vol "$t/log7")
[ -n "$v_opt" ] && [ "$v_opt" = "$v_env" ] && ok || no "--cache-key and CT_CACHE_KEY give different volumes: $v_opt, $v_env"
opt "$t/log7" "$t/src" img true true; [ "$(vol "$t/log7")" != "$v_opt" ] && ok || no "the cache key changes nothing"
OPT_ENV="CT_NAME_PREFIX=from-env" opt "$t/log7" --name-prefix from-opt "$t/src" img true true
grep -q -- '--name from-opt-' "$t/log7" && ! grep -q 'from-env' "$t/log7" && ok || no "the option doesn't win over the variable"
# --timeout: a client that hangs is stopped.
mkdir -p "$t/bin3"; printf '#!/bin/bash\nprintf "%%s\\n" "$*" >> "$STUB_LOG"\n[ "$1" != run ] || exec sleep 30\n' > "$t/bin3/podman"; chmod +x "$t/bin3/podman"; : > "$t/log8"
env PATH="$t/bin3:$PATH" STUB_LOG="$t/log8" TMPDIR="$t/tmp" CT_TIMEOUT=300 bash "$script" --timeout 1 "$t/src" img true true >/dev/null 2>&1; rc=$?
[ "$rc" = 124 ] && ok || no "--timeout 1: exit $rc, want 124"

# Refused before anything runs: a dash in front of any value, a folder that is no checkout, a wrong option or count.
mkdir -p "$t/plain" "$t/linked" "$t/-dash/.git"; ln -s "$t/plain" "$t/linked/.git"; ln -s "$t/nowhere" "$t/plain/.git"
printf 'gitdir: x\n' > "$t/gitfile"; mkdir "$t/wt"; cp "$t/gitfile" "$t/wt/.git"; echo x > "$t/wt/file"
refused() { # refused <name> <part of the message> <args…>
  local n=$1 m=$2; shift 2
  opt "$t/log9" "$@"
  [ "$rc" = 2 ] && ok || no "$n: exit $rc, want 2: $out"
  case $out in *"$m"*) ok ;; *) no "$n: message is: $out" ;; esac
  [ ! -s "$t/log9" ] && ok || no "$n: the runtime was called: $(cat "$t/log9")"
}
for o in --name-prefix --scratch --cache-key --timeout --clean-up; do
  refused "$o with a dash" "starts with a dash" "$o" --privileged "$t/src" img true true
  refused "$o with an empty value" "empty" "$o" '' "$t/src" img true true
done
refused "a folder with a dash" "starts with a dash" -v/:/h img true true
refused "an image with a dash" "starts with a dash" "$t/src" --privileged true true
refused "a prepare command with a dash" "starts with a dash" "$t/src" img -x true
refused "a test command with a dash" "starts with a dash" "$t/src" img true -x
refused "a folder without .git" "not a checkout" "$t/scratch" img true true
refused "a folder whose .git leads nowhere" "not a checkout" "$t/plain" img true true
refused "a missing scratch folder" "no such folder" --scratch "$t/none" "$t/src" img true true
refused "a time limit that is no number" "number of seconds" --timeout 5m "$t/src" img true true
refused "a time limit too large to compare" "number of seconds" --timeout 99999999999999999999 "$t/src" img true true
OPT_ENV="CT_TIMEOUT=2s" refused "a variable that is no number" "number of seconds" "$t/src" img true true
refused "an unknown option" "unknown option" --env X=1 "$t/src" img true true
refused "too few arguments" "usage" "$t/src" img true
refused "an option without a value" "usage" --timeout
opt "$t/log9" "$t/wt" img true true; [ "$rc" = 0 ] && ok || no "a worktree, whose .git is a file: exit $rc: $out"

# Relative folders: made absolute, and CDPATH leads neither of them elsewhere.
mkdir -p "$t/cd/src" "$t/cd/scratch"; echo wrong > "$t/cd/src/wrong"
: > "$t/log9"; out=$(cd "$t" && env PATH="$t/bin:$PATH" STUB_LOG="$t/log9" CDPATH="$t/cd" bash "$script" --scratch scratch src img true true 2>&1); rc=$?
[ "$rc" = 0 ] && [ "$(grep -c -- "source=$t/scratch/ir-container-test\|source=$(cd "$t" && pwd -P)/scratch/ir-container-test" "$t/log9")" = 2 ] && ok || no "relative folders: exit $rc: $out $(cat "$t/log9")"

# A folder behind a link: `link/..` is the real folder's parent, for the option, the variable and the checkout.
mkdir -p "$t/real/in" "$t/real/src" "$t/links/src"; echo x > "$t/real/src/f"; git init -q "$t/real/src"; ln -s "$t/real/in" "$t/links/l"; phys=$(cd "$t" && pwd -P)
: > "$t/log10"; out=$(env PATH="$t/bin:$PATH" STUB_LOG="$t/log10" bash "$script" --scratch "$t/links/l/.." "$t/links/l/../src" img true true 2>&1); rc=$?
[ "$rc" = 0 ] && [ "$(grep -c "source=$phys/real/ir-container-test" "$t/log10")" = 2 ] && ok || no "--scratch link/..: exit $rc: $out $(cat "$t/log10")"
: > "$t/log11"; out=$(cd "$t" && env PATH="$t/bin:$PATH" STUB_LOG="$t/log11" TMPDIR=links/l/.. bash "$script" "$t/src" img true true 2>&1); rc=$?
[ "$rc" = 0 ] && [ "$(grep -c "source=$phys/real/ir-container-test" "$t/log11")" = 2 ] && ok || no "a relative TMPDIR: exit $rc: $out $(cat "$t/log11")"
cp -R "$t/src" "$t/src"$'\n'
refused "a path with a line break" "control character" "$t/src"$'\n' img true true

# The same through a link: the path looks harmless, the folder it leads to has the line break; without one there is a
# sibling, which must not be taken instead.
ln -s "$t/src"$'\n' "$t/lnk"; refused "a link to a folder with a line break" "control character" "$t/lnk" img true true
mkdir "$t/scr" "$t/scr"$'\n'; ln -s "$t/scr"$'\n' "$t/lnks"; refused "a scratch folder behind such a link" "control character" --scratch "$t/lnks" "$t/src" img true true
for v in -P -; do OPT_ENV="TMPDIR=$v" refused "TMPDIR=$v" "starts with a dash" "$t/src" img true true; done

# Stubs for the copy: tar does what $1 says around the real one, podman records what is in the folder it is given.
real_tar=$(command -v tar); mkdir "$t/bin4"
printf '#!/bin/bash\nm=$(printf "%%s\\n" "$@" | sed -n "s/^type=bind,source=\\(.*\\),target=.*/\\1/p"); [ -z "$m" ] || ls -A "$m" >> "$STUB_LOG"\nexit 0\n' > "$t/bin4/podman"; chmod +x "$t/bin4/podman"
copy() { # copy <log> <what tar does before the real one> <… after it> <checkout>
  printf '#!/bin/bash\ncase "$*" in *-xf*) x=1 ;; *) x=0 ;; esac\n%s\n%q "$@"; rc=$?\n%s\nexit $rc\n' "$2" "$real_tar" "$3" > "$t/bin4/tar"; chmod +x "$t/bin4/tar"
  : > "$1"; out=$(env ${COPY_ENV:+"$COPY_ENV"} PATH="${COPY_PATH:-}$t/bin4:$PATH" STUB_LOG="$1" TMPDIR="$t/tmp" bash "$script" "$4" img true true 2>&1); rc=$?
}
# A .git that came along with the copy (a disk that ignores letter case, a checkout with .Git): git never sees it.
copy "$t/log12" : '[ $x = 0 ] || mkdir .git' "$t/src"
[ "$rc" = 2 ] && [ ! -s "$t/log12" ] && ok || no "a .git in the copy: exit $rc: $out"
case $out in *"already holds a .git"*) ok ;; *) no "a .git in the copy, message: $out" ;; esac
copy "$t/log12" : '[ $x = 0 ] || ln -s /nowhere .git' "$t/src"; [ "$rc" = 2 ] && [ ! -s "$t/log12" ] && ok || no "a .git link in the copy: exit $rc: $out"
mkdir -p "$t/case/.Git"; echo x > "$t/case/f"
if [ -d "$t/case/.git" ]; then git init -q "$t/case"; printf '#!/bin/bash\necho ran > %q\n' "$t/ran" > "$t/h.sh"; chmod +x "$t/h.sh"; git -C "$t/case" config core.fsmonitor "$t/h.sh"
  copy "$t/log12" : : "$t/case"; [ "$rc" = 2 ] && [ ! -s "$t/log12" ] && [ ! -e "$t/ran" ] && ok || no "a checkout with .Git on this disk: exit $rc: $out"
fi
[ -z "$(ls -A "$t/tmp")" ] && ok || no "a refused copy stays behind: $(ls -A "$t/tmp")"
# Another folder takes the checkout's place between the check and the copy: the one that was checked is copied.
mkdir -p "$t/sw/a/.git" "$t/sw/b"; echo > "$t/sw/a/checked"; echo > "$t/sw/b/other"
# mktemp makes the swap: it first runs after the check for .git and before anything is copied.
printf '#!/bin/bash\n[ -e %q ] || { mv %q %q && mv %q %q; }\nexec %q "$@"\n' "$t/sw/a2" "$t/sw/a" "$t/sw/a2" "$t/sw/b" "$t/sw/a" "$(command -v mktemp)" > "$t/bin4/mktemp"; chmod +x "$t/bin4/mktemp"
copy "$t/log13" : : "$t/sw/a"; rm "$t/bin4/mktemp"
[ -e "$t/sw/a2" ] && ok || no "the checkout wasn't swapped"
[ "$rc" = 0 ] && grep -qx checked "$t/log13" && ! grep -qx other "$t/log13" && ok || no "a swapped checkout: exit $rc: $out $(cat "$t/log13")"

# A checkout that brings its own programs, and a PATH that would find them there: they never run.
mkdir -p "$t/own/.git" "$t/own/bin"
for c in mktemp tar git rm podman sed; do printf '#!/bin/bash\necho %s >> %q\nexit 1\n' "$c" "$t/ran2" > "$t/own/$c"; chmod +x "$t/own/$c"; cp "$t/own/$c" "$t/own/bin/$c"; done
for v in : .: ./bin: bin: "$t/none::bin:"; do
  COPY_PATH=$v copy "$t/log14" : : "$t/own"
  [ "$rc" = 0 ] && [ -s "$t/log14" ] && [ ! -e "$t/ran2" ] && ok || no "PATH starting with '$v': exit $rc, ran: $(cat "$t/ran2" 2>/dev/null): $out"; rm -f "$t/ran2"
done
b=$(command -v bash); out=$(PATH=bin: "$b" "$script" "$t/own" img true true 2>&1); rc=$?; [ "$rc" = 2 ] && ok || no "a PATH without an absolute folder: exit $rc: $out"
# A variable of the caller with the name of one of the script's: the clean-up leaves that folder alone.
mkdir "$t/keep"; COPY_ENV="nohome=$t/keep" copy "$t/log12" : '[ $x = 0 ] || mkdir .git' "$t/src"; [ "$rc" = 2 ] && [ -d "$t/keep" ] && ok || no "the clean-up removed a folder from the environment: exit $rc: $out"

# The skill, its briefs and the reviewer use the options: a call with a variable in front isn't matched by an exclusion.
grep -En '(CT_[A-Z_]+|TMPDIR)=' "$here/skills/independent-review/SKILL.md" "$here"/skills/independent-review/templates/*.md "$here"/agents/*.md && no "a text still puts a variable in front" || ok

# --clean-up: the containers of one run, both reviewers', and nobody else's.
mkdir -p "$t/bin4"; cat > "$t/bin4/podman" <<'STUB'
#!/bin/bash
printf '%s\n' "$*" >> "$STUB_LOG"
case $1 in
  ps) [ -z "${PS_FAILS:-}" ] || exit 1; cat "$STUB_LOG.names" ;;
  rm) case $3 in *-stuck) exit 1 ;; esac ;;
esac
STUB
chmod +x "$t/bin4/podman"
clean() { : > "$t/log10"; out=$(env PATH="$t/bin4:$PATH" STUB_LOG="$t/log10" bash "$script" --clean-up "$@" 2>&1); rc=$?; }
printf '%s\n' "ir-ct-$run_id-1-2" "ir-ct-$run_id-sec-3-4" "ir-ct-202612281200007a3e-1-2" "x-ir-ct-$run_id-1-2" ir-ct-1-2 other > "$t/log10.names"
clean "ir-ct-$run_id-"
[ "$rc" = 0 ] && ok || no "clean-up: exit $rc"
[ "$(grep '^rm' "$t/log10")" = "rm -f ir-ct-$run_id-1-2
rm -f ir-ct-$run_id-sec-3-4" ] && ok || no "clean-up removed: $(grep '^rm' "$t/log10")"
[ "$out" = "removed ir-ct-$run_id-1-2
removed ir-ct-$run_id-sec-3-4" ] && ok || no "clean-up printed: $out"
echo "ir-ct-$run_id-9-stuck" >> "$t/log10.names"; clean "ir-ct-$run_id-"
[ "$rc" = 1 ] && ok || no "a container that stays: exit $rc, want 1"
: > "$t/log10.names"; clean "ir-ct-$run_id-"; [ "$rc" = 0 ] && [ -z "$out" ] && ok || no "nothing to clean up: exit $rc: $out"
PS_FAILS=1; export PS_FAILS; clean "ir-ct-$run_id-"; unset PS_FAILS; [ "$rc" = 1 ] && ok || no "a list that fails: exit $rc, want 1"
for bad in ir-ct ir-ct- "ir-ct-$run_id" "ir-ct-$run_id-sec-" "ir-ct-${run_id%?}-" "ir-ct-${run_id}0-" ir-ct-20261228120000XXXX- "xir-ct-$run_id-" "ir-ct-$run_id-*" "ir-ct-$run_id-
ir-ct-"; do
  clean "$bad"; [ "$rc" = 2 ] && [ ! -s "$t/log10" ] && ok || no "clean-up with '$bad': exit $rc, want 2, and no call"
done
clean "ir-ct-$run_id-" more; [ "$rc" = 2 ] && [ ! -s "$t/log10" ] && ok || no "clean-up with a second argument: exit $rc, want 2"

echo "container-prefix tests: $pass passed, $fail failed"
[ "$fail" = 0 ]

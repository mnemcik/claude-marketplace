#!/bin/bash
# container-test.sh with a stub runtime (no real container runs): container names, arguments, the snapshot copy and its
# folder, the clean-up.
# Run: bash plugins/independent-review/tests/test-container-prefix.sh
set -u
here=$(cd "$(dirname "$0")/.." && pwd)
script="$here/skills/independent-review/scripts/container-test.sh"
pass=0; fail=0
ok() { pass=$((pass+1)); }
no() { fail=$((fail+1)); echo "FAIL: $1"; }

t=$(mktemp -d "${TMPDIR:-/tmp}/ir-prefix-test.XXXXXX")
t=$(cd "$t" && pwd -P) # as the script prints it: no link, no double slash
trap 'chmod -R u+rwx "$t" 2>/dev/null; rm -rf "$t"' EXIT
mkdir -p "$t/bin" "$t/src" "$t/tmp"
printf 'x\n' > "$t/src/file"; mkdir "$t/src/.git"
# The script's own folder, in here instead of in the home folder.
export XDG_STATE_HOME="$t/state"; own="$t/state/independent-review/snapshots"
empty() { [ -z "$(ls -A "$own" 2>/dev/null)" ] && [ -z "$(ls -A "$t/tmp")" ]; }
# Stub runtime: logs every call, succeeds.
cat > "$t/bin/podman" <<'STUB'
#!/bin/bash
printf '%s\n' "$*" >> "$STUB_LOG"
exit 0
STUB
chmod +x "$t/bin/podman"
# The script looks once a second whether a phase has ended: here more often.
printf '#!/bin/bash\nexec %q 0.05\n' "$(command -v sleep)" > "$t/bin/sleep"; chmod +x "$t/bin/sleep"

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

# The copy lies in the script's own folder, which only the user can open; nothing stays there, and nothing is in TMPDIR.
[ "$(grep -c "source=$own/ir-ct-[0-9]*-[0-9]*\.[A-Za-z0-9]*/src,target=/src" "$t/log1")" = 2 ] && ok || no "the copy isn't in the own folder: $(cat "$t/log1")"
[ "$(ls -ld "$own" | cut -c1-10)" = drwx------ ] && ok || no "the own folder is open to others: $(ls -ld "$own")"
empty && ok || no "script left files: $(ls -A "$own" "$t/tmp")"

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

# The run's folder removed during the prepare phase: the test phase never starts.
cat > "$t/bin2-podman" <<'STUB'
#!/bin/bash
printf '%s\n' "$*" >> "$STUB_LOG"
if [ "$1" = run ]; then
  # find the run's folder from the --mount type=bind,source=<folder>/src,target=/src option and remove it, as --clean-up does
  prev=""; for a in "$@"; do if [ "$prev" = --mount ]; then src=${a#*source=}; src=${src%%,*}; rm -rf "${src%/src}"; fi; prev=$a; done
fi
exit 0
STUB
mkdir -p "$t/bin2"; mv "$t/bin2-podman" "$t/bin2/podman"; chmod +x "$t/bin2/podman"
: > "$t/log4"
env PATH="$t/bin2:$PATH" STUB_LOG="$t/log4" TMPDIR="$t/tmp" bash "$script" "$t/src" img true true >/dev/null 2>&1; rc=$?
[ "$rc" = 2 ] && ok || no "removed snapshot: exit $rc, want 2"
[ "$(grep -c '^run ' "$t/log4")" = 1 ] && ok || no "test phase started after the snapshot was removed"

# The copy goes during the test phase, and the runtime says that all is well: the result doesn't count.
mkdir -p "$t/bin8"; cp "$t/bin/sleep" "$t/bin8"; printf '#!/bin/bash\ncase "$*" in run*--network=none*) m=$(printf "%%s\\n" "$@" | sed -n "s/^type=bind,source=\\(.*\\),target=.*/\\1/p"); mv "${m%%/src}" "${m%%/src}.gone" ;; esac\nexit 0\n' > "$t/bin8/podman"; chmod +x "$t/bin8/podman"
out=$(PATH="$t/bin8:$PATH" bash "$script" "$t/src" img true true 2>&1); rc=$?; [ "$rc" = 2 ] && [[ $out == *"snapshot gone"* ]] && [[ $out != *"== exit"* ]] && ok || no "a copy that goes during the test phase: exit $rc, want 2: $out"; rm -rf "${own:?}"/*.gone
# A long prefix: it is part of a folder's name.
run "$t/log3" CT_NAME_PREFIX="$(printf 'a%.0s' $(seq 101))"; rc=$?; [ "$rc" = 2 ] && [ ! -s "$t/log3" ] && ok || no "a prefix of 101 characters: exit $rc, want 2"

# The snapshot is mounted with --mount type=bind (refused for a missing source), never -v.
grep -Eq -- '--mount type=bind,source=[^ ,]+,target=/src' "$t/log1" && ok || no "snapshot not mounted with --mount type=bind"
grep -Eq -- ' -v [^ ]+:/src' "$t/log1" && no "snapshot mounted with -v" || ok
# Options do what the variables do, and win over them.
opt() { # opt <log> <args…>: the script with these arguments, its output in $out
  local log=$1; shift
  : > "$log"
  out=$(env PATH="$t/bin:$PATH" STUB_LOG="$log" TMPDIR="$t/tmp" ${OPT_ENV:+"$OPT_ENV"} bash "$script" "$@" 2>&1); rc=$?
}
run_id=202612281200007a3f
opt "$t/log7" --name-prefix "ir-ct-$run_id-sec" --scratch "$t/scratch" --cache-key o/r --timeout 60 "$t/src" img true 'a && b'
[ "$rc" = 0 ] && ok || no "options: exit $rc: $out"
[ "$(grep -Ec -- "^run .*--name ir-ct-$run_id-sec-[0-9]+-[0-9]+ " "$t/log7")" = 2 ] && ok || no "--name-prefix didn't reach both phases"
[ "$(grep -c -- "source=$own/ir-ct-$run_id-sec-" "$t/log7")" = 2 ] && ok || no "with --scratch the snapshot goes elsewhere"
[ "$(printf '%s\n' "$out" | grep -c -- '--scratch has no effect')" = 1 ] && [ ! -e "$t/scratch" ] && ok || no "--scratch doesn't say that it has no effect: $out"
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
mkdir "$t/nogit"; refused "a folder without .git" "not a checkout" "$t/nogit" img true true
refused "a folder whose .git leads nowhere" "not a checkout" "$t/plain" img true true
refused "a time limit that is no number" "number of seconds" --timeout 5m "$t/src" img true true
refused "a time limit too large to compare" "number of seconds" --timeout 99999999999999999999 "$t/src" img true true
OPT_ENV="CT_TIMEOUT=2s" refused "a variable that is no number" "number of seconds" "$t/src" img true true
refused "an unknown option" "unknown option" --env X=1 "$t/src" img true true
refused "too few arguments" "usage" "$t/src" img true
refused "an option without a value" "usage" --timeout
opt "$t/log9" "$t/wt" img true true; [ "$rc" = 0 ] && ok || no "a worktree, whose .git is a file: exit $rc: $out"

# A relative checkout: CDPATH doesn't lead elsewhere. One behind a link: `link/..` is the real folder's parent.
printf '#!/bin/bash\nm=$(printf "%%s\\n" "$@" | sed -n "s/^type=bind,source=\\(.*\\),target=.*/\\1/p"); [ -z "$m" ] || (cd "$m" && find . -path ./.git -prune -o -print) >> "$STUB_LOG"\nexit 0\n' > "$t/bin-ls"; mkdir "$t/bin4"; cp "$t/bin/sleep" "$t/bin4/sleep"; mv "$t/bin-ls" "$t/bin4/podman"; chmod +x "$t/bin4/podman"
mkdir -p "$t/cd/src" "$t/real/in" "$t/real/src/.git" "$t/links/src/.git"; echo wrong > "$t/cd/src/wrong"; echo x > "$t/real/src/right"; echo x > "$t/links/src/wrong"; ln -s "$t/real/in" "$t/links/l"
: > "$t/log9"; out=$(cd "$t" && env PATH="$t/bin4:$PATH" STUB_LOG="$t/log9" CDPATH="$t/cd" bash "$script" src img true true 2>&1); rc=$?
[ "$rc" = 0 ] && grep -qx ./file "$t/log9" && ! grep -q wrong "$t/log9" && ok || no "a relative checkout: exit $rc: $out $(cat "$t/log9")"
: > "$t/log10"; out=$(env PATH="$t/bin4:$PATH" STUB_LOG="$t/log10" bash "$script" "$t/links/l/../src" img true true 2>&1); rc=$?
[ "$rc" = 0 ] && grep -qx ./right "$t/log10" && ! grep -q wrong "$t/log10" && ok || no "a checkout link/..: exit $rc: $out $(cat "$t/log10")"
cp -R "$t/src" "$t/src"$'\n'
refused "a path with a line break" "control character" "$t/src"$'\n' img true true

# The same through a link: the path looks harmless, the folder it leads to has the line break.
ln -s "$t/src"$'\n' "$t/lnk"; refused "a link to a folder with a line break" "control character" "$t/lnk" img true true
# The own folder: refused before the runtime is called when it isn't safe to use.
n=0
folder() { # folder <name> <part of the message> <commands that make $f, the state folder> [checkout]
  n=$((n+1)); f="$t/st$n"; mkdir "$f"; eval "$3"
  : > "$t/log9"; out=$(env PATH="$t/bin:$PATH" STUB_LOG="$t/log9" XDG_STATE_HOME="$f" bash "$script" "${4:-$t/src}" img true true 2>&1); rc=$?
  [ "$rc" = 2 ] && [ ! -s "$t/log9" ] && ok || no "$1: exit $rc, want 2, and no call: $out"
  case $out in *"$2"*) ok ;; *) no "$1, message: $out" ;; esac
}
folder "a link as own folder" "or a link" 'mkdir "$f/independent-review" "$f/x"; ln -s "$f/x" "$f/independent-review/snapshots"'
folder "a link above it" "or a link" 'mkdir "$f/x"; ln -s "$f/x" "$f/independent-review"'
folder "a file in its place" "not a folder of yours" ': > "$f/independent-review"'
folder "a base folder that can't be made" "can't make" ': > "$f/x"; f="$f/x/y"' 2>/dev/null
f="$t/st-other"; mkdir -p "$f/independent-review"; if chown 1 "$f/independent-review" 2>/dev/null && [ ! -O "$f/independent-review" ]; then folder "one of another user" "not a folder of yours" 'f="$t/st-other"'
else echo "skipped: a folder of another user (this user can't give one away)"; fi
folder "one that the group can write" "others can write" 'mkdir -p "$f/independent-review/snapshots"; chmod 770 "$f/independent-review/snapshots"'
folder "one below a folder that all can write" "others can write" 'mkdir -p "$f/independent-review/snapshots"; chmod 757 "$f/independent-review"'
folder "a .. in its path" "holds a .." 'f="$f/none/../x"'
[ -z "$(ls -A "$t/st$n")" ] && ok || no "a path with .. left a folder: $(ls -A "$t/st$n")"
folder "a comma in its path" "comma or a quote" 'mkdir "$f/a,b"; f="$f/a,b"'
folder "a quote in its path" "comma or a quote" 'mkdir "$f/a\"b"; f="$f/a\"b"'
folder "a line break in its path" "control character" 'mkdir "$f/a"$'"'\n'"'; f="$f/a"$'"'\n'"
mkdir -p "$t/self/.git/x" "$t/self/state"
folder "one inside the checkout" "lies in the checkout" 'f="$t/self/state"' "$t/self"
mkdir -p "$t/lvl/independent-review/.git"
folder "the checkout is the folder above it" "lies in the checkout" 'f="$t/lvl"' "$t/lvl/independent-review"
[ ! -e "$t/lvl/independent-review/snapshots" ] && ok || no "a refused run made a folder in the checkout above it"
folder "one inside the checkout that isn't there yet" "lies in the checkout" 'f="$t/self/new/state"' "$t/self"
[ "$(cd "$t/self" && find . | LC_ALL=C sort | tr '\n' ' ')" = ". ./.git ./.git/x ./state " ] && ok || no "a refused run made a folder in the checkout: $(cd "$t/self" && find .)"
mkdir "$t/binf"; cp "$t/bin/podman" "$t/bin/sleep" "$t/binf"; printf '#!/bin/bash\nexit 1\n' > "$t/binf/find"; chmod +x "$t/binf/find"; : > "$t/log9"
out=$(PATH="$t/binf:$PATH" STUB_LOG="$t/log9" bash "$script" "$t/src" img true true 2>&1); rc=$?; [ "$rc" = 2 ] && [ ! -s "$t/log9" ] && ok || no "a check that fails: exit $rc, want 2: $out"
out=$(env -u XDG_STATE_HOME -u HOME PATH="$t/bin:$PATH" STUB_LOG="$t/log9" bash "$script" "$t/src" img true true 2>&1); [ $? = 2 ] && ok || no "no HOME and no XDG_STATE_HOME: $out"
mkdir "$t/home"; for v in "" rel; do : > "$t/log9"; env PATH="$t/bin:$PATH" STUB_LOG="$t/log9" HOME="$t/home" XDG_STATE_HOME="$v" bash "$script" "$t/src" img true true >/dev/null 2>&1
  grep -q "source=$t/home/.local/state/independent-review/snapshots/ir-ct-" "$t/log9" && ok || no "XDG_STATE_HOME='$v' doesn't lead to the home folder: $(cat "$t/log9")"; done
# Without a python3 that starts: exit 3, like without a runtime.
mkdir "$t/bin5"; cp "$t/bin/podman" "$t/bin5/podman"; printf '#!/bin/bash\nexit 1\n' > "$t/bin5/python3"; chmod +x "$t/bin5/python3"; : > "$t/log9"
out=$(env PATH="$t/bin5:$PATH" STUB_LOG="$t/log9" bash "$script" "$t/src" img true true 2>&1); rc=$?; [ "$rc" = 3 ] && [ ! -s "$t/log9" ] && ok || no "without python3: exit $rc, want 3: $out"

# A stub python3 for the copy: HOOK (Python) runs before the script's program and can change its calls, AFTER (shell) runs
# in the finished copy. The podman stub lists what is in the folder it is given.
real_py=$(command -v python3)
printf '#!/bin/bash\ncase "${3:-}" in *sys.executable*) echo "$0"; exit ;; esac\n[ "${6:-}" = copy ] || exec %q "$@"\n%q -I -X utf8 -c "$HOOK"$'"'\n'"'"$5" copy "$7"; rc=$?\n(cd "$7" && eval "$AFTER")\nexit $rc\n' "$real_py" "$real_py" > "$t/bin4/python3"; chmod +x "$t/bin4/python3"
copy() { # copy <log> <HOOK> <AFTER> <checkout>
  : > "$1"; out=$(env ${COPY_ENV:+"$COPY_ENV"} HOOK="$2" AFTER="$3" PATH="${COPY_PATH:-}$t/bin4:$PATH" STUB_LOG="$1" TMPDIR="$t/tmp" bash "$script" "$4" img true true 2>&1); rc=$?
}
# A .git that came along with the copy (a disk that ignores letter case, a checkout with .Git): git never sees it.
copy "$t/log12" "" 'mkdir .git' "$t/src"
[ "$rc" = 2 ] && [ ! -s "$t/log12" ] && ok || no "a .git in the copy: exit $rc: $out"
case $out in *"already holds a .git"*) ok ;; *) no "a .git in the copy, message: $out" ;; esac
copy "$t/log12" "" 'ln -s /nowhere .git' "$t/src"; [ "$rc" = 2 ] && [ ! -s "$t/log12" ] && ok || no "a .git link in the copy: exit $rc: $out"
mkdir -p "$t/case/.Git"; echo x > "$t/case/f"
if [ -d "$t/case/.git" ]; then git init -q "$t/case"; printf '#!/bin/bash\necho ran > %q\n' "$t/ran" > "$t/h.sh"; chmod +x "$t/h.sh"; git -C "$t/case" config core.fsmonitor "$t/h.sh"
  copy "$t/log12" "" "" "$t/case"; [ "$rc" = 2 ] && [ ! -s "$t/log12" ] && [ ! -e "$t/ran" ] && ok || no "a checkout with .Git on this disk: exit $rc: $out"
fi
empty && ok || no "a refused copy stays behind: $(ls -A "$own" "$t/tmp")"
# Another folder takes the checkout's place between the check and the copy: the one that was checked is copied.
mkdir -p "$t/sw/a/.git" "$t/sw/b"; echo > "$t/sw/a/checked"; echo > "$t/sw/b/other"
# mktemp makes the swap: it first runs after the check for .git and before anything is copied.
printf '#!/bin/bash\n[ -e %q ] || { mv %q %q && mv %q %q; }\nexec %q "$@"\n' "$t/sw/a2" "$t/sw/a" "$t/sw/a2" "$t/sw/b" "$t/sw/a" "$(command -v mktemp)" > "$t/bin4/mktemp"; chmod +x "$t/bin4/mktemp"
copy "$t/log13" "" "" "$t/sw/a"; rm "$t/bin4/mktemp"
[ -e "$t/sw/a2" ] && ok || no "the checkout wasn't swapped"
[ "$rc" = 0 ] && grep -qx ./checked "$t/log13" && ! grep -qx ./other "$t/log13" && ok || no "a swapped checkout: exit $rc: $out $(cat "$t/log13")"

# What is copied: folders, files, links as links, with permissions and times; no pipe, and no .git, at the top or below.
c="$t/full"; mkdir -p "$c/.git" "$c/d/e" "$c/sub/.git" "$c/ro"; echo a > "$c/d/e/a b"; echo x > "$c/run.sh"; chmod 755 "$c/run.sh"; echo r > "$c/d/r"; chmod 444 "$c/d/r"; echo é > "$c/é"; printf 'n' > "$c/n"$'\n'
ln -s "$t/keep-out" "$c/l"; ln -s d "$c/ld"; mkfifo "$c/pipe"; echo x > "$c/ro/x"; chmod 555 "$c/ro"; touch -t 202001020304 "$c/d/r"; echo x > "$c/sub/.git/x"; echo s > "$c/sub/s"; mkdir "$c/subfile"; echo "gitdir: $t/elsewhere" > "$c/subfile/.git"; echo top > "$c/.git/top"
list() { python3 -I -X utf8 -c 'import os, sys
for d, ds, fs in os.walk(sys.argv[1]):
    if ".git" in ds: ds.remove(".git")
    if ".git" in fs: fs.remove(".git")
    for n in ds + fs:
        p = os.path.join(d, n); m = os.lstat(p); link = os.path.islink(p)
        if n != "pipe": print(ascii(os.path.relpath(p, sys.argv[1])), oct(m.st_mode), None if link else m.st_mtime_ns, os.readlink(p) if link else open(p).read() if n in fs else "")' "$1" | LC_ALL=C sort; }
want=$(list "$c")
export KEEP="$t/kept"; mkdir "$KEEP"; copy "$t/log12" "" 'cp -Rp . "$KEEP"' "$c"
[ "$rc" = 0 ] && [ "$(list "$KEEP")" = "$want" ] && ok || no "the copy differs from the checkout: exit $rc: $out
$(diff <(printf '%s\n' "$want") <(list "$KEEP"))"
[ -L "$KEEP/l" ] && [ -L "$KEEP/ld" ] && [ ! -e "$KEEP/pipe" ] && [ -f "$KEEP/sub/s" ] && [ ! -e "$KEEP/sub/.git" ] && [ ! -e "$KEEP/subfile/.git" ] && [ ! -e "$KEEP/.git" ] && [ -f "$KEEP/n"$'\n' ] && [ "$(ls -ld "$KEEP/ro" | cut -c1-10)" = dr-xr-xr-x ] && ok || no "links, a pipe, .git, a name with a line break or a folder's permissions: $(ls -la "$KEEP")"
empty && ok || no "a copy with a read-only folder stays behind: $(ls -A "$own")"

chmod 755 "$KEEP/ro"
# An entry that changes between the look at it and its opening: the run stops, and nothing from outside is in the copy.
mkdir "$t/out"; echo outside > "$t/out/f"
swap() { # swap <name> <entry> <Python that changes it; w is its path>
  rm -rf "$t/ch"; mkdir -p "$t/ch/.git" "$t/ch/d" "$t/ch/deep/d"; echo in > "$t/ch/d/f"; echo in > "$t/ch/f"; echo in > "$t/ch/deep/d/f"; rm -rf "$KEEP"; mkdir "$KEEP"
  copy "$t/log12" "import os, signal
signal.alarm(20) # a copy that waits for a pipe fails instead of holding the suite
real_lstat, w, out = os.lstat, '$t/ch/$2', '$t/out'
def lstat(n, dir_fd=None):
    m = real_lstat(n, dir_fd=dir_fd)
    if not os.access('$t/swapped', os.F_OK) and (m.st_dev, m.st_ino) == at:
        os.rename(w, '$t/was'); $3; open('$t/swapped', 'w').close()
    return m
at = real_lstat(w); at = (at.st_dev, at.st_ino)
os.lstat = lstat" 'cp -Rp . "$KEEP"' "$t/ch"
  [ -e "$t/swapped" ] && ok || no "$1: nothing was swapped"; rm -rf "$t/swapped" "$t/was"
  [ "$rc" = 2 ] && [ ! -s "$t/log12" ] && ok || no "$1: exit $rc, want 2, and no call: $out"
  case $out in *"did it change meanwhile"*) ok ;; *) no "$1, message: $out" ;; esac
  ! grep -rq outside "$KEEP" && ok || no "$1: a file from outside is in the copy"
  empty && ok || no "$1: something stays behind"
}
swap "a folder that becomes a link" d 'os.symlink(out, w)'
swap "a folder below that becomes a link" deep/d 'os.symlink(out, w)'
swap "a file that becomes a link" f 'os.symlink(out + "/f", w)'
swap "a file that becomes a pipe" f 'os.mkfifo(w)'
swap "a folder that becomes a pipe" d 'os.mkfifo(w)'
swap "a file that becomes a folder" f 'os.mkdir(w)'
swap "a folder that becomes a file" d 'open(w, "w").close()'
swap "an entry that goes" f 'pass'
# A folder that is moved away while it is read: the rest still comes from the checkout, not from the folder it is in now.
rm -rf "$t/ch" "$KEEP"; mkdir -p "$t/ch/.git" "$t/ch/a/b/c" "$t/away" "$KEEP"; echo in > "$t/ch/a/z"; echo outside > "$t/away/z"
copy "$t/log12" "import os
real = os.listdir
def listdir(d):
    n = sorted(real(d))
    if n == ['c']: os.rename('$t/ch/a/b', '$t/away/b')
    return n
os.listdir = listdir" 'cp -Rp . "$KEEP"' "$t/ch"
[ "$rc" = 0 ] && [ -d "$t/away/b" ] && [ "$(cat "$KEEP/a/z")" = in ] && ok || no "a folder that is moved while it is read: exit $rc: $out"

# A name that is taken in the copy already, as on a disk that takes two names for one: the run stops, nothing goes through it.
for e in d f; do
  rm -rf "$t/ch"; mkdir -p "$t/ch/.git" "$t/ch/d"; echo in > "$t/ch/d/new"; echo in > "$t/ch/f"; [ $e = d ] && to="$t/out" || to="$t/out/f"
  copy "$t/log12" "import os, sys; os.symlink('$to', sys.argv[2] + '/$e')" : "$t/ch"
  [ "$rc" = 2 ] && [ ! -s "$t/log12" ] && [ "$(ls "$t/out")" = f ] && [ "$(cat "$t/out/f")" = outside ] && ok || no "a taken name ($e): exit $rc: $out"
  case $out in *"two of its names for one"*) ok ;; *) no "a taken name ($e), message: $out" ;; esac
done
# The same with two real names, where this machine can make a disk that tells them apart (macOS) and its own disk doesn't.
mkdir -p "$t/cs/x"; if [ ! -e "$t/cs/X" ]; then echo "skipped: two names on a real disk (this disk tells them apart)"
elif hdiutil create -quiet -size 8m -fs "Case-sensitive HFS+" -volname ircs "$t/cs.dmg" >/dev/null 2>&1 && hdiutil attach -quiet -nobrowse -mountpoint "$t/cs" "$t/cs.dmg" >/dev/null 2>&1; then
  mkdir -p "$t/cs/co/.git" "$t/cs/co/a"; echo in > "$t/cs/co/a/new"; ln -s "$t/out" "$t/cs/co/A"
  copy "$t/log12" "" : "$t/cs/co"; [ "$rc" = 2 ] && [ ! -s "$t/log12" ] && [ "$(ls "$t/out")" = f ] && ok || no "a link A and a folder a: exit $rc: $out"
  hdiutil detach -quiet "$t/cs" >/dev/null 2>&1 || hdiutil detach -quiet -force "$t/cs"
else echo "skipped: two names on a real disk (no disk image here)"; fi

# A nested .git in other letters, where the disk takes it for .git: the run stops.
rm -rf "$t/ch"; mkdir -p "$t/ch/.git" "$t/ch/sub/.Git"; echo x > "$t/ch/sub/.Git/config"
if [ -e "$t/ch/sub/.git" ]; then copy "$t/log12" "" : "$t/ch"; [ "$rc" = 2 ] && [ ! -s "$t/log12" ] && ok || no "a nested .Git: exit $rc: $out"; case $out in *"spelled differently"*) ok ;; *) no "a nested .Git, message: $out" ;; esac; fi

# After a commit of more files than git's limit for loose objects (about 6,700), no git process is left and nothing gets packed.
real_git=$(command -v git); mkdir -p "$t/bin6" "$t/big/.git"; cp "$t/bin4/python3" "$t/bin4/sleep" "$t/bin6"
python3 -I -c 'import sys
for i in range(7500): open("%s/f%d" % (sys.argv[1], i), "w").write(str(i))' "$t/big"
printf '#!/bin/bash\nexport GIT_TRACE=%q\nexec %q "$@"\n' "$t/trace" "$real_git" > "$t/bin6/git"
printf '#!/bin/bash\n[ "$1" = run ] || exit 0\nm=$(printf "%%s\\n" "$@" | sed -n "s/^type=bind,source=\\(.*\\),target=.*/\\1/p"); %q 1\n{ echo run; ls "$m/.git/objects/pack"; } >> "$STUB_LOG"\n' "$(command -v sleep)" > "$t/bin6/podman"
chmod +x "$t/bin6/git" "$t/bin6/podman"; : > "$t/log12"
out=$(HOOK="" AFTER=: PATH="$t/bin6:$PATH" STUB_LOG="$t/log12" bash "$script" "$t/big" img true true 2>&1); rc=$?
[ "$rc" = 0 ] && grep -q 'git.* commit' "$t/trace" && ! grep -q 'run_command:' "$t/trace" && ok || no "git starts a process of its own: exit $rc: $out $(grep run_command: "$t/trace")"
[ "$(cat "$t/log12")" = "run
run" ] && ok || no "git packed the copy: $(cat "$t/log12")"

# GIT_* variables of the caller, as in a git hook, reach neither another repository nor the copy's.
git init -q "$t/victim"; : > "$t/log12"
GIT_DIR="$t/victim/.git" GIT_WORK_TREE="$t/victim" GIT_INDEX_FILE="$t/victim/i" HOOK="" AFTER=: PATH="$t/bin4:$PATH" STUB_LOG="$t/log12" bash "$script" "$t/src" img true true >/dev/null 2>&1; rc=$?
[ "$rc" = 0 ] && [ -z "$(git -C "$t/victim" for-each-ref)" ] && [ ! -e "$t/victim/i" ] && [ -s "$t/log12" ] && ok || no "GIT_DIR of the caller: exit $rc, $(git -C "$t/victim" for-each-ref)"

# A file that grows while it is read is copied up to its size at the start; a deep tree is copied with a low limit on open files.
mkdir -p "$t/grow/.git" "$t/grown"; echo start > "$t/grow/f"
KEEP="$t/grown" copy "$t/log12" "import os, signal
signal.alarm(20)
real = os.read
def read(s, n):
    with open('$t/grow/f', 'a') as f: f.write('more')
    return real(s, n)
os.read = read" 'cp -Rp . "$KEEP"' "$t/grow"; [ "$rc" = 0 ] && [ "$(cat "$t/grown/f")" = start ] && ok || no "a file that grows: exit $rc: $out"
deep="$t/deep/$(printf 'd/%.0s' $(seq 140))"; mkdir -p "$t/deep/.git" "$deep"; echo x > "${deep}f"
(ulimit -S -n 256; copy "$t/log12" "" : "$t/deep"; [ "$rc" = 0 ] && empty) && ok || no "a deep tree"

# The interpreter is looked up outside the checkout, once, and called by its path.
mkdir "$t/bin7"; cp "$t/bin/podman" "$t/bin/sleep" "$t/bin7"; printf '#!/bin/bash\npwd >> %q\nexec %q "$@"\n' "$t/pywd" "$real_py" > "$t/bin7/python3"; chmod +x "$t/bin7/python3"; : > "$t/log12"
PATH="$t/bin7:$PATH" STUB_LOG="$t/log12" bash "$script" "$t/src" img true true >/dev/null 2>&1; rc=$?; [ "$rc" = 0 ] && [ "$(cat "$t/pywd")" = / ] && ok || no "python3 was started in: $(cat "$t/pywd"), exit $rc"

# A clean-up while a run still copies, or right after: the folder is renamed before anything in it is removed, and the run stops.
printf '#!/bin/bash\nprintf "%%s\\n" "$*" >> %q\nexec %q "$@"\n' "$t/rmlog" "$(command -v rm)" > "$t/bin4/rm"; chmod +x "$t/bin4/rm"
mkdir -p "$t/busy/.git" "$t/busy/d"; echo x > "$t/busy/d/f"; echo x > "$t/busy/g"; real_mkdir=$(command -v mkdir); call="bash $(printf %q "$script") --clean-up ir-ct-202612290000007a3f- > $(printf %q "$t/cleaned") 2>&1"
cp "$t/bin4/podman" "$t/podman-ls"
for when in before during after prepare; do
  hook=""; after=:; rm -f "$t/bin4/mkdir"; cp "$t/podman-ls" "$t/bin4/podman"
  # Before the copy: at the mkdir in the new folder. In the prepare phase: at the runtime's start, which then refuses the mount.
  if [ $when = before ]; then printf '#!/bin/bash\ncase $1 in */src) %s ;; esac\nexec %q "$@"\n' "$call" "$real_mkdir" > "$t/bin4/mkdir"; chmod +x "$t/bin4/mkdir"
  elif [ $when = prepare ]; then printf '#!/bin/bash\n[ "$1" = run ] || exit 0\n%s\nexit 125\n' "$call" > "$t/bin4/podman"
  elif [ $when = after ]; then after=$call; else hook="import os
real = os.listdir
def listdir(d):
    if not os.path.exists('$t/cleaned'): os.system('''$call''')
    return real(d)
os.listdir = listdir"; fi
  : > "$t/rmlog"; COPY_ENV="CT_NAME_PREFIX=ir-ct-202612290000007a3f" copy "$t/log12" "$hook" "$after" "$t/busy"
  name=$(sed -n "s|^removed $own/||p" "$t/cleaned" 2>/dev/null)
  [ "$rc" = 2 ] && [[ $out == *"snapshot gone"* ]] && [ ! -s "$t/log12" ] && [ -n "$name" ] && ok || no "a clean-up $when the copy: exit $rc, removed '$name': $out $(cat "$t/log12")"
  [ -s "$t/rmlog" ] && ! grep -qF "/$name" "$t/rmlog" && ok || no "a clean-up $when the copy removes the folder under its own name: $(cat "$t/rmlog")"
  [ $when != during ] || { [[ $out == *"No such file or directory: '$own/$name/src'"* ]] && ok || no "the copy goes on after a clean-up: $out"; }
  empty && ok || no "a clean-up $when the copy leaves something: $(ls "$own")"; mv "$t/cleaned" "$t/cleaned.$when"
done; mv "$t/bin4/rm" "$t/rm-stub"; cp "$t/podman-ls" "$t/bin4/podman"

# What a killed run left goes once it is old; a new one, a link and a folder of another name stay.
mkdir -p "$own/ir-ct-1-2.abcDEF/src/m" "$own/ir-ct-3-4.abcDEF/src" "$own/other" "$own/ir-ct-5-6.toolong"; : > "$own/ir-ct-1-2.abcDEF/src/m/f"; ln -s "$t/out" "$own/ir-ct-1-2.abcDEF/src/l"; chmod 555 "$own/ir-ct-1-2.abcDEF/src/m"; mkdir -p "$own/ir-ct-1-2.abcDEF/src/none/x"; chmod 000 "$own/ir-ct-1-2.abcDEF/src/none"
ln -s "$t/out" "$own/ir-ct-7-8.abcDEF"; touch -t 202001010000 "$own/ir-ct-1-2.abcDEF" "$own/other" "$own/ir-ct-5-6.toolong"; touch -h -t 202001010000 "$own/ir-ct-7-8.abcDEF"
run "$t/log1"; [ "$(ls "$own" | tr '\n' ' ')" = "ir-ct-3-4.abcDEF ir-ct-5-6.toolong ir-ct-7-8.abcDEF other " ] && [ "$(cat "$t/out/f")" = outside ] && ok || no "old leftovers: $(ls "$own")"
rm -rf "${own:?}"/*

# A checkout that brings its own programs, and a PATH that would find them there: they never run.
mkdir -p "$t/own/.git" "$t/own/bin"
for c in mktemp python3 git rm podman find; do printf '#!/bin/bash\necho %s >> %q\nexit 1\n' "$c" "$t/ran2" > "$t/own/$c"; chmod +x "$t/own/$c"; cp "$t/own/$c" "$t/own/bin/$c"; done
for v in : .: ./bin: bin: "$t/none::bin:"; do
  COPY_PATH=$v copy "$t/log14" "" "" "$t/own"
  [ "$rc" = 0 ] && [ -s "$t/log14" ] && [ ! -e "$t/ran2" ] && ok || no "PATH starting with '$v': exit $rc, ran: $(cat "$t/ran2" 2>/dev/null): $out"; rm -f "$t/ran2"
done
b=$(command -v bash); out=$(PATH=bin: "$b" "$script" "$t/own" img true true 2>&1); rc=$?; [ "$rc" = 2 ] && ok || no "a PATH without an absolute folder: exit $rc: $out"
# A variable of the caller with the name of one of the script's: the clean-up leaves that folder alone.
mkdir "$t/keep"; COPY_ENV="work=$t/keep" copy "$t/log12" "" 'mkdir .git' "$t/src"; [ "$rc" = 2 ] && [ -d "$t/keep" ] && ok || no "the clean-up removed a folder from the environment: exit $rc: $out"

# The skill, its briefs and the reviewer use the options: a call with a variable in front isn't matched by an exclusion.
grep -En '(CT_[A-Z_]+|TMPDIR)=' "$here/skills/independent-review/SKILL.md" "$here"/skills/independent-review/templates/*.md "$here"/agents/*.md && no "a text still puts a variable in front" || ok

# --clean-up: the containers of one run, both reviewers', and nobody else's.
cat > "$t/bin4/podman" <<'STUB'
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
# The run's folders too, both reviewers', also with a read-only folder in one; no other run's, no link, no other name.
mkdir -p "$own/ir-ct-$run_id-1-2.aaaaaa/src/ro" "$own/ir-ct-$run_id-sec-3-4.bbbbbb" "$own/ir-ct-202612281200007a3e-1-2.cccccc" "$own/ir-ct-$run_id-notes"; : > "$own/ir-ct-$run_id-1-2.aaaaaa/src/ro/f"; ln -s "$t/out" "$own/ir-ct-$run_id-1-2.aaaaaa/src/ro/l"
chmod 555 "$own/ir-ct-$run_id-1-2.aaaaaa/src/ro"; chmod 500 "$t/out"; ln -s "$t/out" "$own/ir-ct-$run_id-5-6.dddddd"
cp "$t/log10.names" "$t/names"; : > "$t/log10.names"; clean "ir-ct-$run_id-"
[ "$rc" = 0 ] && [ "$out" = "removed $own/ir-ct-$run_id-1-2.aaaaaa
removed $own/ir-ct-$run_id-sec-3-4.bbbbbb" ] && ok || no "clean-up of folders: exit $rc: $out"
[ "$(ls "$own" | tr '\n' ' ')" = "ir-ct-202612281200007a3e-1-2.cccccc ir-ct-$run_id-5-6.dddddd ir-ct-$run_id-notes " ] && [ "$(ls -ld "$t/out" | cut -c1-10)" = dr-x------ ] && [ -f "$t/out/f" ] && ok || no "clean-up of folders took or changed something else: $(ls -l "$own")"
chmod 700 "$t/out"; rm -rf "${own:?}"/*; cp "$t/names" "$t/log10.names"
XDG_STATE_HOME="$t/nostate" clean "ir-ct-$run_id-"; [ "$rc" = 0 ] && [ ! -e "$t/nostate" ] && ok || no "a clean-up makes no folder: exit $rc: $out"
echo "ir-ct-$run_id-9-stuck" >> "$t/log10.names"; clean "ir-ct-$run_id-"
[ "$rc" = 1 ] && ok || no "a container that stays: exit $rc, want 1"
: > "$t/log10.names"; clean "ir-ct-$run_id-"; [ "$rc" = 0 ] && [ -z "$out" ] && ok || no "nothing to clean up: exit $rc: $out"
mkdir -p "$own/ir-ct-$run_id-1-2.aaaaaa"; PS_FAILS=1; export PS_FAILS; clean "ir-ct-$run_id-"; unset PS_FAILS; [ "$rc" = 1 ] && empty && ok || no "a list that fails: exit $rc, want 1, and the copies gone: $(ls "$own")"
# No runtime at all: the copies go, too. Only these programs are in PATH.
mkdir "$t/bin9"; for c in find rm mv sleep; do ln -s "$(command -v $c)" "$t/bin9/$c"; done; printf '#!/bin/bash\nexec %q "$@"\n' "$real_py" > "$t/bin9/python3"; chmod +x "$t/bin9/python3"
b=$(command -v bash); mkdir -p "$own/ir-ct-$run_id-1-2.aaaaaa"; out=$(PATH="$t/bin9" "$b" "$script" --clean-up "ir-ct-$run_id-" 2>&1); rc=$?
[ "$rc" = 3 ] && empty && [[ $out == *"neither podman nor docker"*"removed $own/ir-ct-$run_id-1-2.aaaaaa"* ]] && ok || no "a clean-up without a runtime: exit $rc, want 3: $out"
# A folder that can't be removed keeps a name of the same length, however often it is tried; then it goes.
mkdir "$t/binu"; for c in rm python3; do printf '#!/bin/bash\nexit 1\n' > "$t/binu/$c"; chmod +x "$t/binu/$c"; done; cp "$t/bin4/podman" "$t/bin/sleep" "$t/binu"
mkdir -p "$own/ir-ct-$run_id-sec-1-2.aaaaaa"; stuck=""
for i in 1 2 3; do PATH="$t/binu:$PATH" STUB_LOG="$t/log10" bash "$script" --clean-up "ir-ct-$run_id-" >/dev/null 2>&1; stuck="$stuck $?"; done
[ "$stuck" = " 1 1 1" ] && [[ $(ls "$own") =~ ^ir-ct-$run_id-sec-[0-9]+-0[0-9]+\.aaaaaa$ ]] && ok || no "a folder that stays: exits$stuck, $(ls "$own")"
clean "ir-ct-$run_id-"; [ "$rc" = 0 ] && empty && ok || no "a folder that stayed before: exit $rc: $out"
# Somebody else takes the folder first: nothing is left to do.
mkdir "$t/binm"; printf '#!/bin/bash\n%q "$1" %q\nexit 1\n' "$(command -v mv)" "$t/taken" > "$t/binm/mv"; chmod +x "$t/binm/mv"; cp "$t/bin4/podman" "$t/binm"; mkdir -p "$own/ir-ct-$run_id-1-2.aaaaaa"
out=$(PATH="$t/binm:$PATH" STUB_LOG="$t/log10" bash "$script" --clean-up "ir-ct-$run_id-" 2>&1); rc=$?; [ "$rc" = 0 ] && [ -d "$t/taken" ] && ok || no "a folder that somebody else took: exit $rc, want 0: $out"
for bad in ir-ct ir-ct- "ir-ct-$run_id" "ir-ct-$run_id-sec-" "ir-ct-${run_id%?}-" "ir-ct-${run_id}0-" ir-ct-20261228120000XXXX- "xir-ct-$run_id-" "ir-ct-$run_id-*" "ir-ct-$run_id-
ir-ct-"; do
  clean "$bad"; [ "$rc" = 2 ] && [ ! -s "$t/log10" ] && ok || no "clean-up with '$bad': exit $rc, want 2, and no call"
done
clean "ir-ct-$run_id-" more; [ "$rc" = 2 ] && [ ! -s "$t/log10" ] && ok || no "clean-up with a second argument: exit $rc, want 2"

echo "container-prefix tests: $pass passed, $fail failed"
[ "$fail" = 0 ]

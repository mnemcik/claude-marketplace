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
trap 'rm -rf "$t"' EXIT
mkdir -p "$t/bin" "$t/src" "$t/tmp"
printf 'x\n' > "$t/src/file"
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
  case $err in *'not a plain image name'*) ok ;; *) no "image '$bad' isn't named as the reason: $err" ;; esac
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

echo "container-prefix tests: $pass passed, $fail failed"
[ "$fail" = 0 ]

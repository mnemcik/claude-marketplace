#!/bin/bash
# may-open.sh: which local files a review may open. Everything happens in a temp folder with its own HOME.
# Run: bash plugins/independent-review/tests/test-may-open.sh
set -u
here=$(cd "$(dirname "$0")/.." && pwd)
script="$here/skills/independent-review/scripts/may-open.sh"
pass=0; fail=0
is() { if [ "$2" = "$3" ]; then pass=$((pass+1)); else fail=$((fail+1)); printf 'FAIL: %s\n  got:  %s\n  want: %s\n' "$1" "$2" "$3"; fi; }

t=$(mktemp -d "${TMPDIR:-/tmp}/ir-may-open.XXXXXX"); t=$(realpath "$t")
trap 'rm -rf "$t"' EXIT
h="$t/home"; r="$h/re po"; o="$h/other"
mkdir -p "$r/docs/sub" "$r/.git" "$o/.git" "$h/re po-2" "$t/scratch/visible"
for f in "$r/plan.md" "$r/docs/a.md" "$r/docs/sub/b.md" "$r/.git/config" "$o/x.md" "$o/.git/config" "$h/re po-2/s.md" "$h/secret" "$t/scratch/draft.md" "$t/scratch/visible/1.md"; do echo x > "$f"; done
ln -s ../a.md "$r/docs/sub/in.md"; ln -s ../../other "$r/docs/out"; ln -s sub "$r/docs/alias"; ln -s "$h/secret" "$r/linked.md"; ln -s "$o" "$h/olink"
m() { HOME="$h" bash "$script" "$@"; }

is "target and its repo" "$(m --target "$r/plan.md")" "file $r/plan.md
root $r"
is "a cited file in the repo" "$(m --target "$r/plan.md" --cited "$r/docs/a.md" | tail -1)" "file $r/docs/a.md"
is "a link that stays inside gives the real path" "$(m --target "$r/plan.md" --cited "$r/docs/sub/in.md" | tail -1)" "file $r/docs/a.md"
is "a link that leads out" "$(m --target "$r/plan.md" --cited "$r/linked.md" | tail -1)" "outside $r/linked.md"
is "below a linked folder" "$(m --target "$r/plan.md" --cited "$r/docs/out/x.md" | tail -1)" "outside $r/docs/out/x.md"
is "dots that lead out" "$(m --target "$r/plan.md" --cited "$r/../secret" | tail -1)" "outside $r/../secret"
is "a sibling with the same start" "$(m --target "$r/plan.md" --cited "$h/re po-2/s.md" | tail -1)" "outside $h/re po-2/s.md"
is "a folder, file by file, its links refused" "$(m --target "$r/plan.md" --cited "$r/docs" | tail -n +3 | sort)" "file $r/docs/a.md
file $r/docs/sub/b.md
refused $r/docs/alias: a link in a folder
refused $r/docs/out: a link in a folder
refused $r/docs/sub/in.md: a link in a folder"
is ".git is refused" "$(m --target "$r/plan.md" --cited "$r/.git/config" | tail -1)" "refused $r/.git/config: in .git"
is "a missing file" "$(m --target "$r/plan.md" --cited "$r/none.md" | tail -1)" "refused $r/none.md: doesn't resolve"
is "a relative path" "$(m --target "$r/plan.md" --cited docs/a.md | tail -1)" "refused docs/a.md: not an absolute path"

is "a named repo is a root, whatever the order" "$(m --cited "$o/x.md" --named "$o" --target "$r/plan.md")" "root $o
file $r/plan.md
root $r
file $o/x.md"
is "a named file allows only itself" "$(m --named "$h/secret" --cited "$o/x.md")" "file $h/secret
outside $o/x.md"
is "a named file that the target cites" "$(m --target "$r/plan.md" --cited "$h/secret" --named "$h/secret" | tail -1)" "file $h/secret"
is "a link in the repo to a named file" "$(m --target "$r/plan.md" --named "$h/secret" --cited "$r/linked.md" | tail -1)" "file $h/secret"
is "a saved file that is cited" "$(m --cited "$t/scratch/draft.md" --saved "$t/scratch/draft.md")" "file $t/scratch/draft.md
file $t/scratch/draft.md"
is "a file in a saved folder that is cited" "$(m --cited "$t/scratch/visible/1.md" --saved "$t/scratch/visible" | tail -1)" "file $t/scratch/visible/1.md"
is "a target without a repo that cites itself" "$(m --target "$t/scratch/draft.md" --cited "$t/scratch/draft.md" | tail -1)" "file $t/scratch/draft.md"
is "a named repo's .git stays closed" "$(m --named "$o" --cited "$o/.git/config" | tail -1)" "refused $o/.git/config: in .git"
is "a link the user gave is asked about first" "$(m --named "$h/olink" --cited "$o/x.md")" "link $h/olink -> $o
outside $o/x.md"
is "a linked target is asked about first" "$(m --target "$r/linked.md" --cited "$r/docs/a.md")" "link $r/linked.md -> $h/secret
outside $r/docs/a.md"

for d in "$h" "$t" /; do
  is "$d is never a root" "$(m --named "$d" --cited "$h/secret")" "refused $d: the home folder, or a folder above it
outside $h/secret"
done
mkdir "$h/.git"
is "a home folder that is a repo is no root" "$(m --target "$h/secret" --cited "$o/x.md")" "file $h/secret
refused $h: the home folder, or a folder above it
outside $o/x.md"
is "the nearest .git decides" "$(m --target "$r/plan.md" | tail -1)" "root $r"
rm -rf "$h/.git"
mkdir "$r/docs/broken"; echo x > "$r/docs/broken/d.md"; ln -s "$t/none" "$r/docs/broken/.git"
is "a .git that leads nowhere gives no root" "$(m --target "$r/docs/broken/d.md" --cited "$r/plan.md")" "file $r/docs/broken/d.md
refused $r/docs/broken: its .git can't be used, or it belongs to another user
outside $r/plan.md"
rm -rf "$r/docs/broken"
printf '[core]\n\tworktree = ../..\n' > "$r/.git/config"
is "the repo's own config can't move the root" "$(m --target "$r/docs/a.md" | tail -1)" "root $r"

mkdir -p "$r/docs/nested/.git" "$r/docs/nested/.GIT"; echo x > "$r/docs/nested/.git/config"; echo x > "$r/docs/nested/.GIT/other"
is "a nested repo's .git isn't listed" "$(m --target "$r/plan.md" --cited "$r/docs" | grep -ci '/\.git')" 0
is "another spelling of .git" "$(m --target "$r/plan.md" --cited "$r/docs/nested/.GIT/other" | tail -1 | grep -c '^refused .*: in .git$')" 1
rm -rf "$r/docs/nested"
is "a cited root that can be searched" "$(m --named "$o" --cited "$o")" "root $o
root $o"
is "a folder as target" "$(m --target "$r/docs")" "refused $r/docs: not a regular file"
is "a file as --root" "$(m --root "$h/secret")" "refused $h/secret: not a folder"
for p in "$o/" "$o//" "$o/." "$o/./" "$h//other" "$h/./other" "$h/.//./other/."; do is "slashes and dots are no link: $p" "$(m --named "$p")" "root $o"; done
is "two dots are asked about" "$(m --named "$r/../other")" "link $r/../other -> $o"
mkfifo "$r/pipe"; is "a special file" "$(m --target "$r/plan.md" --cited "$r/pipe" | tail -1)" "refused $r/pipe: not a regular file or a folder"; rm "$r/pipe"
mkdir -p "$r/docs/priv"; echo x > "$r/docs/priv/p.md"; chmod 000 "$r/docs/priv"
if [ ! -r "$r/docs/priv" ]; then
  is "a root with a folder that can't be read" "$(m --named "$r")" "files-only $r"
  is "a cited folder with one that can't be read" "$(m --named "$r" --cited "$r/docs" | tail -1)" "refused $r/docs: a folder in it can't be read"
fi
chmod 700 "$r/docs/priv"; rm -rf "$r/docs/priv"
mkdir "$h/x:12:y"; is "a root's own name counts" "$(m --named "$h/x:12:y")" "files-only $h/x:12:y"
mkdir "$h/x:12:y/in"; is "and so does a name above it" "$(m --named "$h/x:12:y/in")" "files-only $h/x:12:y/in"; rm -rf "$h/x:12:y"
echo x > "$o/a\`b.md"
is "a backtick in a name: files only" "$(m --named "$o")" "files-only $o"
is "a backtick in a name: refused" "$(m --named "$o" --cited "$o/a\`b.md" | tail -1 | grep -c '^refused ')" 1
rm "$o/a\`b.md"
# macOS: its system link /tmp doesn't count, and the data volume's second path to the home folder does.
if [ "$(realpath /tmp)" = /private/tmp ]; then
  q=$(mktemp -d /tmp/ir-may-open-q.XXXXXX); is "macOS's /tmp" "$(m --named "$q")" "root /private$q"; rmdir "$q"
  for d in /System /System/Volumes /System/Volumes/Data; do is "$d is never a root" "$(m --named "$d")" "refused $d: the home folder, or a folder above it"; done
fi

mkdir -p "$h/ws/p"; echo x > "$h/ws/p/d.md"
is "no repo and no workspace: no root" "$(m --target "$h/ws/p/d.md" --cited "$h/secret")" "file $h/ws/p/d.md
outside $h/secret"
echo '{}' > "$h/ws/.cg.json"
is "a workspace without git" "$(m --target "$h/ws/p/d.md" | tail -1)" "root $h/ws"
mkdir "$h/ws/.git"; echo '{}' > "$h/ws/p/.cg.json"
is ".git comes before .cg.json" "$(m --target "$h/ws/p/d.md" | tail -1)" "root $h/ws"

is "saved files need no root" "$(m --root "$r" --saved "$t/scratch/draft.md" --saved "$t/scratch/visible")" "root $r
file $t/scratch/draft.md
file $t/scratch/visible/1.md"

ln -s "$h/secret" "$t/scratch/visible/l.md"; ln -s "$o" "$t/scratch/dir"
is "a saved link is asked about" "$(m --saved "$t/scratch/visible/l.md")" "link $t/scratch/visible/l.md -> $h/secret"
is "a saved path below a link too" "$(m --saved "$t/scratch/dir/x.md")" "link $t/scratch/dir/x.md -> $o/x.md"
is "a link in a saved folder" "$(m --saved "$t/scratch/visible" | sort)" "file $t/scratch/visible/1.md
refused $t/scratch/visible/l.md: a link in a folder"
is "the home folder can't be saved" "$(m --saved "$h")" "refused $h: the home folder, or a folder above it"

# Names that a search result can't carry: the root can't be searched, its files can still be named one by one.
nl=$'\n'
mkdir "$o/a${nl}b"; echo x > "$o/a${nl}b/f.md"
is "a line break in a name" "$(m --named "$o" --cited "$o/x.md")" "files-only $o
file $o/x.md"
got=$(m --named "$o" --cited "$o/a${nl}b")
is "a path with a line break is refused on one line" "$(printf '%s\n' "$got" | wc -l | tr -d ' ') $(printf '%s\n' "$got" | grep -c '^refused .*control character')" "2 1"
got=$(m --named "$o" --cited "$o")
is "a cited root prints its line again" "$got" "files-only $o
files-only $o"
rm -rf "$o/a${nl}b"; echo x > "$o/x.md:12:y"
is "a name that looks like a search result" "$(m --named "$o")" "files-only $o"
rm "$o/x.md:12:y"; mkdir "$o/.git/a${nl}b"
is "names in .git don't matter" "$(m --named "$o")" "root $o"
# A target whose name ends in a line break must not become the entry without it.
echo x > "$r/plan.md$nl"
is "a line break at the end of the target" "$(m --target "$r/plan.md$nl" | grep -c '^refused ')" 1
got=$(m --saved "$t/scratch/visible"; echo x > "$t/scratch/visible/a${nl}b"; m --saved "$t/scratch/visible" | grep -c '^refused .*control character')
is "a saved file with a line break" "$(printf '%s\n' "$got" | tail -1)" 1
is "nothing else for that target" "$(m --target "$r/plan.md$nl" | grep -c '^file \|^root ')" 0
ln -s "plan.md$nl" "$r/tail.md"
is "a link to such a name" "$(m --named "$r" --cited "$r/tail.md" | grep -c '^file ')" 0

for bad in "" "--cited" "--what $h" "--cited $h --root"; do
  # shellcheck disable=SC2086
  m $bad >/dev/null 2>&1; is "usage: '$bad'" "$?" 2
done
HOME='' bash "$script" --named "$o" >/dev/null 2>&1; is "no home folder" "$?" 3

echo "may-open tests: $pass passed, $fail failed"
[ "$fail" = 0 ]

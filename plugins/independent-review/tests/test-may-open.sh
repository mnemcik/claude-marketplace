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
is "a folder, file by file, without its links" "$(m --target "$r/plan.md" --cited "$r/docs" | tail -n +3 | sort)" "file $r/docs/a.md
file $r/docs/sub/b.md"
is ".git is refused" "$(m --target "$r/plan.md" --cited "$r/.git/config" | tail -1)" "refused $r/.git/config: in .git"
is "a missing file" "$(m --target "$r/plan.md" --cited "$r/none.md" | tail -1)" "refused $r/none.md: doesn't resolve"
is "a relative path" "$(m --target "$r/plan.md" --cited docs/a.md | tail -1)" "refused docs/a.md: not an absolute path"

is "a named repo is a root, whatever the order" "$(m --cited "$o/x.md" --named "$o" --target "$r/plan.md")" "root $o
file $r/plan.md
root $r
file $o/x.md"
is "a named file allows only itself" "$(m --named "$h/secret" --cited "$o/x.md")" "file $h/secret
outside $o/x.md"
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
printf '[core]\n\tworktree = ../..\n' > "$r/.git/config"
is "the repo's own config can't move the root" "$(m --target "$r/docs/a.md" | tail -1)" "root $r"

mkdir -p "$h/ws/p"; echo x > "$h/ws/p/d.md"
is "no repo and no workspace: no root" "$(m --target "$h/ws/p/d.md" --cited "$h/secret")" "file $h/ws/p/d.md
outside $h/secret"
echo '{}' > "$h/ws/.cg.json"
is "a workspace without git" "$(m --target "$h/ws/p/d.md" | tail -1)" "root $h/ws"

is "saved files need no root" "$(m --root "$r" --saved "$t/scratch/draft.md" --saved "$t/scratch/visible")" "root $r
file $t/scratch/draft.md
file $t/scratch/visible/1.md"

# Names that a search result can't carry: the root can't be searched, its files can still be named one by one.
nl=$'\n'
mkdir "$o/a${nl}b"; echo x > "$o/a${nl}b/f.md"
is "a line break in a name" "$(m --named "$o" --cited "$o/x.md")" "files-only $o
file $o/x.md"
got=$(m --named "$o" --cited "$o/a${nl}b")
is "a path with a line break is refused on one line" "$(printf '%s\n' "$got" | wc -l | tr -d ' ') $(printf '%s\n' "$got" | grep -c '^refused .*control character')" "2 1"
got=$(m --named "$o" --cited "$o")
is "a root itself isn't a source" "$(printf '%s\n' "$got" | tail -1)" "outside $o"
rm -rf "$o/a${nl}b"; echo x > "$o/x.md:12:y"
is "a name that looks like a search result" "$(m --named "$o")" "files-only $o"
rm "$o/x.md:12:y"; mkdir "$o/.git/a${nl}b"
is "names in .git don't matter" "$(m --named "$o")" "root $o"
# A target whose name ends in a line break must not become the entry without it.
echo x > "$r/plan.md$nl"
is "a line break at the end of the target" "$(m --target "$r/plan.md$nl" | grep -c '^refused ')" 1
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

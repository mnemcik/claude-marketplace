#!/bin/bash
# may-open.sh: which local files a review may open. Not covered: files of another user, which a test can't create. Everything happens in a temp folder with its own HOME.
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

is "target and its repo" "$(m --target "$r/plan.md")" "root $r
file $r/plan.md"
is "a cited file in the repo" "$(m --target "$r/plan.md" --cited "$r/docs/a.md" | tail -1)" "file $r/docs/a.md"
is "a link that stays inside gives the real path" "$(m --target "$r/plan.md" --cited "$r/docs/sub/in.md" | tail -1)" "file $r/docs/a.md"
is "a link that leads out" "$(m --target "$r/plan.md" --cited "$r/linked.md" | tail -1)" "outside $r/linked.md"
is "below a linked folder" "$(m --target "$r/plan.md" --cited "$r/docs/out/x.md" | tail -1)" "outside $r/docs/out/x.md"
is "dots that lead out" "$(m --target "$r/plan.md" --cited "$r/../secret" | tail -1)" "outside $r/../secret"
is "a sibling with the same start" "$(m --target "$r/plan.md" --cited "$h/re po-2/s.md" | tail -1)" "outside $h/re po-2/s.md"
is "a folder, file by file, and a link that leads out is refused" "$(m --target "$r/plan.md" --cited "$r/docs" | tail -n +3 | sort)" "file $r/docs/a.md
file $r/docs/sub/b.md
refused $r/docs/out: a link, and its target isn't listed"
is ".git is refused" "$(m --target "$r/plan.md" --cited "$r/.git/config" | tail -1)" "refused $r/.git/config: in .git"
is "a missing file" "$(m --target "$r/plan.md" --cited "$r/none.md" | tail -1)" "refused $r/none.md: doesn't resolve"
is "a relative path" "$(m --target "$r/plan.md" --cited docs/a.md | tail -1)" "refused docs/a.md: not an absolute path"

is "a named repo is a root, whatever the order" "$(m --cited "$o/x.md" --target "$r/plan.md" --named "$o")" "root $o
root $r
file $r/plan.md
file $o/x.md"
is "a named file allows only itself" "$(m --named "$h/secret" --cited "$o/x.md")" "file $h/secret
outside $o/x.md"
is "a named file that the target cites" "$(m --target "$r/plan.md" --cited "$h/secret" --named "$h/secret")" "root $r
file $h/secret
file $r/plan.md"
is "a link in the repo to a named file" "$(m --target "$r/plan.md" --named "$h/secret" --cited "$r/linked.md")" "root $r
file $h/secret
file $r/plan.md"
is "a saved file that is cited" "$(m --cited "$t/scratch/draft.md" --saved "$t/scratch/draft.md")" "file $t/scratch/draft.md"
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
is "the nearest .git decides" "$(m --target "$r/plan.md" | head -1)" "root $r"
mkdir -p "$h/near/p"; echo x > "$h/near/p/d.md"; echo '{}' > "$h/near/.cg.json"
is "a .git in the home folder doesn't hide a nearer workspace" "$(m --target "$h/near/p/d.md")" "root $h/near
file $h/near/p/d.md"
rm -rf "$h/near" "$h/.git"
mkdir "$r/docs/broken"; echo x > "$r/docs/broken/d.md"; ln -s "$t/none" "$r/docs/broken/.git"
is "a .git that leads nowhere gives no root" "$(m --target "$r/docs/broken/d.md" --cited "$r/plan.md")" "file $r/docs/broken/d.md
refused $r/docs/broken: its .git can't be used, or it belongs to another user
outside $r/plan.md"
is "unless the user named the folder" "$(m --target "$r/docs/broken/d.md" --named "$r/docs/broken")" "root $r/docs/broken
file $r/docs/broken/d.md"
is "or one above it" "$(m --target "$r/docs/broken/d.md" --named "$r")" "root $r
file $r/docs/broken/d.md"
rm -rf "$r/docs/broken"
printf '[core]\n\tworktree = ../..\n' > "$r/.git/config"
is "the repo's own config can't move the root" "$(m --target "$r/docs/a.md" | head -1)" "root $r"

mkdir -p "$r/docs/nested/.git" "$r/docs/nested/.GIT"; echo x > "$r/docs/nested/.git/config"; echo x > "$r/docs/nested/.GIT/other"
is "a nested repo's .git isn't listed" "$(m --target "$r/plan.md" --cited "$r/docs" | grep -ci '/\.git')" 0
is "another spelling of .git" "$(m --target "$r/plan.md" --cited "$r/docs/nested/.GIT/other" | tail -1 | grep -c '^refused .*: in .git$')" 1
rm -rf "$r/docs/nested"
is "a cited root that can be searched" "$(m --named "$o" --cited "$o")" "root $o"
is "a folder as target that the user named" "$(m --target "$r/docs/" --named "$r/docs")" "root $r/docs"
is "a file as --root that the user named" "$(m --root "$h/secret" --named "$h/secret")" "file $h/secret"
is "a folder as target" "$(m --target "$r/docs")" "refused $r/docs: not a regular file"
is "a file as --root" "$(m --root "$h//secret")" "refused $h/secret: not a folder"
for p in "$o/" "$o//" "$o/." "$o/./" "$h//other" "$h/./other" "$h/.//./other/."; do is "slashes and dots are no link: $p" "$(m --named "$p")" "root $o"; done
is "two dots are asked about" "$(m --named "$r/../other")" "link $r/../other -> $o"
mkfifo "$r/pipe"; is "a special file" "$(m --target "$r/plan.md" --cited "$r/pipe" | tail -1)" "refused $r/pipe: not a regular file or a folder"; rm "$r/pipe"
mkdir -p "$r/docs/priv"; echo x > "$r/docs/priv/p.md"; chmod 000 "$r/docs/priv"
if [ ! -r "$r/docs/priv" ]; then
  is "a root with a folder that can't be read" "$(m --named "$r")" "files-only $r"
  is "a cited folder with one that can't be read" "$(m --named "$r" --cited "$r/docs" | grep docs/priv)" "refused $r/docs/priv: a folder that can't be read"
  is "a named folder that is saved too" "$(m --named "$r/docs" --saved "$r/docs" | grep -c "^refused $r/docs:")" 0
fi
chmod 700 "$r/docs/priv"
# Readable but not searchable: the entries have names, and nothing else can be said about them.
ln -s "$h/secret" "$r/docs/priv/l"; chmod 400 "$r/docs/priv"
if [ ! -x "$r/docs/priv" ]; then
  is "a folder that can't be searched" "$(m --saved "$r/docs" | grep docs/priv | grep -vc '^refused ') $(m --saved "$r/docs" | grep -c "^refused $r/docs/priv: ")" "0 1"
fi
chmod 100 "$r/docs/priv"
if [ ! -r "$r/docs/priv" ]; then is "a folder that can't be listed" "$(m --saved "$r/docs" | grep -c "^refused $r/docs/priv: ")" 1; fi
chmod 700 "$r/docs/priv"; rm -rf "$r/docs/priv"
mkdir "$t/bin"; printf '#!/bin/sh\n%s "$@"; exit 1\n' "$(command -v find)" > "$t/bin/find"; chmod +x "$t/bin/find"
is "a listing that fails" "$(PATH="$t/bin:$PATH" m --saved "$t/scratch/visible")" "file $t/scratch/visible/1.md
refused $t/scratch/visible/*: can't be listed in full"
is "a file given twice" "$(m --named "$h/secret" --target "$h/secret")" "file $h/secret"
is "a path left out twice" "$(m --saved "$r/docs" --cited "$r/docs/out" | grep -c "$r/docs/out")" 1
mkdir "$h/x:12:y"; is "a root's own name counts" "$(m --named "$h/x:12:y")" "files-only $h/x:12:y"
mkdir "$h/x:12:y/in"; is "and so does a name above it" "$(m --named "$h/x:12:y/in")" "files-only $h/x:12:y/in"; rm -rf "$h/x:12:y"
echo x > "$o/a\`b.md"
is "a backtick in a name: files only" "$(m --named "$o")" "files-only $o"
is "a backtick in a name: refused" "$(m --named "$o" --cited "$o/a\`b.md" | tail -1 | grep -c '^refused ')" 1
is "a refused name is escaped" "$(m --cited "$o/none\`\\${nl:-$'\n'}é b.md")" "refused $(printf %s "$o/none" | sed 's/[^a-zA-Z0-9._/ :@%+=,~-]/?/g')\\140\\134\\012\\303\\251 b.md: a character in the name that can't be shown safely"
touch "$o/c\\140d"
is "no path looks like another's escaped form" "$(m --cited "$o/c\\140d" --cited "$o/c\`d" --named "$o" | grep -c '^refused .*/c\\1')" 2; rm "$o/c\\140d"
is "a named link to a file in a root that can be searched" "$(m --target "$r/plan.md" --named "$r/docs/sub/in.md")" "root $r
file $r/plan.md
file $r/docs/a.md"
is "a named link to a file that is named too" "$(m --named "$r/linked.md" --named "$h/secret")" "file $h/secret"
is "no backtick is ever printed" "$(m --target "$o/a\`b.md" --named "$o/a\`b.md" --saved "$o" --cited "$o/no\`ne" --cited "$o" | grep -c '`')" 0
mkdir "$h/a -> b"; echo x > "$h/a -> b/f"; ln -s "$h/a -> b" "$h/arrow"
is "a link with an arrow in a name" "$(m --named "$h/arrow")" "refused $h/arrow: a link, and an arrow in a name"
is "an arrow without a link" "$(m --named "$h/a -> b/f")" "file $h/a -> b/f"; rm -rf "$h/a -> b" "$h/arrow"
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
is "a workspace without git" "$(m --target "$h/ws/p/d.md" | head -1)" "root $h/ws"
mkdir "$h/ws/.git"; echo '{}' > "$h/ws/p/.cg.json"
is ".git comes before .cg.json" "$(m --target "$h/ws/p/d.md" | head -1)" "root $h/ws"

is "saved files need no root" "$(m --root "$r" --saved "$t/scratch/draft.md" --saved "$t/scratch/visible")" "root $r
file $t/scratch/draft.md
file $t/scratch/visible/1.md"

ln -s "$h/secret" "$t/scratch/visible/l.md"; ln -s "$o" "$t/scratch/dir"
is "a saved link is asked about" "$(m --saved "$t/scratch/visible/l.md")" "link $t/scratch/visible/l.md -> $h/secret"
is "a saved path below a link too" "$(m --saved "$t/scratch/dir/x.md")" "link $t/scratch/dir/x.md -> $o/x.md"
is "a link in a saved folder" "$(m --saved "$t/scratch/visible" | sort)" "file $t/scratch/visible/1.md
refused $t/scratch/visible/l.md: a link, and its target isn't listed"
is "a saved folder that is cited" "$(m --cited "$t/scratch/visible" --saved "$t/scratch/visible" | grep -c "^file $t/scratch/visible/1.md$")" 1
is "a named repo that is also the target's" "$(m --target "$r/plan.md" --named "$r")" "root $r
file $r/plan.md"
is "the home folder can't be saved" "$(m --saved "$h")" "refused $h: the home folder, or a folder above it"

# Links in a folder: silent only when the target is allowed, or can be searched, by its own path.
k="$h/links"; mkdir -p "$k/.git" "$k/d/sub" "$k/n"; for f in "$k/p.md" "$k/n/x.md" "$k/d/b.md" "$k/.git/config"; do echo x > "$f"; done
ln -s ../n/x.md "$k/d/1"; ln -s ../n "$k/d/2"; ln -s b.md "$k/d/3"; ln -s sub "$k/d/4"; ln -s ../.git/config "$k/d/5"; ln -s ../../secret "$k/d/6"; ln -s none "$k/d/7"; ln -s .. "$k/d/8"; mkfifo "$k/fifo"; ln -s ../fifo "$k/d/9"
refused() { m "$@" | sed -n "s|^refused $k/d/\([0-9]\): a link, and its target isn't listed$|\1|p" | sort | tr -d '\n'; }
is "links in a root that can be searched" "$(refused --target "$k/p.md" --cited "$k/d")" 5679
is "a link to a named file" "$(refused --target "$k/p.md" --cited "$k/d" --named "$h/secret")" 579
is "links in a saved folder" "$(refused --saved "$k/d")" 1256789
is "a link to a file in the root names the file" "$(m --target "$k/p.md" --cited "$k/d" | grep -c "^file $k/n/x.md$")" 1
echo x > "$k/n:1:z"
is "links in a root that is files-only" "$(refused --target "$k/p.md" --cited "$k/d")" 1256789
is "a link whose target is cited too" "$(refused --target "$k/p.md" --cited "$k/d" --cited "$k/n")" 56789

# Names that a search result can't carry: the root can't be searched, its files can still be named one by one.
nl=$'\n'
mkdir "$o/a${nl}b"; echo x > "$o/a${nl}b/f.md"
is "a line break in a name" "$(m --named "$o" --cited "$o/x.md")" "files-only $o
file $o/x.md"
got=$(m --named "$o" --cited "$o/a${nl}b")
is "a path with a line break is refused on one line" "$(printf '%s\n' "$got" | wc -l | tr -d ' ') $(printf '%s\n' "$got" | grep -c '^refused .*shown safely')" "2 1"
got=$(m --named "$o" --cited "$o")
is "a cited root stays files-only" "$got" "files-only $o"
rm -rf "$o/a${nl}b"; echo x > "$o/x.md:12:y"
is "a name that looks like a search result" "$(m --named "$o")" "files-only $o"
rm "$o/x.md:12:y"; mkdir "$o/.git/a${nl}b"
is "names in .git don't matter" "$(m --named "$o")" "root $o"
rm -rf "$o/.git/a${nl}b"
# The scan skips only what the reviewer's search skips. (A disk that ignores case has no second spelling.)
mkdir "$o/docs"; mkdir "$o/docs/.GIT"; is "a folder .GIT with good names" "$(m --named "$o")" "root $o"
echo x > "$o/docs/.GIT/a${nl}b"; is "a folder .GIT with a line break in a name" "$(m --named "$o")" "files-only $o"
is "its files stay closed" "$(m --named "$o" --cited "$o/docs" | grep -c '^file ')" 0; rm -rf "$o/docs"
for u in '\302\205' '\330\234' '\342\200\216' '\342\200\250' '\342\200\251' '\342\200\256' '\342\201\246' '\342\201\251'; do
  c=$(printf "$u"); echo x > "$o/a${c}b"
  is "U+… $u in a name" "$(m --named "$o" --cited "$o/a${c}b" | cut -d' ' -f1 | tr '\n' ' ')" "files-only refused "
  is "U+… $u isn't printed" "$(m --cited "$o/a${c}b" --cited "$o/none${c}b" | grep -cF "$c")" 0
  rm "$o/a${c}b"
done
for c in 'ľščťžýáíé' '—' '中文' '€' '🙂' 'à'; do echo x > "$o/$c"; is "an ordinary name: $c" "$(m --named "$o" --cited "$o/$c")" "root $o
file $o/$c"; rm "$o/$c"; done
echo x > "$o/x.md:12"; is "a name that ends like a line number" "$(m --named "$o")" "files-only $o"; rm "$o/x.md:12"
# A target whose name ends in a line break must not become the entry without it.
echo x > "$r/plan.md$nl"
is "a line break at the end of the target" "$(m --target "$r/plan.md$nl" | grep -c '^refused ')" 1
got=$(m --saved "$t/scratch/visible"; echo x > "$t/scratch/visible/a${nl}b"; m --saved "$t/scratch/visible" | grep -c '^refused .*shown safely')
is "a saved file with a line break" "$(printf '%s\n' "$got" | tail -1)" 1
is "nothing else for that target" "$(m --target "$r/plan.md$nl" | grep -c '^file \|^root ')" 0
ln -s "plan.md$nl" "$r/tail.md"
is "a link to such a name" "$(m --named "$r" --cited "$r/tail.md" | grep -c '^file ')" 0

# Whatever is combined, no path is both allowed (root, files-only, file) and left out (outside, refused).
mkdir "$r/docs/priv"; chmod 000 "$r/docs/priv"
mkdir "$h/broken"; echo x > "$h/broken/d.md"; ln -s "$t/none" "$h/broken/.git"
paths=("$r" "$r/docs" "$r/plan.md" "$r/linked.md" "$o" "$o/x.md" "$h/secret" "$t/scratch/visible" "$h/broken" "$r/docs/priv" "$k")
cited=(); for b in "${paths[@]}"; do cited+=(--cited "$b"); done
combine() { # combine <target> <option> <path>: prints the paths that are in both groups
  local both
  both=$(m --target "$1" "$2" "$3" "${cited[@]}" | awk '{any=1} /^(root|files-only|file) /{sub(/^[^ ]+ /,""); yes[$0]} /^outside /{sub(/^[^ ]+ /,""); no[$0]} /^refused /{sub(/^[^ ]+ /,""); sub(/: [^:]*$/,""); no[$0]} END{if(!any) print "no result"; for(p in no) if(p in yes) print p}')
  [ -z "$both" ] || echo "[$1 $2 $3: $both]"
}
mkdir "$t/out"; n=0
for tg in "$r/plan.md" "$h/broken/d.md" "$r/docs"; do for kind in --named --saved --root; do
  for a in "${paths[@]}"; do n=$((n+1)); { combine "$tg" "$kind" "$a"; echo done; } > "$t/out/$n" & done; wait
done; done
is "every combination ran" "$(cat "$t/out/"* | grep -c '^done$')" 99
clash=$(cat "$t/out/"* | grep -v '^done$')
is "no path is both allowed and left out" "$clash" ""
chmod 700 "$r/docs/priv"

for bad in "" "--cited" "--what $h" "--cited $h --root"; do
  # shellcheck disable=SC2086
  m $bad >/dev/null 2>&1; is "usage: '$bad'" "$?" 2
done
HOME='' bash "$script" --named "$o" >/dev/null 2>&1; is "no home folder" "$?" 3

echo "may-open tests: $pass passed, $fail failed"
[ "$fail" = 0 ]

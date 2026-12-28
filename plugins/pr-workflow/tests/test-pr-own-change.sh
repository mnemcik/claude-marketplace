#!/bin/bash
# Tests for bin/pr-own-change, on git histories in a temp folder.
here=$(cd "$(dirname "$0")/.." && pwd); t=$(mktemp -d); trap 'rm -rf "$t"' EXIT; pass=0 fail=0; r=$t/r
g() { git -C "$r" -c user.name=t -c user.email=t@example.com -c commit.gpgsign=false -c protocol.file.allow=always "$@" >/dev/null 2>&1; }
at() { git -C "$r" rev-parse HEAD; }
put() { cat > "$r/$1"; g add -A; g commit -m c; }
is() { # want-output want-exit old new what
  local o c; o=$("$here/bin/pr-own-change" "$r" main "$3" "$4" 2>/dev/null); c=$?
  if [ "$o" = "$1" ] && [ $c = "$2" ]; then pass=$((pass+1)); else fail=$((fail+1)); echo "FAIL: $5: exit $c, '$o', want exit $2, '$1'"; fi; }
f() { printf 'changed'; for x in "$@"; do printf '\nfile: %s' "$x"; done; }
none=0123456789012345678901234567890123456789; no2=1123456789012345678901234567890123456789
git init -q "$r"; g checkout -b main; seq 40 | put a; echo x | put log; for i in 1 2 3; do printf 'a\nb\nc\nd\ne\nf\n'; done | put m
g checkout -b pr; { seq 40; echo x; } | put a; printf 'a\0b' | put bin; one=$(at)
g checkout main; { echo 0; seq 40; } | put a; echo y | put other; g checkout pr; g merge main; two=$(at)
is same 0 "$one" "$two" "a plain update"; is same 0 "$two" "$two" "the same head"
printf 'a\0c' | put bin; is "$(f bin)" 0 "$two" "$(at)" "a changed binary file"; is "$(f bin)" 0 "$one" "$(at)" "an update and a change: only the change"
g checkout -B b1 "$two"; { echo 0; seq 40; echo 'x '; } | put a; is "$(f a)" 0 "$two" "$(at)" "a changed space"
g checkout -B b2 "$two"; g mv other new; g commit -m r; is "$(f new other)" 0 "$two" "$(at)" "a rename has both paths"
g checkout -B b3 "$two"; chmod +x "$r/a"; g commit -am mode; is "$(f a)" 0 "$two" "$(at)" "a changed mode"
g checkout -B b4 "$two"; echo 1 | put same; is "$(f same)" 0 "$two" "$(at)" "a file named like a verdict"
g checkout -B b5 "$two"; echo 1 | put 'žluť b.sh'; is "$(f 'žluť b.sh')" 0 "$two" "$(at)" "a name that isn't ASCII"
# A name that isn't valid UTF-8, put in through the index, because macOS refuses such a file: it and all after it are listed.
g checkout -B b9 "$two"; bl=$(git -C "$r" rev-parse HEAD:a); bad=$(printf 'b\377.txt'); for n in "$bad" evil.sh; do g update-index --add --cacheinfo "100644,$bl,$n"; done; g commit -m bad; b9=$(at); g checkout -f main
for l in C en_US.UTF-8 C.UTF-8; do o=$(LC_ALL=$l "$here/bin/pr-own-change" "$r" main "$two" "$b9" 2>/dev/null | LC_ALL=C tr '\377' '?'); [ "$o" = "$(f 'b?.txt' evil.sh)" ] && pass=$((pass+1)) || { fail=$((fail+1)); echo "FAIL: a name that isn't UTF-8, $l: '$o'"; }; done
# Settings that change what git diff prints.
g checkout "$two"; mkdir "$r/d"; echo 1 | put d/s; echo 1 | put top; o=$(at); g config diff.relative true; g config color.ui always; g config diff.external false; rr=$r; r=$r/d; is "$(f d/s top)" 0 "$two" "$o" "a subfolder and diff.relative"; r=$rr; is same 0 "$one" "$two" "color.ui=always"
for k in diff.relative color.ui diff.external; do g config --unset $k; done
nl=$(printf 'x\nsame'); g checkout -B b6 "$two"; echo 1 | put "$nl"; is "$(f '"x\nsame"')" 0 "$two" "$(at)" "a name with a line break stays on its line"
g checkout -B b7 "$two"; g checkout "$one" -- a; g commit -m revert; is "$(f a)" 0 "$one" "$(at)" "a merge that drops the default branch's change"
g checkout -B b8 "$two"; g commit --allow-empty -m e; is same 0 "$two" "$(at)" "an empty commit"
# Lines moved to a place with the same surroundings: git patch-id alone calls that unchanged.
g checkout -B c1 main; awk 'NR==9{print "new"} 1' "$r/m" > "$t/x"; put m < "$t/x"; o=$(at); g checkout main -- m; awk 'NR==15{print "new"} 1' "$r/m" > "$t/x"; put m < "$t/x"; is "$(f m)" 0 "$o" "$(at)" "moved lines"
# The default branch changes a line next to the pull request's.
g checkout -B near main; { echo 0; seq 19; echo mine; seq 21 40; } | put a; o=$(at); g checkout main; { echo 0; seq 16; echo near; seq 18 40; } | put a; g checkout near; g merge main; is "update only" 0 "$o" "$(at)" "the default branch changed a line nearby"
# A conflict, resolved by hand: no clean merge to compare with.
g checkout -B conf main; echo mine | put log; o=$(at); g checkout main; echo theirs | put log; g checkout conf; g merge main; printf 'mine\ntheirs\n' | put log; is "can't compare" 2 "$o" "$(at)" "a resolved conflict"
# A submodule moved, and the repo asks to ignore that.
g checkout -B sub main; printf '[submodule "s"]\n\tpath = s\n\turl = ./s\n\tignore = all\n' | put .gitmodules; g update-index --add --cacheinfo "160000,$one,s"; g commit -m s1; o=$(at); g update-index --cacheinfo "160000,$two,s"; g commit -m s2; is "$(f s)" 0 "$o" "$(at)" "a moved submodule"
g checkout -f main; is "can't compare" 2 "$none" "$two" "a missing old head"; is "can't compare" 2 "$two" "$none" "a missing new head"; is "can't compare" 2 "$none" "$no2" "two missing heads"; is "can't compare" 2 "$none" "$none" "one missing head twice"
is "" 1 HEAD "$two" "a name instead of a SHA"; is "" 1 --all "$two" "an option instead of a SHA"
# git without merge-tree --write-tree (older than 2.38): never a verdict.
mkdir "$t/bin"; rg=$(command -v git); printf '#!/bin/bash\nfor a in "$@"; do [ "$a" = merge-tree ] && exit 129; done\nexec "%s" "$@"\n' "$rg" > "$t/bin/git"; chmod +x "$t/bin/git"
PATH="$t/bin:$PATH" is "can't compare" 2 "$one" "$two" "an old git"
echo "pr-own-change tests: $pass passed, $fail failed"
[ "$fail" = 0 ]

#!/bin/bash
# Offline tests for bin/pr-gate. Run: bash plugins/pr-workflow/tests/test-pr-gate.sh
set -u
export LC_ALL=C
here=$(cd "$(dirname "$0")/.." && pwd)
pg="$here/bin/pr-gate"
tmp=$(mktemp -d)
trap 'rm -rf "$tmp"' EXIT
mkdir -p "$tmp/bin"

# Stubs. Both log their arguments to $FIX/args and the call as "<who> METHOD path" to $FIX/calls, and read the answer
# from $FIX/<who>-<METHOD>-<path with /?=& as _>: line 1 the HTTP code (or `fail N`: no answer, exit N), then the
# body. curl's standard input (the authorization header) goes to $FIX/auth. No fixture: curl answers 404, gh fails.
# A file $FIX/<fixture>.kill makes the stub signal pr-gate and itself first, as Ctrl-C would, with the signal it holds.
cat > "$tmp/bin/answer" <<'EOS'
f="$FIX/$who-$method-$(printf '%s' "$path" | tr '/?=&' '____')"
echo "$who $method $path" >> "$FIX/calls"
[ -f "$f.kill" ] && { kill -"$(cat "$f.kill")" "$(cat "$FIX/pid")"; kill -"$(cat "$f.kill")" $$; sleep 0.3; }
code=404 body='{"message":"Not Found"}'
[ -f "$f" ] && { code=$(head -n 1 "$f"); body=$(tail -n +2 "$f"); }
EOS
cat > "$tmp/bin/curl" <<'EOS'
#!/bin/bash
printf 'curl %s\n' "$*" >> "$FIX/args"
env >> "$FIX/env-curl"
who=curl method=GET url="" data=""
[ "$1" = -q ] || echo "curlrc not disabled" >> "$FIX/bad"
while [ $# -gt 0 ]; do
  case "$1" in
    -X) method=$2; shift 2 ;;
    --data) data=$2; shift 2 ;;
    -H) [ "$2" = @- ] && cat >> "$FIX/auth"; shift 2 ;;
    -w|--proto|--connect-timeout|--max-time) shift 2 ;;
    -L|--location) echo "follows redirects" >> "$FIX/bad"; shift ;;
    -*) shift ;;
    *) url=$1; shift ;;
  esac
done
case "$url" in https://api.github.com/*) ;; *) echo "wrong host $url" >> "$FIX/bad" ;; esac
path=${url#https://api.github.com/}
[ -n "$data" ] && printf '%s\n' "$data" >> "$FIX/data"
. "$(dirname "$0")/answer"
case "$code" in fail*) printf '\n000'; exit "${code#fail }" ;; esac
printf '%s\n%s' "$body" "$code"
EOS
cat > "$tmp/bin/gh" <<'EOS'
#!/bin/bash
printf 'gh %s\n' "$*" >> "$FIX/args"
env >> "$FIX/env-gh"
[ "$1" = api ] || exit 1; shift
who=gh method=GET path="" inc=0 input=0
while [ $# -gt 0 ]; do
  case "$1" in
    --method) method=$2; shift 2 ;;
    --hostname) [ "$2" = github.com ] || echo "wrong host $2" >> "$FIX/bad"; shift 2 ;;
    --input) input=1; shift 2 ;;
    -i) inc=1; shift ;;
    --paginate) shift ;;
    *) path=$1; shift ;;
  esac
done
[ "$input" = 1 ] && cat >> "$FIX/data"
. "$(dirname "$0")/answer"
case "$code" in fail*) echo "gh: no network" >&2; exit "${code#fail }" ;; esac
[ "$inc" = 1 ] && printf 'HTTP/2.0 %s X\r\nContent-Type: application/json\r\n\r\n' "$code"
printf '%s\n' "$body"
[ "$code" -lt 300 ]
EOS
# cut and jq: the real ones, except that cut signals pr-gate once the status is posted when $FIX/late.kill exists, and
# jq fails on the token request when $FIX/jq.fail exists.
realcut=$(command -v cut) realjq=$(command -v jq)
cat > "$tmp/bin/cut" <<EOS
#!/bin/bash
env >> "\$FIX/env-cut"; printf 'cut %s\n' "\$*" >> "\$FIX/args"
[ -f "\$FIX/late.kill" ] && grep -q 'POST repos/' "\$FIX/calls" && { kill -"\$(cat "\$FIX/late.kill")" "\$(cat "\$FIX/pid")"; rm "\$FIX/late.kill"; sleep 0.3; }
exec "$realcut" "\$@"
EOS
cat > "$tmp/bin/jq" <<EOS
#!/bin/bash
env >> "\$FIX/env-jq"; printf 'jq %s\n' "\$*" >> "\$FIX/args"
[ -f "\$FIX/jq.fail" ] && case "\$*" in *'repositories: ['*) exit 5 ;; esac
exec "$realjq" "\$@"
EOS
# The other children only log their arguments and environment, for the search for secrets.
for c in tr openssl; do
  printf '#!/bin/bash\nenv >> "$FIX/env-%s"; printf "%s %%s\\n" "$*" >> "$FIX/args"\nexec "%s" "$@"\n' $c $c "$(command -v $c)" > "$tmp/bin/$c"
done
chmod +x "$tmp"/bin/*
mkdir -p "$tmp/fix"; export PATH="$tmp/bin:$PATH" FIX="$tmp/fix"   # each section below has its own FIX

openssl genrsa -out "$tmp/key.pem" 2048 2>/dev/null; chmod 600 "$tmp/key.pem"
openssl rsa -in "$tmp/key.pem" -pubout -out "$tmp/pub.pem" 2>/dev/null
openssl genrsa -aes128 -passout pass:secret -out "$tmp/enc.pem" 2048 2>/dev/null; chmod 600 "$tmp/enc.pem"
# About 520 characters, as GitHub's tokens are since 2026-10.
TOK="ghs_123_eyJ$(printf 'aB3.-_%.0s' $(seq 85))"
H=abcdef1234567890abcdef1234567890abcdef12
S="repos/o/r/statuses/$H"; L="repos_o_r_commits_${H}_statuses_per_page_100"
APPO=(--client-id Iv1.abc --key-file "$tmp/key.pem")

names=$(grep -oE '\b[a-z_]+=' "$pg" | tr -d = | sort -u)
case " $(echo $names) " in *" token "*" out "*|*" out "*" token "*) ;; *) echo "FAIL: can't list pr-gate's variables"; exit 1 ;; esac
pass=0; fail=0
ok() { pass=$((pass+1)); }
no() { fail=$((fail+1)); echo "FAIL: $1"; }
fx() { printf '%s\n' "$2" > "$FIX/$(printf '%s' "$1" | tr '/?=&' '____')"; }
status() { jq -nc --arg s "$1" --arg c "$2" --arg u "$3" '{state:$s, context:$c, creator:(if $u == "" then null else {login:$u} end)}'; }
reset() {
  rm -rf "$FIX"; mkdir -p "$FIX"; : > "$FIX/args"; : > "$FIX/calls"
  fx "gh-GET-repos/o/r/pulls/5" $'200\n{"state":"open","head":{"sha":"'$H'"}}'
  fx "curl-GET-app" $'200\n{"id":42,"slug":"gate-app","permissions":{"metadata":"read","statuses":"write"}}'
  fx "curl-GET-repos/o/r/installation" $'200\n{"id":77}'
  fx "curl-POST-app/installations/77/access_tokens" $'201\n{"token":"'"$TOK"'","permissions":{"statuses":"write"}}'
  fx "curl-DELETE-installation/token" $'204\n'
  fx "curl-POST-$S" $'201\n'"$(status success gate 'gate-app[bot]')"
  fx "gh-POST-$S" $'201\n'"$(status success gate me)"
  fx "gh-GET-$L" $'200\n['"$(status success gate 'gate-app[bot]')"']'
}
# run ARGS…: runs pr-gate; sets out (both streams) and rc. Then B4 holds whatever happened: no secret in the output,
# in an argument, in a child's environment or in a file pr-gate left; and a minted token was revoked last.
run() {
  mkdir -p "$tmp/t"
  # perl: a background job starts with SIGINT and SIGQUIT ignored, which a shell can't undo.
  # The caller exports every variable name pr-gate uses: none may carry a secret to its children.
  out=$(for v in $names; do export "$v=x"; done; TMPDIR="$tmp/t" perl -e '$SIG{INT} = $SIG{QUIT} = "DEFAULT"; open(F, ">", "$ENV{FIX}/pid"); print F $$; close F; exec @ARGV' "$BASH" "$pg" "$@" 2>&1 </dev/null); rc=$?
  local j s
  j=$(sed -n 's/^Authorization: Bearer \(eyJ.*\)/\1/p' "$FIX/auth" 2>/dev/null | head -n 1)
  for s in "$TOK" "${j:-none-signed}" "$(sed -n 2p "$tmp/key.pem")"; do
    case "$out$(cat "$FIX/args" "$FIX/data" "$FIX"/env-* 2>/dev/null)" in *"$s"*) no "a secret leaked: pr-gate $*" ;; *) ok ;; esac
  done
  [ -z "$(ls -A "$tmp/t")" ] && ok || no "left a file behind: pr-gate $*"
  [ ! -e "$FIX/bad" ] && ok || no "$(cat "$FIX/bad"): pr-gate $*"
  if grep -q "^Authorization: Bearer $TOK" "$FIX/auth" 2>/dev/null; then
    [ "$(grep -c access_tokens "$FIX/calls")" = "$(grep -c '^curl DELETE installation/token' "$FIX/calls")" ] && ok || no "a token wasn't revoked: pr-gate $*"
  fi
}
t() { # label expected-rc expected-text
  if [ "$rc" = "$2" ]; then ok; else no "$1: exit $rc, expected $2: $out"; fi
  case "$out" in *"$3"*) ok ;; *) no "$1: no '$3' in: $out" ;; esac
}
posted() { grep -q "POST repos/o/r/statuses/" "$FIX/calls"; }
refused() { t "$1" 1 "$2"; posted && no "$1: posted" || ok; }
P=(post o/r 5 --head "$H" --context gate)
C=(check o/r 5 --context gate)

# The sections run side by side, each in a subshell with its own fixtures; every one prints its counts at the end.
test_post() {
# post, both modes.
reset; run "${P[@]}" "${APPO[@]}"; t "app post" 0 "posted: gate on o/r#5 @ $H by gate-app[bot]"
[ "$(grep -c '"state":"success","context":"gate","description":"Impact reviewed"' "$FIX/data")" = 1 ] && ok || no "app post: body"
grep -qF '{"repositories":["r"],"permissions":{"statuses":"write"}}' "$FIX/data" && ok || no "app post: the token isn't limited to the repo and statuses"
grep -q '^gh POST' "$FIX/calls" && no "app post used gh" || ok
[ "$(tail -n 1 "$FIX/calls")" = "curl DELETE installation/token" ] && ok || no "app post: the revocation isn't last"
# The JWT: signed by the key, the claims of the spec.
j=$(sed -n 's/^Authorization: Bearer \(eyJ.*\)/\1/p' "$FIX/auth" | head -n 1)
dec() { local v; v=$(printf '%s' "$1" | tr '_-' '/+'); while [ $(( ${#v} % 4 )) != 0 ]; do v="$v="; done; printf '%s' "$v" | openssl base64 -d -A; }
dec "${j##*.}" > "$tmp/sig"
printf '%s' "${j%.*}" | openssl dgst -sha256 -verify "$tmp/pub.pem" -signature "$tmp/sig" >/dev/null 2>&1 && ok || no "JWT signature"
[ "$(dec "${j%%.*}" | jq -r .alg)" = RS256 ] && ok || no "JWT alg"
b=${j#*.}; dec "${b%.*}" | jq -e --argjson n "$(date +%s)" '.iss == "Iv1.abc" and (.iat <= $n - 60) and (.iat > $n - 120) and (.exp - .iat <= 600) and (.exp > $n)' >/dev/null && ok || no "JWT claims"
reset; run "${P[@]}"; t "account post" 0 "by me"
grep -q '^curl' "$FIX/calls" && no "account post used curl" || ok
reset; run "${P[@]}" --client-id "" --key-file ""; t "two empty App options are none" 0 "by me"
reset; run post o/r 5 --head "$(printf '%s' "$H" | tr a-f A-F)" --context gate; t "an upper-case SHA" 0 "posted"
reset; out=$(TMPDIR="$tmp" "$BASH" -x "$pg" "${P[@]}" "${APPO[@]}" 2>&1); case "$out" in *"$TOK"*|*eyJ0*) no "bash -x prints a secret" ;; *posted*) ok ;; *) no "bash -x: $out" ;; esac

}
test_refusals() {
# Refusals (B3), nothing posted.
reset; fx "gh-GET-repos/o/r/pulls/5" $'200\n{"state":"closed","head":{"sha":"'$H'"}}'
run "${P[@]}" "${APPO[@]}"; refused "closed PR" "not an open PR"; run "${P[@]}"; refused "closed PR, account" "not an open PR"; run "${C[@]}"; refused "closed PR, check" "not an open PR"
reset; fx "gh-GET-repos/o/r/pulls/5" $'200\n{"state":"open","head":{"sha":"1111111111111111111111111111111111111111"}}'
run "${P[@]}" "${APPO[@]}"; refused "moved head" "not $H"; run "${P[@]}"; refused "moved head, account" "not $H"
for a in "--client-id Iv1.abc" "--key-file $tmp/key.pem"; do
  # shellcheck disable=SC2086
  { reset; run "${P[@]}" $a; refused "only $a" "go together"; run "${C[@]}" $a; refused "check, only $a" "go together"; run app $a; refused "app, only $a" "go together"; }
done
reset; run "${P[@]}" --client-id "" --key-file "$tmp/key.pem"; refused "one empty" "go together"
reset; rm "$FIX/curl-GET-repos_o_r_installation"
run "${P[@]}" "${APPO[@]}"; refused "App not installed" "isn't installed on o/r"; run "${C[@]}" "${APPO[@]}"; refused "check, App not installed" "isn't installed on o/r"
reset; run "${P[@]}" --client-id Iv1.abc --key-file "$tmp/none.pem"; refused "no key file" "no key file"
run "${P[@]}" --client-id Iv1.abc --key-file key.pem; refused "relative key path" "absolute path"
run "${P[@]}" --client-id Iv1.abc --key-file "$tmp"; refused "a folder as key" "isn't a regular file"
for m in 640 620 604 602; do
  chmod $m "$tmp/key.pem"; run "${P[@]}" "${APPO[@]}"; refused "key mode $m" "read or written by group or others"
done
ln -s "$tmp/key.pem" "$tmp/link.pem"; run "${P[@]}" --client-id Iv1.abc --key-file "$tmp/link.pem"; refused "a link to an open key" "read or written by group or others"
chmod 600 "$tmp/key.pem"
printf '#!/bin/bash\n[ "$1" = -u ] && { echo 54321; exit; }\n' > "$tmp/bin/id"; chmod +x "$tmp/bin/id"
run "${P[@]}" "${APPO[@]}"; refused "someone else's key" "isn't owned by you"; rm "$tmp/bin/id"
grep -q '^curl' "$FIX/calls" && no "called GitHub with a refused key" || ok
echo "not a key" > "$tmp/bad.pem"; chmod 600 "$tmp/bad.pem"
run "${P[@]}" --client-id Iv1.abc --key-file "$tmp/bad.pem"; refused "not a key" "can't sign"
run "${P[@]}" --client-id Iv1.abc --key-file "$tmp/enc.pem"; refused "an encrypted key" "can't sign"
}
test_calls() {
# Each call before the post: failing, unexpected status, unexpected shape.
reset; : > "$FIX/jq.fail"; run "${P[@]}" "${APPO[@]}"; refused "the token's limits can't be built" "can't build the App's token request"
grep -q access_tokens "$FIX/calls" && no "asked for a token without limits" || ok
for a in 'fail 1' $'500\n{}' $'200\n[]' $'200\n{"state":"open","head":{}}'; do reset; fx "gh-GET-repos/o/r/pulls/5" "$a"; run "${P[@]}"; refused "account, the PR read: ${a%%$'\n'*}" "pr-gate: "; done
for f in curl-GET-app curl-GET-repos_o_r_installation curl-POST-app_installations_77_access_tokens gh-GET-repos_o_r_pulls_5; do
  for a in 'fail 6' $'500\n{}' $'401\n{"message":"Bad credentials '"$TOK"'"}' $'200\n[]' $'201\nnot json' $'200\n{"id":null,"token":7}'; do
    reset; fx "$f" "$a"; run "${P[@]}" "${APPO[@]}"; refused "$f: ${a%%$'\n'*}" "pr-gate: "
  done
done
reset; fx "curl-POST-app/installations/77/access_tokens" $'201\n{"token":"a b"}'; run "${P[@]}" "${APPO[@]}"; refused "a token no header can hold" "unexpected answer"
# A child reading the token could be ended by a Ctrl-C before it is stored.
reset; run "${P[@]}" "${APPO[@]}"; grep -q '^jq .*\.token' "$FIX/args" && no "a child process reads the token" || ok
reset; fx "curl-POST-app/installations/77/access_tokens" $'201\n{\n  "note": "\\"token\\":\\"no\\"",\n  "token" : "'"$TOK"$'"\n}'; run "${P[@]}" "${APPO[@]}"; t "a token in other JSON formatting" 0 "posted"
for a in $'401\n{"message":"Bad credentials"}' $'403\n{"message":"no"}' $'422\n{"message":"no"}'; do
  reset; fx "curl-POST-$S" "$a"; fx "gh-POST-$S" "$a"
  run "${P[@]}" "${APPO[@]}"; t "rejected ${a%%$'\n'*}" 1 "GitHub rejected the status (HTTP ${a%%$'\n'*}"; run "${P[@]}"; t "rejected, account ${a%%$'\n'*}" 1 "GitHub rejected the status (HTTP ${a%%$'\n'*}"
done
}
test_unclear() {
# An unclear outcome.
for a in 'fail 28' $'500\n{}' $'502\n<html>' $'302\n' $'200\n{}' $'201\nnot json' $'201\n{}' $'201\n'"$(status pending gate 'gate-app[bot]')" $'201\n'"$(status success other 'gate-app[bot]')"; do
  reset; fx "curl-POST-$S" "$a"; fx "gh-POST-$S" "$a"
  run "${P[@]}" "${APPO[@]}"; t "unclear: ${a%%$'\n'*}" 3 "run pr-gate check"; run "${P[@]}"; t "unclear, account: ${a%%$'\n'*}" 3 "run pr-gate check"
done
for u in me 'other-app[bot]' ''; do reset; fx "curl-POST-$S" $'201\n'"$(status success gate "$u")"; run "${P[@]}" "${APPO[@]}"; t "created by '$u'" 3 "not gate-app[bot]"; done
}
test_revocation() {
# Once the status is posted nothing exits 1: a late signal, or a result that can't be printed.
for o in account app; do
  reset; echo TERM > "$FIX/late.kill"
  if [ $o = app ]; then run "${P[@]}" "${APPO[@]}"; else run "${P[@]}"; fi
  t "TERM after the post, $o" 3 "interrupted while posting"
  reset
  if [ $o = app ]; then "$BASH" "$pg" "${P[@]}" "${APPO[@]}" >&- 2>"$tmp/err"; else "$BASH" "$pg" "${P[@]}" >&- 2>"$tmp/err"; fi
  rc=$? out=$(cat "$tmp/err"); t "closed output, $o" 3 "couldn't be printed"
done
grep -q '^curl DELETE' "$FIX/calls" && ok || no "closed output: not revoked"
reset; { "$BASH" "$pg" "${P[@]}" "${APPO[@]}" 2>"$tmp/err"; echo $? > "$tmp/prc"; } | true; rc=$(cat "$tmp/prc") out=$(cat "$tmp/err"); t "the reader is gone" 3 "couldn't be printed"
reset; fx "gh-POST-$S" $'500\n{}'
out=$(env SHELLOPTS=errexit "$BASH" "$pg" "${P[@]}" 2>&1); rc=$?; t "errexit inherited, account" 3 "posting failed (HTTP 500"
# The exit handler turns an exit 1 while posting into 3: a copy that errexit can end shows it.
sed 's/^set +x +v +a +e$/set +x +v +a/' "$pg" > "$tmp/no-e"; cmp -s "$pg" "$tmp/no-e" && no "no +e to take out"
out=$(env SHELLOPTS=errexit "$BASH" "$tmp/no-e" "${P[@]}" 2>&1); rc=$?; t "an exit 1 while posting" 3 "the outcome of the post is unclear, run pr-gate check"
case "$out" in *"posting failed"*) no "errexit didn't end the copy" ;; *) ok ;; esac
# A signal while on_exit starts, before it ignores signals: a copy that sends itself one there still revokes once.
sed 's/^  local rc=$?$/&; kill -TERM $$/' "$pg" > "$tmp/late"; [ "$(grep -c 'kill -TERM' "$tmp/late")" = 1 ] && ok || no "not one place for the signal in on_exit"
reset; keep=$pg; pg="$tmp/late"; run "${P[@]}" "${APPO[@]}"; pg=$keep; t "a signal while exiting" 3 "interrupted while posting"
[ "$(grep -c '^curl DELETE' "$FIX/calls")" = 1 ] && ok || no "a signal while exiting: not revoked once"
# The revocation: a failed one is a warning; an interrupted run still revokes.
for a in 'fail 6' $'500\n{}'; do reset; fx "curl-DELETE-installation/token" "$a"; run "${P[@]}" "${APPO[@]}"; t "revocation ${a%%$'\n'*}" 0 "warning: the App's token couldn't be revoked"; done
reset; fx "curl-DELETE-installation/token" 'fail 6'; fx "curl-POST-$S" 'fail 6'; run "${P[@]}" "${APPO[@]}"; t "revocation and post fail" 3 "couldn't be revoked"
for s in TERM HUP INT QUIT; do
  reset; echo $s > "$FIX/curl-POST-$(printf '%s' "$S" | tr / _).kill"; run "${P[@]}" "${APPO[@]}"; t "$s while posting" 3 "interrupted while posting"
  grep -q '^curl DELETE' "$FIX/calls" && ok || no "$s while posting: not revoked"
  reset; echo $s > "$FIX/curl-GET-app.kill"; run "${P[@]}" "${APPO[@]}"; refused "$s before the post" "interrupted"
  reset; echo $s > "$FIX/curl-POST-app_installations_77_access_tokens.kill"; run "${P[@]}" "${APPO[@]}"; refused "$s while minting" "interrupted"
  grep -q '^curl DELETE' "$FIX/calls" && ok || no "$s while minting: the token is lost"
done

}
test_check() {
# check.
reset; run "${C[@]}" "${APPO[@]}"; t "check, the App's" 0 "set: gate on o/r#5 @ $H by gate-app[bot]"
grep -q 'access_tokens\|POST' "$FIX/calls" && no "check mints or posts" || ok
c() { reset; fx "gh-GET-$L" $'200\n'"$1"; run "${C[@]}" ${2:+"${APPO[@]}"}; }
A1=$(status success gate 'gate-app[bot]'); ME=$(status success gate me); GA=$(status success gate 'github-actions[bot]')
c "[$ME]" app; t "check, the owner's status" 2 "set by me"
c "[$ME,$A1]" app; t "check, a newer one by the owner" 2 "set by me"
c "[$(status failure gate 'gate-app[bot]'),$A1]" app; t "check, newest failed" 2 "its state is failure"
c "[$(status failure other me),$A1]" app; t "check, another status is newer" 0 "set:"
c "[$(status success GATE me),$A1]" app; t "check, the name in another case" 2 "set by me"
c "[]" app; t "check, none" 2 "no such status"
c "[$(status success gate '')]" app; t "check, no creator" 2 "set by an unknown account"
c "[$(status success other me)]"$'\n'"[$A1]" app; t "check, on the second page" 0 "set:"
c "[$ME]"; t "check, account" 0 "by me"
c "[$GA]"; t "check, account: a workflow's" 2 "github-actions[bot]"
c "[$GA]" app; t "check, app: a workflow's" 2 "github-actions[bot]"
c "[]"; t "check, account: none" 2 "no such status"
for a in 'fail 1' $'500\n{}' $'200\n{}' $'200\nnot json' $'200\n[7]' $'200\n[{"state":"success"}]' $'200\n'; do reset; fx "gh-GET-$L" "$a"; run "${C[@]}" "${APPO[@]}"; t "check fails: ${a#*$'\n'}" 1 "pr-gate: "; done
reset; fx "curl-GET-app" 'fail 6'; run "${C[@]}" "${APPO[@]}"; t "check, the App can't be read" 1 "can't read the App"

}
test_app() {
# app.
R="curl-GET-installation/repositories?per_page=100&page="
inst() { fx "curl-GET-app/installations?per_page=100" $'200\n'"$1"; }
I1='{"id":77,"account":{"login":"o"},"repository_selection":"selected","suspended_at":null,"permissions":{"metadata":"read","statuses":"write"}}'
reset; inst "[$I1]"; fx "${R}1" $'200\n{"total_count":2,"repositories":[{"full_name":"o/r"},{"full_name":"o/q"}]}'
run app "${APPO[@]}"; t "app" 0 "App ID: 42
Slug: gate-app
Permissions: metadata: read, statuses: write
Installed on o (selected repositories; granted metadata: read, statuses: write):
  o/r
  o/q"
grep -qF '{"permissions":{"metadata":"read"}}' "$FIX/data" && ok || no "app: its token can do more than read metadata"
reset; inst "[$I1]"; fx "${R}1" $'200\n{"total_count":2,"repositories":[{"full_name":"o/r"}]}'; fx "${R}2" $'200\n{"total_count":2,"repositories":[{"full_name":"o/q"}]}'
run app "${APPO[@]}"; t "app, two pages" 0 "  o/q"
reset; inst "[$I1]"; fx "${R}1" $'200\n{"total_count":2,"repositories":[{"full_name":"o/r"}]}'; fx "${R}2" $'200\n{"total_count":2,"repositories":[]}'
run app "${APPO[@]}"; t "app, a short list" 1 "incomplete (1 of 2)"
reset; inst "[]"; run app "${APPO[@]}"; t "app, not installed" 0 "Installed on: nothing"
reset; inst "[$(printf '%s' "$I1" | jq -c '.suspended_at = "2026-01-01T00:00:00Z"')]"; run app "${APPO[@]}"; t "app, suspended" 0 "suspended"
reset; inst '{}'; run app "${APPO[@]}"; t "app, bad list" 1 "unexpected answer"
reset; inst "[$I1]"; run app "${APPO[@]}"; t "app, repositories unreadable" 1 "can't list the App's repositories"

}
test_usage() {
# Without the App options only gh and jq are needed.
mkdir "$tmp/few"; for b in bash tr cut cat head tail env grep sed dirname rm sleep; do ln -s "$(command -v $b)" "$tmp/few/$b"; done
rm "$tmp/few/cut"; ln -s "$tmp/bin/gh" "$tmp/few/gh"; ln -s "$tmp/bin/jq" "$tmp/few/jq"; ln -s "$tmp/bin/cut" "$tmp/few/cut"; ln -s "$tmp/bin/answer" "$tmp/few/answer"
reset; out=$(PATH="$tmp/few" "$BASH" "$pg" "${P[@]}" 2>&1); rc=$?; t "account post without openssl and curl" 0 "posted"
reset; out=$(PATH="$tmp/few" "$BASH" "$pg" "${P[@]}" "${APPO[@]}" 2>&1); rc=$?; t "app post without openssl" 1 "needs openssl"
# Usage.
u() { reset; run "$@"; t "usage: $*" 1 ""; [ -s "$FIX/calls" ] && no "usage: called GitHub: $*" || ok; }
u; u nope; u post; u post o/r; u post o 5 --head $H --context g; u post ../r 5 --head $H --context g; u post o/r x --head $H --context g
u post o/r 5 --context g; u post o/r 5 --head ${H:0:7} --context g; u post o/r 5 --head $H; u post o/r 5 --head $H --context ""; u post o/r 5 --head; u post o/r 5 --head $H --context g --force
u check o/r 5; u check o/r 5 --context g --head $H; u app; u app o/r 5; u app --client-id "" --key-file ""
u post o/r 5 --head $H --context $'g\nx'; u post o/r 5 --head $H --context g --client-id 'a b' --key-file "$tmp/key.pem"
reset; run --help; t "help" 0 "Usage:"
}
parts="post refusals calls unclear revocation check app usage"
for p in $parts; do
  ( trap - EXIT; w="$tmp/w-$p"; mkdir -p "$w/bin" "$w/fix"; cp -p "$tmp"/bin/* "$w/bin/"; cp -p "$tmp"/*.pem "$w/"
    tmp=$w FIX="$w/fix"; export FIX PATH="$w/bin:$PATH"; APPO=(--client-id Iv1.abc --key-file "$tmp/key.pem")
    "test_$p"; echo "$pass $fail" > "$w/count" ) > "$tmp/out-$p" 2>&1 &
done
wait
for p in $parts; do
  cat "$tmp/out-$p"
  if read -r a b 2>/dev/null < "$tmp/w-$p/count"; then pass=$((pass+a)); fail=$((fail+b)); else no "the $p tests didn't finish"; fi
done
echo "pr-gate tests: $pass passed, $fail failed"
[ "$fail" = 0 ]

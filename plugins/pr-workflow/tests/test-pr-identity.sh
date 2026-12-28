#!/bin/bash
# Offline tests for bin/pr-identity and its use by bin/pr-session, against a fake GitHub (a stand-in for curl and gh).
# Run: bash plugins/pr-workflow/tests/test-pr-identity.sh
# shellcheck disable=SC2015,SC2016
set -u
export LC_ALL=C
here=$(cd "$(dirname "$0")/.." && pwd)
pi="$here/bin/pr-identity" ps="$here/bin/pr-session"
tmp=$(cd -P "$(mktemp -d)" && pwd)
trap 'rm -rf "$tmp"' EXIT
mkdir -p "$tmp/bin" "$tmp/old" "$tmp/home" "$tmp/cfg"
export HOME="$tmp/home" CLAUDE_CONFIG_DIR="$tmp/cfg" XDG_CONFIG_HOME="$tmp/xdg" XDG_STATE_HOME="$tmp/state" GH="$tmp/github"
export GIT_CONFIG_NOSYSTEM=1
unset PR_WORKFLOW_PROFILE GH_TOKEN GITHUB_TOKEN GH_CONFIG_DIR TMUX GIT_CONFIG_COUNT
pass=0 fail=0
ok() { pass=$((pass+1)); }
no() { fail=$((fail+1)); echo "FAIL: $1"; }
is() { [ "$2" = "$3" ] && ok || no "$1: got '$2', want '$3'"; }
has() { case "$2" in *"$3"*) ok ;; *) no "$1: no '$3' in: $2" ;; esac; }
hasnt() { case "$2" in *"$3"*) no "$1: '$3' in: $2" ;; *) ok ;; esac; }
# till SECONDS COMMAND…: waits until it is true.
till() { local n=$(($1 * 5)); shift; while [ $n -gt 0 ]; do "$@" && return 0; sleep 0.2; n=$((n-1)); done; return 1; }

# The fake GitHub, in $GH: app.<which> and inst.<which> (JSON), repos.<which>, life (seconds a token lives), down (the
# number of token requests to refuse), and what happened: args, calls, tokens (`<token> <end>`), revoked.
cat > "$tmp/bin/curl" <<'EOS'
#!/bin/bash
printf '%s\n' "$*" >> "$GH/args"
[ "$1" = -q ] || echo "curlrc not disabled" >> "$GH/bad"
method=GET data="" url=""
while [ $# -gt 0 ]; do
  case "$1" in
    -X) method=$2; shift 2 ;; --data) data=$2; shift 2 ;; -H|-w|--proto|--connect-timeout|--max-time) shift 2 ;;
    -L|--location) echo "follows redirects" >> "$GH/bad"; shift ;; -*) shift ;; *) url=$1; shift ;;
  esac
done
read -r _ _ auth
env | grep -q 'ghs_\|eyJ' && : > "$GH/envleak"
case "$url" in https://api.github.com/*) ;; *) echo "wrong host" >> "$GH/bad" ;; esac
path=${url#https://api.github.com/}
echo "$method $path" >> "$GH/calls"
say() { printf '%s\n%s' "$2" "$1"; exit 0; }
[ -f "$GH/offline" ] && { printf '\n000'; exit 6; }
now=$(date +%s)
case "$auth" in
  ey*) which=$(printf '%s' "$auth" | cut -d. -f2 | tr -- '-_' '+/' | { read -r b; while [ $((${#b} % 4)) != 0 ]; do b="$b="; done; printf '%s' "$b" | openssl base64 -d -A; } | jq -r .iss)
       which=${which#Iv1.}
       # The signature is checked with the App's own key.
       printf '%s' "$auth" | cut -d. -f3 | tr -- '-_' '+/' | { read -r b; while [ $((${#b} % 4)) != 0 ]; do b="$b="; done; printf '%s' "$b" | openssl base64 -d -A; } > "$GH/sig.$$"
       printf '%s' "${auth%.*}" | openssl dgst -sha256 -verify "$GH/$which.pub" -signature "$GH/sig.$$" >/dev/null 2>&1 || { rm -f "$GH/sig.$$"; say 401 '{"message":"A JSON web token could not be decoded"}'; }
       rm -f "$GH/sig.$$" ;;
  *) end=$(awk -v t="$auth" '$1 == t {print $2}' "$GH/tokens" 2>/dev/null)
     { [ -n "$end" ] && [ "$now" -lt "$end" ] && ! grep -Fxq -- "$auth" "$GH/revoked" 2>/dev/null; } || say 401 '{"message":"Bad credentials"}'
     which=${auth#ghs_}; which=${which%%_*} ;;
esac
case "$method $path" in
  "GET app") say 200 "$(cat "$GH/app.$which")" ;;
  "GET app/installations?per_page=100") say 200 "$(cat "$GH/inst.$which")" ;;
  "GET repos/"*/installation) say 200 '{"id":7}' ;;
  "POST app/installations/"*)
    left=$(cat "$GH/down.$which" 2>/dev/null || echo 0); [ "$left" -gt 0 ] && { echo $((left-1)) > "$GH/down.$which"; say 500 '{"message":"Server Error"}'; }
    printf '%s %s\n' "$which" "$data" >> "$GH/minted"
    [ -f "$GH/cut" ] && say 201 '{"token":"ghs_au_half'
    end=$((now + $(cat "$GH/life"))); t="ghs_${which}_$$.a-B_$RANDOM"; echo "$t $end" >> "$GH/tokens"
    [ -f "$GH/signal" ] && { kill -"$(cat "$GH/signal")" "$(cat "$GH/pid")"; rm "$GH/signal"; sleep 0.3; }
    say 201 "{\"token\":\"$t\",\"expires_at\":\"$(jq -rn --argjson e "$end" '$e | todate')\"}" ;;
  "DELETE installation/token") printf '%s\n' "$auth" >> "$GH/revoked"; say 204 "" ;;
  "GET installation/repositories"*) say 200 "$(jq -R . "$GH/repos.$which" | jq -sc '{total_count: length, repositories: map({full_name: .})}')" ;;
  "GET repos/"*"/collaborators/me/permission") r=${path#repos/}; r=${r%/coll*}; say 200 "{\"permission\":\"$(grep -Fxq "$r" "$GH/notadmin" 2>/dev/null && echo write || echo admin)\"}" ;;
  "GET repos/forks/"*) say 200 "$(cat "$GH/fork.${path##*/}" 2>/dev/null || echo "{\"parent\":{\"full_name\":\"o/${path##*/}\"}}")" ;;
  "GET users/au-app%5Bbot%5D") [ -f "$GH/race" ] && { mkdir "$(cat "$GH/race")"; : > "$(cat "$GH/race")/theirs"; }; say 200 '{"login":"au-app[bot]","id":99}' ;;
  *) say 404 '{"message":"Not Found"}' ;;
esac
EOS
# gh: works as the App while its config folder's token is good, and as nobody else.
cat > "$tmp/bin/gh" <<'EOS'
#!/bin/bash
printf 'gh %s\n' "$*" >> "$GH/args"
[ -f "$GH/wrapper" ] && GH_TOKEN=owner
t=${GH_TOKEN:-$(sed -n 's/^    oauth_token: //p' "${GH_CONFIG_DIR:-/none}/hosts.yml" 2>/dev/null)}
end=$(awk -v t="$t" '$1 == t {print $2}' "$GH/tokens" 2>/dev/null)
if [ "$t" = owner ]; then who=me push=true
elif [ -n "$end" ] && [ "$(date +%s)" -lt "$end" ] && ! grep -Fxq -- "$t" "$GH/revoked" 2>/dev/null; then who="au-app[bot]" push=false; case "$t" in ghs_pu_*) who="pu-app[bot]" ;; esac
else echo "Bad credentials" >&2; exit 1; fi
case "$*" in
  *graphql*) [ -f "$GH/graphql-as-app" ] && who="au-app[bot]"; echo "{\"data\":{\"viewer\":{\"login\":\"$who\"}}}" ;;
  *repos/*) [ -f "$GH/norights" ] && { echo '{}'; exit 0; }; echo "{\"permissions\":{\"admin\":$push,\"maintain\":$push,\"push\":$push}}" ;;
  *) echo "as $who: $*" ;;
esac
EOS
# git: github.com is served from $GH/git; the machine's own credential helper leaves a trace.
realgit=$(command -v git)
cat > "$tmp/bin/git" <<EOS
#!/bin/bash
for a in "\$@"; do case "\$a" in clone|fetch) exec "$realgit" -c "url.\$GH/git/.insteadOf=https://github.com/" "\$@" ;; esac; done
exec "$realgit" "\$@"
EOS
printf '#!/bin/bash\n[ -f "$GH/nostore" ] && case "${!#}" in */push.token) exit 1 ;; esac\nexec /bin/mv "$@"\n' > "$tmp/bin/mv"
chmod +x "$tmp"/bin/*; export PATH="$tmp/bin:$PATH"

for w in au pu; do openssl genrsa -out "$tmp/$w k'y.pem" 2048 2>/dev/null; mv "$tmp/$w k'y.pem" "$tmp/$w key.pem"; chmod 600 "$tmp/$w key.pem"; openssl rsa -in "$tmp/$w key.pem" -pubout -out "$tmp/$w.pub" 2>/dev/null; done
S=$(jq -nc --arg t "$tmp" '{author_repos:"o/r1, o/r2", intake_repos:"o/r2,o/r3", bot_logins:"dep[bot]", author_login:"au-app[bot]", author_app_client_id:"Iv1.au", author_app_key_file:($t + "/au key.pem"),
  push_app_client_id:"Iv1.pu", push_app_key_file:($t + "/pu key.pem"), fork_owner:"forks", owner_login:"me"}')
user() { jq -nc --argjson o "$1" '{pluginConfigs: {"pr-workflow@m": {options: $o}}}' > "$tmp/cfg/settings.json"; }
with() { printf '%s' "$S" | jq -c "$1"; }
AR='{"pull_requests":"write","issues":"write","contents":"read","actions":"read","checks":"read","statuses":"read","metadata":"read"}'
PR='{"contents":"write","workflows":"write","actions":"write","metadata":"read"}'
inst() { printf '[{"id":7,"account":{"login":"%s"},"repository_selection":"%s","permissions":%s,"suspended_at":%s}]' "$1" "$2" "$3" "${4:-null}"; }
reset() {
  rm -rf "$GH" "$tmp/state"; mkdir -p "$GH"; : > "$GH/args"; : > "$GH/calls"; : > "$GH/tokens"; : > "$GH/revoked"
  cp "$tmp/au.pub" "$tmp/pu.pub" "$GH/"; echo 3600 > "$GH/life"
  echo "{\"slug\":\"au-app\",\"permissions\":$AR}" > "$GH/app.au"; echo "{\"slug\":\"pu-app\",\"permissions\":$PR}" > "$GH/app.pu"
  inst o selected "$AR" > "$GH/inst.au"; inst forks all "$PR" > "$GH/inst.pu"
  printf 'o/%s\n' r1 r2 r3 > "$GH/repos.au"; printf 'forks/%s\n' r1 r2 r3 > "$GH/repos.pu"
  user "$S"
}
# live: how many tokens would still work: neither revoked nor past their end.
live() { awk -v now="$(date +%s)" 'FILENAME == ARGV[1] {r[$1]; next} !($1 in r) && $2 > now' "$GH/revoked" "$GH/tokens" | wc -l | tr -d ' '; }
# clean LABEL: whatever happened, no secret was in an argument or in the output, and the fake saw nothing wrong.
clean() {
  local s
  for s in $(cut -d' ' -f1 "$GH/tokens") eyJ "$(sed -n 2p "$tmp/au key.pem")" "$(sed -n 2p "$tmp/pu key.pem")"; do
    case "$out$(cat "$GH/args")" in *"$s"*) no "$1: a secret leaked" ;; *) ok ;; esac
  done
  [ ! -e "$GH/bad" ] && ok || no "$1: $(cat "$GH/bad")"
}
run() { out=$("$BASH" "$pi" "$@" 2>&1 </dev/null); rc=$?; }
t() { is "$1 (exit): $out" "$rc" "$2"; has "$1" "$out" "$3"; }

part_settings() {
  reset
  rm "$tmp/cfg/settings.json"; run check; t "no settings file" 1 "isn't configured"
  echo '{}' > "$tmp/cfg/settings.json"; run check; t "no entry" 1 "isn't configured"
  user '{"author_repos":"o/r1"}'; run check; t "all empty" 1 "isn't configured"
  run run -- touch "$tmp/ran"; t "run without settings refuses" 1 "isn't configured"; [ ! -e "$tmp/ran" ] && ok || no "run started the command without an identity"
  echo '{' > "$tmp/cfg/settings.json"; run check; t "broken settings" 1 "can't be read as JSON"
  echo '{"pluginConfigs":[]}' > "$tmp/cfg/settings.json"; run check; t "odd settings" 1 "not the shape"
  rm "$tmp/cfg/settings.json"; ln -s "$tmp/nowhere/x" "$tmp/cfg/settings.json"; run check; t "a settings link that leads nowhere" 1 "can't tell whether"; rm "$tmp/cfg/settings.json"
  local k v
  for k in author_login author_app_client_id author_app_key_file push_app_client_id push_app_key_file fork_owner owner_login; do
    user "$(with "del(.$k)")"; run check; t "only $k missing" 1 "go together: $k is empty"
    user "$(with ".$k = 5")"; run check; t "$k is no string" 1 "$k must be a string"
    user "$(with ".$k += \"\\n\"")"; run check; t "$k with a newline" 1 "$k must be a string without control characters"
  done
  for v in '.author_login = "au-app"=ends in [bot]' '.author_app_client_id = "a b"=may hold only' '.push_app_key_file = "k.pem"=must be an absolute path' '.fork_owner = "a/b"=must be a GitHub login' \
           '.bot_logins = "x, AU-APP[bot]"=must not be in bot_logins' '.owner_login = "Au-App"=must not have the name of owner_login' '.fork_owner = "O"=must be another account' '.intake_repos = "p/r3"=under one account' '.intake_repos = "o/r3/x"=has a bad entry' '.author_repos = "" | .intake_repos = ""=are empty'; do
    user "$(with "${v%=*}")"; run check; t "$v" 1 "${v##*=}"
  done
  jq -nc --argjson o "$S" '{pluginConfigs: {"pr-workflow@m": {options: $o}, "pr-workflow@n": {options: ($o + {owner_login:"you"})}}}' > "$tmp/cfg/settings.json"; run check; t "two entries that differ" 1 "entries differ"
  jq -nc --argjson o "$S" '{pluginConfigs: {"pr-workflow@m": {options: $o}, "pr-workflow@n": {options: $o}, "other@m": {options: {owner_login: 1}}}}' > "$tmp/cfg/settings.json"; run check; t "two entries that agree" 0 "ok: au-app[bot] on 3 repos"
  # A profile: read instead of the user settings, also when it has none of the seven.
  mkdir -p "$tmp/xdg/pr-workflow/profiles"; printf '%s' "$S" > "$tmp/xdg/pr-workflow/profiles/a.json"; echo '{"author_repos":"o/r1"}' > "$tmp/xdg/pr-workflow/profiles/b.json"; chmod 600 "$tmp"/xdg/pr-workflow/profiles/*
  user '{}'; PR_WORKFLOW_PROFILE=a run check; t "a profile's settings" 0 "ok: au-app[bot]"
  user "$S"; PR_WORKFLOW_PROFILE=b run check; t "a profile without them" 1 "isn't configured"
  PR_WORKFLOW_PROFILE=c run check; t "no such profile" 1 "no such file"
  chmod 620 "$tmp/xdg/pr-workflow/profiles/a.json"; PR_WORKFLOW_PROFILE=a run check; t "a profile others can write" 1 "writable by others"
  chmod 600 "$tmp/xdg/pr-workflow/profiles/a.json"; for v in xdg xdg/pr-workflow; do chmod 777 "$tmp/$v"; PR_WORKFLOW_PROFILE=a run check; t "others can write to $v" 1 "the folder $tmp/$v, above"; chmod 700 "$tmp/$v"; done
  chmod 1777 "$tmp/xdg/pr-workflow/profiles"; PR_WORKFLOW_PROFILE=a run check; t "others can write to the profiles folder" 1 "profiles isn't yours"; chmod 700 "$tmp/xdg/pr-workflow/profiles"
  PR_WORKFLOW_PROFILE=a run check; t "the profile again" 0 "ok: au-app[bot]"
  mkdir "$tmp/links"; ln -s "$pi" "$tmp/links/one"; ln -s one "$tmp/links/two"; out=$("$BASH" "$tmp/links/two" check 2>&1); rc=$?; t "started through links" 0 "ok: au-app[bot]"
  clean settings
}

part_check() {
  reset; run check; t "a good setup" 0 "ok: au-app[bot] on 3 repos, forks in forks"; is "check leaves no token" "$(live)" 0; clean check
  c() { run check; t "$1" 1 "$2"; has "$1 (verdict)" "$out" "isn't set up as agreed"; is "$1: tokens" "$(live)" 0; clean "$1"; reset; }
  jq -c '.permissions.administration = "write"' "$GH/app.au" > "$GH/x"; mv "$GH/x" "$GH/app.au"; c "author App with one right more" "the author App has more rights than agreed: administration: write"
  jq -c '.permissions.contents = "write"' "$GH/app.au" > "$GH/x"; mv "$GH/x" "$GH/app.au"; c "author App that may write code" "more rights than agreed: contents: write"
  jq -c '.[0].permissions.pull_requests = "write"' "$GH/inst.pu" > "$GH/x"; mv "$GH/x" "$GH/inst.pu"; c "push App with more on its installation" "the push App on forks has more rights than agreed: pull_requests: write"
  jq -c 'del(.permissions.workflows)' "$GH/app.pu" > "$GH/x"; mv "$GH/x" "$GH/app.pu"; c "push App without a right it needs" "lacks a right it needs: workflows: write"
  jq -c '. + [.[0] | .id = 8 | .account.login = "forks"]' "$GH/inst.au" > "$GH/x"; mv "$GH/x" "$GH/inst.au"; c "author App on the forks" "the author App is installed on forks, where it shouldn't be"
  inst o all "$PR" > "$GH/inst.pu"; c "push App on the repos" "the push App is installed on o, where it shouldn't be"
  inst o all "$AR" > "$GH/inst.au"; c "author App on all repos" "installed on all repositories of o"
  inst o selected "$AR" '"2026-01-01T00:00:00Z"' > "$GH/inst.au"; c "a suspended App" "the author App is suspended on o"
  echo o/r1 > "$GH/repos.au"; c "author App misses a repo" "the author App isn't installed on o/r3"
  echo forks/r1 > "$GH/repos.pu"; c "push App misses a fork" "the push App isn't installed on forks/r2"
  echo o/other >> "$GH/repos.au"; c "author App on one repo more" "the author App is installed on o/other too"
  echo forks/other >> "$GH/repos.pu"; c "push App on one fork more" "the push App is installed on forks/other too"
  echo '{"parent":{"full_name":"x/r2"}}' > "$GH/fork.r2"; c "a fork of another repo" "forks/r2 isn't a fork of o/r2"
  echo '{}' > "$GH/fork.r2"; c "a repo that is no fork" "forks/r2 isn't a fork of o/r2"
  echo o/r2 > "$GH/notadmin"; c "owner_login without admin rights" "owner_login me isn't an admin of o/r2"
  user "$(with '.author_login = "zz[bot]"')"; c "a login that doesn't match" "author_login is zz[bot], but the author App is au-app[bot]"
  user "$(with '.push_app_key_file = .author_app_key_file')"; c "the wrong key" "the push App can't sign in (HTTP 401"
  user "$(with '.author_app_key_file = "/nowhere"')"; c "no key file" "author_app_key_file: no such file"
  chmod 640 "$tmp/au key.pem"; c "a key others can read" "author_app_key_file: group or others can read"; chmod 600 "$tmp/au key.pem"
  : > "$GH/offline"; c "no network" "can't sign in (no answer from GitHub"
  # A signal while GitHub makes the token: the token isn't lost.
  local s; for s in TERM HUP; do for w in check "run -- $tmp/probe" "checkout o/r1 $tmp/sigco"; do
    echo $s > "$GH/signal"; out=$(sh -c 'echo $$ > "$GH/pid"; exec "$@"' x "$BASH" "$pi" $w 2>&1); rc=$?; is "SIG$s while minting: ${w%% *}" "$rc" 1; has "it says so" "$out" interrupted; [ -s "$GH/tokens" ] && ok || no "nothing was minted"; is "no token stays" "$(live)" 0; reset; done; done
}

# What a session sees; written by the command that run starts.
cat > "$tmp/probe" <<'EOS'
#!/bin/bash
{ echo "pid=$$ dir=$PR_IDENTITY_DIR umask=$(umask) lc=${LC_ALL-unset} tok=${GH_TOKEN-unset}${GITHUB_TOKEN-unset} args=$*"; } > "$OUT"
export -p | grep ' GIT_' > "$OUT.git"
[ -z "${HOLD:-}" ] || while [ ! -e "$OUT.stop" ]; do sleep 0.2; done
exit 7
EOS
chmod +x "$tmp/probe"; export OUT="$tmp/seen"
# hold: starts the probe under run in the background and waits for it; sets rpid and dir.
hold() { rm -f "$OUT" "$OUT.stop" "$OUT.git"; HOLD=1 "$BASH" "$pi" run -- "$tmp/probe" >"$tmp/hold.out" 2>&1 </dev/null & rpid=$!; till 20 test -s "$OUT.git" || no "the command didn't start: $(cat "$tmp/hold.out")"; dir=$(sed -n 's/.* dir=\([^ ]*\) .*/\1/p' "$OUT"); }
# who: whoami as the session runs it, with its git settings.
who() { out=$(. "$OUT.git"; GH_CONFIG_DIR="$dir/gh" "$BASH" "$pi" whoami --expect 'au-app[bot]' 2>&1); rc=$?; }
release() { : > "$OUT.stop"; wait "$rpid" 2>/dev/null; }
now_tok() { sed -n 's/^    oauth_token: //p' "$dir/gh/hosts.yml"; }
gone() { [ "$(live)" = 0 ]; }
ended() { [ -e "$dir/ended" ]; }
export PR_IDENTITY_POLL=1 PR_IDENTITY_RETRY=1 PR_IDENTITY_GRACE=1

part_run() {
  reset
  # With the sandbox, the way to the owner's SSH keys and password manager isn't in the session's environment.
  local e='printf "%s." "${SSH_AUTH_SOCK-}" "${OP_SERVICE_ACCOUNT_TOKEN-}" "${OP_CONNECT_TOKEN-}" "${OP_SESSION_a-}" "${OP_SESSION_b-}" "${OP_ACCOUNT-}"'
  left() { SSH_AUTH_SOCK=1 OP_SERVICE_ACCOUNT_TOKEN=2 OP_CONNECT_TOKEN=3 OP_SESSION_a=4 OP_SESSION_b=5 OP_ACCOUNT=6 run run -- bash -c "$e"; }
  left; is "without the sandbox the environment stays" "$out" 1.2.3.4.5.6.; user "$(with '.author_sandbox = "/x/sandbox.json"')"; left; is "with it these are gone" "$out" .....6.; till 10 gone; reset
  out=$(umask 022; unset LC_ALL; GH_TOKEN=owner GITHUB_TOKEN=owner "$BASH" "$pi" run -- "$tmp/probe" a "b c" 2>&1); rc=$?
  is "the command's own exit code" "$rc" 7; is "nothing printed" "$out" ""
  has "the caller's umask and locale, no token variable, the arguments" "$(cat "$OUT")" "umask=0022 lc=unset tok=unsetunset args=a b c"
  till 10 gone && ok || no "tokens live after the end"; clean run
  is "the author token's limits" "$(sed -n 's/^au //p' "$GH/minted" | jq -cS .)" "$(jq -ncS --argjson p "$AR" '{repositories:["r1","r2","r3"], permissions:($p | del(.metadata))}')"
  is "the push token's limits" "$(sed -n 's/^pu //p' "$GH/minted" | jq -cS .)" "$(jq -ncS --argjson p "$PR" '{repositories:["r1","r2","r3"], permissions:($p | del(.metadata))}')"
  out=$(i=x s=x token=x l=x u=x no=x; export i s token l u no; "$BASH" "$pi" run -- "$tmp/probe" 2>&1); till 10 gone; [ -e "$GH/envleak" ] && no "a token in a child's environment" || ok
  reset; echo 1 > "$GH/down.pu"; out=$(s=x; export s; "$BASH" "$pi" run -- "$tmp/probe" 2>&1); rc=$?; is "the push App gets no token" "$rc" 1; is "the other token is revoked" "$(live)" 0; [ -e "$GH/envleak" ] && no "a token in a child's environment at the failure" || ok; reset
  hold; is "the command is run's own process" "$(sed -n 's/^pid=\([0-9]*\) .*/\1/p' "$OUT")" "$rpid"
  is "only you can read the folder" "$(find "$dir" \( -perm -040 -o -perm -004 -o -perm -020 -o -perm -002 \) -print)" ""
  who; t "whoami" 0 "account: au-app[bot]"; has "whoami names the owner" "$out" "owner: me"
  out=$(GH_CONFIG_DIR="$dir/gh" "$BASH" "$pi" whoami --expect 'au-app[bot]' 2>&1); rc=$?; t "whoami where git lacks the identity" 1 "doesn't refuse a repo outside the forks"
  out=$(PR_IDENTITY_DIR="$dir" GH_TOKEN=owner "$BASH" "$pi" fork -- gh workflow run x 2>&1); rc=$?; t "fork" 0 "as pu-app[bot]: workflow run x"
  release; till 10 ended && ok || no "the helper didn't end"
  who; t "after the end gh fails" 1 "its sign-in fails"
  [ -n "$(now_tok)" ] && ok || no "gh's file lost its token (gh would look in the keychain)"
  # The ways a session ends.
  local s
  for s in KILL TERM HUP; do hold; kill -$s "$rpid"; wait "$rpid" 2>/dev/null; till 10 gone && ok || no "tokens live after SIG$s"; done
  # A start that fails leaves nothing.
  rm -rf "$tmp/state"; echo 1 > "$GH/down.pu"; rm -f "$OUT"; run run -- "$tmp/probe"; t "the push App can't sign in" 1 "can't sign in as the push App"; [ ! -e "$OUT" ] && ok || no "started anyway"
  is "its tokens" "$(live)" 0; is "its folder" "$(ls -A "$tmp/state/pr-workflow/identity")" ""; clean "failed start"
  printf 'machine api.x login a\nmachine\tgithub.com login me password p\n' > "$HOME/.netrc"; run run -- "$tmp/probe"; t "a .netrc with github.com" 1 ".netrc"; printf 'machine example.com login a password default1\n' > "$HOME/.netrc"; run run -- "$tmp/probe"; is "another .netrc" "$rc" 7; printf 'machine "github.com" login me\n' > "$HOME/.netrc"; run run -- "$tmp/probe"; t "a quoted one" 1 ".netrc"; rm "$HOME/.netrc"
  printf 'MACHINE GitHub.com login me\n' > "$HOME/.netrc"; run run -- "$tmp/probe"; t "one in capitals" 1 ".netrc"; rm "$HOME/.netrc"
  printf 'Default login me\n' > "$tmp/nrc"; NETRC="$tmp/nrc" run run -- "$tmp/probe"; t "the file NETRC names" 1 ".netrc"
  run run -- no-such-command; t "no such command" 1 "no command"
  # Old folders: one that ended more than a day ago goes, a running or fresh one stays.
  local r="$tmp/state/pr-workflow/identity"; mkdir -p "$r/s.oldold" "$r/s.runrun" "$r/s.newnew"; echo 999999 > "$r/s.oldold/pid"; echo $$ > "$r/s.runrun/pid"; echo 999999 > "$r/s.newnew/pid"; touch -t 202601010000 "$r/s.oldold" "$r/s.runrun"
  run run -- true; is "sweep" "$(ls -d "$r"/s.oldold "$r"/s.runrun "$r"/s.newnew 2>/dev/null | sed 's/.*s\.//' | tr '\n' ' ')" "newnew runrun "
  till 10 gone; clean "run, all of it"
}
part_past() {
  reset; local i
  # git settings that lead past the identity, in the user's settings (run) and in a clone's own (whoami).
  g() { git config --global "$1" "$2"; run run -- "$tmp/probe"; t "git setting $1" 1 "$3"; has "it names the reason" "$out" "past the identity"; hasnt "it names no login" "$out" s3cret; git config --global --unset "$1"; }
  g url.git@github.com:.insteadOf https://github.com/ "another address"; g url.https://me:s3cret@github.com/.insteadOf https://github.com/ "another address"; g url.ssh://x/.pushInsteadOf https:// "another address"
  g url.ssh://x/.insteadOf https://github.com/o/ "another address"; g url.ssh://x/.pushInsteadOf https://github.com/forks/r2 "another address"
  g url.https://me:s3cret@github.com/.insteadOf gh: "a login in its address"; g http.https://github.com/o/.extraHeader "A: s3cret" "a header of its own"
  g url.git@github.com:o/r1.git.insteadOf https://github.com/o/r1.git "another address"; g http.https://github.com/forks/r1.git.extraHeader "A: s3cret" "a header of its own"; g url.https://me:s3cret@github.com.insteadOf ghx "a login in its address"; g url.https://me@github.com/.insteadOf gh: "a login in its address"
  # A tool that fails counts as a refusal, not as "nothing found".
  mkdir -p "$tmp/nogrep"; printf '#!/bin/bash\ncase "$1" in -Eic) exit "$(cat "$GH/grepfail")" ;; esac\nexec "%s" "$@"\n' "$(command -v grep)" > "$tmp/nogrep/grep"; chmod +x "$tmp/nogrep/grep"; for i in 2 1; do echo $i > "$GH/grepfail"; PATH="$tmp/nogrep:$PATH" run run -- "$tmp/probe"; t "a search that fails with $i" 1 "can't be searched"; done
  mkdir -p "$tmp/nomatch"; printf '#!/bin/bash\ncase "$*" in *--get-urlmatch*) exit 128 ;; esac\nexec "%s" "$@"\n' "$realgit" > "$tmp/nomatch/git"; chmod +x "$tmp/nomatch/git"; PATH="$tmp/nomatch:$PATH" run run -- "$tmp/probe"; t "git can't tell the header" 1 "can't say which header"
  # Many settings after the one that matters.
  git config --global url.https://me:s3cret@github.com/.insteadOf gh:; cp "$HOME/.gitconfig" "$tmp/gc"; awk 'BEGIN {for (i = 0; i < 5000; i++) printf "[branch \"b%d\"]\n\tremote = x\n", i}' >> "$HOME/.gitconfig"; run run -- "$tmp/probe"; t "a long list of settings" 1 "a login in its address"; mv "$tmp/gc" "$HOME/.gitconfig"; git config --global --unset url.https://me:s3cret@github.com/.insteadOf
  mkdir "$tmp/tmpd"; out=$(cd "$tmp" && TMPDIR="$tmp/tmpd" "$BASH" "$pi" run -- "$tmp/probe" 2>&1); is "outside a repository" "$?" 7
  git config --global url.x:.insteadOf https://github.com/; out=$(cd "$tmp" && TMPDIR="$tmp/tmpd" "$BASH" "$pi" run -- "$tmp/probe" 2>&1); rc=$?; t "a rewrite, outside a repository" 1 "another address"; git config --global --unset url.x:.insteadOf
  git config --global safe.bareRepository explicit; out=$(cd "$tmp" && "$BASH" "$pi" run -- "$tmp/probe" 2>&1); is "with safe.bareRepository" "$?" 7; git config --global --unset safe.bareRepository
  is "no folder left behind" "$(ls -A "$tmp/tmpd")" ""
  GIT_DIR=$tmp/none run run -- "$tmp/probe"; is "a GIT_DIR that isn't there: the user's settings are asked" "$rc" 7
  # Harmless ones start as before: other hosts, SSH addresses made HTTPS, a short name for SSH.
  ok7() { git config --global "$1" "$2"; run run -- "$tmp/probe"; is "harmless: $1" "$rc" 7; git config --global --unset "$1"; }
  ok7 http.https://github.company.example/.extraHeader "A: b"; ok7 http.https://gist.github.com/.extraHeader "A: b"; ok7 credential.https://github.com/forks.helper store
  ok7 'http.https://*.com/.extraHeader' "A: b"; ok7 safe.bareRepository explicit; ok7 http.extraHeader "A: b"
  ok7 url.x:.insteadOf https://gitlab.com/; ok7 url.https://github.com/.insteadOf git@github.com:; ok7 url.git@github.com:.insteadOf gh:; ok7 http.https://gitlab.com/.extraHeader "A: b"
  cp "$HOME/.gitconfig" "$tmp/gc" 2>/dev/null; echo '[broken' >> "$HOME/.gitconfig"; run run -- "$tmp/probe"; t "settings git can't read" 1 "can't read its settings"; if [ -f "$tmp/gc" ]; then mv "$tmp/gc" "$HOME/.gitconfig"; else rm "$HOME/.gitconfig"; fi
  GIT_CONFIG_COUNT=x run run -- "$tmp/probe"; t "a malformed GIT_CONFIG_COUNT" 1 "can't read its settings"
  printf '#!/bin/bash\nunset GIT_CONFIG_COUNT; exec "%s" "$@"\n' "$realgit" > "$tmp/old/git"; chmod +x "$tmp/old/git"; PATH="$tmp/old:$PATH" run run -- "$tmp/probe"; t "git older than 2.31" 1 "needs git 2.31"
  hold; "$realgit" init -q "$tmp/clone"; "$realgit" -C "$tmp/clone" config url.git@github.com:.insteadOf https://github.com/
  w() { cd "$tmp/clone" || return; GIT_CONFIG=$tmp/none who; cd "$OLDPWD" || return; }
  w; t "whoami in a clone that rewrites" 1 "past the identity here"
  "$realgit" -C "$tmp/clone" config --unset url.git@github.com:.insteadOf; "$realgit" -C "$tmp/clone" remote add f https://github.com/forks/r1
  w; is "whoami in a good clone" "$rc" 0; "$realgit" -C "$tmp/clone" config remote.f.pushurl https://me:s3cret@GitHub.com/forks/r1; w; t "whoami with a login in a remote" 1 "a login in its address"; hasnt "it names no login" "$out" s3cret
  "$realgit" -C "$tmp/clone" config remote.f.pushurl https://ghp_s3cret@github.com/forks/r1; w; t "whoami with a token as the name" 1 "a login in its address"; hasnt "it names no token" "$out" s3cret; release
}
part_names() {
  reset; local s i
  # git that would go on to another source of a login, or only fails because it can't ask.
  mkdir -p "$tmp/nohelp"; printf '#!/bin/bash\ncase "$*" in "credential fill") cat "$GH/fill"; exit "$(cat "$GH/fillrc")" ;; esac\nexec "%s" "$@"\n' "$realgit" > "$tmp/nohelp/git"; chmod +x "$tmp/nohelp/git"
  rm -f "$OUT"; echo "password=owner" > "$GH/fill"; echo 0 > "$GH/fillrc"; PATH="$tmp/nohelp:$PATH" run run -- "$tmp/probe"; t "git finds another login" 1 "doesn't refuse a repo outside the forks"; hasnt "it isn't shown" "$out" "password"
  echo "fatal: could not read Username: terminal prompts disabled" > "$GH/fill"; echo 128 > "$GH/fillrc"; PATH="$tmp/nohelp:$PATH" run run -- "$tmp/probe"; t "git only can't ask" 1 "doesn't refuse a repo outside the forks"; [ ! -e "$OUT" ] && ok || no "started anyway"; till 10 gone && ok || no "tokens live after that refusal"
  # Names for commits that would win over the clone's.
  for s in GIT_AUTHOR_NAME GIT_AUTHOR_EMAIL GIT_COMMITTER_NAME GIT_COMMITTER_EMAIL; do out=$(export "$s=x"; "$BASH" "$pi" run -- "$tmp/probe" 2>&1); rc=$?; t "$s" 1 "$s is set"; done
  for s in Author.Name committer.email user.name; do GIT_CONFIG_COUNT=1 GIT_CONFIG_KEY_0=$s GIT_CONFIG_VALUE_0=x run run -- "$tmp/probe"; t "$s from the environment" 1 "GIT_CONFIG_KEY_0 sets a name"; done
  for s in include.path IncludeIf.gitdir:/.path; do GIT_CONFIG_COUNT=1 GIT_CONFIG_KEY_0=$s GIT_CONFIG_VALUE_0=/x run run -- "$tmp/probe"; t "$s from the environment" 1 "GIT_CONFIG_KEY_0 includes a settings file"; done
  # git reads the count as decimal, also with a zero in front.
  printf '#!/bin/bash\necho "$GIT_CONFIG_COUNT $(git config pr.k9) $(git config pr.k0)" > "$OUT"\n' > "$tmp/count"; chmod +x "$tmp/count"
  out=$(export GIT_CONFIG_COUNT=010; for i in 0 1 2 3 4 5 6 7 8 9; do export "GIT_CONFIG_KEY_$i=pr.k$i" "GIT_CONFIG_VALUE_$i=v$i"; done; "$BASH" "$pi" run -- "$tmp/count" 2>&1); is "a count of 010 ($out)" "$(cat "$OUT")" "14 v9 v0"
  for s in +1 " 1"; do GIT_CONFIG_COUNT=$s GIT_CONFIG_KEY_0=pr.k GIT_CONFIG_VALUE_0=x run run -- "$tmp/probe"; t "a count of '$s'" 1 "isn't a plain number"; done
  # A folder above the state folder that others can write to; with the sticky bit it is fine.
  mkdir -p "$tmp/open/in"; chmod 777 "$tmp/open"; XDG_STATE_HOME="$tmp/open/in" run run -- "$tmp/probe"; t "others can write above the state folder" 1 "the folder $tmp/open, above"; [ ! -e "$tmp/open/in/pr-workflow" ] && ok || no "made a folder there first"
  mkdir -p "$tmp/open/in/pr-workflow/identity"; chmod 755 "$tmp/open/in/pr-workflow/identity"; XDG_STATE_HOME="$tmp/open/in" run run -- "$tmp/probe"; is "nor is an existing one changed" "$(find "$tmp/open/in/pr-workflow/identity" -prune -perm 755)" "$tmp/open/in/pr-workflow/identity"
  mkdir "$tmp/safe"; for s in "$tmp/safe/none/../../open/up" "$tmp/safe/a"$'\n'"b"; do XDG_STATE_HOME=$s run run -- "$tmp/probe"; t "a path that leads elsewhere" 1 "a .. or a control character"; done; is "nothing is made for it" "$(ls -A "$tmp/safe" "$tmp/open" | tr '\n' ' ')" "$tmp/open: in  $tmp/safe: "
  chmod 1777 "$tmp/open"; XDG_STATE_HOME="$tmp/open/in" run run -- "$tmp/probe"; is "with the sticky bit" "$rc" 7
  # `check` finds the same, says how to repair it, and makes and changes nothing.
  chmod 777 "$tmp/open"; mkdir -p "$tmp/new"; XDG_STATE_HOME="$tmp/open/in" run check; t "check: others can write above the state folder" 1 "above $tmp/open/in/pr-workflow/identity, isn't yours or root's, or group or others can write to it (fix: chmod go-w $(printf %q "$tmp/open"))"; has "check: the verdict" "$out" "isn't set up as agreed"
  XDG_STATE_HOME="$tmp/new" run check; t "check: no state folder yet" 0 "ok: "; is "check makes none" "$(ls -A "$tmp/new")" ""
  mkdir -p "$tmp/new/pr-workflow"; : > "$tmp/new/pr-workflow/identity"; XDG_STATE_HOME="$tmp/new" run check; t "check: a file in its place" 1 "it isn't a folder of yours"
  rm "$tmp/new/pr-workflow/identity"; ln -s "$tmp/open" "$tmp/new/pr-workflow/identity"; XDG_STATE_HOME="$tmp/new" run check; t "check: a link in its place" 1 "it isn't a folder of yours"
  chmod 1777 "$tmp/open"
  ln -s "$tmp/open/in" "$tmp/tolink"; XDG_STATE_HOME="$tmp/tolink" run run -- "$tmp/probe"; is "a link above it" "$rc" 7; has "its real path is used" "$(cat "$OUT")" "dir=$tmp/open/in/"
  chmod 777 "$tmp/open"; XDG_STATE_HOME="$tmp/tolink" run run -- "$tmp/probe"; t "and checked" 1 "the folder $tmp/open, above"; till 10 gone
}

# The renewal, in four parts with a real margin each, so that a busy machine doesn't decide the result.
gh_works() { (who; [ "$rc" = 0 ]); }
other_token() { [ "$(now_tok)" != "$1" ]; }
revoked_one() { grep -q '^DELETE installation/token' "$GH/calls"; }
over() { local e; e=$(awk -v t="$1" '$1 == t {print $2}' "$GH/tokens"); [ "$(date +%s)" -ge "$e" ]; }
finish() { release; till 20 ended && ok || no "the helper didn't end"; is "tokens after the end" "$(live)" 0; out=""; clean "$1"; }
part_renew() {
  reset; echo 30 > "$GH/life"; hold; local a; a=$(now_tok)
  till 40 other_token "$a" && ok || no "the token wasn't renewed"; over "$a" && no "it was renewed only after its end" || ok
  till 20 revoked_one && ok || no "the replaced token wasn't revoked"
  till 40 over "$a"; gh_works && ok || no "gh fails after the first token's end"
  finish renew
}
# broken LABEL SET UNSET: renewals fail until the token has ended. The file keeps it, gh fails, and works again later.
broken() {
  reset; echo 12 > "$GH/life"; hold; local a; $2; a=$(now_tok)
  till 30 over "$a"; is "$1: the file keeps the old token" "$(now_tok)" "$a"; gh_works && no "$1: gh works with an ended token" || ok
  echo 3600 > "$GH/life"; $3; till 20 gh_works && ok || no "$1: didn't recover"
  finish "$1"
}
# The push App's new token reaches gh's file but not git's: it stays good, since one file holds it, until a retry works.
part_store() {
  reset; echo 30 > "$GH/life"; hold; pu() { grep -c '^pu ' "$GH/minted"; }; two() { [ "$(pu)" -ge 3 ]; }
  : > "$GH/nostore"; till 40 two && ok || no "no renewal"; sleep 1
  grep -q ghs_pu_ "$GH/revoked" && no "a token that gh's file may hold was revoked" || ok
  rm "$GH/nostore"; same() { [ "$(cat "$dir/push.token")" = "$(sed -n 's/^    oauth_token: //p' "$dir/push/hosts.yml")" ]; }; till 10 same && ok || no "the retry didn't store it"
  finish store
}
part_offline() { up() { rm "$GH/offline"; }; down() { : > "$GH/offline"; }; broken "no network" down up; }
part_cut() { up() { rm "$GH/cut"; }; down() { : > "$GH/cut"; }; broken "a cut-off answer" down up; }
# The machine sleeps past the token's end: the helper stands still, then renews at its next look at the clock.
part_sleep() { up() { kill -CONT "$(cat "$dir/helper")"; }; down() { kill -STOP "$(cat "$dir/helper")"; }; broken "sleep" down up; }

part_git() {
  reset; git config --global credential.helper '!f() { echo asked >> "$GH/machine-helper"; echo username=me; echo password=owner; }; f'
  cat > "$tmp/gitprobe" <<'EOS'
#!/bin/bash
fill() { printf 'protocol=%s\nhost=%s\npath=%s\n\n' "$1" "$2" "$3" | GIT_TERMINAL_PROMPT=0 git credential fill 2>&1; }
fill https github.com forks/r1.git > "$OUT.1"; fill https github.com Forks/r1 > "$OUT.2"; fill https github.com o/r1.git > "$OUT.3"; fill https github.com forks/../o/r1 > "$OUT.4"; fill https github.com forksx/r1 > "$OUT.5"
[ ! -e "$GH/machine-helper" ] && echo no > "$OUT.6"
fill https example.com a/b > "$OUT.7"; rm "$PR_IDENTITY_DIR/push.token"; fill https github.com forks/r1 > "$OUT.8"
export SSH_ASKPASS="$GH/ask"
chmod -x "$PR_IDENTITY_DIR/credential"; fill https github.com o/r1 > "$OUT.9"
mv "$PR_IDENTITY_DIR" "$PR_IDENTITY_DIR.away"; fill https github.com o/r1 > "$OUT.10"; fill https github.com forks/r1 > "$OUT.11"; mv "$PR_IDENTITY_DIR.away" "$PR_IDENTITY_DIR"
fill https nowhere.example a/b > "$OUT.12"
EOS
  printf '#!/bin/sh\necho asked >> "$GH/asked"; echo owner\n' > "$GH/ask"; chmod +x "$GH/ask"; git config --global core.askPass "$GH/ask"
  chmod +x "$tmp/gitprobe"; run run -- "$tmp/gitprobe"
  has "git to a fork" "$(cat "$OUT.1")" "password=ghs_pu_"; has "letter case" "$(cat "$OUT.2")" "password=ghs_pu_"
  local i; for i in 3 4 5 8 9 10 11; do hasnt "git elsewhere ($i)" "$(cat "$OUT.$i")" "password="; has "git is stopped ($i)" "$(cat "$OUT.$i")" "quit"; done
  is "the machine's helper isn't asked for github.com" "$(cat "$OUT.6")" no; has "it still serves other hosts" "$(cat "$OUT.7")" "password=owner"
  git config --global --unset credential.helper; till 10 gone; clean git
  # No askpass program either, where no helper answers. And a state path that needs quoting in every sh.
  XDG_STATE_HOME="$tmp/st á'\"\$x" run run -- "$tmp/gitprobe"; has "a state path with odd characters" "$(cat "$OUT.1")" "password=ghs_pu_"; has "it stops git elsewhere" "$(cat "$OUT.3")" "quit"
  hasnt "no login from an askpass program" "$(cat "$OUT.12")" "password="; [ ! -e "$GH/asked" ] && ok || no "an askpass program was asked"; till 10 gone; git config --global --unset core.askPass
}

part_whoami() {
  reset; local w=(whoami --expect 'au-app[bot]')
  run "${w[@]}"; t "nobody signed in" 1 "its sign-in fails"
  GH_TOKEN=owner run "${w[@]}"; t "the owner" 1 "gh works as me here, not as au-app[bot]"
  : > "$GH/wrapper"; : > "$GH/graphql-as-app"; run "${w[@]}"; t "a wrapper that switches per repo" 1 "does a gh wrapper switch accounts per repo? gh is $tmp/bin/gh"; rm "$GH/wrapper" "$GH/graphql-as-app"
  echo "ghs_au_x $(($(date +%s) + 99))" > "$GH/tokens"; : > "$GH/norights"; GH_TOKEN=ghs_au_x run "${w[@]}"; t "an answer without rights" 1 "can't read the rights"
  run whoami; t "no --expect" 1 "usage"; PR_IDENTITY_DIR="" run fork -- gh x; t "fork outside a session" 1 "only in a session"; run fork -- rm x; t "fork runs gh only" 1 "usage"; run nope; t "unknown command" 1 "unknown command"
}

part_checkout() {
  reset; local v g="$GH/git" c="$tmp/co"
  "$realgit" init -q -b main "$tmp/src" && "$realgit" -C "$tmp/src" -c user.name=x -c user.email=x@x commit -q --allow-empty -m 1
  mkdir -p "$g/o" "$g/forks"; "$realgit" clone -q --bare "$tmp/src" "$g/o/r1"; "$realgit" clone -q --bare "$tmp/src" "$g/forks/r1"
  "$realgit" -C "$g/forks/r1" branch gh-1; "$realgit" -C "$g/o/r1" branch gh-2
  out=$(umask 022; "$BASH" "$pi" checkout O/r1 "$c 1" --branch gh-1 2>&1); rc=$?; t "checkout" 0 "o/r1, branch gh-1 from forks/r1; pushes go to forks/r1"; clean checkout; is "one line and no error" "$(printf '%s\n' "$out" | wc -l | tr -d ' ')" 1; is "its token" "$(live)" 0
  is "origin" "$(git -C "$c 1" remote get-url origin)" "https://github.com/o/r1"; hasnt "pushing to origin is off" "$(git -C "$c 1" remote get-url --push origin)" github
  is "a push goes to the fork" "$(git -C "$c 1" config remote.pushDefault) $(git -C "$c 1" remote get-url --push fork)" "fork https://github.com/forks/r1"
  is "the commits' author" "$(git -C "$c 1" var GIT_AUTHOR_IDENT | sed 's/> .*/>/')" 'au-app[bot] <99+au-app[bot]@users.noreply.github.com>'
  is "in this clone only" "$(git config --global --get user.email)" ""; is "the branch" "$(git -C "$c 1" branch --show-current) $(git -C "$c 1" rev-parse --abbrev-ref '@{u}')" "gh-1 fork/gh-1"
  is "the caller's umask" "$(find "$c 1" -maxdepth 0 -perm 755)" "$c 1"
  run checkout o/r1 "$c 2" --branch gh-2; t "a branch only the repo has" 0 "branch gh-2 from o/r1"
  run checkout o/r1 "$c 3" --branch gh-3; t "a branch nobody has" 1 "no branch gh-3"; [ ! -e "$c 3" ] && ok || no "a failed checkout left its folder"
  run checkout o/r1 "$c 3"; t "without a branch" 0 "pushes go to forks/r1"; is "on main" "$(git -C "$c 3" branch --show-current)" main
  run checkout o/r1 "$c 3"; t "an existing folder" 1 "exists already"; [ -d "$c 3/.git" ] && ok || no "the existing folder is gone"
  # Someone else makes the folder while GitHub is asked: it isn't deleted.
  echo "$c 5" > "$GH/race"; run checkout o/r1 "$c 5"; t "a folder that appears meanwhile" 1 "can't create"; [ -e "$c 5/theirs" ] && ok || no "deleted a folder it didn't make"; rm "$GH/race"
  : > "$GH/tokens"; run checkout o/r1 "$tmp/no such/co"; t "no folder to make it in" 1 "no folder $tmp/no such"; [ ! -s "$GH/tokens" ] && ok || no "a token was made first"
  run checkout o/zz "$c 4"; t "another repo" 1 "isn't one of"; run checkout o/r1 "$c 4" --branch -x; t "a bad branch" 1 "bad branch"
  # Variables of a git hook: the other repository stays as it is.
  "$realgit" init -q -b main "$tmp/hooked"; cp "$tmp/hooked/.git/config" "$tmp/hooked.was"; GIT_DIR="$tmp/hooked/.git" GIT_WORK_TREE="$tmp/hooked" GIT_INDEX_FILE="$tmp/hooked/.git/index" GIT_CONFIG_PARAMETERS="'user.name'='me'" run checkout o/r1 "$c 6" --branch gh-1; t "inside a git hook" 0 "pushes go to forks/r1"
  is "the hook's repository is unchanged" "$(cat "$tmp/hooked/.git/config")" "$(cat "$tmp/hooked.was")"; is "the clone is set up" "$(git -C "$c 6" config remote.pushDefault) $(git -C "$c 6" branch --show-current)" "fork gh-1"
  # Whose name commits carry.
  git config --global author.name me; git config --global author.email me@x; git config --global committer.name me; git config --global committer.email me@x
  run checkout o/r1 "$c 7"; t "with a name for authors on the machine" 0 "pushes go to"; for v in AUTHOR COMMITTER; do is "$v" "$(git -C "$c 7" var GIT_${v}_IDENT | sed 's/> .*/>/')" 'au-app[bot] <99+au-app[bot]@users.noreply.github.com>'; done
  git config --global --remove-section author; git config --global --remove-section committer
  for v in GIT_AUTHOR_NAME GIT_AUTHOR_EMAIL GIT_COMMITTER_NAME GIT_COMMITTER_EMAIL; do out=$(export "$v=me@x"; "$BASH" "$pi" checkout o/r1 "$c 8" 2>&1); rc=$?; t "checkout with $v" 1 "another name than au-app[bot]"; [ ! -e "$c 8" ] && ok || no "left its folder"; done
  GIT_CONFIG_COUNT=1 GIT_CONFIG_KEY_0=committer.name GIT_CONFIG_VALUE_0=me run checkout o/r1 "$c 8"; t "a name from the environment's settings" 1 "another name than au-app[bot]"
  git config --global url.git@github.com:.pushInsteadOf https://github.com/; run checkout o/r1 "$c 4"; t "pushes rewritten to SSH" 1 "rewrites https://github.com"; [ ! -e "$c 4" ] && ok || no "left its folder"
  git config --global --remove-section url.git@github.com:; is "tokens" "$(live)" 0; clean "checkout, all of it"
}

part_session() {
  local v; reset; mkdir -p "$tmp/ws"
  s() { out=$("$BASH" "$ps" --state-dir "$tmp/ss" --window w --dir "$tmp/ws" --orchestrator orch "$@" 2>&1 </dev/null); rc=$?; }
  local a=(--role author --item https://github.com/o/r1/issues/1 --stop spec)
  s "${a[@]}"; t "an author gets the identity" 2 "bash $here/bin/pr-identity run -- claude --agent pr-workflow:pr-author"; has "after a check" "$out" "ok: au-app[bot]"; clean "pr-session"
  s --role intake; t "the intake doesn't" 2 "&& claude --agent"; hasnt "the intake isn't checked" "$out" "au-app"
  echo '{"slug":"other","permissions":{}}' > "$GH/app.au"; s "${a[@]}"; t "a failed check starts no author" 1 "no author is started"; s --role intake; is "and the intake as before" "$rc" 2
  user "$(with 'del(.owner_login)')"; s "${a[@]}"; t "a half-filled setup starts no author" 1 "owner_login is empty"; s --role orchestrator; is "and the orchestrator as before" "$rc" 2
  echo '{' > "$tmp/cfg/settings.json"; s "${a[@]}"; t "settings that can't be read start no author" 1 "can't be read as JSON"
  user '{}'; s "${a[@]}"; t "not configured: as before" 2 " claude --agent"; hasnt "no identity then" "$out" "pr-identity"
  rm "$tmp/cfg/settings.json"; mkdir -p "$tmp/elsewhere/lib" "$tmp/elsewhere/bin"; cp "$here"/lib/*.sh "$tmp/elsewhere/lib/"; cp "$ps" "$pi" "$tmp/elsewhere/bin/"
  out=$("$BASH" "$tmp/elsewhere/bin/pr-session" --state-dir "$tmp/ss" --window w --dir "$tmp/ws" --orchestrator orch "${a[@]}" 2>&1); rc=$?; t "no settings file, outside the plugin cache" 2 " claude --agent"
  # Through a link, a relative one too, for every role.
  mkdir "$tmp/links"; ln -s "$ps" "$tmp/links/one"; ln -s one "$tmp/links/two"; user '{}'
  for v in author intake; do out=$("$BASH" "$tmp/links/two" --state-dir "$tmp/ss" --window w --dir "$tmp/ws" --orchestrator orch --role $v --item https://github.com/o/r1/issues/1 --stop spec 2>&1); rc=$?; t "$v through links" 2 "claude --agent pr-workflow:pr-$v"; done
  # The window: the launcher runs it, and a session that can't sign in never starts.
  reset; printf '#!/bin/bash\necho "$GH_CONFIG_DIR" > "$OUT"\n' > "$tmp/bin/claude-stub"; chmod +x "$tmp/bin/claude-stub"
  PR_SESSION_CLAUDE="$tmp/bin/claude-stub" s "${a[@]}"; rm -f "$OUT"; bash -c "$(printf '%s\n' "$out" | tail -n 1)" >/dev/null 2>&1; has "the printed command works" "$(cat "$OUT")" "/pr-workflow/identity/s."
  : > "$GH/offline"; rm -f "$OUT"; bash -c "$(printf '%s\n' "$out" | tail -n 1)" >/dev/null 2>&1; [ ! -e "$OUT" ] && ok || no "started without a sign-in"
  # In tmux: the launcher the window runs starts the session with the identity, as the window's own process.
  reset; cat > "$tmp/bin/tmux" <<'EOS'
#!/bin/bash
case "$1 $*" in display*'#S'*) echo s ;; display*pane_id*) echo "%7 4242" ;; new-window*) echo "${!#}" > "$GH/window"; echo @9 ;; list-windows*window_id*) echo @9 ;; esac
EOS
  chmod +x "$tmp/bin/tmux"; rm -f "$OUT"
  printf '#!/bin/bash\necho "$$ $GH_CONFIG_DIR" > "$OUT"\n' > "$tmp/bin/claude-stub"
  TMUX=x PR_SESSION_WAIT=0 PR_SESSION_CLAUDE="$tmp/bin/claude-stub" s "${a[@]}"; t "tmux mode" 0 "started @9 w"
  sh -c 'echo $$ > "$GH/pid"; exec sh -c "exec $(cat "$GH/window")"' >/dev/null 2>&1; has "the window runs it with the identity" "$(cat "$OUT")" "/pr-workflow/identity/s."; is "as its own process" "$(cut -d' ' -f1 "$OUT")" "$(cat "$GH/pid")"
  # The window's environment isn't the caller's: the session reads the settings that were checked, set or not.
  printf '#!/bin/bash\necho "$HOME ${CLAUDE_CONFIG_DIR-unset} ${XDG_CONFIG_HOME-unset} ${PR_WORKFLOW_PROFILE-unset}" > "$OUT"\n' > "$tmp/bin/claude-stub"
  other() { HOME="$tmp/other" CLAUDE_CONFIG_DIR="$tmp/other" XDG_CONFIG_HOME="$tmp/other" PR_WORKFLOW_PROFILE=zz sh -c "$1" >/dev/null 2>&1; }
  export PR_SESSION_CLAUDE="$tmp/bin/claude-stub"
  TMUX=x PR_SESSION_WAIT=0 s "${a[@]}"; rm -f "$OUT"; other "$(cat "$GH/window")"; is "the window: set as checked" "$(cat "$OUT")" "$tmp/home $tmp/cfg $tmp/xdg unset"
  s "${a[@]}"; rm -f "$OUT"; other "$(printf '%s\n' "$out" | tail -n 1)"; is "the printed command: the same" "$(cat "$OUT")" "$tmp/home $tmp/cfg $tmp/xdg unset"
  s "${a[@]}"; rm -f "$OUT"; other "readonly PR_WORKFLOW_PROFILE; $(printf '%s\n' "$out" | tail -n 1)"; [ ! -e "$OUT" ] && ok || no "started though a variable couldn't be unset"
  user '{}'; PR_SESSION_CLAUDE=claude s "${a[@]}"; rm -f "$OUT"; printf 'shopt -s expand_aliases\nalias claude=%q\n%s\n' "$tmp/bin/claude-stub" "$(printf '%s\n' "$out" | tail -n 1)" > "$tmp/typed"; other "bash '$tmp/typed'"; is "an alias for claude still works" "$(cat "$OUT")" "$tmp/home $tmp/cfg $tmp/xdg unset"; user "$S"
  mkdir -p "$HOME/.claude"; cp "$tmp/cfg/settings.json" "$HOME/.claude/"
  out=$(unset CLAUDE_CONFIG_DIR XDG_CONFIG_HOME; TMUX=x PR_SESSION_WAIT=0 "$BASH" "$ps" --state-dir "$tmp/ss" --window w --dir "$tmp/ws" --orchestrator orch "${a[@]}" 2>&1); rm -f "$OUT"; other "$(cat "$GH/window")"; is "the window: unset as checked ($out)" "$(cat "$OUT")" "$tmp/home unset unset unset"
  out=$(cd "$tmp" && CLAUDE_CONFIG_DIR=cfg "$BASH" "$ps" --state-dir "$tmp/ss" --window w --dir "$tmp/ws" --orchestrator orch "${a[@]}" 2>&1); rm -f "$OUT"; other "$(printf '%s\n' "$out" | tail -n 1)"; is "a relative folder" "$(cat "$OUT")" "$tmp/home $tmp/cfg $tmp/xdg unset"
  # A resumed author (#117) has the identity too: the launcher is the start's but for the ID's option and the message.
  reset; printf '#!/bin/bash\n[ "$1" = agents ] && echo "[]"\n' > "$tmp/bin/claude-stub"; rm -rf "$tmp/ss"
  TMUX=x PR_SESSION_WAIT=0 s "${a[@]}"; v=$(ls -d "$tmp/ss/prompts"/w.*); cp "$v/launcher.sh" "$tmp/first"
  res() { out=$(TMUX=x PR_SESSION_WAIT=0 "$BASH" "$ps" --state-dir "$tmp/ss" --resume w 2>&1 </dev/null); rc=$?; }
  : > "$GH/calls"; res; t "resumed with the identity" 0 "started @9 w"; has "after a check" "$out" "ok: au-app[bot]"
  is "the same launcher" "$(cat "$v/launcher.sh")" "$(sed 's/ --session-id / --resume /; s/prompt\.md/resume.md/' "$tmp/first")"; has "with the identity" "$(cat "$v/launcher.sh")" "pr-identity run --"
  echo '{"slug":"other","permissions":{}}' > "$GH/app.au"; res; t "a failed check resumes no author" 1 "no author is started"; is "its ID stays recorded" "$(ls "$v")" "$(printf '%s\n' launcher.sh prompt.md resume.md session start)"
  unset PR_SESSION_CLAUDE; rm "$tmp/bin/tmux"
  # A profile carries the seven, empty when it has none.
  reset; user '{}'; mkdir -p "$tmp/xdg/pr-workflow/profiles"; chmod 700 "$tmp/xdg" "$tmp/xdg/pr-workflow" "$tmp/xdg/pr-workflow/profiles"; rm -f "$tmp"/xdg/pr-workflow/profiles/*
  local base='{gate_status:"", standing_merge:false, standing_triage:false, tracker_repo:"o/t"}' f="$tmp/xdg/pr-workflow/profiles/p.json"
  p() { out=$("$BASH" "$ps" --state-dir "$tmp/ss" --window p-w --dir "$tmp/ws" --orchestrator p-o --profile p --plugin-id pr-workflow@m "${a[@]}" 2>&1 </dev/null); rc=$?; }
  with ". + $base" > "$f"; chmod 600 "$f"; p; t "a profile with the identity" 2 "PR_WORKFLOW_PROFILE=p bash $here/bin/pr-identity run --"; has "its values are passed" "$out" 'fork_owner'
  with "del(.author_login, .author_app_client_id, .author_app_key_file, .push_app_client_id, .push_app_key_file, .fork_owner, .owner_login) + $base" > "$f"; user "$(with '.author_repos = "o/u" | .intake_repos = "o/u"')"; p; t "a profile without it, the user settings with it" 2 "PR_WORKFLOW_PROFILE=p claude"
  has "the empty values are passed" "$out" 'author_login\":\"\"'
  with ".fork_owner = \"\" | . + $base" > "$f"; p; t "a half-filled profile" 1 "fork_owner is empty"
  a=(--role intake); p; t "a faulty profile starts no role, as before" 1 "fork_owner is empty"
}

# Each part has a folder of its own, so they run side by side: the timed ones would take minutes one after another.
if [ -n "${PART:-}" ]; then "part_$PART"; echo "$pass $fail"; exit 0; fi
trap - EXIT; rm -rf "$tmp"
out=$(mktemp -d); trap 'rm -rf "$out"' EXIT
parts="settings check run past names renew store offline cut sleep git whoami checkout session"
for p in $parts; do PART=$p "$BASH" "$0" > "$out/$p" 2>&1 & done; wait
for p in $parts; do
  sed '$d' "$out/$p" | sed "s/^/[$p] /"; read -r a b <<< "$(tail -n 1 "$out/$p")"
  case "$a$b" in ''|*[!0-9]*) echo "FAIL: part $p broke off: $(tail -n 1 "$out/$p")"; a=0 b=1 ;; esac
  pass=$((pass + a)) fail=$((fail + b))
done
echo "pr-identity tests: $pass passed, $fail failed"
[ "$fail" = 0 ]

#!/bin/bash
# Offline tests of the author sandbox: the settings pr-session makes and what it refuses, and whoami's own try from
# inside. Claude Code's sandbox itself isn't here: "denied" is a file nobody can read.
# Run: bash plugins/pr-workflow/tests/test-author-sandbox.sh
# shellcheck disable=SC2015,SC2016
set -u
export LC_ALL=C
umask 022
here=$(cd "$(dirname "$0")/.." && pwd)
pi="$here/bin/pr-identity"
tmp=$(cd -P "$(mktemp -d)" && pwd) && [ -n "$tmp" ] || exit 1
trap 'chmod -R u+rwX "${tmp:?}"; rm -rf "${tmp:?}"' EXIT
mkdir -p "$tmp/bin" "$tmp/home" "$tmp/cfg" "$tmp/ws/.claude" "$tmp/xdg/pr-workflow" "$tmp/keys" "$tmp/co" "$tmp/t"
export HOME="$tmp/home" CLAUDE_CONFIG_DIR="$tmp/cfg" XDG_CONFIG_HOME="$tmp/xdg" XDG_STATE_HOME="$tmp/state" STUB="$tmp/stub" GIT_CONFIG_NOSYSTEM=1 PR_SESSION_TMP="$tmp/t"
unset PR_WORKFLOW_PROFILE GH_TOKEN GITHUB_TOKEN GH_CONFIG_DIR TMUX PR_IDENTITY_DIR SSH_AUTH_SOCK PR_WORKFLOW_SANDBOX_PLACES PR_WORKFLOW_TMPDIR CLAUDE_ENV_FILE GIT_CONFIG_COUNT
pass=0 fail=0
ok() { pass=$((pass+1)); }
no() { fail=$((fail+1)); echo "FAIL: $1"; }
is() { [ "$2" = "$3" ] && ok || no "$1: got '$2', want '$3'"; }
has() { case "$2" in *"$3"*) ok ;; *) no "$1: no '$3' in: $2" ;; esac; }
hasnt() { case "$2" in *"$3"*) no "$1: '$3' in: $2" ;; *) ok ;; esac; }

# A copy of the plugin whose `pr-identity check` passes: GitHub isn't here.
cp -R "$here" "$tmp/plugin"
printf '#!/bin/bash\n[ "$1" = check ] && { echo checked >> "$STUB/check"; [ ! -e "$STUB/swap" ] || . "$STUB/swap"; exit 0; }\n[ "$1" = run ] && { echo ran >> "$STUB/ran"; env > "$STUB/env"; exit 0; }\nexit 9\n' > "$tmp/plugin/bin/pr-identity"
ps="$tmp/plugin/bin/pr-session"
# claude: only the plugin list.
rv="$tmp/cache/m/independent-review/0.7.0"; mkdir -p "$rv/skills/independent-review/scripts"
script="$rv/skills/independent-review/scripts/container-test.sh"; printf '#!/bin/bash\n' > "$script"; chmod +x "$script"
printf '#!/bin/bash\n[ "$*" = "plugin list --json" ] || exit 9\n[ ! -e "$STUB/nolist" ] || exit 1\ncat "$STUB/plugins"\n' > "$tmp/bin/claude"
# ssh-add: no agent, unless the stub's file names the socket. security, git's keychain helper and gh: refused, unless told.
printf '#!/bin/bash\ngrep -Fxq -- "$SSH_AUTH_SOCK" "$STUB/agents" 2>/dev/null && exit 1\nexit 2\n' > "$tmp/bin/ssh-add"
printf '#!/bin/bash\n[ -e "$STUB/keychain" ]\n' > "$tmp/bin/security"
printf '#!/bin/bash\n[ -e "$STUB/helper" ] && printf "username=x\\npassword=s3cret\\n"\n' > "$tmp/bin/git-credential-osxkeychain"
printf '#!/bin/bash\ncase "$*" in *"auth token"*) [ -e "$STUB/ghtoken" ] && echo s3cret ;; *) echo "no GitHub here" >&2; exit 1 ;; esac\n' > "$tmp/bin/gh"
# A PATH of the system's folders only, because a start follows every linked tool on it. What isn't there gets a wrapper.
for t in jq git realpath perl openssl; do x=$(command -v "$t") || continue; [ -n "$(PATH=/usr/bin:/bin:/usr/sbin:/sbin command -v "$t")" ] || printf '#!/bin/bash\nexec "%s" "$@"\n' "$x" > "$tmp/bin/$t"; done
chmod +x "$tmp"/bin/*; export PATH="$tmp/bin:/usr/bin:/bin:/usr/sbin:/sbin"

sbf="$tmp/xdg/pr-workflow/sandbox.json"
S=$(jq -nc --arg t "$tmp" '{author_repos:"o/r", intake_repos:"o/r", gate_app_client_id:"Iv1.g", gate_app_key_file:($t + "/keys/gate.pem"), author_login:"au-app[bot]", author_app_client_id:"Iv1.au", author_app_key_file:($t + "/keys/au.pem"),
  push_app_client_id:"Iv1.pu", push_app_key_file:($t + "/keys/pu.pem"), fork_owner:"forks", owner_login:"me", author_sandbox:($t + "/xdg/pr-workflow/sandbox.json")}')
user() { jq -nc --argjson o "$1" '{pluginConfigs: {"pr-workflow@m": {options: $o}}}' > "$tmp/cfg/settings.json"; }
with() { printf '%s' "$S" | jq -c "$1"; }
plugins() { jq -nc --arg p "$rv" "[{id:\"pr-workflow@m\",version:\"9\",enabled:true}, {id:\"independent-review@m\",version:\"0.7.0\",enabled:true,installPath:\$p}] | $1" > "$STUB/plugins"; }
reset() {
  local k
  rm -rf "${tmp:?}/stub" "${tmp:?}/state" "${tmp:?}/home" "${tmp:?}/ws/.claude" "${tmp:?}/keys"; mkdir -p "$STUB" "$HOME" "$tmp/ws/.claude" "$tmp/keys"
  for k in gate au pu; do echo MADE-UP > "$tmp/keys/$k.pem"; chmod 600 "$tmp/keys/$k.pem"; done
  user "$S"; plugins .; rm -f "$sbf"; echo '{}' > "$sbf"; chmod 600 "$sbf"
}
s() { out=$("$BASH" "$ps" --state-dir "$tmp/ss" --window w --dir "$tmp/ws" --orchestrator orch "$@" 2>&1 </dev/null); rc=$?; }
A=(--role author --item https://github.com/o/r/issues/1 --stop spec)
# conf: the settings of the printed command, as JSON.
conf() { local q; q=$(printf '%s\n' "$out" | tail -n 1 | sed 's/.*--settings \(.*\) --no-chrome.*/\1/'); eval "printf '%s' $q"; }
# own: the author's temporary folder, as the printed command names it.
own() { printf '%s\n' "$out" | tail -n 1 | sed -n 's/.*PR_WORKFLOW_TMPDIR=\([^ ]*\) .*/\1/p'; }
j() { printf '%s' "$c" | jq -r "$1"; }
refuses() { s "${A[@]}"; is "$1 (exit): $out" "$rc" 1; has "$1" "$out" "$2"; hasnt "$1: no command" "$out" "--settings"; [ ! -e "$STUB/check" ] && ok || no "$1: GitHub was asked first"; reset; }

# --- What an author gets.
part_gets() {
  local x h p places l r a c
  reset; mkdir -p "$HOME/.ssh" "$HOME/.config/gh" "$tmp/dot"; echo k > "$tmp/dot/id"; ln -s "$tmp/dot/id" "$HOME/.ssh/id"
  mv "$tmp/keys/au.pem" "$tmp/dot/real.pem"; ln -s "$tmp/dot/real.pem" "$tmp/keys/au.pem"
  echo '{"hosts":["proxy.golang.org","*.example.com:443"],"write":["~/Library/Caches/go-build","/opt/x/"],"local_ports":true,"protect":["~/notes"]}' > "$sbf"
  s "${A[@]}" --checkout "$tmp/co"; is "it starts: $out" "$rc" 2; c=$(conf)
  is "the sandbox's switches" "$(j '.sandbox | [.enabled, .failIfUnavailable, .allowUnsandboxedCommands, .enableWeakerNetworkIsolation, .network.strictAllowlist, .network.allowLocalBinding] | map(tostring) | join(" ")')" "true true false true true true"
  is "the one exclusion" "$(j '.sandbox.excludedCommands | tojson')" "[\"$script *\"]"
  x=$(own); is "its allow rules, no more" "$(j '.permissions.allow | tojson')" "[\"Bash($script *)\",\"Edit(/$x/**)\"]"
  is "writing" "$(j '.sandbox.filesystem.allowWrite | tojson')" "[\"$HOME/Library/Caches/go-build\",\"/opt/x\",\"$x\"]"
  h=$(j '.sandbox.network.allowedDomains[]'); for x in github.com api.github.com productionresultssa0.blob.core.windows.net productionresultssa199.blob.core.windows.net proxy.golang.org '*.example.com:443'; do grep -Fxq -- "$x" <<< "$h" && ok || no "host $x is missing"; done
  is "no other host" "$(wc -l <<< "$h" | tr -d ' ')" 144
  places="$tmp/keys/gate.pem $tmp/keys/au.pem $tmp/dot/real.pem $tmp/keys/pu.pem $HOME/.ssh $tmp/dot/id $HOME/.config/gh $tmp/xdg/gh $HOME/.netrc $HOME/.git-credentials $HOME/.config/git/credentials $tmp/xdg/git/credentials $HOME/.local/share/containers/podman/machine $HOME/notes"
  [ "$(uname -s)" != Darwin ] || places="$places $HOME/Library/Keychains"
  for p in $places; do
    is "$p is closed to commands" "$(j ".sandbox.filesystem.denyRead | index(\"$p\") != null")" true
    is "$p is closed to the Read tool" "$(j "[\"Read(/$p)\", \"Read(/$p/**)\"] - .permissions.deny | length")" 0
  done
  for p in "$tmp/plugin" "$rv"; do is "the code that runs outside can't be edited: $p" "$(j ".permissions.deny | index(\"Edit(/$p/**)\") != null")" true; done
  is "the sandbox file can't be edited" "$(j ".permissions.deny | index(\"Edit(/$sbf)\") != null")" true
  is "what was denied before still is" "$(j '.permissions.deny | index("Agent(pr-intake)") != null')" true
  is "the checkout is a working folder" "$(j '.permissions.additionalDirectories | tojson')" "[\"$tmp/co\"]"
  l=$(printf '%s\n' "$out" | tail -n 1 | sed -n 's/.*PR_WORKFLOW_SANDBOX_PLACES=\([^ ]*\) .*/\1/p'); is "the session gets the list" "$(sort "$l")" "$(j '.sandbox.filesystem.denyRead[]' | sort)"
  reset; s "${A[@]}"; c=$(conf); is "an empty sandbox file" "$(j '[(.sandbox.filesystem.allowWrite | length), .sandbox.network.allowLocalBinding, (.sandbox.network.allowedDomains | length)] | tojson')" "[1,false,142]"
  s "${A[@]}" --full-start; is "a full start" "$rc" 2; has "a full start has it too" "$out" "failIfUnavailable"
  XDG_DATA_HOME="$tmp/data" s "${A[@]}"; has "a moved folder of Podman's" "$out" "$tmp/data/containers/podman/machine"
  GH_CONFIG_DIR="$tmp/mygh" s "${A[@]}"; has "a moved gh folder" "$out" "$tmp/mygh"
  # What a folder is follows from the setting that names it, not from how its path looks.
  GH_CONFIG_DIR="$tmp/pr-workflow/identity/s.own/gh" s "${A[@]}"; has "a gh folder that looks like a session's" "$out" "$tmp/pr-workflow/identity/s.own/gh"
  PR_IDENTITY_DIR="$tmp/s.1" GH_CONFIG_DIR="$tmp/s.1/gh" s "${A[@]}"; hasnt "a session's own isn't protected" "$out" "$tmp/s.1/gh"
  for x in "$tmp/profiles/c" "$tmp/pr-workflow/profiles/x.json"; do
    mkdir -p "$x"; cp "$tmp/cfg/settings.json" "$x/"; CLAUDE_CONFIG_DIR=$x s "${A[@]}"; is "the config folder $x: $out" "$rc" 2; c=$(conf)
    is "its keys are closed" "$(j "[\"$tmp/keys/gate.pem\", \"$tmp/keys/au.pem\", \"$tmp/keys/pu.pem\"] - .sandbox.filesystem.denyRead | length")" 0
  done
  is "a key of the identity that wasn't found" "$(. "$here/lib/author-sandbox.sh"; ID_push_app_key_file=/x/pu.pem; sb_keys || echo "$SB_ERROR" | grep -c /x/pu.pem)" 1
  s "${A[@]}"; c=$(conf); mkdir -p "$tmp/state"; for p in "$tmp/xdg/pr-workflow/profiles" "$tmp/ss" "$tmp/state/pr-workflow"; do is "can't be edited, also without a profile: $p" "$(j ".permissions.deny | map(select(. == \"Edit(/$p/**)\")) | length")" 1; done
  if [ "$(uname -s)" = Darwin ] && [ -d "/System/Volumes/Data$tmp/co" ]; then s "${A[@]}" --checkout "/System/Volumes/Data$tmp/co"; c=$(conf); x=$(cat "$(printf '%s\n' "$out" | tail -n 1 | sed 's/.*"$(cat \(.*\))".*/\1/')"); has "a second name: the session is told the name it is granted" "$x" "checkout: $(j '.permissions.additionalDirectories[0]')"$'\n'; fi

  if [ -L /tmp ]; then echo '{"write":["/tmp"]}' > "$sbf"; s "${A[@]}"; c=$(conf); is "a folder behind a link that root owns, by its real path" "$(j '.sandbox.filesystem.allowWrite[0]')" /private/tmp; reset; fi
  ln -s "$tmp/later" "$HOME/.netrc"; s "${A[@]}"; c=$(conf); is "what a link that leads nowhere names" "$(j ".sandbox.filesystem.denyRead | index(\"$tmp/later\") != null")" true
  mkdir -p "$HOME/.ssh" "$tmp/n1" "$tmp/n2"; echo k > "$tmp/n2/key"; ln -s "$tmp/n1" "$HOME/.ssh/d"; ln -s "$tmp/n2/key" "$tmp/n1/k"; s "${A[@]}"; c=$(conf); is "a link behind a link" "$(j ".sandbox.filesystem.denyRead | index(\"$tmp/n2/key\") != null")" true
  ln -s "$tmp/xdg/pr-workflow" "$HOME/cf"; user "$(with ".author_sandbox = \"$HOME/cf/sandbox.json\"")"; s "${A[@]}"; c=$(conf); is "a sandbox file behind a linked folder is denied both ways" "$(j "[\"Edit(/$HOME/cf/sandbox.json)\", \"Edit(/$sbf)\"] - .permissions.deny | length")" 0; reset
  out=$(cd "$tmp" && XDG_CONFIG_HOME=nosuch "$BASH" "$ps" --state-dir "$tmp/ss" --window w --dir "$tmp/ws" --orchestrator o "${A[@]}" 2>&1); is "a relative config folder that isn't there: $out" "$?" 2; c=$(conf); is "it is made absolute" "$(j ".sandbox.filesystem.denyRead | index(\"$tmp/nosuch/gh\") != null")" true

  # Who isn't affected. A start's own folder has a random name.
  same() { sed 's/w\.[A-Za-z0-9]*/w/g' <<< "$1"; }
  for r in intake orchestrator; do s --role $r; is "$r starts" "$rc" 2; hasnt "$r has no sandbox" "$out" andbox; a=$out; user "$(with 'del(.author_sandbox)')"; s --role $r; is "$r starts the same without the setting" "$(same "$out")" "$(same "$a")"; reset; done
  user "$(with 'del(.author_sandbox)')"; s "${A[@]}"; is "an author without the setting" "$rc" 2; hasnt "no sandbox" "$out" andbox; hasnt "no allow rule" "$out" '"allow'
  user "$(with '.author_sandbox = ""')"; echo '{"sandbox":{}}' > "$tmp/ws/.claude/settings.json"; rm "$STUB/plugins"; s "${A[@]}"; is "nothing of it is checked then" "$rc" 2; hasnt "empty: no sandbox" "$out" andbox; reset
  : > "$tmp/cfg/settings.json"; s "${A[@]}"; is "empty user settings: $out" "$rc" 2; hasnt "empty user settings: no sandbox" "$out" andbox; reset
  user "$(with '.author_sandbox = 5')"; s --role intake; is "a wrong value stops authors only" "$rc" 2
}

# --- What refuses the start.
part_file() {
  reset
  user "$(with '.author_sandbox = 5')"; refuses "a value that is no text" "must be a string"
  user "$(with '.author_sandbox = "x.json"')"; refuses "a relative path" "must be an absolute path"
  user "$(with 'del(.author_login, .author_app_client_id, .author_app_key_file, .push_app_client_id, .push_app_key_file, .fork_owner, .owner_login)')"; refuses "without the identity" "needs the author identity"
  jq -nc --argjson o "$S" '{pluginConfigs: {"pr-workflow@m": {options: $o}, "pr-workflow@n": {options: ($o + {author_sandbox:""})}}}' > "$tmp/cfg/settings.json"; refuses "two entries that differ" "differ in author_sandbox"
  rm "$sbf"; refuses "no sandbox file" "no such file"
  rm "$sbf"; echo '{}' > "$tmp/other.json"; ln -s "$tmp/other.json" "$sbf"; refuses "a linked one" "a link"
  chmod 620 "$sbf"; refuses "one that others can write" "writable by others"
  chmod 777 "$tmp/xdg"; s "${A[@]}"; is "a folder above that others can write" "$rc" 1; has "it says which" "$out" "$tmp/xdg"; chmod 755 "$tmp/xdg"; reset
  bad() { printf '%s' "$1" > "$sbf"; refuses "sandbox file $1" "$2"; }
  bad '{' "can't be read as JSON"; bad '' "not one JSON object"; bad '[]' "not one JSON object"; bad '{} {}' "not one JSON object"
  bad '{"host":[]}' 'unknown key "host"'; bad '{"hosts":"x.y"}' "hosts must be a list"; bad '{"hosts":["*"]}' "isn't a host name"; bad '{"hosts":["a b.c"]}' "isn't a host name"; bad '{"hosts":[5]}' "isn't a host name"; bad '{"hosts":["localhost"]}' "isn't a host name"; bad '{"hosts":["a.b\nc.d"]}' "isn't a host name"; bad '{"hosts":["a.b\n"]}' "isn't a host name"
  bad '{"local_ports":"yes"}' "local_ports must be true or false"
}
part_paths() {
  reset
  bad() { printf '%s' "$1" > "$sbf"; refuses "sandbox file $1" "$2"; }
  bad '{"write":["x"]}' "starts with / or ~/"; bad '{"protect":[5]}' "is no text"; bad '{"write":["/a/../b"]}' "isn't a plain path"; bad '{"write":["/a*"]}' "as a pattern"; bad '{"protect":["/a[b"]}' "as a pattern"; bad '{"protect":["/a\tb"]}' "starts with / or ~/"; bad '{"protect":["/a\n"]}' "starts with / or ~/"
  bad '{"write":["/"]}' "too wide"; bad '{"write":["~/"]}' "too wide"; bad "{\"write\":[\"$tmp\"]}" "too wide"
  bad '{"protect":["/"]}' "place / is too wide"; bad '{"protect":["~/"]}' "too wide"; mkdir "$HOME/priv"; ln -s "$HOME" "$HOME/priv/h"; bad '{"protect":["~/priv"]}' "is too wide"
  bad '{"write":["~/.ssh/x"]}' "must not change"; bad '{"write":["~/.config"]}' "must not change"; bad "{\"write\":[\"$tmp/xdg/pr-workflow\"]}" "must not change"; bad "{\"write\":[\"$tmp/state\"]}" "must not change"; bad "{\"write\":[\"$tmp/cfg/x\"]}" "must not change"; bad '{"write":["~/a"],"protect":["~/a/b"]}' "must not change"
  ln -s "$tmp/keys" "$HOME/l"; bad '{"write":["~/l"]}' "must not change"
  ln -s "$tmp/nowhere" "$HOME/l"; bad '{"write":["~/l"]}' "leads nowhere"
  mkdir "$tmp/g*" "$tmp/d"$'\n'; for x in "g*" "d"$'\n'; do ln -s "$tmp/$x" "$HOME/q"; bad '{"write":["~/q"]}' "as a pattern"; done
  mkdir -p "$tmp/dots"; mv "$tmp/cfg/settings.json" "$tmp/dots/s.json"; ln -s "$tmp/dots/s.json" "$tmp/cfg/settings.json"; echo "{\"write\":[\"$tmp/dots\"]}" > "$sbf"; s "${A[@]}"; is "the folder a linked settings file is in" "$rc" 1; has "it says so" "$out" "must not change"; rm "$tmp/cfg/settings.json"; reset
  # A link through which one of the places is named, in a folder that commands can write.
  mkdir -p "$tmp/hop"; hop() { echo "{\"write\":[\"$tmp/hop\"]}" > "$sbf"; s "${A[@]}"; is "a link to $1 in a write folder: $out" "$rc" 1; has "$1" "$out" "must not change"; rm "$tmp/hop/l"; reset; }
  ln -s "$tmp/keys" "$tmp/hop/l"; user "$(with ".gate_app_key_file = \"$tmp/hop/l/gate.pem\"")"; hop "a key"
  ln -s "$tmp/xdg/pr-workflow" "$tmp/hop/l"; user "$(with ".author_sandbox = \"$tmp/hop/l/sandbox.json\"")"; hop "the sandbox file"
  ln -s "$rv" "$tmp/hop/l"; plugins ".[1].installPath = \"$tmp/hop/l\""; hop "the review plugin"
  mkdir "$HOME/.ssh"; echo c > "$tmp/config"; ln -s "$tmp/config" "$tmp/hop/l"; ln -s "$tmp/hop/l" "$HOME/.ssh/config"; hop "what a link in a protected folder goes through"
  # The same file under two names that are both real paths: only what is on the disk shows it.
  ln "$tmp/keys/gate.pem" "$tmp/other-name"; bad "{\"write\":[\"$tmp/other-name\"]}" "must not change"; rm "$tmp/other-name"
  # A link on the way counts by the folder it lies in: a folder beside the link's own, or the one it leads to, may be used.
  mkdir -p "$tmp/far/k" "$tmp/far/w"; ln -s "$tmp/far" "$tmp/near"; mv "$tmp/keys/gate.pem" "$tmp/far/k/"; user "$(with ".gate_app_key_file = \"$tmp/near/k/gate.pem\"")"
  echo "{\"write\":[\"$tmp/far/w\"]}" > "$sbf"; s "${A[@]}"; is "a folder beside a key that is named through a link: $out" "$rc" 2
  echo "{\"write\":[\"$tmp/far\"]}" > "$sbf"; s "${A[@]}"; is "the folder above that key" "$rc" 1; reset
  # Neither is there yet: the missing rest is compared without letter case, and what can't be told apart is refused.
  bad '{"write":["~/.NETRC"]}' "must not change"; bad '{"write":["~/.netrc/x"]}' "must not change"; bad '{"write":["~/zväzok"]}' "must not change"
  echo '{"write":["~/.netrc2"]}' > "$sbf"; s "${A[@]}"; is "another missing name in the same folder: $out" "$rc" 2; reset
  # The path that was checked is the one that is used, also when it becomes a link during GitHub's check.
  mkdir "$tmp/one"; echo "{\"write\":[\"$tmp/one\"]}" > "$sbf"
  printf 'rmdir %q; ln -s %q %q\n' "$tmp/one" "$tmp/keys" "$tmp/one" > "$STUB/swap"
  s "${A[@]}"; is "a folder that is swapped during the start: $out" "$rc" 2; c=$(conf); is "the checked folder to write in" "$(j '.sandbox.filesystem.allowWrite | tojson')" "[\"$tmp/one\",\"$(own)\"]"
  # The start folder has to be the checked one when the session starts too: the launcher in tmux has the same line (below).
  reset; mkdir "$tmp/sd" "$tmp/sd2"; s "${A[@]}" --dir "$tmp/sd"; c=$(printf '%s\n' "$out" | tail -n 1)
  (eval "$c") >/dev/null 2>&1; is "the checked folder starts" "$(cat "$STUB/ran" 2>/dev/null)" ran; rm -f "$STUB/ran"
  rmdir "$tmp/sd"; ln -s "$tmp/sd2" "$tmp/sd"; x=$(eval "$c" 2>&1); has "a swapped one doesn't" "$x" "no longer the one that was checked"; [ ! -e "$STUB/ran" ] && ok || no "it started all the same"
  rm "$tmp/sd"; reset
  mkdir "$tmp/tb"; printf '#!/bin/bash\ncase "$1" in new-window) for l; do :; done; cp "${l#bash }" "$STUB/launcher"; echo @9 ;; list-windows|list-panes) exit 1 ;; display) echo sess ;; esac\n' > "$tmp/tb/tmux"; chmod +x "$tmp/tb/tmux"
  mkdir "$tmp/sd"; out=$(PATH="$tmp/tb:$PATH" TMUX=x TMUX_PANE=%1 PR_SESSION_CLAUDE_PID=none "$BASH" "$ps" --state-dir "$tmp/ss" --window w --dir "$tmp/sd" --orchestrator orch "${A[@]}" 2>&1 </dev/null)
  has "a window that closed at once" "$out" "start folder no longer the one that was checked"
  rm -f "$STUB/ran"; (cd "$tmp/sd" && bash "$STUB/launcher") >/dev/null 2>&1; is "the launcher in the checked folder" "$(cat "$STUB/ran" 2>/dev/null)" ran
  rm -f "$STUB/ran"; rmdir "$tmp/sd"; ln -s "$tmp/sd2" "$tmp/sd"; x=$(bash "$STUB/launcher" 2>&1); is "the launcher when the folder is another" "$?" 1; rm "$tmp/sd"; has "it says why" "$x" "no longer the one that was checked"; [ ! -e "$STUB/ran" ] && ok || no "the launcher started in another folder"; reset
  # A resumed author (#117) has the sandbox too: the launcher is the start's but for the ID's option and the message.
  mkdir "$tmp/tr" "$tmp/sr"; printf '#!/bin/bash\ncase "$1 $*" in new-window*|list-windows*window_id*) echo @9 ;; display*pane_id*) echo "%%7 4242" ;; display*) echo sess ;; esac\n' > "$tmp/tr/tmux"
  printf '#!/bin/bash\n[ "$1" = agents ] && { echo "[]"; exit; }\nexec "%s" "$@"\n' "$tmp/bin/claude" > "$tmp/tr/claude"; chmod +x "$tmp/tr/tmux" "$tmp/tr/claude"
  tr_() { out=$(PATH="$tmp/tr:$PATH" TMUX=x PR_SESSION_WAIT=0 "$BASH" "$ps" --state-dir "$tmp/sr" "$@" 2>&1 </dev/null); rc=$?; }
  tr_ --window w --dir "$tmp/ws" --orchestrator orch "${A[@]}"; is "a start to resume: $out" "$rc" 0; x=$(ls -d "$tmp/sr/prompts"/w.*); cp "$x/launcher.sh" "$tmp/first"; cp "$x/protected" "$tmp/first.p"
  tr_ --resume w; is "resumed in the sandbox: $out" "$rc" 0; has "it has the sandbox" "$(cat "$x/launcher.sh")" failIfUnavailable
  is "the same launcher" "$(cat "$x/launcher.sh")" "$(sed 's/ --session-id / --resume /; s/prompt\.md/resume.md/' "$tmp/first")"; is "the same protected places" "$(cat "$x/protected")" "$(cat "$tmp/first.p")"
  echo '{"sandbox":{"enabled":false}}' > "$tmp/ws/.claude/settings.json"; tr_ --resume w; is "a loosened sandbox: no resume: $out" "$rc" 1; has "it says why" "$out" "would loosen it"; reset
  # A start folder that goes away between two looks at it never means a start without the sandbox.
  mkdir "$tmp/sg"; printf '#!/bin/bash\nrmdir "%s" 2>/dev/null\nexec "%s" "$@"\n' "$tmp/sg" "$(command -v jq)" > "$tmp/tr/jq"; chmod +x "$tmp/tr/jq"
  tr_ --window w2 --dir "$tmp/sg" --orchestrator orch "${A[@]}"; is "a start folder that goes away: $out" "$rc" 1; hasnt "it is the sandbox's check that refuses" "$out" "can't open --dir"; rm "$tmp/tr/jq"; reset
  mkdir "$tmp/wide"; mkdir "$tmp/wide/start"; echo "{\"write\":[\"$tmp/wide\"]}" > "$sbf"; s "${A[@]}" --dir "$tmp/wide/start"; is "a start folder in a write folder" "$rc" 1; has "it says why" "$out" "lies in the sandbox file's write entry"; reset
  # The folders of PATH: the container script and the hooks look up their tools there.
  mkdir -p "$tmp/tl/bin" "$tmp/tl/other" "$tmp/tl2"; ln -s "$tmp/tl/bin" "$tmp/tl2/link"
  onpath() { local PATH=$PATH; PATH="$1"; refuses "$2" "$3"; }
  for x in "$tmp/tl/bin" "$tmp/tl" "$tmp/tl/bin/sub"; do jq -nc --arg w "$x" '{write: [$w]}' > "$sbf"; onpath "$PATH:$tmp/tl/bin" "write $x with a folder on PATH" "meets $tmp/tl/bin, which is on PATH"; done
  jq -nc --arg w "$tmp/tl2" '{write: [$w]}' > "$sbf"; onpath "$tmp/tl2/link:$PATH" "a link on the way to one" "where a tool on PATH is, or a link on the way to it"
  # A tool on PATH that is a link: straight into a folder to write in, through one, and to a file that isn't there yet.
  mkdir -p "$tmp/tl3" "$tmp/co/b" "$tmp/tl4"; : > "$tmp/co/b/tool"; : > "$tmp/tl4/tool"
  for x in "$tmp/co/b/tool" "$tmp/co/hop" "$tmp/co/none"; do
    ln -s "$tmp/tl4/tool" "$tmp/co/hop"; ln -s "$x" "$tmp/tl3/t"; jq -nc --arg w "$tmp/co" '{write: [$w]}' > "$sbf"; onpath "$PATH:$tmp/tl3" "a tool linked to $x" "where a tool on PATH is"; rm "$tmp/tl3/t" "$tmp/co/hop"
  done
  ln -s "$tmp/tl3/t" "$tmp/tl3/t"; ln -s "$tmp/tl4/tool" "$tmp/tl3/u"; jq -nc --arg w "$tmp/co" '{write: [$w]}' > "$sbf"; x=$PATH; PATH="$PATH:$tmp/tl3"; s "${A[@]}"; PATH=$x; is "tools linked elsewhere, one in a circle: $out" "$rc" 2
  ln -s "$tmp/co/b/tool" "$tmp/tl3/v"$'\n'"w"; ln -s "$tmp/co/b/a"$'\n'"b" "$tmp/tl3/x"; rm "$STUB/check"; onpath "$PATH:$tmp/tl3" "links with a line break" "where a tool on PATH is"; rm -r "${tmp:?}/co/b" "${tmp:?}/tl3"
  mkdir "$tmp/tl5"; ln -s "$tmp/tl5/o" "$tmp/tl5/o"; onpath "$PATH:$tmp/tl5/o" "an entry in a circle" "an entry of PATH: "
  jq -nc --arg w "$tmp/later" '{write: [$w]}' > "$sbf"; onpath "$PATH:$tmp/later/bin" "one that isn't there yet" "which is on PATH"
  for x in "$PATH:" ":$PATH" "$PATH::/usr/bin" "bin:$PATH" "$PATH:."; do onpath "$x" "PATH with an entry that isn't absolute" "PATH holds an entry"; done
  jq -nc --arg w "$tmp/tl/other" '{write: [$w]}' > "$sbf"; x=$PATH; PATH="$PATH:$tmp/tl/bin:$tmp/tl/bin"; s "${A[@]}"; PATH=$x; is "a folder next to one: $out" "$rc" 2; reset
  mkdir "$tmp/ws/bin"; onpath "$PATH:$tmp/ws/bin" "the start folder holds one" "the start folder $tmp/ws meets $tmp/ws/bin"
  # The workspace's text: an author could commit a link in its place, and the next session would be shown any file.
  first() { cat "$(printf '%s\n' "$out" | tail -n 1 | sed 's/.*"$(cat \(.*\))".*/\1/')"; }
  mkdir "$tmp/ws/.claude/pr-workflow"; printf 'line one\n\nlast\n' > "$tmp/ws/.claude/pr-workflow/preamble.md"; s "${A[@]}"; is "the workspace's text" "$(first | sed -n '1,5p')" $'line one\n\nlast\n\nLoad the `pr-workflow:pr-author` skill and follow it.'
  user "$(with 'del(.author_sandbox)')"; x=$(first); s "${A[@]}"; is "the same without the sandbox" "$(first)" "$x"; user "$S"
  rm "$tmp/ws/.claude/pr-workflow/preamble.md"; ln -s "$tmp/keys/gate.pem" "$tmp/ws/.claude/pr-workflow/preamble.md"; rm "$STUB/check"; refuses "a link in its place" "preamble.md must be a regular file"
  mkdir "$tmp/text"; echo k > "$tmp/text/preamble.md"; ln -s "$tmp/text" "$tmp/ws/.claude/pr-workflow"; refuses "a linked folder above it" "preamble.md must be a regular file"
  mkdir -p "$tmp/ws/.claude/pr-workflow"; echo ok > "$tmp/ws/.claude/pr-workflow/preamble.md"
  is "a file that is swapped while it is opened" "$(. "$here/lib/author-sandbox.sh"; f="$tmp/ws/.claude/pr-workflow/preamble.md"; sb_real() { SB_REAL=$1; mv "$f" "$f.old"; echo new > "$f"; }; sb_read "$f" || echo "refused$SB_TEXT")" refused; reset
  # A command in the sandbox can swap a folder it may write to for a link; the next start must not follow it.
  reset
  bad "{\"write\":[\"$tmp/one\"]}" "must not change"; rm "$tmp/one"
  if [ "$(id -u)" != 0 ]; then
    mkdir "$tmp/else" "$tmp/else/sub"; ln -s "$tmp/else" "$tmp/one"
    bad "{\"write\":[\"$tmp/one\"]}" "through the link $tmp/one, and"; bad "{\"write\":[\"$tmp/one\"]}" "write the real path instead: $tmp/else"
    bad "{\"write\":[\"$tmp/one/sub\"]}" "instead: $tmp/else/sub"; bad "{\"write\":[\"$tmp/one/later\"]}" "instead: $tmp/else/later"
    via() { s "${A[@]}" "$@"; is "$* (exit): $out" "$rc" 1; has "$*" "$out" "through the link $tmp/one, and"; hasnt "$*: no command" "$out" "--settings"; reset; }
    via --checkout "$tmp/one"; via --add-dir "$tmp/one/sub"; via --dir "$tmp/one"; via --dir "$tmp/one/sub/.."
    user "$(with 'del(.author_sandbox)')"; s "${A[@]}" --checkout "$tmp/one"; is "without the sandbox a linked folder is as before: $out" "$rc" 2; reset; rm "$tmp/one"
  fi
  # `..` after a folder that isn't there, on the way of a link.
  ln -s "$tmp/nosuch/../later2" "$HOME/.netrc"; s "${A[@]}"; c=$(conf); is "a link through a missing folder and back" "$(j ".sandbox.filesystem.denyRead | index(\"$tmp/later2\") != null")" true; reset
  mkdir "$HOME/.ssh"; echo k > "$tmp/nl"; ln -s "$tmp/nl" "$HOME/.ssh/a"$'\n'"b"; s "${A[@]}"; is "a line break in a link's name" "$rc" 2; c=$(conf); is "what it leads to is closed" "$(j ".sandbox.filesystem.denyRead | index(\"$tmp/nl\") != null")" true; reset
  if [ -d /System/Volumes/Data/private ]; then bad "{\"write\":[\"/System/Volumes/Data$tmp/keys\"]}" "must not change"; for p in /System/Volumes/Data /System/Volumes /System; do bad "{\"write\":[\"$p\"]}" "too wide"; done
    bad "{\"write\":[\"/.nofollow$tmp/keys\"]}" "pattern"
    is "a second name that no rule here knows" "$(. "$here/lib/author-sandbox.sh"; sb_in "/.nofollow$tmp/keys/x" "$tmp/keys" && echo same)" same; fi
  # Where a way can't be followed to its end, nothing is guessed.
  mkdir "$HOME/.ssh"; ln -s loop "$HOME/.ssh/loop"; refuses "a link that leads to itself" "go in a circle"
  ln -s "$tmp/c2" "$tmp/c1"; ln -s "$tmp/c1" "$tmp/c2"; ln -s "$tmp/c1/x" "$HOME/.netrc"; refuses "a protected place that is a circle" "go in a circle"; rm "$tmp/c1" "$tmp/c2"
  ln -s "$tmp/$(printf 'n/%.0s' {1..450})x" "$HOME/.netrc"; refuses "too many parts" "too many parts"
  if [ "$(id -u)" != 0 ]; then mkdir -p "$tmp/shut/in"; ln -s "$tmp/shut/in/x" "$HOME/.netrc"; chmod 000 "$tmp/shut"; refuses "a folder on the way that can't be opened" "the folder $tmp/shut can't be opened"; chmod 700 "$tmp/shut"; fi
  # `..` in the paths of the settings: it leaves a folder again, which could be swapped for a link.
  user "$(with ".author_sandbox = \"$tmp/ws/../xdg/pr-workflow/sandbox.json\"")"; refuses "a sandbox file with .." 'the setting author_sandbox holds `..`'
  user "$(with ".gate_app_key_file = \"$tmp/ws/../keys/gate.pem\"")"; refuses "a key file with .." 'the setting gate_app_key_file in'
  mkdir -p "$HOME/.ssh" "$tmp/v/a/b"; echo k > "$tmp/v/key"; ln -s "$tmp/v/a/b/../../key" "$HOME/.ssh/id"; bad "{\"write\":[\"$tmp/v/a\"]}" "a link in it leads to"
  mkdir -p "$HOME/.ssh"; ln -s "$tmp/v/a/../key" "$HOME/.ssh/id"; bad "{\"write\":[\"$tmp/v/a\"]}" "a link in it leads to"
  # Links that go round, and many of them.
  mkdir "$HOME/.ssh"; ln -s . "$HOME/.ssh/a"; ln -s .. "$HOME/.ssh/b"; s "${A[@]}"; is "a link to the folder above" "$rc" 1; has "it is too wide" "$out" "is too wide"; rm "$HOME/.ssh/b"
  ln -s . "$HOME/.ssh/b"; mkdir "$HOME/.ssh/k"; for x in 1 2 3; do ln -s ../k "$HOME/.ssh/k/$x"; done; s "${A[@]}"; is "links that go round: $out" "$rc" 2
  mkdir "$tmp/many"; for x in $(seq 1 320); do echo > "$tmp/many/$x"; ln -s "$tmp/many/$x" "$HOME/.ssh/m$x"; done; s "${A[@]}"; is "too many links" "$rc" 1; has "it says so" "$out" "more than 300"; reset
  bad '{"write":["~/.claude.json"]}' "must not change"; bad "{\"write\":[\"$rv/skills\"]}" "must not change"; bad "{\"write\":[\"$tmp/plugin/bin\"]}" "must not change"
  # The session's own folders are written to as well.
  far() { s "${A[@]}" "$@"; is "$* (exit): $out" "$rc" 1; has "$*" "$out" "must not change"; hasnt "$*: no command" "$out" "--settings"; reset; }
  far --add-dir "$tmp/xdg/pr-workflow"; far --add-dir "$tmp/cfg"; far --checkout "$rv"; far --checkout "$tmp/keys"; far --dir "$tmp/xdg/pr-workflow"; mkdir -p "$tmp/state/pr-workflow"; far --checkout "$tmp/state/pr-workflow"
  s "${A[@]}" --dir "$HOME"; is "the home folder as the start folder" "$rc" 1; has "it says so" "$out" "too wide"; reset
  if [ "$(id -u)" != 0 ]; then mkdir -p "$HOME/.ssh/x"; chmod 000 "$HOME/.ssh/x"; s "${A[@]}"; chmod 700 "$HOME/.ssh/x"; is "a protected folder that can't be searched" "$rc" 1; has "it says which" "$out" "can't search the protected folder"; reset; fi
  rm "$tmp/keys/gate.pem"; refuses "a key that isn't there" "can't read the key file $tmp/keys/gate.pem"
  if [ "$(id -u)" != 0 ]; then chmod 000 "$tmp/keys/gate.pem"; refuses "a key the launcher can't read" "can't read the key file"; fi
  user "$(with '.gate_app_key_file = "/a(b).pem"')"; refuses "a key path that a rule would misread" "as a pattern"
}
# Settings that would loosen it.
part_loose() {
  local f v; reset
  for f in "$tmp/ws/.claude/settings.json" "$tmp/ws/.claude/settings.local.json" "$tmp/cfg/settings.json"; do
    for v in '{"sandbox":{}}=a sandbox block' '{"sandbox":{"enabled":true}}=a sandbox block' '{"permissions":{"allow":["Bash(x)","Edit(//a/**)"]}}=allow rule "Edit(//a/**)"' '{"permissions":{"allow":["Edit"]}}=allow rule "Edit"' '{"permissions":{"allow":["WebFetch(domain:x.y)"]}}=allow rule "WebFetch' '{"permissions":{"additionalDirectories":["/a"]}}=additionalDirectories' '{"permissions":{"allow":5}}=no list'; do
      [ -s "$f" ] || echo '{}' > "$f"
      jq -c --argjson x "${v%%=*}" '. + $x' "$f" > "$tmp/x" && cat "$tmp/x" > "$f"; refuses "${f#"$tmp/"}: ${v%%=*}" "${v#*=}"
    done
  done
  echo '{' > "$tmp/ws/.claude/settings.json"; refuses "start folder settings that can't be read" "can't be read as JSON"
  echo '{"permissions":{"allow":["Bash(git *)","Read","EditX(a)"],"deny":["Edit(//a)"],"additionalDirectories":[]}}' > "$tmp/ws/.claude/settings.json"; s "${A[@]}"; is "harmless settings: $out" "$rc" 2; reset
  git -C "$tmp/ws" init -q; mkdir -p "$tmp/ws/sub"; echo '{"sandbox":{}}' > "$tmp/ws/.claude/settings.json"; out=$("$BASH" "$ps" --state-dir "$tmp/ss" --window w --dir "$tmp/ws/sub" --orchestrator o "${A[@]}" 2>&1); is "settings at the top of the start folder's repo" "$?" 1; rm "$tmp/ws/.claude/settings.json"
  # A linked worktree: Claude Code reads the main checkout's local settings.
  git -C "$tmp/ws" -c user.name=t -c user.email=t@example.com commit -q --allow-empty -m x; git -C "$tmp/ws" worktree add -q "$tmp/wt" 2>/dev/null
  wt() { out=$("$BASH" "$ps" --state-dir "$tmp/ss" --window w --dir "$tmp/wt" --orchestrator o "${A[@]}" 2>&1); rc=$?; }
  wt; is "a worktree: $out" "$rc" 2; echo '{"permissions":{"allow":["Edit(//x)"]}}' > "$tmp/ws/.claude/settings.local.json"; wt; is "the main checkout's local settings" "$rc" 1; git init -q "$tmp/elsewhere"; export GIT_DIR="$tmp/elsewhere/.git"; wt; unset GIT_DIR; is "also with GIT_DIR set" "$rc" 1; has "it names the file" "$out" "$tmp/ws/.claude/settings.local.json"
  rm "$tmp/ws/.claude/settings.local.json"; echo "gitdir: $tmp/gone" > "$tmp/wt/.git"; wt; is "a repo git can't read" "$rc" 1; has "it says so" "$out" "git can't say"
}
# The review plugin.
part_review() {
  local v; reset
  plugins 'map(select(.id == "pr-workflow@m"))'; refuses "independent-review missing" "listed 0 times"
  plugins '. + [.[1] | .id = "independent-review@n"]'; refuses "listed twice" "listed 2 times"
  plugins '.[1].enabled = false'; refuses "switched off" "is off"
  for v in 0.6.9 0.7 1.0.0-beta x; do plugins ".[1].version = \"$v\""; refuses "version $v" "or newer is needed"; done
  for v in 0.7.1 0.10.0 1.0.0; do plugins ".[1].version = \"$v\""; s "${A[@]}"; is "version $v" "$rc" 2; done; reset
  plugins '.[1].installPath += "x"'; refuses "no script there" "isn't there"
  plugins '.[1].installPath = "/a b"'; refuses "a path with a space" "needs quotes"
  : > "$STUB/nolist"; refuses "no plugin list" "can't read the installed plugins"
}
part_profile() {
  local d="$tmp/xdg/pr-workflow/profiles" f P='. + {gate_status:"", standing_merge:false, standing_triage:false, bot_logins:"", tracker_repo:"o/t"}'
  reset; mkdir -p "$d"; chmod 700 "$d"; f="$d/p.json"
  p() { out=$("$BASH" "$ps" --state-dir "$tmp/ss" --window p-w --dir "$tmp/ws" --orchestrator p-o --profile p --plugin-id pr-workflow@m "$@" 2>&1 </dev/null); rc=$?; }
  user '{}'; with "$P" > "$f"; chmod 600 "$f"; p "${A[@]}"; is "a profile with it: $out" "$rc" 2; has "it is in the sandbox" "$out" failIfUnavailable; has "the value is passed" "$out" 'author_sandbox\":\"/'
  echo OTHER > "$tmp/keys/other.pem"; jq -nc --arg k "$tmp/keys/other.pem" '{author_repos:"x/y", intake_repos:"x/y", gate_status:"", standing_merge:false, standing_triage:false, bot_logins:"", tracker_repo:"", gate_app_client_id:"I", gate_app_key_file:$k}' > "$d/q.json"; chmod 600 "$d"/*
  p "${A[@]}"; has "another profile's key is closed too" "$out" "keys/other.pem"; rm "$d/q.json"
  with "del(.author_sandbox) | $P" > "$f"; p "${A[@]}"; is "a profile without it" "$rc" 2; hasnt "no sandbox" "$out" failIfUnavailable
  with "$P | .author_sandbox = 5" > "$f"; p --role intake; is "a faulty profile stops every role" "$rc" 1; has "and says why" "$out" "author_sandbox must be a string"
}

# --- Where a path leads, against realpath. The tree `all` has every folder; in `some` those named n are missing, so there
# the walk has to give a path that leads to the same place once they appear. (A link inside a missing folder can't be
# known.) The paths come from a fixed seed.
part_walk() {
  local t=$tmp/walk d x=456 k p want n=0 seg=(d n l m k u . .. '' d/ n)
  . "$here/lib/author-sandbox.sh"
  mkdir -p "$t/all"
  tree() { # tree FOLDER DEPTH
    local s
    ln -s d "$1/l"; ln -s n/./n/../../n "$1/m"; ln -s n//../d "$1/k"; ln -s d/../d/. "$1/u"
    [ "$2" = 0 ] || for s in d n; do mkdir "$1/$s"; tree "$1/$s" $(($2 - 1)); done
  }
  tree "$t/all" 4; cp -R "$t/all" "$t/some"; find "$t/some" -type d -name n -prune -exec rm -r {} +
  for _ in {1..150}; do
    p=d/d
    for k in 1 2 3 4; do x=$(((x * 1103515245 + 12345) % 2147483648)); p="$p/${seg[$((x / 65536 % ${#seg[@]}))]}"; done
    want=$(realpath "$t/all/$p" 2>/dev/null) || continue
    n=$((n + 1)); sb_real "$t/all/$p"; is "where $p leads" "$SB_REAL" "$want"
    sb_real "$t/some/$p"; is "where $p will lead ($SB_REAL)" "$(realpath "$t/all${SB_REAL#"$t/some"}")" "$want"
    case "$SB_REAL/" in */./*|*/../*|*//*) no "$p: not a plain path: $SB_REAL" ;; "$t/some"/*) ok ;; *) no "$p leaves the tree: $SB_REAL" ;; esac
  done
  [ $n -ge 50 ] && ok || no "only $n of the generated paths exist"
}

# --- The author's own temporary folder (#156).
part_tmp() {
  local a b e x sh r d f
  reset; s "${A[@]}"; a=$(own); s "${A[@]}"; b=$(own); [ "$a" != "$b" ] && ok || no "two starts share $a"
  case "$a" in "$tmp/t/pr-w."??????) ok ;; *) no "the folder's name: $a" ;; esac
  for x in "$a" "$b"; do [ -d "$x" ] && ok || no "no folder $x"; is "only for the user" "$(ls -ld "$x" | cut -c1-10)" drwx------; done
  # envf: the script that Claude Code runs before each command. run: what TMPDIR is after it.
  envf() { eval "printf '%s' $(printf '%s\n' "$out" | tail -n 1 | sed -n 's/.*CLAUDE_ENV_FILE=\(.*env\.sh\) .*/\1/p')"; }
  run() { TMPDIR=/shared "$sh" -c '. "$1"; printf "%s|" "$TMPDIR"' x "$e" 2>&1; }
  e=$(envf); for sh in bash zsh; do
    command -v $sh >/dev/null || { echo "$sh isn't here: skipped" >&2; continue; }
    is "$sh: TMPDIR" "$(run)" "$b|"; rmdir "$b"; is "$sh: the folder was cleared" "$(run)" "$b|"; is "$sh: it is there again, for the user only" "$(ls -ld "$b" | cut -c1-10)" drwx------
  done
  for sh in bash zsh; do command -v $sh >/dev/null || continue
    for x in "$tmp/co" "$tmp/none"; do rm -rf "$b"; ln -s "$x" "$b"; has "$sh: a link to $x came in its place" "$(run)" "is a link, no folder"; hasnt "$sh: it isn't used" "$(run)" "$b|"; done; rm "$b"
  done
  c=$(conf); is "the settings name the script too, which wins over a settings file" "$(j .env.CLAUDE_ENV_FILE)" "$e"
  # A relative state folder: a relative name would be looked up in the start folder.
  out=$(cd "$tmp" && "$BASH" "$ps" --state-dir rel --window w --dir "$tmp/ws" --orchestrator orch "${A[@]}" 2>&1 </dev/null); c=$(conf)
  case "$(j .env.CLAUDE_ENV_FILE)" in "$tmp/rel/prompts/w."??????/env.sh) ok ;; *) no "a relative state folder: $(j .env.CLAUDE_ENV_FILE)" ;; esac
  # One that is set already. name_env FILE VALUE: into a settings file.
  name_env() { [ -e "$1" ] || echo '{}' > "$1"; jq --argjson v "$2" '.env.CLAUDE_ENV_FILE = $v' "$1" > "$tmp/new" && mv "$tmp/new" "$1"; }
  rm -f "$STUB/check"; export CLAUDE_ENV_FILE=/x/env; refuses "set in the shell" "already set in this shell"
  name_env "$tmp/cfg/settings.json" null; s "${A[@]}"; has "null in the settings counts as absent" "$out" "already set in this shell"
  name_env "$tmp/cfg/settings.json" '""'; s "${A[@]}"; is "an empty one takes the shell's away: $out" "$rc" 2; unset CLAUDE_ENV_FILE; reset
  for x in "$tmp/cfg/settings.json" "$tmp/ws/.claude/settings.json" "$tmp/ws/.claude/settings.local.json"; do name_env "$x" '"/x/env"'; refuses "set in $x" "already set in the \`env\` of $x,"; done
  git -c init.defaultBranch=main init -q "$tmp/m"; git -C "$tmp/m" -c user.name=a -c user.email=a@example.com commit -q --allow-empty -m x; git -C "$tmp/m" worktree add -q "$tmp/wt" 2>/dev/null; mkdir "$tmp/m/.claude"
  name_env "$tmp/m/.claude/settings.local.json" '"/x/env"'; s "${A[@]}" --dir "$tmp/wt"; is "set in the main checkout of a worktree" "$rc" 1; has "it says where" "$out" "the \`env\` of $tmp/m/.claude/settings.local.json,"
  # The order: all four are set, and the first is taken away each time. An empty one hides those after it.
  mkdir -p "$tmp/wt/.claude"; x="$tmp/wt/.claude"; for f in "$x/settings.local.json" "$x/settings.json" "$tmp/cfg/settings.json"; do name_env "$f" '"/x/env"'; done
  for f in "$tmp/m/.claude/settings.local.json" "$x/settings.local.json" "$x/settings.json" "$tmp/cfg/settings.json"; do
    s "${A[@]}" --dir "$tmp/wt"; has "the next in the order" "$out" "the \`env\` of $f,"; name_env "$f" '""'; s "${A[@]}" --dir "$tmp/wt"; is "an empty $f hides the rest: $out" "$rc" 2; name_env "$f" null
  done
  reset; echo "{\"protect\":[\"$tmp/t\"]}" > "$sbf"; refuses "its place is protected" "where its temporary folder goes"
  s --role intake; hasnt "no other role has one" "$out" TMPDIR; hasnt "nor the variable" "$out" CLAUDE_ENV_FILE
  user "$(with 'del(.author_sandbox)')"; s "${A[@]}"; hasnt "nor an author without the sandbox" "$out" TMPDIR
  CLAUDE_ENV_FILE=/x/env s "${A[@]}"; is "which starts with the variable set: $out" "$rc" 2; reset; CLAUDE_ENV_FILE=/x/env s --role intake; is "so does the intake: $out" "$rc" 2; reset

  # In a window, and a resume. tmux, ps and `claude agents` are stand-ins.
  mkdir "$tmp/bin2"; export PATH="$tmp/bin2:$PATH" TMUX=fake PR_SESSION_WAIT=0 PR_SESSION_CLAUDE_PID=none
  printf '#!/bin/bash\ncase "$1" in show-environment) case "$*" in *" -g "*) f=global ;; *"-t =other "*) f=other ;; *) f=own ;; esac; cat "$STUB/tmux-$f" 2>/dev/null ;; display) case "$*" in *socket_path*) echo "/s,7,\\$3" ;; *pane_id*) echo "%%7 4242" ;; *) echo sess ;; esac ;; list-windows) case "$*" in *" -a "*) echo "@9" ;; esac ;; new-window) echo "@9" ;; esac\n' > "$tmp/bin2/tmux"
  printf '#!/bin/bash\necho "1 1 init"\n' > "$tmp/bin2/ps"
  printf '#!/bin/bash\n[ "$1" != agents ] || { echo "[]"; exit; }\nexec "%s/bin/claude" "$@"\n' "$tmp" > "$tmp/bin2/claude"; chmod +x "$tmp"/bin2/*
  s "${A[@]}"; is "a start in a window: $out" "$rc" 0
  for f in "$tmp"/ss/prompts/w.*/session; do d=${f%/session}; done; a="$tmp/t/pr-${d##*/}"
  bash "$d/launcher.sh" >/dev/null 2>&1; has "the launcher passes the folder" "$(cat "$STUB/env")" "PR_WORKFLOW_TMPDIR=$a"; has "and the script" "$(cat "$STUB/env")" "CLAUDE_ENV_FILE=$d/env.sh"
  echo CLAUDE_ENV_FILE=/x/env > "$STUB/tmux-global"; s "${A[@]}" --window v; is "set in tmux" "$rc" 1; has "it says so" "$out" "already set in tmux's environment,"
  s "${A[@]}" --window v --print; is "a start by hand doesn't get tmux's: $out" "$rc" 2
  echo CLAUDE_ENV_FILE=/x/env > "$STUB/tmux-own"; rm "$STUB/tmux-global"; s "${A[@]}" --window v; has "set in the tmux session only" "$out" "already set in tmux's environment,"; rm "$STUB/tmux-own"
  r() { out=$("$BASH" "$ps" --state-dir "$tmp/ss" --resume w 2>&1 </dev/null); rc=$?; }
  CLAUDE_ENV_FILE=/x/env r; is "a resume follows the same rule" "$rc" 1; has "it says where" "$out" "already set in this shell"
  out=$(CLAUDE_ENV_FILE=/x/env "$BASH" "$ps" --state-dir "$tmp/ss" --resume w --check 2>&1 </dev/null); is "and --check too" "$?" 1; has "it says where" "$out" "already set in this shell"
  echo CLAUDE_ENV_FILE=/x/env > "$STUB/tmux-other"; for x in --check ""; do
    out=$(session=mine "$BASH" "$ps" --state-dir "$tmp/ss" --resume w --tmux-session other $x 2>&1 </dev/null); is "set in the named tmux session, resume $x" "$?" 1; has "it says where" "$out" "already set in tmux's environment,"
  done; rm "$STUB/tmux-other"
  name_env "$tmp/cfg/settings.json" '"/x/env"'; r; is "a resume looks at the settings too" "$rc" 1; has "it says where" "$out" "already set in the \`env\` of $tmp/cfg/settings.json,"; name_env "$tmp/cfg/settings.json" null
  echo mine > "$a/pr.md"; chmod 777 "$a"; r; is "others could write there: $out" "$rc" 1; has "it says so" "$out" "writable by others"; chmod 700 "$a"; r; is "a resume: $out" "$rc" 0; is "its files are still there" "$(cat "$a/pr.md")" mine; has "the same folder" "$(cat "$d/launcher.sh")" "PR_WORKFLOW_TMPDIR=$a"
  rm -r "$a"; r; is "a resume without the folder: $out" "$rc" 0; [ -d "$a" ] && ok || no "it isn't made again"
  for x in link broken file; do
    rm -rf "$a"; case $x in link) ln -s "$tmp/co" "$a" ;; broken) ln -s "$tmp/none" "$a" ;; file) : > "$a" ;; esac
    out=$("$BASH" "$ps" --state-dir "$tmp/ss" --resume w --check 2>&1 </dev/null); is "--check refuses a $x too: $out" "$?" 1
    r; is "a $x in its place: $out" "$rc" 1; has "it says so" "$out" "temporary folder $a is a link"
  done
  # Last, because a start that works replaces the stand-in's window w.
  echo CLAUDE_ENV_FILE=/x/env > "$STUB/tmux-global"; echo -CLAUDE_ENV_FILE > "$STUB/tmux-own"; s "${A[@]}" --window v; is "taken away in the tmux session: $out" "$rc" 0
}

# --- push_check: the check that the plugin's hook runs outside the sandbox for each push (#155).
part_push() {
  local ck="$tmp/ck/check" root="$tmp/state/pr-workflow-push" x a b p places
  # key PATH [MORE]: the sandbox file names that check. part: this session's part of the work folder, as the command names it.
  key() { local m=${2:-}; [ -n "$m" ] || m='{}'; jq -nc --arg c "$1" --argjson m "$m" '{push_check: $c} + $m' > "$sbf"; }
  part() { printf '%s\n' "$out" | tail -n 1 | sed -n 's/.*PR_WORKFLOW_PUSH=\([^ ]*\) .*/\1/p'; }
  fresh() { [ ! -d "$root" ] || chmod -R u+rwX "$root"; reset; rm -rf "${tmp:?}/ck"; mkdir -p "$tmp/ck"; printf '#!/bin/bash\n' > "$ck"; chmod 700 "$ck"; key "$ck"; }
  reset; s "${A[@]}"; is "a start without a check: $out" "$rc" 2; c=$(conf); places=$(j '.sandbox.filesystem.denyRead | tojson'); is "its settings name no part" "$(j .env.PR_WORKFLOW_PUSH)" ""; is "it makes none" "$(ls "$root")" ""; is "nor is anything else denied" "$(j '.sandbox.filesystem.denyWrite')" null
  is "the work folder is closed all the same (AC15): commands" "$(j ".sandbox.filesystem.denyRead | index(\"$root\") != null")" true
  is "and the Read and Edit tools" "$(j "[\"Read(/$root)\", \"Read(/$root/**)\", \"Edit(/$root/**)\"] - .permissions.deny | length")" 0; is "only for the user" "$(ls -ld "$root" | cut -c1-10)" drwx------
  has "whoami gets it as a place" "$(cat "$(printf '%s\n' "$out" | tail -n 1 | sed -n 's/.*PR_WORKFLOW_SANDBOX_PLACES=\([^ ]*\) .*/\1/p')")" "$root"

  fresh; s "${A[@]}"; is "a start with a check: $out" "$rc" 2; c=$(conf); a=$(part); case "$a" in "$root/w."??????) ok ;; *) no "the part's name: $a" ;; esac
  is "the settings name the part (AC17)" "$(j .env.PR_WORKFLOW_PUSH)" "$a"; is "it is only for the user" "$(ls -ld "$a" | cut -c1-10)" drwx------; is "it is empty" "$(ls -A "$a")" ""
  is "the check can't be edited (AC6)" "$(j ".permissions.deny | index(\"Edit(/$ck)\") != null")" true; is "it can be read: it holds no secret" "$(j ".sandbox.filesystem.denyRead | index(\"$ck\")")" null
  is "nor written by a command, wherever it lies" "$(j '.sandbox.filesystem.denyWrite | tojson')" "[\"$ck\"]"
  has "the command names the check that was looked at" "$out" "PR_WORKFLOW_PUSH_CHECK=$ck "; s "${A[@]}"; b=$(part); [ -n "$b" ] && [ "$a" != "$b" ] && ok || no "two starts share the part $a"
  rm -f "$STUB/env"; (eval "$(printf '%s\n' "$out" | tail -n 1)") >/dev/null 2>&1; is "the session gets it" "$(sed -n 's/^PR_WORKFLOW_PUSH=//p' "$STUB/env")" "$b"
  for x in "$tmp/cfg/settings.json" "$tmp/ws/.claude/settings.json" "$tmp/ws/.claude/settings.local.json"; do [ -e "$x" ] || echo '{}' > "$x"; jq '.env.PR_WORKFLOW_PUSH = "/x/other"' "$x" > "$tmp/new" && mv "$tmp/new" "$x"; done
  s "${A[@]}"; c=$(conf); is "another part in the settings files doesn't change it" "$(j .env.PR_WORKFLOW_PUSH)" "$(part)"
  fresh; mkdir -p "$HOME/bin"; cp "$ck" "$HOME/bin/check"; key '~/bin/check'; s "${A[@]}"; is "a check below ~: $out" "$rc" 2; has "written out" "$out" "PR_WORKFLOW_PUSH_CHECK=$HOME/bin/check "
  mkdir "$tmp/ck2"; ln -s "$ck" "$tmp/ck2/l"; key "$tmp/ck2/l"; s "${A[@]}"; is "a linked one: $out" "$rc" 2; c=$(conf); is "both names can't be edited" "$(j "[\"Edit(/$ck)\", \"Edit(/$tmp/ck2/l)\"] - .permissions.deny | length")" 0
  for x in intake orchestrator; do s --role $x; hasnt "$x has no part" "$out" PR_WORKFLOW_PUSH; done

  # AC6: what refuses the start.
  no_start() { refuses "$1" "$2"; fresh; }
  fresh; key check; no_start "a relative path" "starts with / or ~/"; echo '{"push_check":5}' > "$sbf"; no_start "a number" "push_check must be a text"; key ""; no_start "an empty one" "push_check"; key "$tmp/ck/../ck/check"; no_start "one with .." "isn't a plain path"
  key "$tmp/ck/none"; no_start "one that isn't there" "isn't a file that can be run"; key "$tmp/ck"; no_start "a folder" "isn't a file that can be run"; chmod 600 "$ck"; [ "$(id -u)" = 0 ] && [ -x "$ck" ] && fresh || no_start "one that can't be run" "isn't a file that can be run"
  chmod 720 "$ck"; no_start "one that the group can write" "others can write to it"; chmod 702 "$ck"; no_start "one that everybody can write" "others can write to it"; chmod 777 "$tmp/ck"; no_start "one in a folder that everybody can write" "push_check"
  for x in "$tmp/ck" "$ck"; do key "$ck" "{\"write\":[\"$x\"]}"; no_start "it meets the write entry $x" "must not change"; done
  mkdir -p "$tmp/hop2"; ln -s "$ck" "$tmp/hop2/l"; key "$tmp/hop2/l" "{\"write\":[\"$tmp/hop2\"]}"; no_start "a link to it in a write folder" "must not change"
  mkdir -p "$tmp/co" "$tmp/add"; for x in "$tmp/ws" "$tmp/co" "$tmp/add"; do cp "$ck" "$x/check"; key "$x/check"; s "${A[@]}" --checkout "$tmp/co" --add-dir "$tmp/add"; is "it lies in $x: $out" "$rc" 1; has "it lies in $x" "$out" "must not change"; rm "$x/check"; fresh; done
  key "$ck" "{\"write\":[\"$root/x\"]}"; no_start "a write entry in the work folder" "must not change"; key "$ck" "{\"write\":[\"$root\"]}"; no_start "the work folder itself" "must not change"

  # Where commands can write although nobody said so: the repository of a linked worktree, Claude Code's own folders.
  git -c init.defaultBranch=main init -q "$tmp/pm"; git -C "$tmp/pm" -c user.name=a -c user.email=a@example.com commit -q --allow-empty -m x; git -C "$tmp/pm" worktree add -q "$tmp/pw" 2>/dev/null; cp "$ck" "$tmp/pm/.git/check"; cp "$ck" "$tmp/pm/check"
  key "$tmp/pm/.git/check"; s "${A[@]}" --dir "$tmp/pw"; is "in the repository of the start folder's worktree: $out" "$rc" 1; has "it says so" "$out" "push_check meets $tmp/pm/.git"; s "${A[@]}" --checkout "$tmp/pw"; is "in that of the checkout" "$rc" 1
  ln -s "$ck" "$tmp/pm/.git/l"; key "$tmp/pm/.git/l"; s "${A[@]}" --checkout "$tmp/pw"; is "a link to it in there" "$rc" 1; key "$tmp/pm/check"; s "${A[@]}" --checkout "$tmp/pw"; is "beside it, in the main checkout: $out" "$rc" 2
  mkdir -p "$HOME/.npm/_logs"; cp "$ck" "$HOME/.npm/_logs/check"; mkdir "$tmp/t/pr-w.other1"; cp "$ck" "$tmp/t/pr-w.other1/check"; key "$tmp/t/pr-w.other1/check"; rm -f "$STUB/check"; no_start "in an author's temporary folder" "where commands in the sandbox can write"
  mkdir -p "$HOME/.npm/_logs"; cp "$ck" "$HOME/.npm/_logs/check"; key "$HOME/.npm/_logs/check"; rm -f "$STUB/check"; no_start "in a folder that Claude Code opens" "where commands in the sandbox can write"

  # AC17: what a check needs besides. Without a check none of it is asked for.
  mkdir -p "$tmp/old" "$tmp/noperl"; printf '#!/bin/bash\n[ "$1" = --version ] && { echo "git version 2.45.4"; exit; }\nexec "%s" "$@"\n' "$(command -v git)" > "$tmp/old/git"; chmod +x "$tmp/old/git"
  x=$PATH; PATH="$tmp/old:$x"; refuses "git 2.45" "needs git 2.46"; s "${A[@]}"; is "git 2.45 without a check: $out" "$rc" 2; PATH=$x; fresh
  is "no perl" "$(. "$here/lib/pr-config.sh" 2>/dev/null; . "$here/lib/author-sandbox.sh"; PATH="$tmp/noperl"; sb_push_tools || echo "$SB_ERROR")" "push_check needs perl"

  # AC18: whatever lies in the work folder is nobody else's trouble.
  mkdir -p "$root/w.aaaaaa/job/shut"; ln -s "$tmp/co" "$root/w.aaaaaa/l"; ln -s "$root/w.aaaaaa/c" "$root/w.aaaaaa/c"; ln -s /usr "$root/w.aaaaaa/job/usr"; mkfifo "$root/w.aaaaaa/job/p"; chmod 000 "$root/w.aaaaaa/job/shut"
  echo '{}' > "$sbf"; s "${A[@]}" --checkout "$tmp/co"; is "links and closed folders in there (AC18): $out" "$rc" 2; c=$(conf); is "the same protected places" "$(j '.sandbox.filesystem.denyRead | tojson')" "$places"
  (while [ ! -e "$tmp/enough" ]; do mkdir -p "$root/w.bbbbbb/job/d"; : > "$root/w.bbbbbb/job/d/f"; rm -rf "${root:?}/w.bbbbbb/job"; done) 2>/dev/null & p=$!
  key "$ck"; s "${A[@]}"; is "files that come and go: $out" "$rc" 2; : > "$tmp/enough"; wait $p; rm "$tmp/enough"

  # AC21: what a crash left goes after a day; not what is younger, runs, or isn't a part.
  fresh; mkdir -p "$root/w.oldone/job/shut" "$root/w.oldrun" "$root/w.newone" "$root/other"; : > "$root/w.oldone/job/shut/f"; chmod 000 "$root/w.oldone/job/shut"; echo $$ > "$root/w.oldrun/pid"; mkdir "$tmp/kept"; : > "$tmp/kept/f"; ln -s "$tmp/kept" "$root/w.linked"; ln -s "$tmp/kept" "$root/w.oldone/job/l"
  (exit 0) & p=$!; wait $p; echo $p > "$root/w.oldone/pid"; touch -t 202001010000 "$root/w.oldone" "$root/w.oldrun" "$root/other"; s "${A[@]}"; is "a start that clears up: $out" "$rc" 2
  is "what is left" "$(cd "$root" && for x in w.oldone w.oldrun w.newone w.linked other; do [ ! -e "$x" ] || printf '%s ' "$x"; done)" "w.oldrun w.newone w.linked other "; [ -e "$tmp/kept/f" ] && ok || no "it followed a link"
  fresh; mkdir -p "${root%/*}"; ln -s "$tmp/kept" "$root"; s "${A[@]}"; is "the work folder is a link of the owner's: $out" "$rc" 2; c=$(conf); case "$(part)" in "$tmp/kept/w."??????) ok ;; *) no "the part isn't at its real path: $(part)" ;; esac
  is "its real path is closed" "$(j "[(.sandbox.filesystem.denyRead | index(\"$tmp/kept\") != null), (.permissions.deny | index(\"Edit(/$tmp/kept/**)\") != null)] | tojson")" "[true,true]"; rm "$root"; fresh
}

# --- whoami, from inside. The real pr-identity; it stops at the sandbox before it asks GitHub.
part_whoami() {
  [ "$(id -u)" != 0 ] || return 0 # root reads everything
  local k x past="can't read which account" # the step after the sandbox
  w() { out=$("$BASH" "$pi" whoami --expect 'au-app[bot]' 2>&1 </dev/null); rc=$?; is "whoami fails" "$rc" 1; }
  free() { chmod 700 "$tmp/state/pr-workflow"; }
  # held: as in the sandbox: no key can be read, the state folder can't be written.
  held() { [ ! -d "$tmp/state/pr-workflow" ] || free; reset; rm -f "$tmp"/keys/*.pem; mkdir -p "$tmp/state/pr-workflow"; chmod 500 "$tmp/state/pr-workflow"; }
  export GIT_EXEC_PATH="$tmp/bin" # else git would run its own keychain helper, not the stub
  held; w; has "nothing reached: it goes on to GitHub" "$out" "$past"
  mkdir "$HOME/.ssh"; ln -s /dev/null "$HOME/.netrc"; w; has "how Linux shows a denied folder and file" "$out" "$past"; rm "$HOME/.netrc"; echo k > "$HOME/.ssh/id"; w; has "a folder" "$out" "reached from here: $HOME/.ssh"; hasnt "only that" "$out" ".ssh;"; chmod 000 "$HOME/.ssh"; w; has "a folder that can't be listed" "$out" "$past"; chmod 700 "$HOME/.ssh"; rm -r "${HOME:?}/.ssh"
  x="$tmp/state/pr-workflow-push"; mkdir -p "$x/w.aaaaaa"; echo "$x" > "$tmp/list"; export PR_WORKFLOW_SANDBOX_PLACES="$tmp/list"; w; has "the folder for pushes can be read (#155, AC15)" "$out" "reached from here: $x"
  chmod 000 "$x"; w; has "the same one closed" "$out" "$past"; chmod 700 "$x"; rm -r "$x"; unset PR_WORKFLOW_SANDBOX_PLACES
  for k in gate au pu; do echo MADE-UP > "$tmp/keys/$k.pem"; w; has "the key $k" "$out" "keys/$k.pem"; hasnt "never its text" "$out" MADE-UP; rm "$tmp/keys/$k.pem"; done
  for x in .netrc .git-credentials .config/gh .config/git/credentials .local/share/containers/podman/machine; do mkdir -p "$HOME/$(dirname "$x")"; if [ "$x" = .config/gh ]; then mkdir "$HOME/$x"; echo s3cret > "$HOME/$x/hosts.yml"; else echo s3cret > "$HOME/$x"; fi; w; has "$x" "$out" "reached from here: $HOME/$x"; hasnt "$x: no value" "$out" s3cret; rm -rf "${HOME:?}/$x"; done
  echo '{"protect":["~/notes"]}' > "$sbf"; echo x > "$HOME/notes"; w; has "a place of the sandbox file" "$out" "$HOME/notes"; rm "$HOME/notes"
  mkdir "$HOME/notes"; : > "$HOME/notes/"$'\n'"q"; w; has "a folder whose first name starts with a line break" "$out" "$HOME/notes"; rm -r "${HOME:?}/notes"
  mkdir "$HOME/notes"; (cd "$HOME/notes" && seq 1 5000 | xargs touch); w; has "a folder with many files" "$out" "$HOME/notes"; rm -r "${HOME:?}/notes"
  mkfifo "$HOME/notes"; w; has "a pipe is reached, not opened" "$out" "$HOME/notes"; rm "$HOME/notes"
  echo x > "$HOME/linked"; echo "$HOME/linked" > "$tmp/list"; export PR_WORKFLOW_SANDBOX_PLACES="$tmp/list"; w; has "a place only the launcher saw" "$out" "$HOME/linked"; PR_WORKFLOW_SANDBOX_PLACES="$tmp/none"; w; has "its list is gone" "$out" "can't read the launcher's list"; unset PR_WORKFLOW_SANDBOX_PLACES
  : > "$STUB/ghtoken"; w; has "gh's own way" "$out" "gh's saved sign-in"; hasnt "gh: no value" "$out" s3cret; rm "$STUB/ghtoken"
  : > "$STUB/keychain"; w; has "the keychain" "$out" "the Mac's keychain"; rm "$STUB/keychain"
  : > "$STUB/helper"; w; has "git's helper" "$out" "git's sign-in"; hasnt "git: no value" "$out" s3cret; rm "$STUB/helper"
  echo /x/agent > "$STUB/agents"; export SSH_AUTH_SOCK=/x/agent; w; has "the SSH agent" "$out" "the SSH agent at /x/agent"; unset SSH_AUTH_SOCK
  echo "$HOME/.1password/agent.sock" > "$STUB/agents"; w; has "an agent at a usual place" "$out" "the SSH agent at $HOME/.1password"; rm "$STUB/agents"
  free; w; has "the state folder" "$out" "writing to the plugin's state folder"; is "the try leaves nothing there" "$(ls -A "$tmp/state/pr-workflow")" ""
  user "$(with 'del(.author_sandbox)')"; for k in gate au pu; do echo x > "$tmp/keys/$k.pem"; done; w; has "without the setting nothing is tried" "$out" "$past"
  held; mkdir "$tmp/t/me" "$tmp/t/ro"; chmod 500 "$tmp/t/ro"; export PR_WORKFLOW_TMPDIR="$tmp/t/me"
  TMPDIR="$tmp/t/me" w; has "its own temporary folder" "$out" "$past"; is "the try leaves nothing there either" "$(ls -A "$tmp/t/me")" ""
  TMPDIR="$tmp" w; has "another temporary folder" "$out" "TMPDIR is $tmp, not this author's own"; (unset TMPDIR; w; has "no TMPDIR" "$out" "TMPDIR is not set"; [ "$fail" = 0 ]) && ok || no "without TMPDIR"
  PR_WORKFLOW_TMPDIR="$tmp/t/ro" TMPDIR="$tmp/t/ro" w; has "one that can't be written" "$out" "can't write to"; unset PR_WORKFLOW_TMPDIR
  held; echo '{"x":1}' > "$sbf"; w; has "a faulty sandbox file" "$out" "unknown key"
  held; user "$(with '.author_sandbox = 5')"; w; has "a faulty setting" "$out" "must be a string"; free
}

# Each part has a folder of its own, so they run side by side.
if [ -n "${PART:-}" ]; then "part_$PART"; echo "$pass $fail"; exit 0; fi
res=$(mktemp -d "$tmp/res.XXXXXX")
parts="gets file paths walk loose review profile tmp whoami push"
for p in $parts; do PART=$p "$BASH" "$0" > "$res/$p" 2>&1 & done; wait
for p in $parts; do
  sed '$d' "$res/$p" | sed "s/^/[$p] /"; read -r a b <<< "$(tail -n 1 "$res/$p")"
  case "$a$b" in ''|*[!0-9]*) echo "FAIL: part $p broke off: $(tail -n 1 "$res/$p")"; a=0 b=1 ;; esac
  pass=$((pass + a)) fail=$((fail + b))
done
echo "author-sandbox tests: $pass passed, $fail failed"
[ "$fail" = 0 ]

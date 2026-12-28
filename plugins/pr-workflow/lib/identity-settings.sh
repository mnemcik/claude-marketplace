# identity-settings.sh — reads the seven settings of the author sessions' own GitHub identity (README, pr-identity), and
# author_sandbox, which needs them (README, "The author sandbox").
# Sourced by bin/pr-identity, bin/pr-fork-runs and bin/pr-session. Not a command.
# shellcheck shell=bash

ID_KEYS="author_login author_app_client_id author_app_key_file push_app_client_id push_app_key_file fork_owner owner_login"

# The checks on the seven values, for a list of option objects (one profile, or every pr-workflow@* entry of the user
# settings). Prints one JSON value: {error}, {none: true} or {values: [seven], repos: [owner/repo]}. pr-session uses
# identity_errors for a profile's values too, so the rules are written once.
# shellcheck disable=SC2016
ID_JQ='
  def id_keys: ["author_login","author_app_client_id","author_app_key_file","push_app_client_id","push_app_key_file","fork_owner","owner_login"];
  def id_list($k): (.[$k] // "" | if type == "string" then . else "" end) | split(",") | map(gsub("^[[:space:]]+|[[:space:]]+$"; "")) | map(select(. != ""));
  # The first thing wrong with one set of options, or nothing.
  def identity_errors:
    . as $o
    | (id_keys[] as $k | select(has($k)) | .[$k] | select(type != "string" or test("[[:cntrl:]\u2028\u2029\u0027]")) | "\($k) must be a string without control characters or a single quote"),
      (if any(id_keys[]; ($o[.] // "") != "" and ($o[.] | type) == "string") then
        (id_keys[] as $k | select(($o[$k] // "") == "") | "the seven settings of the author identity go together: \($k) is empty") else empty end),
      (("author_app_client_id","push_app_client_id") as $k | select((.[$k] | type) == "string" and (.[$k] | test("^[A-Za-z0-9._-]*$") | not)) | "\($k) may hold only letters, digits and . _ -"),
      (("author_app_key_file","push_app_key_file") as $k | select((.[$k] | type) == "string" and .[$k] != "" and (.[$k] | startswith("/") | not)) | "\($k) must be an absolute path"),
      (("fork_owner","owner_login") as $k | select((.[$k] | type) == "string" and .[$k] != "" and (.[$k] | test("^[A-Za-z0-9][A-Za-z0-9-]*$") | not)) | "\($k) must be a GitHub login"),
      (select((.author_login | type) == "string" and .author_login != "" and (.author_login | test("^[A-Za-z0-9][A-Za-z0-9-]*\\[bot\\]$") | not)) | "author_login must be an App login that ends in [bot]"),
      (select((.author_login | type) == "string" and .author_login != "") | (.author_login | ascii_downcase) as $a | select(any(id_list("bot_logins")[]; ascii_downcase == $a)) | "author_login must not be in bot_logins"),
      (select((.author_login | type) == "string" and (.owner_login | type) == "string" and .owner_login != "" and (.author_login | ascii_downcase) == ((.owner_login | ascii_downcase) + "[bot]")) | "the author App must not have the name of owner_login");
  # author_sandbox, for the same list: {sandbox} and, when it is wrong, {sandbox_error}, which only stops authors.
  def sandbox_read: (map(.author_sandbox | if . == null then "" else . end) | unique) as $s
    | if any($s[]; type != "string" or test("[[:cntrl:]\u2028\u2029\u0027]")) then {sandbox: "", sandbox_error: "author_sandbox must be a string without control characters or a single quote"}
      elif ($s | length) > 1 then {sandbox: "", sandbox_error: "two pr-workflow@… entries differ in author_sandbox"}
      elif any($s[]; . != "" and (startswith("/") | not)) then {sandbox: "", sandbox_error: "author_sandbox must be an absolute path"}
      else {sandbox: ($s[0] // "")} end;
  def identity_values:
    ([.[] | [identity_errors][0] // empty][0]) as $e
    | (map(. as $o | id_keys | map($o[.] // "")) | unique) as $u
    | (map(id_list("author_repos") + id_list("intake_repos")) | add // [] | unique_by(ascii_downcase)) as $r
    | if $e then {error: $e}
      elif ($u | length) > 1 then {error: "two pr-workflow@… entries differ in the settings of the author identity"}
      elif ($u | length) == 0 or all($u[0][]; . == "") then {none: true}
      elif any($r[]; test("^[A-Za-z0-9._-]+/[A-Za-z0-9._-]+$") | not) then {error: "author_repos or intake_repos has a bad entry"}
      elif ($r | length) == 0 then {error: "author_repos and intake_repos are empty"}
      elif ($r | map(split("/")[0] | ascii_downcase) | unique | length) > 1 then {error: "the author identity needs all author and intake repos under one account"}
      elif ($r[0] | split("/")[0] | ascii_downcase) == ($u[0][5] | ascii_downcase) then {error: "fork_owner must be another account than the one that owns the repos"}
      else {values: $u[0], repos: $r} end;
  def identity_read: sandbox_read as $s | identity_values + $s;
'

# id_hidden PATH: true when PATH can't be told apart from a missing one (a link on it that leads nowhere, or a folder
# above it that can't be searched).
id_hidden() {
  local d=$1
  [ -L "$d" ] && [ ! -e "$d" ] && return 0
  [ -e "$d" ] && return 1
  while :; do
    case "$d" in */*) d=${d%/*}; [ -n "$d" ] || d=/ ;; *) d=. ;; esac
    [ -L "$d" ] && [ ! -e "$d" ] && return 0
    if [ -e "$d" ]; then { [ ! -d "$d" ] || [ -x "$d" ]; } && return 1; return 0; fi
    { [ "$d" = / ] || [ "$d" = . ]; } && return 1
  done
}

# id_safe_dir DIR: true when the folder is yours and writable by you alone, and every folder above it is yours or root's
# and not writable by group or others, unless sticky: nobody else can swap a part of the path. Sets ID_DIR, its path
# without links, for all later use; or ID_ERROR. With "above" as second argument, DIR is only a folder on the way: it is
# checked like those above it. Owner and mode bits only: an access list (ACL) that lets others write isn't seen, and
# neither is a folder that holds a link on the way, because the check starts from the path without links.
# shellcheck disable=SC2034
id_safe_dir() {
  local d o u fix
  ID_DIR=""
  u=$(id -u) && d=$(CDPATH="" cd -P -- "$1" 2>/dev/null && pwd -P) && [ -n "$d" ] || { ID_ERROR="can't open the folder $1"; return 1; }
  case "$d" in *[[:cntrl:]]*) ID_ERROR="a control character in the path of the folder $1"; return 1 ;; esac
  # The hint for a folder of yours; one of somebody else's isn't yours to change.
  hint() { fix=""; [ ! -O "$1" ] || fix=" (fix: chmod go-w $(printf %q "$1"))"; }
  # A find that fails or complains counts as a hit.
  if [ "${2:-}" != above ]; then
    o=$(find "$d" -prune \( ! -user "$u" -o -perm -020 -o -perm -002 \) -print 2>&1) && [ -z "$o" ] \
      || { hint "$d"; ID_ERROR="the folder $d isn't yours, or group or others can write to it$fix"; return 1; }
  fi
  ID_DIR=$d
  [ "${2:-}" = above ] || d=$(dirname "$d")
  while :; do
    o=$(find "$d" -prune \( ! -user "$u" ! -user 0 -o \( -perm -020 -o -perm -002 \) ! -perm -1000 \) -print 2>&1) && [ -z "$o" ] \
      || { hint "$d"; ID_ERROR="the folder $d, above $1, isn't yours or root's, or group or others can write to it$fix"; ID_DIR=""; return 1; }
    [ "$d" != / ] || break
    d=$(dirname "$d")
  done
}

# identity_load [PROFILE]: the settings of that profile, or without one of the user settings.
# Returns 0 configured (sets ID_<setting> and the array ID_REPOS), 2 not configured, 1 with the reason in ID_ERROR.
# With 0 and 2 also ID_author_sandbox (empty for an empty settings file), or what is wrong with that setting in ID_SANDBOX_ERROR.
# ID_* are read by the scripts that source this file.
# shellcheck disable=SC2034
identity_load() {
  local profile=${1:-} f out k l
  ID_ERROR="" ID_REPOS=() ID_author_sandbox="" ID_SANDBOX_ERROR=""
  for k in $ID_KEYS; do printf -v "ID_$k" %s ""; done
  command -v jq >/dev/null 2>&1 || { ID_ERROR="jq not found (needed to read the settings)"; return 1; }
  if [ -n "$profile" ]; then
    case "$profile" in *[!A-Za-z0-9_]*|_*) ID_ERROR="bad profile name"; return 1 ;; esac
    id_safe_dir "${XDG_CONFIG_HOME:-${HOME:-}/.config}/pr-workflow/profiles" || { ID_ERROR="profile $profile: $ID_ERROR"; return 1; }
    f="$ID_DIR/$profile.json"
    { [ -f "$f" ] && [ ! -L "$f" ] && [ -O "$f" ] && [ -z "$(find "$f" -prune \( -perm -020 -o -perm -002 \) -print 2>&1)" ]; } \
      || { ID_ERROR="profile $profile: no such file, a link, not yours, or writable by others"; return 1; }
    out=$(jq -c -s "$ID_JQ"' if length != 1 or (.[0] | type) != "object" then {error: "not one JSON object"} else identity_read end' "$f" 2>/dev/null) \
      || { ID_ERROR="profile $profile: can't be read as JSON"; return 1; }
  else
    f="${CLAUDE_CONFIG_DIR:-${HOME:-}/.claude}/settings.json"
    id_hidden "$f" && { ID_ERROR="can't tell whether the user settings $f exist"; return 1; }
    [ -e "$f" ] || return 2
    out=$(jq -c -s "$ID_JQ"'
      if length == 0 then {none: true}
      elif length > 1 or (.[0] | type) != "object" or ((.[0].pluginConfigs // {}) | type) != "object" then {error: "not the shape Claude Code writes"}
      else [(.[0].pluginConfigs // {}) | to_entries[] | select(.key | startswith("pr-workflow@")) | .value | if type == "object" then (.options // {}) else 0 end]
        | if any(.[]; type != "object") then {error: "not the shape Claude Code writes"} else identity_read end
      end' "$f" 2>/dev/null) || { ID_ERROR="the user settings $f can't be read as JSON"; return 1; }
  fi
  case "$out" in '{"none":true'*|'{"values":'*)
    { IFS= read -r ID_author_sandbox; IFS= read -r ID_SANDBOX_ERROR; } < <(printf '%s' "$out" | jq -r '.sandbox // "", .sandbox_error // ""') \
      || { ID_ERROR="the settings couldn't be read"; return 1; } ;;
  esac
  case "$out" in
    '{"none":true'*) return 2 ;;
    '{"values":'*) ;;
    *) ID_ERROR=$(printf '%s' "$out" | jq -r '.error // "unexpected settings"' 2>/dev/null); ID_ERROR=${ID_ERROR:-unexpected settings}
       [ -z "$profile" ] || ID_ERROR="profile $profile: $ID_ERROR"; return 1 ;;
  esac
  { for k in $ID_KEYS; do IFS= read -r l || return 1; printf -v "ID_$k" %s "$l"; done
    while IFS= read -r l; do ID_REPOS+=("$l"); done; } < <(printf '%s' "$out" | jq -r '.values[], .repos[]')
  [ ${#ID_REPOS[@]} -gt 0 ] && [ -n "$ID_owner_login" ] || { ID_ERROR="the settings couldn't be read"; return 1; }
}

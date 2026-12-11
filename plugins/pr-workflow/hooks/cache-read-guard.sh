#!/bin/bash
# pr-workflow PreToolUse hook (Bash, `if: "Bash(sed *)"`). Denies a `sed`
# subcommand one of whose file arguments names a file of this plugin in the
# plugin cache (/plugins/cache/<marketplace>/pr-workflow/...), every time, and
# says to read it with the Read tool. Claude Code checks `sed` as a possible
# write; through a config folder linked into a `.claude` folder that becomes a
# "sensitive file" dialog no allow rule or working directory clears (#73).
# Never returns "allow". Fails open on any error.
#
# What counts (it doesn't rely on the `if` filter):
# - heredoc bodies are removed first (quote-blind), then the command is split
#   into shell words: quotes are taken off a word, and only unquoted ; & | ( )
#   newlines, $( and backticks end a subcommand. Text inside quotes, including
#   $(...) and backticks in double quotes, stays part of its word.
# - a subcommand is a `sed` one when its first word, after VAR=value prefixes,
#   shell keywords and the wrappers command, builtin, exec, env, nice, nohup,
#   noglob, stdbuf and timeout (with their options), is `sed` or a path ending
#   in /sed.
# - its file arguments are its non-option words other than the script (the
#   first non-option word when no -e/-f is given) and every -f value. -e
#   values, -l values, a BSD in-place suffix (`-i ''`, `-i .bak`), fd numbers
#   (`2>`, `>&1`) and input redirection (`< path`) are not; an output
#   redirection target (`> path`, `&> path`) is.
# - a leading `~/`, `$HOME/` or `${HOME}/` is expanded; a word starting with
#   another `$` is matched and named as written; `$'...'` and `$"..."` quotes
#   lose their `$`.
# - a relative argument is read against the call's working directory; `.`,
#   `..` and repeated slashes are resolved by name (links aren't followed).
# - an unquoted `#` starting a word starts a comment, to the end of the line.
# Known limits (all fail open: no deny, Claude Code's own check applies):
# other wrappers (`xargs`, `sh -c`), abbreviated wrapper long options
# (`timeout --sig KILL`), a path in a variable or `eval`, a `cd`
# earlier in the same command (relative paths are read against the call's
# working directory), `$(sed ...)` inside double quotes, and commands over
# 128 KiB.

trap 'exit 0' ERR
export LC_ALL=C   # lengths in bytes; awk splits bytes
input=$(cat) || exit 0
command -v jq >/dev/null 2>&1 || exit 0

cmd=$(printf '%s' "$input" | jq -r '.tool_input.command // empty' 2>/dev/null) || exit 0
cwd=$(printf '%s' "$input" | jq -r '.cwd // empty' 2>/dev/null) || exit 0
[ -n "$cmd" ] || exit 0

# Cheap pre-check: no `sed`, or neither `pr-workflow/` in the command (a
# relative path may start anywhere below the cache) nor a cwd inside the plugin's
# cache, passes; so does a command over 128 KiB (building one long quoted word
# costs quadratic time in macOS awk). The awk scan decides on the resolved path.
case "$cmd" in *sed*) ;; *) exit 0 ;; esac
[ ${#cmd} -le 131072 ] || exit 0
case "$cmd" in *pr-workflow/*) ;; *) case "$cwd/" in */plugins/*cache/*pr-workflow/*) ;; *) exit 0 ;; esac ;; esac

# The scan runs in awk, a line at a time (bash 3.2's ${s:i:1} is linear per
# call, so a long message body would take quadratic time).
# shellcheck disable=SC2016
prog='
function norm(p,   parts, n, k, d, st, out) {
  n = split(p, parts, "/"); d = 0
  for (k = 1; k <= n; k++) {
    if (parts[k] == "" || parts[k] == ".") continue
    if (parts[k] == "..") { if (d > 0) d--; continue }
    st[++d] = parts[k]
  }
  out = ""
  for (k = 1; k <= d; k++) out = out "/" st[k]
  return (substr(p, length(p)) == "/") ? out "/" : out
}
function is_cache(p,   h) {
  h = ENVIRON["HOME"]
  if (substr(p, 1, 2) == "~/") p = h substr(p, 2)
  else if (h != "" && substr(p, 1, 6) == "$HOME/") p = h substr(p, 6)
  else if (h != "" && substr(p, 1, 8) == "${HOME}/") p = h substr(p, 8)
  if (substr(p, 1, 1) == "$") { resolved = p; return p ~ /\/plugins\/cache\/[^\/]+\/pr-workflow\// }
  if (substr(p, 1, 1) != "/" && cwd != "") p = cwd "/" p
  if (substr(p, 1, 1) != "/") return 0
  p = norm(p)
  resolved = p
  return p ~ /\/plugins\/cache\/[^\/]+\/pr-workflow\//
}
function check_sed(s,   k, w, nn, nf, have, done, j, c, rest, L, nonopt, files) {
  nn = 0; nf = 0; have = 0; done = 0
  for (k = s + 1; k <= nw; k++) {
    w = W[k]
    if (done || w == "-" || substr(w, 1, 1) != "-") { nonopt[++nn] = w; continue }
    if (w == "--") { done = 1; continue }
    if (w ~ /^--expression=/) { have = 1; continue }
    if (w == "--expression") { have = 1; k++; continue }
    if (w ~ /^--file=/) { have = 1; files[++nf] = substr(w, 8); continue }
    if (w == "--file") { have = 1; if (k < nw) files[++nf] = W[k + 1]; k++; continue }
    if (w == "--line-length") { k++; continue }
    if (substr(w, 1, 2) == "--") continue
    L = length(w)
    for (j = 2; j <= L; j++) {
      c = substr(w, j, 1)
      if ((c == "i" || c == "I") && j == L && k < nw && (W[k + 1] == "" || (substr(W[k + 1], 1, 1) == "." && W[k + 1] !~ /\//))) { k++; break }
      if (c == "e" || c == "f" || c == "l") {
        rest = substr(w, j + 1)
        if (rest == "" && k < nw) rest = W[++k]
        if (c == "e") have = 1
        if (c == "f") { have = 1; files[++nf] = rest }
        break
      }
    }
  }
  for (j = (have ? 1 : 2); j <= nn; j++) if (is_cache(nonopt[j])) { found = resolved; return }
  for (j = 1; j <= nf; j++) if (is_cache(files[j])) { found = resolved; return }
}
function end_word() {
  if (hw) { if (skip) skip = 0; else W[++nw] = word }
  word = ""; hw = 0
}
function end_cmd(   k, w, wr) {
  k = 1
  while (k <= nw) {
    w = W[k]
    if (w == "!" || w == "{" || w == "if" || w == "then" || w == "else" || w == "elif" || w == "do" || w == "while" || w == "until" || w == "time") { k++; continue }
    if (w ~ /^[A-Za-z_][A-Za-z0-9_]*=/) { k++; continue }
    if (w == "command" || w == "builtin" || w == "exec" || w == "env" || w == "nice" || w == "nohup" || w == "noglob" || w == "stdbuf" || w == "timeout") {
      wr = w; k++
      while (k <= nw && substr(W[k], 1, 1) == "-" && W[k] != "-") {
        if (W[k] == "--") { k++; break }
        if ((wr == "env" && (W[k] == "-u" || W[k] == "-C" || W[k] == "-S" || W[k] == "--unset" || W[k] == "--chdir" || W[k] == "--split-string")) || (wr == "nice" && (W[k] == "-n" || W[k] == "--adjustment")) || (wr == "exec" && W[k] == "-a") || (wr == "stdbuf" && (W[k] == "-i" || W[k] == "-o" || W[k] == "-e" || W[k] == "--input" || W[k] == "--output" || W[k] == "--error")) || (wr == "timeout" && (W[k] == "-s" || W[k] == "-k" || W[k] == "--signal" || W[k] == "--kill-after"))) k++
        k++
      }
      if (wr == "timeout" && k <= nw) k++
      continue
    }
    break
  }
  if (k <= nw && (W[k] == "sed" || W[k] ~ /\/sed$/)) check_sed(k)
  nw = 0
}
BEGIN { cwd = ENVIRON["CRG_CWD"]; cur = ""; qh = 0; qt = 0; nl = 0 }
# 1. Heredoc bodies are dropped (quote-blind).
{
  line = $0
  if (cur != "") {
    chk = line
    if (substr(cur, 1, 1) == "-") sub(/^\t+/, "", chk)
    if (chk == substr(cur, 2)) { cur = ""; if (qh < qt) cur = Q[++qh] }
    next
  }
  L[++nl] = line
  rest = line
  while (match(rest, /(^|[^<])<<-?[ \t]*[\\"\047]?[A-Za-z0-9_.-]+/)) {
    m = substr(rest, RSTART, RLENGTH)
    rest = substr(rest, RSTART + RLENGTH)
    m = substr(m, index(m, "<<") + 2)
    d = "+"
    if (substr(m, 1, 1) == "-") { d = "-"; m = substr(m, 2) }
    sub(/^[ \t]*[\\"\047]?/, "", m)
    Q[++qt] = d m
  }
  if (cur == "" && qh < qt) cur = Q[++qh]
}
# 2. Shell words and subcommands.
END {
  nw = 0; word = ""; hw = 0; skip = 0; q = 0; found = ""
  for (ln = 1; ln <= nl && found == ""; ln++) {
  n = split(L[ln], ch, "")
  ch[++n] = "\n"
  for (i = 1; i <= n && found == ""; i++) {
    c = ch[i]; nx = (i < n) ? ch[i + 1] : ""
    if (c == "\n" && q == 0 && comment) { comment = 0 }
    if (comment) continue
    if (q == 1) { if (c == "\047") q = 0; else word = word c; continue }
    if (q == 2) {
      if (c == "\"") q = 0
      else if (c == "\\" && (nx == "\"" || nx == "\\" || nx == "$" || nx == "`")) { word = word nx; i++ }
      else if (c == "\\" && nx == "\n") i++
      else word = word c
      continue
    }
    if (c == "\\") { if (nx != "\n") { word = word nx; hw = 1 }; i++ }
    else if (c == "\047") { q = 1; hw = 1 }
    else if (c == "\"") { q = 2; hw = 1 }
    else if (c == " " || c == "\t") end_word()
    else if (c == "#" && !hw) comment = 1
    else if (c == "&" && nx == ">") { end_word(); i++; if (i < n && ch[i + 1] == ">") i++ }
    else if (c == "\n" || c == ";" || c == "&" || c == "|" || c == "(" || c == ")" || c == "`") { end_word(); end_cmd() }
    else if (c == "$" && nx == "(") { end_word(); end_cmd(); i++ }
    else if (c == "$" && (nx == "\047" || nx == "\"")) hw = 1
    else if (c == "<") {
      if (hw && word ~ /^[0-9]+$/) { word = ""; hw = 0 }
      end_word()
      if (nx == "<") {
        i++
        if (i < n && (ch[i + 1] == "<" || ch[i + 1] == "-")) i++
        skip = 1
      } else if (nx != "(") {
        if (nx == "&") i++
        skip = 1
      }
    }
    else if (c == ">") {
      if (hw && word ~ /^[0-9]+$/) { word = ""; hw = 0 }
      end_word()
      if (nx == ">" || nx == "|") i++
      else if (nx == "&") { i++; if (i < n && ch[i + 1] ~ /^[0-9-]$/) skip = 1 }
    }
    else { word = word c; hw = 1 }
  }
  }
  if (found == "") { end_word(); end_cmd() }
  if (found != "") print found
}'
found=$(printf '%s' "$cmd" | CRG_CWD="$cwd" awk "$prog" 2>/dev/null) || exit 0
[ -n "$found" ] || exit 0

reason="pr-workflow: don't read the plugin's own files with \`sed\`: Claude Code checks \`sed\` as a possible write, and when the plugin cache is reached through a linked config folder that stops at a permission dialog no rule clears (claude-marketplace#73). Read $found with the Read tool instead (its offset and limit take a line range; Grep finds a section's line)."
jq -n --arg r "$reason" '{hookSpecificOutput:{hookEventName:"PreToolUse",permissionDecision:"deny",permissionDecisionReason:$r}}'
exit 0

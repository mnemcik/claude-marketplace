#!/bin/bash
# Offline tests for bin/pr-fork-runs. Run: bash plugins/pr-workflow/tests/test-pr-fork-runs.sh
set -u
here=$(cd "$(dirname "$0")/.." && pwd)
fr="$here/bin/pr-fork-runs"
tmp=$(cd "$(mktemp -d)" && pwd -P)
trap 'rm -rf "$tmp"' EXIT
unset PR_WORKFLOW_PROFILE XDG_CONFIG_HOME
mkdir -p "$tmp/bin" "$tmp/cfg"
export PATH="$tmp/bin:$PATH" FIX="$tmp/fix" CLAUDE_CONFIG_DIR="$tmp/cfg" PR_FORK_RUNS_WAIT=2 PR_FORK_RUNS_POLL=1

# The short wait is for cases where nothing appears; one that expects something later sets a long one, so that a busy
# machine doesn't decide the result.

# Fake GitHub: the pull request in $FIX/pr (then pr.2, pr.3 … when they exist, one per read), the runs in $FIX/runs (or
# runs.2 …), the workflow files in $FIX/wf/. Approving a run lets it run: its conclusion goes and it is in progress.
cat > "$tmp/bin/gh" <<'E'
#!/bin/bash
[ "$1" = api ] || exit 1; shift
path="" method=GET raw=0
while [ $# -gt 0 ]; do
  case "$1" in --method) method=$2; shift 2 ;; -H) raw=1; shift 2 ;; --paginate) shift ;; --jq) shift 2 ;; *) path=$1; shift ;; esac
done
echo "$method $path" >> "$FIX/calls"
nth() { local n; n=$(grep -c "^GET $2" "$FIX/calls"); while [ "$n" -gt 1 ] && [ ! -f "$FIX/$1.$n" ]; do n=$((n - 1)); done; if [ "$n" -gt 1 ]; then echo "$FIX/$1.$n"; else echo "$FIX/$1"; fi; }
no() { echo '{"message":"Not Found","status":"404"}'; exit 1; }
[ ! -f "$FIX/fail" ] || ! grep -q "$(cat "$FIX/fail")" <<< "$method $path" || { echo '{"message":"Server Error","status":"500"}'; exit 1; }
case "$method $path" in
  "GET repos/o/r/pulls/5") cat "$(nth pr repos/o/r/pulls/5)" ;;
  "GET repos/o/r/actions/runs?head_sha="*) f=$(nth runs 'repos/o/r/actions/runs')
    jq -c --rawfile a <(cat "$FIX/approved" 2>/dev/null) '($a | split("\n")) as $a | .workflow_runs |= map(if (.id | tostring | IN($a[])) then .status = "in_progress" | .conclusion = null else . end)' "$f" ;;
  "POST repos/o/r/actions/runs/"*"/approve") i=${path%/approve}; echo "${i##*/}" >> "$FIX/approved"; echo '{}' ;;
  "GET repos/o/r/contents/.github/workflows?ref="*) [ -d "$FIX/wf" ] || no; [ ! -f "$FIX/empty" ] || exit 0
    for f in "$FIX"/wf/*; do [ -f "$f" ] && jq -nc --arg n "${f##*/}" '{name: $n, path: (".github/workflows/" + $n), type: "file"}'; done | jq -sc . ;;
  "GET repos/o/r/contents/.github/workflows/"*) f=${path#*workflows/}; [ $raw = 1 ] && cat "$FIX/wf/${f%%\?*}" ;;
  "GET repos/o/r/commits/"*) [ -f "$FIX/nocommit" ] || echo "{\"sha\":\"${path##*/}\"}" ;;
  *) no ;;
esac
E
chmod +x "$tmp/bin/gh"
H=abcdef1234567890abcdef1234567890abcdef12 M=1234567890abcdef1234567890abcdef12345678
settings() { jq -nc '{pluginConfigs: {"pr-workflow@m": {options: {author_repos: "o/r", intake_repos: "o/r, o/s", author_login: "au-app[bot]", author_app_client_id: "a", author_app_key_file: "/a", push_app_client_id: "p", push_app_key_file: "/p", fork_owner: "forks", owner_login: "me"}}}}' > "$tmp/cfg/settings.json"; }
pr() { jq -nc --arg h "$H" --arg m "$M" '{state: "open", user: {login: "au-app[bot]", type: "Bot"}, base: {repo: {full_name: "o/r"}}, head: {sha: $h, ref: "topic", repo: {full_name: "forks/r", fork: true}}, mergeable: true, merge_commit_sha: $m}' | jq -c "${2:-.}" > "$FIX/${1:-pr}"; }
runs() { # FILE [id status conclusion event repo]…
  local f=$1 a='[]'; shift
  while [ $# -gt 0 ]; do a=$(jq -c --argjson i "$1" --arg s "$2" --arg c "$3" --arg e "$4" --arg r "$5" --arg h "$H" '. + [{id: $i, name: "CI", status: $s, conclusion: (if $c == "-" then null else $c end), event: $e, head_sha: $h, head_branch: "topic", head_repository: {full_name: $r}}]' <<< "$a"); shift 5; done
  jq -nc --argjson a "$a" '{total_count: ($a | length), workflow_runs: $a}' > "$FIX/$f"
}
wf() { mkdir -p "$FIX/wf"; printf '%b' "$2" > "$FIX/wf/$1"; }
reset() { rm -rf "$FIX"; mkdir -p "$FIX"; : > "$FIX/calls"; settings; pr; runs runs; wf ci.yml 'name: CI\non:\n  push:\n  pull_request:\njobs:\n  a: 1\n'; }
pass=0; fail=0
ok() { pass=$((pass + 1)); }
no() { fail=$((fail + 1)); echo "FAIL: $1"; printf '%s\n' "$out" | sed 's/^/    /'; }
run() { out=$("${BASH:-bash}" "$fr" "$@" 2>&1); rc=$?; }
t() { if [ "$rc" = "$2" ] && case "$out" in *"$3"*) true ;; *) false ;; esac; then ok; else no "$1: exit $rc, want $2 and: $3"; fi; }
approved() { local a; a=$(cat "$FIX/approved" 2>/dev/null | tr '\n' ' '); [ "$a" = "$2" ] && ok || no "$1: approved '$a', want '$2'"; }
W="completed action_required pull_request forks/r"

# AC10: what waits is started, whichever way GitHub shows that it waits; what runs or ended is left alone.
reset; runs runs 1 $W 2 action_required - pull_request forks/r 3 completed success pull_request forks/r; run approve o/r 5
t "approve starts what waits" 0 "ok: 2 runs started on o/r#5 @ $H"; approved "approve" "1 2 "
reset; runs runs 1 in_progress - pull_request forks/r; run approve o/r 5; t "a run that started by itself is success" 0 "ok: 0 runs started"; approved "started by itself" ""
reset; runs runs 1 $W; runs runs.2 1 $W 2 $W; PR_FORK_RUNS_WAIT=60 run approve o/r 5; t "a run that appears after the first start" 0 "ok: 2 runs"; approved "the later one" "1 2 "
reset; runs runs.2 7 $W; PR_FORK_RUNS_WAIT=60 run approve o/r 5; t "a run that appears later" 0 "ok: 1 runs"; approved "waited for" "7 "
reset; run approve o/r 5; t "no run appears" 2 "no run appeared on o/r#5 @ $H in 2 seconds"
reset; runs runs 9 completed action_required push forks/r; run approve o/r 5; t "a run of another event is started, but isn't the pull request's" 2 "no run appeared"; approved "another event" "9 "
reset; runs runs 1 $W; echo 'POST' > "$FIX/fail"; run approve o/r 5; t "a refused start" 1 "can't start run 1"
# The same commit on somebody else's pull request.
reset; runs runs 4 completed action_required pull_request outsider/r 1 $W; run approve o/r 5; t "only the fork's runs" 0 "ok: 1 runs"; approved "only the fork's" "1 "
reset; runs runs 4 completed action_required pull_request outsider/r; run approve o/r 5; t "somebody else's run doesn't count" 2 "no run appeared"; approved "somebody else's" ""
# The same commit on another pull request from the fork: an earlier one, whose work goes on from another branch.
other() { jq '.workflow_runs[0].head_branch = "old-topic"' "$FIX/runs" > "$FIX/x"; mv "$FIX/x" "$FIX/runs"; }
reset; runs runs 4 $W 1 $W; other; run approve o/r 5; t "only this branch's runs" 0 "ok: 1 runs"; approved "only this branch's" "1 "
reset; runs runs 4 $W; other; run approve o/r 5; t "another branch's run doesn't count" 2 "no run appeared"; approved "another branch's" ""
reset; runs runs 4 completed success pull_request forks/r; other; run check o/r 5; t "check: another branch's run doesn't count" 2 "has no run yet"
reset; pr pr '.head.ref = null'; run check o/r 5; t "a pull request without a branch" 1 "can't read the branch"
# A push meanwhile.
reset; runs runs 1 completed success pull_request forks/r; pr pr.2 '.head.sha = "ffffff1234567890abcdef1234567890abcdef12"'; run check o/r 5; t "check: the head moved" 2 "moved from abcdef1 to ffffff1"
reset; pr pr.2 '.head.sha = "ffffff1234567890abcdef1234567890abcdef12"'; PR_FORK_RUNS_WAIT=60 run approve o/r 5; t "the head moved" 1 "moved from abcdef1 to ffffff1"

# Whose pull request: nobody else's, and nothing is started for them.
while IFS='~' read -r name edit why; do
  for c in approve check; do reset; runs runs 1 $W; pr pr "$edit"; run $c o/r 5; t "$c: $name" 1 "$why"; approved "$c: $name" ""; done
done <<'E'
an outside contributor's~.user = {login: "someone", type: "User"} | .head.repo.full_name = "someone/r"~the author App didn't open it
a person with the App's bare name~.user = {login: "au-app", type: "User"}~the author App didn't open it
a person's, whatever the login says~.user.type = "User"~the author App didn't open it
another bot's~.user.login = "dependabot[bot]" | .head.repo = {full_name: "o/r", fork: false}~the author App didn't open it
the owner's~.user = {login: "me", type: "User"}~the author App didn't open it
from another fork~.head.repo.full_name = "someone/r"~doesn't come from the fork forks/r
from the repo itself~.head.repo = {full_name: "o/r", fork: false}~doesn't come from the fork
from a deleted fork~.head.repo = null~doesn't come from the fork
a repo of that name that is no fork~.head.repo.fork = false~doesn't come from the fork
closed~.state = "closed"~isn't open
E
reset; pr pr '.user.login = "AU-App[bot]" | .head.repo.full_name = "Forks/R"'; runs runs 1 $W; run approve O/R 5; t "names in another case" 0 "ok: 1 runs"

# check.
reset; runs runs 1 completed success pull_request forks/r 2 completed failure pull_request forks/r; run check o/r 5; t "all ended" 0 "done: 2 runs on o/r#5 @ $H"
reset; runs runs 1 completed success pull_request forks/r 2 $W; run check o/r 5; t "one waits" 2 "run 2 (CI) waits for an approval"
for s in queued in_progress waiting pending requested; do reset; runs runs 1 completed success pull_request forks/r 2 $s - pull_request forks/r; run check o/r 5; t "one is $s" 2 "run 2 (CI) is still going"; done
reset; run check o/r 5; t "none yet" 2 "has no run yet"
reset; runs runs 1 completed success push forks/r; run check o/r 5; t "only another event's" 2 "has no run yet"
reset; runs runs 1 completed success pull_request outsider/r; run check o/r 5; t "only somebody else's" 2 "has no run yet"
reset; runs runs 1 $W; run check o/r 5; approved "check starts nothing" ""

for c in approve check; do
  reset; runs runs 1 completed success pull_request forks/r 2 $W; jq '.workflow_runs[1].head_repository = null' "$FIX/runs" > "$FIX/x"; mv "$FIX/x" "$FIX/runs"; run $c o/r 5; t "$c: a run that names no repository" 1 "which repository and branch these come from: 2"
  reset; runs runs 1 completed success pull_request forks/r 2 $W; jq '.workflow_runs[1].head_branch = null' "$FIX/runs" > "$FIX/x"; mv "$FIX/x" "$FIX/runs"; run $c o/r 5; t "$c: a run that names no branch" 1 "which repository and branch these come from: 2"; approved "$c: no branch" ""
  reset; runs runs 1 completed success pull_request forks/r; jq '.total_count = 5' "$FIX/runs" > "$FIX/x"; mv "$FIX/x" "$FIX/runs"; run $c o/r 5; t "$c: a list that isn't complete" 1 "can't list the runs"
done
reset; runs runs 1 completed success pull_request forks/r; runs more 2 $W; jq '.total_count = 2' "$FIX/runs" > "$FIX/x"; jq '.total_count = 2' "$FIX/more" >> "$FIX/x"; mv "$FIX/x" "$FIX/runs"; run check o/r 5; t "a run on the second page" 2 "run 2 (CI) waits"

# A conflict: GitHub starts nothing. Runs from before it still count.
for c in approve check; do reset; pr pr '.mergeable = false'; run $c o/r 5; t "$c: a conflict" 3 "has a conflict with its base"; done
reset; pr pr '.mergeable = false'; runs runs 1 $W; run approve o/r 5; t "a conflict with a run waiting" 0 "ok: 1 runs"
reset; pr pr '.mergeable = false'; runs runs 1 completed success pull_request forks/r; run check o/r 5; t "a conflict after the runs" 0 "done"
reset; pr pr '.mergeable = null'; run check o/r 5; t "check: not worked out yet" 2 "still working out"
reset; pr pr '.mergeable = null'; pr pr.2 '.mergeable = false'; PR_FORK_RUNS_WAIT=60 run approve o/r 5; t "approve: worked out later" 3 "conflict"

# Whether the repo has a workflow for pull requests: a file that names the event has one, wherever it stands.
none() { for c in approve check; do run $c o/r 5; if [ $c = approve ]; then t "$1 ($c)" 0 "no workflow for pull requests"; else t "$1 ($c)" 0 "done: 0 runs"; fi; done; }
reset; rm -r "$FIX/wf"; none "no workflows"
reset; rm -r "$FIX/wf"; echo 'commits/' > "$FIX/fail"; run check o/r 5; t "no workflows, and a test merge that can't be read" 1 "can't list the workflows"
reset; rm "$FIX/wf/ci.yml"; none "an empty folder"
reset; wf ci.yml 'on:\n  push: {branches: ["main", '"'"'v*'"'"']}\n  schedule:\n    - cron: "0 3 * * 1"  # Mondays\njobs:\n  a:\n    run: |\n      make \\\\\n        all "x\\n"\n'; none "a push-only workflow"
reset; wf ci.yml "on:\n  push:\n    tags: ['v[0-9]+.[0-9]+']\njobs: 1\n"; none "a release workflow with a quoted tag filter"
reset; wf ci.yml 'on:\n  pull_request_target:\n  pull_request_review:\njobs: 1\n'; none "other events with that beginning"
for x in 'on: pull_request\n' 'on: [push, pull_request]\n' '"on":\n  pull_request:\n    branches: [main]\n' "'on':\n- push\n- 'pull_request'\njobs: 1\n" 'on:\r\n  pull_request:\r\njobs: 1\r\n' 'on: {pull_request: {}}\n' 'on: [push,\npull_request]\njobs: 1\n' \
         'on: {push: {branches: ["a #b"]}, pull_request: {}}\n' 'on: [push, "]",\npull_request]\njobs: 1\n' "on: [it's, 'a]',\npull_request]\njobs: 1\n" 'on: # x\r  pull_request:\njobs: 1\n' 'on: # x\rpull_request\n' 'on: # x\302\205  pull_request:\njobs: 1\n' 'on: # x\342\200\250  pull_request:\njobs: 1\n' \
         'x: &all [pull_request]\non: *all\n' 'on: "pull\\x5frequest"\n' 'on: "pull\\u005frequest"\n' 'on: "pull_\\\n  request"\n' 'on: "pull_\\\r\n  request"\r\n' 'on: push\njobs:\n  a:\n    if: github.event_name == '"'pull_request'"'\n'; do
  reset; wf ci.yml "$x"; run check o/r 5; t "names it: $x" 2 "has no run yet"; done
reset; wf a.yml 'on: push\n'; wf b.yaml 'on: pull_request\n'; run check o/r 5; t "in the second file" 2 "has no run yet"
reset; wf notes.md 'on: pull_request\n'; rm "$FIX/wf/ci.yml"; none "not a workflow file"
grep -q "ref=$M" "$FIX/calls" && ok || no "the files of the test merge are read"

# A read that fails is never an answer.
for p in pulls/5 actions/runs contents/; do for c in approve check; do reset; echo "GET repos/o/r/$p" > "$FIX/fail"; run $c o/r 5; t "$c: $p fails" 1 "pr-fork-runs: can't"; done; done
reset; echo '{"message":"odd"}' > "$FIX/runs"; run check o/r 5; t "an odd answer" 1 "can't list the runs"

# Settings: read as pr-identity does.
reset; echo '{}' > "$tmp/cfg/settings.json"; run approve o/r 5; t "not configured" 1 "isn't configured"; [ ! -s "$FIX/calls" ] && ok || no "not configured: GitHub was asked"
reset; jq '.pluginConfigs["pr-workflow@m"].options.fork_owner = ""' "$tmp/cfg/settings.json" > "$tmp/x"; mv "$tmp/x" "$tmp/cfg/settings.json"; run approve o/r 5; t "half filled in" 1 "fork_owner is empty"
reset; PR_WORKFLOW_PROFILE=nope run approve o/r 5; t "a profile that isn't there" 1 "nope"
reset; run approve o/other 5; t "another repo" 1 "isn't one of the author or intake repos"
for a in "" "start o/r 5" "approve o/r" "approve o/r 5 6" "approve or 5" "approve o/.. 5" "approve o/r 0" "approve o/r 5x"; do reset; run $a; [ "$rc" = 1 ] && [ ! -s "$FIX/calls" ] && ok || no "usage: '$a'"; done
run --help; t "help" 0 "Usage:"
[ -x "$fr" ] && ok || no "not executable"

# A step that fails is a failed read, never a "no": a jq that fails where its arguments hold $FIX/jqfail.
real=$(command -v jq); mkdir -p "$tmp/jq"
printf '#!/bin/bash\n[ ! -f "$FIX/jqfail" ] || case "$*" in *"$(cat "$FIX/jqfail")"*) exit 2 ;; esac\nexec "%s" "$@"\n' "$real" > "$tmp/jq/jq"; chmod +x "$tmp/jq/jq"
jqfail() { printf '%s' "$1" > "$FIX/jqfail"; local p=$PATH; PATH="$tmp/jq:$PATH"; run "$2" o/r 5; PATH=$p; }
for c in approve check; do
  reset; jqfail 'pull_request([^' $c; t "a search that fails ($c)" 1 "can't search .github/workflows/ci.yml"
  reset; jqfail 'any(.[]; .event ==' $c; t "a look for the event that fails ($c)" 1 "can't look through the runs"
  reset; jqfail '.mergeable ==' $c; t "a mergeable that can't be read ($c)" 1 "can't read whether"
  reset; jqfail '.merge_commit_sha' $c; t "a test merge that can't be read ($c)" 1 "can't read the test merge"
done
reset; runs runs 1 $W; jqfail '.waits or .open' check; t "a look for open runs that fails" 1 "can't look through the runs"
reset; runs runs 1 $W 2 completed success pull_request forks/r; jqfail 'select(.waits) | .id' approve; t "a list of waiting runs that fails" 1 "can't look through the runs"; approved "none started" ""
for c in approve check; do reset; touch "$FIX/empty"; run $c o/r 5; t "an empty answer about the workflows ($c)" 1 "unexpected answer about the workflows"
  reset; : > "$FIX/wf/ci.yml"; run $c o/r 5; t "an empty answer for a workflow file ($c)" 1 "ci.yml is empty, or GitHub sent nothing for it"
  reset; rm -r "$FIX/wf"; touch "$FIX/nocommit"; run $c o/r 5; t "no folder, and an empty answer about the test merge ($c)" 1 "can't list the workflows"; done
reset; : > "$FIX/wf/a.yml"; run check o/r 5; t "an empty file before one that names the event" 2 "has no run yet"
reset; for i in $(seq 1 999); do : > "$FIX/wf/$i.txt"; done; echo 'on: push' > "$FIX/wf/ci.yml"; run check o/r 5; t "a list as long as GitHub's limit" 1 "unexpected answer about the workflows"
# A large file, and no folder for temporary files.
reset; wf ci.yml 'on: pull_request\n'; head -c 300000 /dev/zero | tr '\0' '#' >> "$FIX/wf/ci.yml"; TMPDIR=/nonexistent run check o/r 5; t "a large workflow file" 2 "has no run yet"
# A run that names an empty branch or repository names none.
for x in '.head_branch = ""' '.head_repository.full_name = ""'; do for c in approve check; do
  reset; runs runs 6 completed success pull_request forks/r; jq -c ".workflow_runs[0] |= ($x)" "$FIX/runs" > "$FIX/x"; mv "$FIX/x" "$FIX/runs"; run $c o/r 5; t "a run with $x ($c)" 1 "GitHub doesn't say which repository and branch these come from: 6"; done; done
# A name that goes on after a backslash and a Unicode line break.
for x in '\302\205' '\342\200\250' '\342\200\251'; do reset; wf ci.yml "on: \"pull_\\\\${x}request\"\n"; run check o/r 5; t "a name broken by $x" 2 "has no run yet"; done

echo "pr-fork-runs tests: $pass passed, $fail failed"; [ "$fail" = 0 ]

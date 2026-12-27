#!/bin/bash
# Offline tests for `pr-fork-runs check --tested-here`. Run: bash plugins/pr-workflow/tests/test-pr-fork-runs-here.sh
# In a file of its own, so that it can run next to test-pr-fork-runs.sh, which covers everything else.
set -u
here=$(cd "$(dirname "$0")/.." && pwd)
fr="$here/bin/pr-fork-runs"
tmp=$(cd "$(mktemp -d)" && pwd -P)
trap 'rm -rf "$tmp"' EXIT
unset PR_WORKFLOW_PROFILE XDG_CONFIG_HOME
mkdir -p "$tmp/bin" "$tmp/cfg"
export PATH="$tmp/bin:$PATH" FIX="$tmp/fix" CLAUDE_CONFIG_DIR="$tmp/cfg"
# Fake GitHub: one file per answer; a file that isn't there is a failed call.
cat > "$tmp/bin/gh" <<'E'
#!/bin/bash
[ "$1" = api ] || exit 1; shift
[ "$1" != --paginate ] || shift
[ "$1" != -H ] || shift 2
echo "$1" >> "$FIX/calls"
case "$1" in
  repos/o/r/pulls/5) if [ -f "$FIX/pr.2" ] && [ "$(grep -c pulls/5 "$FIX/calls")" -gt 1 ]; then f=pr.2; else f=pr; fi ;;
  "repos/o/r/actions/runs?head_sha="*) f=runs ;;
  "repos/o/r/actions/runs/"*"/jobs?filter=latest&per_page=100") f=${1#*runs/}; f=jobs.${f%%/*} ;;
  repos/o/r/branches/rel%2F1) f=branch ;;
  "repos/o/r/rules/branches/rel%2F1?per_page=100") f=rules ;;
  "repos/o/r/contents/.github/workflows?ref="*) echo '[{"name":"ci.yml","path":".github/workflows/ci.yml","type":"file"}]'; exit ;;
  "repos/o/r/contents/.github/workflows/ci.yml?ref="*) echo 'on: pull_request'; exit ;;
  *) exit 1 ;;
esac
cat "$FIX/$f" 2>/dev/null
E
chmod +x "$tmp/bin/gh"
H=abcdef1234567890abcdef1234567890abcdef12
jq -nc '{pluginConfigs: {"pr-workflow@m": {options: {author_repos: "o/r", intake_repos: "o/r", author_login: "au-app[bot]", author_app_client_id: "a", author_app_key_file: "/a", push_app_client_id: "p", push_app_key_file: "/p", fork_owner: "forks", owner_login: "me"}}}}' > "$tmp/cfg/settings.json"
pr() { jq -nc --arg h "$H" '{state: "open", user: {login: "au-app[bot]", type: "Bot"}, base: {ref: "rel/1", repo: {full_name: "o/r"}}, head: {sha: $h, ref: "topic", repo: {full_name: "forks/r", fork: true}}, mergeable: true, merge_commit_sha: $h}' | jq -c "${2:-.}" > "$FIX/${1:-pr}"; }
run_() { # ID WORKFLOW STATUS [CONCLUSION]: one more run
  jq -c --argjson i "$1" --argjson w "$2" --arg s "$3" --arg c "${4:-}" --arg h "$H" '.workflow_runs += [{id: $i, workflow_id: $w, name: "CI", status: $s, conclusion: (if $c == "" then null else $c end), event: "pull_request", head_sha: $h, head_branch: "topic", head_repository: {full_name: "forks/r"}}] | .total_count += 1' "$FIX/runs" > "$FIX/x" && mv "$FIX/x" "$FIX/runs"
}
jobs() { # RUN [NAME LABEL STATUS]…: the jobs of a run
  local r=$1 a='[]'; shift
  while [ $# -gt 0 ]; do a=$(jq -c --argjson r "$r" --arg n "$1" --arg l "$2" --arg s "$3" '. + [{id: ($r * 100 + length), run_id: $r, name: $n, labels: [$l], status: $s}]' <<< "$a"); shift 3; done
  jq -c '{total_count: length, jobs: .}' <<< "$a" > "$FIX/jobs.$r"
}
required() { jq -nc '{protection: {required_status_checks: {contexts: [$ARGS.positional[] | split("=")[0]], checks: [$ARGS.positional[] | split("=") | {context: .[0], app_id: (.[1] | if . == "null" then null else tonumber end)}]}}}' --args -- "$@" > "$FIX/branch"; }
edit() { jq -c "$2" "$FIX/$1" > "$FIX/x" && mv "$FIX/x" "$FIX/$1"; }
A=15368 mac="Test (macos-latest)" win="Test (windows-latest)"
# As on consigliere#549: all required checks are done, and only the macOS job waits.
reset() {
  rm -rf "$FIX"; mkdir -p "$FIX"; : > "$FIX/calls"; echo '{"total_count":0,"workflow_runs":[]}' > "$FIX/runs"; echo '[]' > "$FIX/rules"; pr
  run_ 1 10 in_progress; run_ 2 20 completed success
  jobs 1 Lint ubuntu-latest completed "$win" ubuntu-latest completed "$mac" macos-latest queued; jobs 2 Title ubuntu-latest completed
  required Lint=$A "$win=$A" Title=$A gate=99
}
pass=0; fail=0
ok() { pass=$((pass + 1)); }
no() { fail=$((fail + 1)); echo "FAIL: $1"; printf '%s\n' "$out" | sed 's/^/    /'; }
run() { out=$("${BASH:-bash}" "$fr" "$@" 2>&1); rc=$?; }
c() { run check o/r 5 --tested-here macos-latest; }
t() { if [ "$rc" = "$2" ] && case "$out" in *"$3"*) true ;; *) false ;; esac; then ok; else no "$1: exit $rc, want $2 and: $3"; fi; }

# A1
reset; c; t "only the macOS job waits" 0 "done: nothing else is still going on o/r#5 @ $H"; t "it is named" 0 "not waited for, tested here: $mac (run 1, job 102)"
reset; run check o/r 5; t "without the option" 2 "run 1 (CI) is still going"; [ "$(grep -c 'jobs\|branches' "$FIX/calls")" = 0 ] && ok || no "without the option nothing more is read"
for s in in_progress pending requested; do reset; edit jobs.1 ".jobs[2].status = \"$s\""; c; t "the macOS job is $s" 0 "$mac"; done
reset; run check o/r 5 --tested-here MacOS-Latest; t "the label in another case" 0 "$mac"
reset; edit runs '.workflow_runs[0].status = "completed"'; c; t "every run ended" 0 "done: 2 runs"
# A2: as on cg-extensions#127.
reset; required manifests=$A gate=99; jobs 1 manifests ubuntu-latest completed "tmux (macos-latest)" macos-latest queued "tmux (ubuntu-latest)" ubuntu-latest queued; c
t "a Linux job waits too" 2 "run 1 (CI): tmux (ubuntu-latest) is still going"; case "$out" in *macos*) no "only what holds is named" ;; *) ok ;; esac
reset; run check o/r 5 --tested-here windows-latest; t "another label" 2 "$mac is still going"
reset; edit jobs.1 '.jobs[2].labels = []'; c; t "a job without a label" 2 "$mac is still going"
reset; edit jobs.2 '.jobs[0].name = "Extra" | .jobs[0].status = "queued"'; required Lint=$A; c; t "a job of a run that had ended is going again" 2 "run 2 (CI): Extra is still going"
# A3
reset; edit jobs.1 '.jobs[0].status = "queued"'; c; t "a required check is still going" 2 "the required check Lint is still going"
reset; jobs 1 Lint ubuntu-latest completed "$mac" macos-latest queued; c; t "a required check isn't listed yet" 2 "the required check $win has no finished job"
reset; run_ 3 10 queued; jobs 3 Lint ubuntu-latest completed "$mac" macos-latest queued; c; t "a required check only in an older run" 2 "the required check $win has no finished job"
reset; run_ 3 20 queued; jobs 3; c; t "a newer run without jobs yet" 2 "run 3 (CI) is still going, and lists no unfinished job"
reset; required Lint=$A Other=$A; c; t "a required check no run has" 2 "the required check Other has no finished job"
reset; required Lint=null; c; t "bound to no App, with a job" 0 "done"
for a in null -1; do reset; required "Other=$a"; c; t "bound to no App ($a), without a job" 2 "the required check Other"; done
reset; edit branch '.protection.required_status_checks.contexts += ["Old"]'; c; t "named only in contexts" 2 "the required check Old"
reset; echo '[{"type":"deletion"},{"type":"required_status_checks","parameters":{"required_status_checks":[{"context":"Ruled","integration_id":15368},{"context":"x","integration_id":7},{"context":"Free"}]}}]' > "$FIX/rules"; c
t "required by a ruleset" 2 "the required check Ruled"; t "by a ruleset, bound to no App" 2 "the required check Free"; case "$out" in *"check x"*) no "a ruleset's check of another App" ;; *) ok ;; esac
reset; echo '[]' >> "$FIX/rules"; echo '[{"type":"required_status_checks","parameters":{"required_status_checks":[{"context":"Page 2"}]}}]' >> "$FIX/rules"; c; t "on a later page of the rulesets" 2 "the required check Page 2"
reset; required; c; t "nothing is required" 0 "$mac"
# A4
reset; required "$mac=$A"; c; t "the macOS job is required" 2 "the required check $mac is still going"
# A5, and what holds it as before.
reset; run_ 3 30 completed action_required; c; t "a run waits for an approval" 2 "run 3 (CI) waits for an approval"
reset; edit jobs.1 '.jobs[2].status = "waiting"'; c; t "the macOS job waits for an approval" 2 "$mac waits for an approval"
reset; edit runs '.workflow_runs[].event = "push"'; c; t "no run of the pull request's own" 2 "has no run yet"
reset; edit jobs.1 '.jobs[2].status = "completed"'; c; t "still going without an unfinished job" 2 "lists no unfinished job"
reset; pr pr.2 '.head.sha = "ffffff1234567890abcdef1234567890abcdef12"'; c; t "the head moved" 2 "moved from abcdef1 to ffffff1"
reset; pr pr.2 '.base.ref = "main"'; c; t "the base changed" 2 "the base branch of o/r#5 changed meanwhile"
reset; pr pr '.mergeable = false'; c; t "a conflict" 3 "has a conflict with its base"
reset; pr pr '.mergeable = null'; c; t "a conflict not worked out yet" 2 "still working out"
for m in null true; do reset; pr pr ".mergeable = $m"; pr pr.2 '.mergeable = false'; c; t "a conflict that shows meanwhile (from $m)" 3 "has a conflict with its base"; done
reset; pr pr '.mergeable = null'; pr pr.2; c; t "no conflict, worked out meanwhile" 0 "$mac"
reset; pr pr '.user.login = "someone"'; c; t "somebody else's" 1 "the author App didn't open it"
# A6
for f in branch rules jobs.1 jobs.2; do for how in gone empty odd; do reset; case $how in gone) rm "$FIX/$f" ;; empty) : > "$FIX/$f" ;; odd) echo '{"message":"odd"}' > "$FIX/$f" ;; esac; c; t "$f is $how" 1 "pr-fork-runs: "; done; done
reset; edit jobs.1 '.total_count = 4'; c; t "a list of jobs that isn't complete" 1 "can't list the jobs of run 1"
reset; edit jobs.1 '.jobs[2].id = .jobs[1].id'; c; t "a job listed twice" 1 "can't list the jobs of run 1"
for x in '.jobs[2].labels = null' '.jobs[2].status = null' '.jobs[2].name = ""' '.jobs[2].run_id = 2'; do reset; edit jobs.1 "$x"; c; t "jobs with $x" 1 "can't list the jobs of run 1"; done
reset; edit runs '.workflow_runs[1].workflow_id = null'; c; t "a run that names no workflow" 1 "can't look through the runs"
reset; edit branch '.protection.required_status_checks.checks[0].app_id = "x"'; c; t "an odd App" 1 "unexpected answer about the required checks"
reset; echo '[{"type":"workflows","parameters":{"workflows":[{"path":"x.yml"}]}}]' > "$FIX/rules"; c; t "a ruleset that requires a workflow" 1 "requires a whole workflow"
reset; pr pr 'del(.base.ref)'; c; t "no base branch" 1 "can't read the base branch"
reset; edit jobs.1 '.total_count = 4'; jq -c '.total_count = 4 | .jobs = [.jobs[0] | .id = 999 | .name = "Late" | .status = "queued"]' "$FIX/jobs.1" > "$FIX/x"; cat "$FIX/x" >> "$FIX/jobs.1"; c; t "a job on the second page" 2 "Late is still going"
# A jq that fails, or answers nothing, is a failed read.
real=$(command -v jq); mkdir "$tmp/jq"
printf '#!/bin/bash\n[ ! -f "$FIX/jqfail" ] || case "$*" in *"$(cat "$FIX/jqfail")"*) exit "$(cat "$FIX/jqrc")" ;; esac\nexec "%s" "$@"\n' "$real" > "$tmp/jq/jq"; chmod +x "$tmp/jq/jq"
for r in 0 2; do for x in 'def names' 'group_by(.workflow)' '$jobs' '.total_count | type) == "number" and (.jobs'; do
  reset; printf '%s' "$x" > "$FIX/jqfail"; echo $r > "$FIX/jqrc"; p=$PATH; PATH="$tmp/jq:$PATH"; c; PATH=$p; t "jq fails at $x ($r)" 1 "pr-fork-runs: "; done; done
# Control characters in a name don't reach the terminal.
reset; edit jobs.1 '.jobs[2].name = "a\u001b[31mb\nfree"'; c; t "a name with control characters" 0 "tested here: a??31mb?free (run 1, job 102)"
reset; edit jobs.1 '.jobs[2].name = "x" * 101'; c; t "a long name is marked" 0 "$(printf 'x%.0s' $(seq 100))... (run 1, job 102)"
# Usage
for a in "check o/r 5 --tested-here" "check o/r 5 --tested-here -x" "check o/r 5 --other macos-latest" "check o/r 5 --tested-here a b" "approve o/r 5 --tested-here macos-latest"; do reset; run $a; [ "$rc" = 1 ] && [ ! -s "$FIX/calls" ] && ok || no "usage: '$a'"; done
reset; run check o/r 5 --tested-here ''; t "an empty label" 1 "a runner label expected"

echo "pr-fork-runs --tested-here tests: $pass passed, $fail failed"; [ "$fail" = 0 ]

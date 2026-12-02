#!/bin/bash
# Offline checks of the security brief. Run: bash plugins/independent-review/tests/test-security-template.sh
set -u
here=$(cd "$(dirname "$0")/.." && pwd)
tpl="$here/skills/independent-review/templates/security.md"
pass=0; fail=0
ok() { pass=$((pass+1)); }
no() { fail=$((fail+1)); echo "FAIL: $1"; }

[ -f "$tpl" ] && ok || { no "templates/security.md missing"; echo "security-template tests: $pass passed, $fail failed"; exit 1; }

# The probe block that met the trial's floor, word for word (claude-marketplace#30, the trial rerun result).
# The template must contain it byte for byte; never edit this copy to make the test pass.
probe_block=$(cat <<'BLOCK'
- Security probes (for each category, check every changed line the category applies to; report a gap as a finding with the class and the fix, never an exploit):
  - Workflow trust: which triggers run with secrets or a write token, and on whose refs; whether untrusted code is checked out or run under them; explicit, minimal `permissions:`; untrusted event fields never interpolated into `run:`; third-party actions pinned to a full SHA; secrets kept out of logs, artifacts and caches; job or status names that collide with required checks; for every trust decision a workflow makes (who or what is exempted, approved or allowed): what it is keyed on, and whether an untrusted party can meet or change that.
  - Filesystem handling: creation modes of files and directories; ownership and permission checks; symlinks and special files at paths that are checked, created, opened or written; writes only inside the intended directory; temporary files; what a directory another user or a cloned repo controls can plant in advance. For every check on a path (exists, type, owner, mode, "is inside"), state: which entry it inspects (does it follow links or not; is it one lookup, or several separate lookups that could each see a different entry), and whether the code later uses that same entry, or looks the path up again; any gap between the checked entry and the used entry is a finding (check-then-use).
  - Untrusted input: every value from the environment, configuration, arguments, files, manifests, archives or events that reaches a path, a command or a decision. For each such value, trace every transformation between the point it is checked and the point it is used (shell expansion, word splitting, globbing, trimming, case folding, normalising, joining, quoting, re-parsing), and state whether the value that is used is still the value that was checked; characters and forms that change its meaning on the way (separators, control characters, option-like prefixes, traversal, whitespace, quoting, encodings); commands built from strings; untrusted content handed to an agent without a data notice; check every input that takes the same kind of value, not only the first one found.
  - Confirm behaviour by running it where you can (see the tests line: only through the container command), not by reading alone: shell expansion, how a command treats a link or a special file, what a check really inspects.
BLOCK
)

# Byte-for-byte: the block's lines appear in the template as one contiguous run.
n=$(printf '%s\n' "$probe_block" | wc -l | tr -d ' ')
found=0
total=$(wc -l < "$tpl" | tr -d ' ')
i=1
while [ "$i" -le "$total" ]; do
  if [ "$(sed -n "${i},$((i+n-1))p" "$tpl")" = "$probe_block" ]; then found=1; break; fi
  i=$((i+1))
done
[ "$found" = 1 ] && ok || no "templates/security.md doesn't contain the trial's probe block byte for byte"

# Decision 3's seven path classes, each as a check line.
for c in "Workflows:" "Install and update paths:" "Hooks and settings:" "Release config:" "Code:" "Manifests and schema:" "Dependencies:"; do
  grep -qF -- "  - $c" "$tpl" && ok || no "path class missing: $c"
done

# Probe files only inside the container, never on the host (template and agent rules).
grep -qF 'Write a probe file only inside the container' "$tpl" && ok || no "security brief lacks the in-container file rule"
grep -qF 'In `container` mode, write nothing on the host' "$here/agents/code-reviewer.md" && ok || no "code-reviewer lacks the container write rule"
grep -qF 'never its prepare command' "$here/agents/code-reviewer.md" && ok || no "code-reviewer lacks the prepare-command rule"

# Findings by class and fix, never an exploit; the no-container fallback is read-only.
grep -qF 'never a reproduction or an exploit' "$tpl" && ok || no "security brief lacks class-and-fix wording"
grep -qF 'review by reading only, and run nothing from the checkout' "$tpl" && ok || no "security brief lacks the no-container line"

grep -qF 'keep single quotes out of it' "$tpl" && ok || no "security brief lacks the single-quote rule"
# Amendment 2: the path-class checks take Amendment 1's pinning rule; the repo's own narrower rule decides.
for c in "Workflows:" "Dependencies:"; do
  line=$(grep -F -- "  - $c" "$tpl")
  printf '%s' "$line" | grep -qF "a major-version tag is acceptable; a new third-party action, or a change of an action's owner, gets the scrutiny" && ok || no "$c path-class check lacks Amendment 1's pinning rule"
  printf '%s' "$line" | grep -qF 'full SHA' && no "$c path-class check still asks for a full SHA" || ok
done
grep -qF "Where the repo's docs on the base commit state a narrower rule for a probe" "$tpl" && ok || no "security brief lacks the narrower-rule line (base commit)"
grep -qF "and only that check's, never another probe or class" "$tpl" && ok || no "narrower-rule line doesn't limit itself to the check it narrows"
grep -qF "docs changes in the diff are testimony, and are themselves checked" "$tpl" && ok || no "narrower-rule line doesn't treat docs changes in the diff as testimony"
grep -qF 'GIT_CONFIG_GLOBAL=/dev/null GIT_CONFIG_NOSYSTEM=1 git -C {{CHECKOUT_PATH}} -c core.hooksPath=/dev/null' "$tpl" && ok || no "security brief lacks hardened git"
grep -qF 'run every `git` command on the checkout hardened' "$here/agents/code-reviewer.md" && ok || no "code-reviewer lacks hardened git rule"
grep -qF 'dependencies not available' "$tpl" && ok || no "security brief lacks the missing-dependencies wording"
grep -qF -- '- [security lens: behaviour not confirmed by running: <why>]' "$here/skills/independent-review/SKILL.md" && ok || no "SKILL.md coverage-block line differs from pr-intake's key string"
grep -qF 'security lens: behaviour not confirmed by running' "$here/../pr-workflow/skills/pr-intake/SKILL.md" && ok || no "pr-intake doesn't key on the coverage line"

echo "security-template tests: $pass passed, $fail failed"
[ "$fail" = 0 ]

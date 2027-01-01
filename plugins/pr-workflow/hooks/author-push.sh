#!/bin/bash -p
# PostToolUse on Bash: checks and pushes what `pr-identity push BRANCH` handed over (#155). A hook runs outside the
# sandbox, so the check can read its list here. It ends at once in every session that wasn't started with push_check.
# The work is in bin/pr-identity (take). What it goes by was noted when the session started; nothing of this process's
# own environment is used but the path of that note, which the launcher sets. -p: nor does bash take functions or a start-up
# file from it.
[ -n "${PR_WORKFLOW_PUSH:-}" ] || exit 0
part=$PR_WORKFLOW_PUSH here=${BASH_SOURCE[0]%/*}
for v in $(compgen -e); do case $v in SHELLOPTS|BASHOPTS) ;; *) unset -v "$v" ;; esac; done
export PATH=/usr/bin:/bin
# shellcheck disable=SC1091
[ ! -r "$part/note" ] || . "$part/note"
export PR_WORKFLOW_PUSH=$part
exec "$BASH" -p "$here/../bin/pr-identity" take

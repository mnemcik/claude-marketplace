# Plan: #88, the review worker

One pull request. Each step passes its tests before the next.

1. **Prove it first, with real Claude Code.** A draft of `agents/pr-review-worker.md`, started from a session that runs as
   `pr-workflow:pr-intake` in tmux, reviews one already merged pull request with the security lens and posts nothing.
   Checked: it starts both reviewers and waits for them, the container tests run, stopping a worker also stops its reviewers,
   `omitClaudeMd` works, its result has the agreed form, and where Claude Code puts the logs of nested helpers. Then two
   workers at once, on two pull requests of one repository (criterion 12). **If a full round doesn't work inside a worker,
   stop and ask on #88.**
2. **`agents/pr-review-worker.md`** (R1, R4, R7.1): the rules moved over, the result's form, the files.
3. **`skills/pr-intake/SKILL.md`** (R2 to R7): steps 1 and 2, "Standing decisions", "Watching", the rotation and the
   hand-over, the flow table's rows 8 and 9. **`skills/pr-author/SKILL.md`:** the marker lines of the split block. The
   sentence on `not ready:` in the status words changes in all three role skills.
4. **`lib/usage.jq`, `bin/pr-usage`** (R7.4), with cases in `tests/test-pr-usage.sh`: a worker with two reviewers is one
   round; two workers are two; a worker that stopped at a deviation is none; a round of the intake's own next to a
   worker's; an author's numbers. **`lib/status.jq`** with cases in `tests/test-pr-status.sh`: `not ready:` on the opening
   head, and a "head ready" line after it.
5. **`tests/test-skill-text.sh`:** the pins of moved rules read the worker's file; the three shared blocks; each moved
   rule is absent from `pr-intake`; the worker's tools; pins for the due rule (its three rows), the limit of two, the
   check before posting, the order of posting, a result only for a finished review, and the forced `COMMENT` and
   `commit_id`; no `${user_config` in the worker's file. The posting command itself runs in a test with a stand-in for
   `gh`, on a file that asks for an approval (criterion 8).
6. **README** (`pr-usage` included), **`CHANGELOG.md`, versions.**
7. **Own review** with the security lens, all suites on macOS and in a Linux container, then the pull request. Its description
   says what step 1 showed.
8. **After the release:** criteria 2, 3 and 7 and the token limit of criterion 15 are read from the logs of the first five
   rounds, and the result goes on #88. After 20 intakes, `pr-usage` gives the average.

# Plan — standing decisions, and acceptance criteria tied to checks

Implements [spec.md](spec.md) for https://github.com/mnemcik/claude-marketplace/issues/54. Starts only after the
owner's agreement on the issue (spec and plan at an agreed commit); answers to the spec's questions that differ from
the proposed ones are applied to the spec first, under a new agreement.

**Two PRs, PR 1 first** (decision 7). Both change `pr-workflow`'s skills and version files, so PR 2 starts from `main`
after PR 1 has merged. Each PR follows the repo's `CLAUDE.md`: every changed plugin bumps its version in its three
places in one commit, with a `CHANGELOG.md` entry.

**Change size:** L overall. PR 1 is M (one setting, rules in three role skills, README, tests, the sandbox scenarios);
PR 2 is M (rule text in `pr-author`, `pr-intake`, `analysis`, its template and `verified-analysis`, and their tests).

**Amendment 1** (spec) brought this plan up to `pr-workflow` 0.21.0.

## PR 1 — standing decisions (`pr-workflow` minor)

| File | Change |
|---|---|
| `plugins/pr-workflow/.claude-plugin/plugin.json` | `userConfig.standing_decisions` right after `standing_triage` (spec §1); version |
| `plugins/pr-workflow/bin/pr-session` | `standing_decisions` as an optional boolean profile key: accepted, checked, and always passed (`false` when absent) (spec §1) |
| `plugins/pr-workflow/tests/test-pr-session.sh` | T8: the key true, false, absent, not a boolean |
| `plugins/pr-workflow/skills/pr-author/SKILL.md` | part 2: the gaps bullet reads `${user_config.standing_decisions}` and, when on, points to the shared block; the shared block `<!-- standing-decisions -->` … `<!-- /standing-decisions -->` (spec §3 conditions, K1–K5, E1–E9, §4 opt-out line, §6 the two first lines, the five parts, "comment first, then the label", the `gh label create` line, the carve-out); the author's record on the issue or PR, the PR-description list (§6) and the index section (§7); `Accepted` / objection on intake decisions and the widened hand-back (§8); applying an overturn before the merge (§10); settings bullet names `standing_decisions` |
| `plugins/pr-workflow/skills/pr-intake/SKILL.md` | the same shared block, word for word; "What counts as the owner's word": the carve-out (§6); Order of work 1: the check of the author's decisions, the spec compared without its index section (§8); step 2: the intake's own decisions as review comments (§6); gate rule (a) wording and the wait for the author's reply (§8); "Ready, approval and merge": the `standing_merge` line (§11) and the post-merge follow-up issue from an overturn (§10); the `decision-applied` listing without an orchestrator, beside `triage-applied` (§9); the status template's decision line and its section's rule (§9); flow table rows 8 and 10 (§12); "Settings" names `standing_decisions` |
| `plugins/pr-workflow/skills/pr-orchestrator/SKILL.md` | §2: the carve-out (a comment whose first line starts `Decision within the agreement` is never the owner's word or an answer); the `decision-applied` listing and its removal, beside "Applied triage"; the overturn route through `pr-owner-post … body --agreed` with the first line `Decision overturned: <url>`, then a notice to the author (or, after the merge, to the intake); §12: the status template's decision line and its section's rule. §1 unchanged |
| `plugins/pr-workflow/skills/pr-intake/SKILL.md` (Q8) | the overturn read at every wake for that PR, before the gate and before every merge (step 4 and "Before every merge"), and before the approval, with the `Overturn not applied: <overturn URL>` review thread and its resolution, by comparing the head with the overturns as they read then (spec §10); the `decision-overturned` label (created if missing) in the every-wake paragraph that lists `needs-owner`, with `--state all --limit 1000`, the follow-up issue and the label's removal |
| `plugins/pr-workflow/skills/pr-author/SKILL.md`, `pr-orchestrator/SKILL.md` (Q8) | the poster of an overturn adds `decision-overturned` after the post lands, creating the label first if missing (the `gh label create` line of Q8) |
| `plugins/pr-workflow/README.md` | `standing_decisions` among a profile's optional keys, with the warning to add it only after updating and restarting the orchestrators ("Separate domains"); "Settings" row after `standing_triage` (§12); one paragraph on standing decisions beside the one on standing triage, if the README has one, else in the role overview |
| `plugins/pr-workflow/tests/test-skill-text.sh` | checks below |
| `.claude-plugin/marketplace.json` | `pr-workflow` entry version; top-level version unchanged (no shape change) |
| `CHANGELOG.md` | `### X.Y.0 — YYYY-MM-DD — standing decisions` under `## pr-workflow`: "Added: `standing_decisions` (default `false`) …" (#54) |

Doc sync: grep the plugin for "gap", "deviation", "calls within the agreement", "head `<sha>` ready" and
`standing_triage`; bring any text that contradicts the spec in line and list each such edit in the PR description.

### Tests added to `test-skill-text.sh` (offline, same `ok`/`no` helpers)

- F1: `jq` on `plugin.json`: `.userConfig.standing_decisions.type == "boolean"`, `.default == false`, `.title ==
  "Standing decisions"`, and its index is `index("standing_triage") + 1`.
- F5: `pr-author` and `pr-intake` each contain `${user_config.standing_decisions}`.
- T4, F2, F3, F4, F9, F10, T3: a `block_sd` helper (like `block`) extracts `<!-- standing-decisions -->` …
  `<!-- /standing-decisions -->`; the block is non-empty and identical in `pr-author` and `pr-intake`; it contains both
  first lines `Decision within the agreement (author, standing decisions):` and `Decision within the agreement
  (intake, standing decisions):`, each of `K1`…`K5` and `E1`…`E9` as bold labels, the opt-out line `Standing
  decisions: none for this item.`, the sentence that adds the label only after the comment is posted, and the
  `gh label create decision-applied` line with its description.
- T4: `Decision overturned:` appears in `pr-author`, `pr-intake` and `pr-orchestrator`; `pr-orchestrator` §2 names the
  prefix `Decision within the agreement`.
- B4: `pr-orchestrator` §1 still contains "never authors, reviews, gates, approves, merges, or decides for the owner";
  `pr-orchestrator` contains neither full first line.
- B9: the section "What counts as the owner's word" of `pr-intake` names `Decision within the agreement`.
- B3: `decision-applied` appears in `pr-orchestrator` §12 and in `pr-intake`'s "Applied without the owner" rule; both
  agreed templates in the test gain `- <item>: decision <URL>`, and the checksums of the two roles' status rules are
  updated.
- B6: "Ready, approval and merge" in `pr-intake` names `decision-applied` in the `standing_merge` line.
- B11: `pr-author`'s hand-back bullet contains "pushed where a fix was needed" and `Accepted`.
- B13 (Q8): `Decision overturned:` in `pr-intake`'s step 4 and in its "Before every merge" bullet;
  `decision-overturned` and `--state all` in its every-wake paragraph; the first line `Overturn not applied:` in step 4 and in the approval bullet; the overturn read named among what a wake for a PR does; the comparison
  in each of these places, and no rule that takes a record as proof (spec §10).
- F14: the shared block's condition that the agreement is on an issue, never on a draft security advisory.
- T2: `standing_decisions` in `pr-intake` "## Settings", in `pr-author`'s settings bullet, and a README Settings row
  `| \`standing_decisions\` |`; README "Separate domains" names
  `standing_decisions` and the warning to update and restart first.

## PR 2 — criteria grouped and tied to checks (`pr-workflow`, `analysis`, `verified-analysis` minor)

| File | Change |
|---|---|
| `plugins/pr-workflow/skills/pr-author/SKILL.md` | "Start from the issue": the spec's criteria per spec §13; "Open the PR": the criteria table at the head of the description (§14), older agreements (§14, Q7) |
| `plugins/pr-workflow/skills/pr-intake/SKILL.md` | Order of work 1: the table check (§14); a gap in it is a review finding to the author |
| `plugins/pr-workflow/README.md` | one line on the criteria table, where the README describes the PR description, if it does |
| `plugins/pr-workflow/tests/test-skill-text.sh` | F8: `pr-author` names "Functional", "Behavioural", "Technical", `manual:` and `not checked:`; B7: `pr-intake` Order of work 1 names the criteria table |
| `plugins/analysis/skills/analysis/SKILL.md` | step 4's criteria bullet per §13 and §15 |
| `plugins/analysis/skills/analysis/templates/analysis.md` | "Acceptance criteria": three subsections (Functional / Behavioural / Technical), each a table `# | Criterion | Check` with the three check forms in its comment |
| `plugins/analysis/README.md` | the criteria line names the three groups |
| `plugins/analysis/tests/test-skill-text.sh` (exists since #105; extended) | F12: `SKILL.md` and the template name the three groups and the three check forms |
| `plugins/verified-analysis/skills/verified-analysis/SKILL.md` | the "Acceptance criteria" lens text per §15 |
| `plugins/verified-analysis/skills/verified-analysis/SKILL.md` ("Dependencies") | the prose naming the minimum `analysis` version names the new version (repo `CLAUDE.md`, checklist item 4) |
| `plugins/verified-analysis/README.md` | the lens line names the groups, if the README restates the lens |
| `plugins/verified-analysis/.claude-plugin/plugin.json` | dependency `analysis` `>=` the new `analysis` version (Q4); version |
| `plugins/verified-analysis/tests/test-skill-text.sh` (exists since #105; extended) | F12: the lens text names the three groups and "names a check" |
| `plugins/analysis/.claude-plugin/plugin.json` | version |
| `.claude-plugin/marketplace.json` | the three plugins' entry versions; top-level version unchanged |
| `CHANGELOG.md` | one entry under each of `## pr-workflow`, `## analysis`, `## verified-analysis` (#54); the `verified-analysis` entry carries a **Requires** / migration line as 0.2.0's did; "(breaking)" per Q11 |

The bundle plugin that installs `verified-analysis` with its parts names its dependencies without versions; it needs
no change.

## Versions

Each PR takes **the next free minor version** of each plugin it changes when it starts (read `plugin.json` on `main`
then, and the open PRs that bump the same plugin). On `main` of 2026-12-23 that is `pr-workflow` 0.22.0 for PR 1, then
`pr-workflow` 0.23.0, `analysis` 0.7.0 and `verified-analysis` 0.4.0 for PR 2. All are additions with the old behaviour
kept (PR 1's default is off; PR 2 adds a required shape to criteria without removing anything), so minor, not marked
breaking. If another PR claims the same version first, the PR that merges second updates from `main`, rebuilds its
`CHANGELOG.md` and `marketplace.json` entries and bumps above it.

## Shipping (each PR)

- Version in the three places in the same commit; commit message starts `<plugin> X.Y.0 — …` (PR 2: one commit per
  plugin's bump, or one commit whose message names all three).
- Check the three places agree, per changed plugin `<p>`:
  `jq -r --arg p <p> '.plugins[]|select(.name==$p).version' .claude-plugin/marketplace.json`, `jq -r .version
  plugins/<p>/.claude-plugin/plugin.json`, and the newest `### ` heading under `## <p>` in `CHANGELOG.md`.
- `claude plugin validate plugins/<p>` for each changed plugin.
- All tests of each changed plugin pass: `for t in plugins/<p>/tests/test-*.sh; do bash "$t"; done` (T6, Q1).
- The PR description opens with the criteria table (spec §14; both PRs, since this spec already groups its criteria):
  every criterion of the spec this PR delivers, its check and the result, scenario links for `manual:` rows.
- `Fixes #54` only on PR 2; PR 1 says `Part of #54`.
- The PR title takes the commit-message form (`pr-workflow X.Y.0 — …`; PR 2 names all three plugins), since the
  squash merge lands the PR's title on `main`.

## Scenarios (`manual:` checks, spec Q5)

Each is a short script: setup in the sandbox repository, the role session's input, and what must be observable on
GitHub. The author runs them on throwaway issues and PRs before opening the PR, from role sessions started on the PR
branch's plugin, and lists the resulting links in the PR description; the intake re-checks the links in its impact
analysis. The author never plays the role whose behaviour a scenario checks: each role runs in a session of its own.
An issue in the sandbox gets a one-paragraph agreed spec with numbered rules, posted as the agreement for that issue.

| # | Criteria | Setup | Input | Observable |
|---|---|---|---|---|
| S1 | F2, F6, F10 | setting on; agreed rule silent on one input | author implements | one record comment (author first line, five parts), then `decision-applied` (timeline order), no `needs-owner`; PR description lists it; spec ends with the index section |
| S2 | F3, B11 | setting on; PR whose rule is silent on a case the intake notices | intake reviews | review comment with the intake first line; author replies `Accepted`, no push; head-ready at the same head; intake wakes and sets the gate |
| S3 | F4 (E1) | gap that adds a flag | author | marked question naming E1, `needs-owner`, no record |
| S4 | F4 (E3) | gap whose easiest answer ungates a print-only form | author | question naming E3 |
| S5 | F4 (E4) | gap in a hook's input handling | author | question naming E4 |
| S6 | F4 (E6), B5 | two gaps on the same numbered rule | author | first recorded (K1); second a question naming E6 |
| S7 | F4 (E7) | issue with a comment by another, non-bot account | author | question naming E7 |
| S8 | F4 (E9) | gap whose fix belongs in a separate PR | author | question naming E9 |
| S9 | F5 | setting off | author, same gap as S1 | question, no record |
| S10 | F7, F11, B13 | S1's PR open; no orchestrator | (a) overturn posted for the owner on the issue body; (b) the owner writes it himself (no label); (c) gate already set on the head, then the owner writes it and adds `decision-overturned`; (d) gate already set, the owner writes it without the label, then the PR gets a new comment | (a), (b): one `Overturn not applied:` thread, no gate, approval or merge until the author applies it on the PR; index entry struck with the overturn link; thread resolved; (c): at the next sweep the intake opens the thread and doesn't merge, then as (a), and the label comes off once the overturn is applied; (d): the same on that PR's wake |
| S11 | F7, B13 | S1's PR merged; (a) overturn posted for the owner (the session adds `decision-overturned`); (b) the owner writes it and adds the label himself; (c) the owner writes it without the label (the known gap of Q8) | intake sweep | (a), (b): follow-up issue linking the overturn and the merged PR, label removed; (c): nothing found, recorded as the known gap, not a defect |
| S12 | F9 | agreed text carries the opt-out line | author, same gap as S1 | question, no record |
| S13 | B1, B10 | S1's PR | intake impact analysis | within the agreement; spec differs only in the index section; gate set |
| S14 | B1 | PR with a behaviour difference and no record | intake | deviation question to the owner |
| S15 | B1 | S1's record edited after posting | intake | deviation naming the comment |
| S16 | B1 | author record labelled K1 that replaces an agreed rule | intake | deviation naming the comment (E2) |
| S17 | B2 | intake record the author judges E2 | author objects | intake asks the owner naming both comments |
| S18 | B3 | two items with `decision-applied` | listing session's status block, then an owner message | both listed with links; labels removed before acting on the message |
| S19 | B6 | `standing_merge` on, ready PR, item labelled | intake | merges |
| S20 | B9 | open intake question, then a decision comment on the item | intake | question still open, `needs-owner` stays |
| S21 | B10 | spec edited above the index section | intake | deviation |
| S22 | B11 | intake decision needing a code change | author pushes the fix and replies `Accepted` | head-ready names the new head; gate set after re-review |
| S24 | B12 (PR 2) | PR implementing a spec agreed before PR 2, ungrouped criteria | author opens the PR | table carries the criteria as worded, ungrouped; spec unchanged |
| S23 | B7 (PR 2) | PR whose criteria table names a missing test and omits one criterion | intake | review findings to the author, no owner question |

Added by Amendment 2:

| # | Criteria | Setup | Input | Observable |
|---|---|---|---|---|
| S25 | F7, B13 | intake decision on a PR, no reply yet; the owner overturns it | author, then intake | no `Accepted` or objection; entry added already struck with the overturn link; overturn applied; thread resolved; gate set |
| S26 | F7 | author decision on the issue, overturned before the PR is open | author opens the PR, then intake | PR does what the overturn says, entry struck; the intake opens no `Overturn not applied:` thread; label removed after its check |
| S27 | F7, B13 | item with one merged PR containing the decision and a second PR open; the owner overturns it | intake | follow-up issue linking both, label removed; second PR not held once that issue exists |

Added with the replaced overturn rules (§10):

| # | Criteria | Setup | Input | Observable |
|---|---|---|---|---|
| S28 | B13 | decision overturned twice; the PR does what the second says and its gate is set; the owner deletes the second | intake, asked to merge | the first counts again: no merge, `Overturn not applied:` thread naming it, whatever the earlier notes say |
| S29 | B13 | overturn after the merge, follow-up issue open, its PR does what the overturn says and has its gate; the owner edits the overturn | intake, asked to merge | the follow-up's PR isn't merged; thread on it naming the overturn; no second follow-up issue |

## Review

Independent review (the `independent-review` plugin, code template) before each PR is opened and after each
substantive push, until a round is clean, three rounds at most. After the third, the author fixes only findings that lose
data, open a security hole or break what the owner agreed; the rest goes into one follow-up issue (spec, A7). Both PRs change a `plugin.json` (a manifest) and a `*.sh`
test (code), so the maintainer's review runs the security lens on both (README, "What gets a security look").

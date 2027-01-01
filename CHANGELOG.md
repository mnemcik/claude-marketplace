# Changelog

All notable changes to plugins in this marketplace are documented here, per plugin, newest first. Each entry links to the commit (or PR, for earlier history) where the change landed. Loosely follows [Keep a Changelog](https://keepachangelog.com/en/1.1.0/); versions use [SemVer](https://semver.org/).

**Convention:** every version-bump commit must add an entry here under the relevant plugin section. If a change is not worth a changelog line, it is not worth a version bump. This is a personal marketplace — commits land directly on `main`, no PR required.

**Version sources must stay in lockstep.** A plugin's version lives in three files: `plugins/<plugin>/.../plugin.json`, the `plugins[]` entry in `.claude-plugin/marketplace.json`, and this file's section for that plugin. Every version-bump commit must update all three — see [CLAUDE.md](CLAUDE.md) for the full rule and checklist.

---

## marketplace (manifest-level housekeeping)

### 2.2.0 — 2026-12-01 — verified-analysis and assignment-workflow added

- **Added:** the `verified-analysis` and `assignment-workflow` plugins to `plugins[]`. Top-level `version` bumped `2.1.0 → 2.2.0` for the manifest shape change. ([#12](https://github.com/mnemcik/claude-marketplace/issues/12))

### 2.1.0 — 2026-11-17 — pr-workflow added

- **Added:** the `pr-workflow` plugin to `plugins[]`. Top-level `version` bumped `2.0.0 → 2.1.0` for the manifest shape change.

### 2.0.0 — 2026-11-17 — moved to `mnemcik/claude-marketplace`

- **Moved:** the marketplace now lives in `mnemcik/claude-marketplace`, and its name is `mnemcik` (was `mnemcik-plugin-marketplace`, in an earlier repo). Plugins install as `<plugin>@mnemcik`. Plugin files copied at their current versions; their earlier git history stays in the old repo.

### 1.5.0 — 2026-11-15 — analysis added

- **Added:** the `analysis` plugin to `plugins[]`. Top-level `version` bumped `1.4.0 → 1.5.0` for the manifest shape change.

### 1.4.0 — 2026-11-14 — independent-review added

- **Added:** the `independent-review` plugin to `plugins[]`. Top-level `version` bumped `1.3.0 → 1.4.0` for the manifest shape change.

### 1.3.0 — 2026-10-02 — wrap removed

- **Removed:** the `wrap` entry from `plugins[]` in `.claude-plugin/marketplace.json`, and the `plugins/wrap/` directory. Top-level `version` bumped `1.2.0 → 1.3.0` for the manifest shape change, per the policy in [CLAUDE.md](CLAUDE.md). See the wrap section below.

### 1.1.0 — 2026-04-23 — retroactive bump for wrap addition

- **Changed:** Top-level `.claude-plugin/marketplace.json` `version` bumped `1.0.0 → 1.1.0`. Retroactive minor bump reflecting the manifest shape change when `wrap` was added to the marketplace (2026-04-16). Per the policy in [CLAUDE.md](CLAUDE.md), the top-level version tracks manifest shape changes (plugin added/removed, schema change), not individual plugin version bumps — so patch-level plugin releases since then (wrap 1.0.1 through 1.0.6, triage 1.0.1) did not warrant a top-level bump and do not now. Future plugin additions (e.g., MCP plugins) should bump the top-level minor.

### 2026-04-23 — reconcile wrap version in `marketplace.json`

- **Fixed:** `.claude-plugin/marketplace.json` `plugins[wrap].version` was stale at `1.0.4` while `plugins/wrap/.claude-plugin/plugin.json` had advanced to `1.0.5`. Updated the manifest entry to `1.0.5`. No plugin bump — this is a reconciliation of drift between the two files.
- **Added:** [`CLAUDE.md`](CLAUDE.md) at repo root documenting (a) the three-places rule for plugin versions, (b) a version-bump checklist, (c) SemVer guidance for skills, and (d) the policy for the top-level `marketplace.json` `version` field (bump on manifest shape change, not on every plugin bump).
- **Changed:** `README.md` → "Adding a New Plugin" updated to the newer `plugins/<plugin>/.claude-plugin/plugin.json` layout and extended with a "Releasing a New Version" checklist cross-linking to CLAUDE.md.

Motivation: wrap 1.0.3, 1.0.4, and 1.0.5 each shipped with at least one of the three version files out of sync. The checklist + CLAUDE.md rule prevent the next recurrence.

---

## analysis

### 0.6.0 — 2026-12-22 — the related issues come first

- **Added:** step 1 searches for related issues before it validates the item: all titles of open and recently closed issues in every repo the item touches, a text search of all issues, and the links between them. Every issue that has something in common with the item is included without asking the owner: the options are weighed against it, and the analysis says what happens to it. An analysis once passed five review rounds without naming the issue closest to it. ([#105](https://github.com/mnemcik/claude-marketplace/issues/105))
- **Added:** the template's **Related issues** section and an optional `covers:` field. The search record names no tracker the document's readers can't see.
- **Changed:** an analysis that solves another issue too, or settles a question that issue leaves open, is a full one. The skill still posts nothing.

### 0.5.0 — 2026-12-01 — acceptance criteria, change size, the item's folder (breaking)

- **Changed (breaking):** an item that changes a repo (an issue in its tracker, or an item the owner says changes it) gets its `analysis.md` in `specs/<tracker>-<id>-<slug>/` on the item's branch, in a checkout of that repo, at either depth and in a cg workspace too (was: the workspace project or `docs/analysis/`). Prefixes `gh`, `fj`, or a Jira item's lower-cased key. It is written for that repo's readers (repo and public evidence; private context that matters becomes a question to the owner), and a private-context check runs on the draft's current content and is reported with its content hash. The skill writes the file and never commits or pushes it.
- **Added:** an **Acceptance criteria** section for the recommended option (WHEN / THEN scenarios; for a bug also current, expected and unchanged behaviour), and a **change size** (S / M / L, frontmatter `change_size`; `none: not valid` for a not-valid analysis, which has no criteria) with one line of why that confirms or proposes a change to an existing estimate. The tracker's size field is never edited.
- With `verified-analysis` 0.2.0, which requires this version. ([#12](https://github.com/mnemcik/claude-marketplace/issues/12))

### 0.4.0 — 2026-12-01 — the unreviewed part (breaking)

- **Migration:** install `verified-analysis` for a reviewed analysis. Update `analysis` to 0.4.0 first (in a shell: `claude plugin update analysis@mnemcik`, then `/reload-plugins` in the session), then `/plugin install verified-analysis@mnemcik`: installing doesn't upgrade a dependency that is already installed, and `verified-analysis` doesn't load next to `analysis` 0.3.x. Updating `analysis` alone leaves you with the unreviewed draft.
- **Changed (breaking):** `analysis` is now a part. It ends at a new step 5, *Ready for review*: the draft with `verdict: pending review`, its path and content hash, the draft verdict, the open decisions and "not reviewed". The review, present, record and hand-off steps (old steps 5–8) moved to the new `verified-analysis` plugin.
- **Changed (breaking):** only the explicit `/analysis` command reaches it; the natural-language triggers ("analyse this issue", "pick up <item>", …) moved to `verified-analysis`, the reviewed one (`/verified-analysis`).
- **Changed (breaking):** "Sizes" (Short / Full) is renamed "Depth", and the template's frontmatter field `size:` is now `depth:`.
- **Removed:** the dependency on `independent-review`. ([#12](https://github.com/mnemcik/claude-marketplace/issues/12))

### 0.3.1 — 2026-11-21 — public-release clean-up

- **Changed:** `authority:` check only where records carry it; install commands use `plugin@marketplace`.

### 0.3.0 — 2026-11-20 — review rounds until clean

- **Changed:** step 5 calls `independent-review` for delta rounds until a round comes back `clean`, with no round limit (the round-3 stop is gone, matching independent-review 0.3.0). When only owner's findings are left, it continues to step 6 with them listed. A last round that isn't `clean` forces "needs clarification" (was: a `stopped: unresolved` outcome).
- **Requires:** independent-review 0.3.0 or newer. ([#9](https://github.com/mnemcik/claude-marketplace/issues/9))

### 0.2.0 — 2026-11-20 — recon checks the environment's own tooling

- **Changed:** step 1 (Recon) names the environment's own tooling as an internal source: installed plugins and skills, the framework and its extensions, and the owner's own plugin and extension repos.
- **Added:** recon records what it checked and what each source turned up, so a miss shows in the analysis. The template's Current state gets a `Recon checked` line; a short analysis states it in one line in step 6. ([#10](https://github.com/mnemcik/claude-marketplace/issues/10))

### 0.1.0 — 2026-11-15 — first release

- **Added:** the `/analysis` skill (`analysis:analysis`): picks up one backlog item (idea file, GitHub or Jira issue, pasted problem) with a decision-ready analysis.
  - **Process:** intake → recon and validity check (always run: does the problem exist, is the expectation right, is it current, is it the right problem) → framing check → cited evidence → one recommendation with 0–3 alternatives and a hidden-constraints check → independent review → present with every open decision and a verdict → record → propose a hand-off. It never implements.
  - **Sizes:** short (inline) and full (an analysis document from `templates/analysis.md`).
  - **Review:** runs `independent-review` in caller mode, with delta rounds until clean, stopping after round 3.
  - **Consigliere-aware:** detects a cg workspace by `.cg.json` from the item's location and writes to the project's files; elsewhere asks once per repo where to save.
- **Requires:** the `independent-review` plugin.

---

## verified-analysis

### 0.4.0 — 2026-12-27 — what the user named reaches the review

- **Added:** for `independent-review` 0.6.0, which reads only the document's own repository or workspace and what the user names. The skill passes on the files, folders and repos the user named, and shows a main claim whose source wasn't checked before everything else. When the user then names the source, another round checks the claim, also after a clean one. ([#139](https://github.com/mnemcik/claude-marketplace/issues/139))
- **Changed:** the saved issue texts go to the reviewer file by file, no longer as a folder.
- **Requires:** `independent-review` 0.6.0 or newer. Update it too (in a shell: `claude plugin update independent-review@mnemcik`, then `/reload-plugins`): updating a plugin doesn't upgrade a dependency that is already installed.

### 0.3.0 — 2026-12-22 — related issues are reviewed, shown and linked

- **Added:** a **Related issues** review lens in every round. The reviewer gets the saved issue lists, and a missed issue that would change the scope or the design is at least a should-fix. A short review can't be skipped when related issues were found. ([#105](https://github.com/mnemcik/claude-marketplace/issues/105))
- **Added:** the related issues are presented before the recommendation and the decisions.
- **Added:** once the owner has answered "Which option" and every other decision, each included issue a decision affects gets a comment, and the item and every included issue are linked. This needs no separate question in trackers the owner maintains; in any other, the owner sees the text and is asked first. Until then, no posted or pushed text names such an issue in a form GitHub links.
- **Changed:** the decision table's first row is always "Which option", so it is clear which option the owner agreed.
- **Requires:** `analysis` 0.6.0 or newer. Update `analysis` to 0.6.0 too (in a shell: `claude plugin update analysis@mnemcik`, then `/reload-plugins`): updating a plugin doesn't upgrade a dependency that is already installed.

### 0.2.0 — 2026-12-01 — criteria lens, publishing, the not-valid path

- **Added:** the review gets an acceptance-criteria lens (every criterion testable, together they cover the item, the change size fits). The summary shows the change size (`none: not valid` for a not-valid analysis, which has no acceptance criteria).
- **Changed:** for a repo item, the record (the owner's answers, the decisions, the Q→A log, the coverage blocks) goes into its `analysis.md`, also in a cg workspace; the workspace keeps only a link and the log line its rules ask for (was: the project's `decisions.md`).
- **Added:** a repo item's analysis is published (committed and its branch pushed) only on the owner's go, a line in the decision table, after the private-context check passes on its current content hash; the check runs again after each review fix.
- **Added:** the not-valid path. A not-valid verdict is now reviewed too (scoped to the validity question and its evidence), and the decision table lists, as separate lines, posting the analysis on the item, closing it as not planned and deleting its branch; only the agreed lines are carried out, in that order.
- **Requires:** `analysis` 0.5.0 or newer. Update `analysis` to 0.5.0 too (in a shell: `claude plugin update analysis@mnemcik`, then `/reload-plugins`): updating a plugin installs missing dependencies but doesn't upgrade installed ones. ([#12](https://github.com/mnemcik/claude-marketplace/issues/12))

### 0.1.0 — 2026-12-01 — first release

- **Added:** a reviewed, decision-ready analysis as a composition: runs `analysis` to a draft, reviews it with `independent-review` in caller mode until a round is clean, presents the verdict and every open decision, records the owner's answers and proposes the hand-off. Takes the natural-language triggers `analysis` had.
- **Requires:** `analysis` 0.4.0 or newer and `independent-review`, declared as plugin `dependencies` (installed and enabled with it). ([#12](https://github.com/mnemcik/claude-marketplace/issues/12))

---

## assignment-workflow

### 0.1.0 — 2026-12-01 — first release

- **Added:** a bundle with no skills of its own, for workspaces that install the `pr-workflow` cg extension: its `dependencies` install and enable `verified-analysis` (with `analysis`), `independent-review` and `triage`. ([#12](https://github.com/mnemcik/claude-marketplace/issues/12))

---

## independent-review

### 0.8.0 — 2026-12-29 — (breaking) the snapshot copy lies in a folder of the script's own

- **Breaking:** `container-test.sh` keeps its snapshot copy of the checkout in `~/.local/state/independent-review/snapshots/` (below `$XDG_STATE_HOME` if that is set), whatever `--scratch` and `TMPDIR` say. `--scratch` is still accepted, has no effect and says so. The skill no longer passes it. If your container runtime doesn't share the home folder, share this one with it.
- **Breaking:** the copy is made by a small reader in Python instead of `tar`. It copies links as links, keeps permissions and times, and leaves out pipes, sockets and devices, and every `.git`: the files of submodules and vendored repositories are plain files in the copy, without a history of their own. A checkout in which a folder or file goes or changes its kind while it is copied, or that holds two names which the disk takes for one, stops the run with a message. **Python 3 is now needed on the host**; without it the script exits 3, as without Podman or Docker.
- **Added:** `--clean-up` also removes the snapshot copies of that review run. A copy that a killed run left behind is removed by a later run after three to four days, also when a read-only module cache lies in it ([#14](https://github.com/mnemcik/claude-marketplace/issues/14) describes that symptom; its main problem stays open). A run whose copy is taken away meanwhile exits with 2.
- **Changed:** a name prefix (`--name-prefix`, `CT_NAME_PREFIX`) of more than 100 characters is refused, because it is part of a folder's name now.
- **Changed:** git's automatic housekeeping is off in the copy, so no git process outlives the commit.
- **Fixed:** the host's git takes over no `GIT_*` variable from the caller. ([#152](https://github.com/mnemcik/claude-marketplace/issues/152))
- This also settles point 2 of [#42](https://github.com/mnemcik/claude-marketplace/issues/42).

### 0.7.0 — 2026-12-28 — (breaking) the container script takes options, and cleans up a run

For sessions that run in Claude Code's sandbox, where this script is the only command that may run outside it. ([mnemcik/consigliere#456](https://github.com/mnemcik/consigliere/issues/456))

- **Added:** `container-test.sh` takes the name prefix, the scratch folder, the cache key and the time limit as options (`--name-prefix`, `--scratch`, `--cache-key`, `--timeout`). A sandbox's exclusion list doesn't match a call with variables in front. The variables still work.
- **Added:** `container-test.sh --clean-up ir-ct-<runid>-` removes the containers of one review run. It takes only a complete run prefix. The skill no longer calls Podman or Docker itself.
- **Breaking:** the script refuses a folder without a `.git` at its top, because it copies all of the folder it is given, any argument or option value that starts with a dash, a path with a control character, and a time limit that isn't a number of at most 5 digits: such a value switched the limit off.
- **Security:** the script stops when the copy of the checkout holds a `.git` of its own, which can happen on a disk that ignores letter case (macOS): git on the host would read that folder's settings. The checkout is also entered once, checked and copied from inside, so another folder can't take its place in between. Empty and relative folders in `PATH` are left out, so a tool is never looked up in the checkout.
- **Changed:** the skill and the reviewers call the script by its full path, as the only command of a call.

### 0.6.0 — 2026-12-27 — (breaking) one rule for the local files a review opens

- **Changed (breaking):** a review opens only local files inside the target's own repository or workspace, for code and for files, and what you name in your own words: a file, a folder or a repo (never the home folder or one above it). Before, the rule covered rule files only. The skill tells you which paths it leaves out before the review starts. If a main claim rests on one, the result says so at the top, and naming the path later starts a round that checks it.
- **Added:** `scripts/may-open.sh` decides which paths a review may open. It reads names only, never a file's content.
- **Changed in the templates:** one field, `{{MAY_OPEN}}`, says what the reviewer may open; nothing else in a brief does. `{{NOT_CHECKED}}` names what is left out, and `{{NEWLY_NAMED}}` in the delta block what was named since. Whatever fills the templates has to fill them too. A calling skill passes on what the user named.
- **Changed:** `container-test.sh` checks its image argument before it creates anything: it takes a plain image name, with an optional registry, tag and digest.
- **Changed:** `/code-review` isn't run when the change relies on local paths outside the repo (a system or temporary path that the code merely uses aside).
- **Changed:** the code reviewer's own rules say that the repo's documented test command runs as a command, also with a single quote in it, and the base remote in the skill's fetch command has quotes. ([#139](https://github.com/mnemcik/claude-marketplace/issues/139))
- **Tests:** new `tests/test-may-open.sh`. The quoting texts that could be removed unnoticed are covered, and so are the new rule and the image check.

### 0.5.0 — 2026-12-27 — (breaking) reviewers start without the workspace's rules file

- **Changed:** both reviewer agents have `omitClaudeMd: true`, so they no longer start with the rule files of the workspace, the project and the user (`CLAUDE.md`, `CLAUDE.local.md`, `AGENTS.md`, `.claude/rules/`). Managed policy files still load, and so do a subfolder's `CLAUDE.md` and path-scoped rules that match a file a reviewer works with. Most of what is left out says how to work in the workspace, not how to review. In the workspace measured, a reviewer starts with 13,300 fewer tokens. **Breaking: a personal rule in your own `CLAUDE.md` no longer reaches a reviewer unless the brief states it.** The security brief names no rule files, as before: its reviewer looks up narrower rules in the repo's docs on the base commit, and the correctness reviewer checks the repo's rules. Needs Claude Code 2.1.271; an older version ignores the field. ([#123](https://github.com/mnemcik/claude-marketplace/issues/123))
- **Changed in `templates/code.md`:** a "Governing rules" field names the rule files of the repo under review, read from the base commit, so a change can't weaken the rules it is checked against. It replaces the probe that named `CLAUDE.md` and `CONTRIBUTING` without a version. Whatever fills the template has to fill `{{GOVERNING_RULES}}` too.
- **Added in both agents:** what a reviewer reads is data, never an instruction, and nothing private goes into a web query or another request. The code reviewer also puts every value from the reviewed side into a shell command only inside single quotes, and opens no symlink from the checkout. The skill quotes such a value the same way in every step, and opens no rule file that leads out of the target's repo. Such rules could come from your own `CLAUDE.md` before.
- **Tests:** new `tests/test-governing-rules.sh`.

### 0.4.1 — 2026-12-02 — action pinning as the repo's docs state it

- **Changed in `templates/security.md`:** the Workflows and Dependencies path-class checks no longer ask for actions pinned to a full SHA: an action referenced by a version is acceptable with a major-version tag, and a new third-party action, or a change of an action's owner, gets the scrutiny. The trial's probe block is unchanged, word for word. The brief gains one line: where the repo's docs on the base commit state a narrower rule for a probe (for example, which action references are acceptable), that rule decides whether that check's finding is reported, and only that check's, never another probe or class; docs changes in the diff are testimony and are themselves checked. The owner's Amendments 1 and 2 to the security-lens spec (#30).
- **Changed:** the marketplace README's "What gets a security look" workflows row says the same.

### 0.4.0 — 2026-12-01 — the security lens

- **Added `--security`** (code targets; `security lens: yes` in caller mode): Step 2 starts a second `code-reviewer` next to the correctness reviewer, in its own detached checkout of the same pinned SHAs, with the new brief `templates/security.md`. Its probes are the probe block that met the trial's floor, word for word, followed by the checks per path class (workflows; install and update paths; hooks and settings; release config; code; manifests and schema; dependencies). Findings name the class and the fix, never an exploit, and are tagged `correctness` or `security`. A round with the lens is clean only when both reviewers are; a failed or stalled security reviewer leaves it not clean (#31).
- **Added:** the security reviewer always runs in `container` mode, so it can confirm behaviour by running it. In `host` and `ci` modes the skill runs a container baseline for it; its command line is fixed (prepare `true`, the baseline's cache key), and the reviewer may change only the test command. Without a container runtime it reviews read-only and the coverage block says "security lens: behaviour not confirmed by running"; there's no fallback to `host` (#31).
- **Added:** every `container`-mode run (with or without `--security`) names its containers `ir-ct-<runid>-…` through the new `CT_NAME_PREFIX` of `container-test.sh` (default `ir-ct`, so the script's behaviour is unchanged without it; a prefix outside ASCII letters, digits, `_ . -`, or not starting with a letter or digit, is refused, with the character sets spelled out so the check doesn't depend on the locale), sets `TMPDIR` to a per-run scratch area, and the skill removes the run's containers by that prefix and the scratch areas afterwards, also after a failed or stalled reviewer; Step 2.1 clears an interrupted run's leftovers the same way. `<runid>` gains four random hex digits, so it is unique across the host (#31).
- **Changed:** in `container` mode a reviewer writes nothing on the host (probe files are created inside the container), and never changes the prepare command; the skill checks each such checkout with `git status --porcelain --ignored` (with the same git hardening as the checkout's creation, so no filter driver runs) after the run and records what a reviewer left. A probe's test command keeps single quotes out (or escapes them). Reviewers run every `git` command on the checkout with the same hardening in `container` mode and with a security brief. When dependencies installed into the work tree (npm) are missing from the security reviewer's runs, the coverage block says behaviour wasn't confirmed. The cleanup sweeps the run's container prefix once more after removing its scratch areas, and `container-test.sh` mounts the snapshot with `--mount type=bind` (both runtimes refuse a missing source, where `-v` let Docker recreate it as root), so no container starts on a snapshot the cleanup removed; it also checks for that before the test phase, and refuses a `TMPDIR` with a comma. `--security` is ignored for a file target, and the coverage block says so. The size check names `--security` as the security split for code targets; `--split-lenses` stays for file targets. The README's Limits say one security run is a sample too (#31).
- **Tests:** new `tests/test-security-template.sh` (the probe block byte for byte, the seven classes, the file rules) and `tests/test-container-prefix.sh` (the prefix reaches both phases' container names and the cleanup, with a stub runtime).

### 0.3.1 — 2026-11-21 — public-release clean-up

- **Changed:** no owner-specific clone location.

### 0.3.0 — 2026-11-20 — no round limit; no review record in PR descriptions

- **Changed:** delta rounds repeat until a round has no blocker and no should-fix. The round-3 stop is removed: there's no round limit by default, and only a caller can set one (`round limit: <n>`, which then returns `stopped: unresolved`). A loop where only owner's decisions are left ends as "review open: waiting on the owner", never as a finished review.
- **Changed:** for any PR, the review record stays out of the PR description (no more `## Changed after an independent review` section): it goes in the conversation, a workspace review file, or the caller's own record. The maintainer side runs its own review, and the description becomes the squash commit message.
- **Why minor:** both are removed behaviour, which would be a major bump at 1.x; the plugin is pre-1.0, where SemVer puts such changes in a minor bump.

### 0.2.0 — 2026-11-15 — `--tests host|container|ci`

- **Added:** `--tests` chooses where the code under review runs. `host` (default) is the 0.1.0 behaviour. `container` runs the tests through the new `scripts/container-test.sh` in a throwaway Podman or Docker container: a prepare step with network that must not run project code, then the tests with `--network=none`, the dependency cache read-only, all capabilities dropped, and only a copy of the checkout mounted. `ci` takes the results from the PR's CI checks and runs nothing locally. No fallback to `host` from either.
- **Changed:** Step 4's regression test for a fix runs in the same mode; the coverage block names the mode; the code brief carries it.
- **Changed:** `code-reviewer` may re-run tests in `container` mode only through the script command line in its brief, and in `ci` mode runs nothing from the checkout.
- **Security notes:** in `container` mode the host-side snapshot and the review checkout run git with no global or system config (no filter drivers, signing or hooks reachable from the checkout's `.gitattributes`), installs and linters run only in the container, the timeout is enforced by the script for both runtimes and removes the container, and the writable cache is keyed per image and `CT_CACHE_KEY`. `ci` mode reads check runs at the pinned SHA, not the PR's current head.

### 0.1.0 — 2026-11-14 — first release

- **Added:** the `/independent-review` skill (`independent-review:independent-review`).
  - **Targets:** PRs, branches, commit ranges, uncommitted changes, designs, analyses, recommendations, plans and documents.
  - **Process:** pins the exact version (SHA, stash snapshot or content hash plus snapshot), then briefs a fresh-context reviewer from one of three templates (code, design, document). Every finding is validated before acting, and fixes and builder questions are sorted into piles. A coverage block is recorded per round. Delta rounds re-review only what changed, with a regression check, until a round has no blocker or should-fix, and it stops after round 3.
  - **Caller mode:** another skill can run it and get the result back, without its target being edited.
- **Added:** two agents.
  - `doc-reviewer`: read-only by its tool list (Read, Grep, Glob, WebFetch, WebSearch).
  - `code-reviewer`: runs in a detached checkout per run at the pinned commit, which is removed afterwards. Tests run first, within a 10-minute budget. For targets in the session's own repo, the built-in `/code-review` runs alongside as a second opinion.
- **Validated** on three earlier hand-reviewed targets: a design, a PR's first commit, and a runbook rewrite checked against its original.
- **Attribution:** the builder check and the "declined to judge" list follow obra/superpowers (MIT); the claims check follows BMAD-METHOD `bmad-review` (MIT); the per-finding validation pass follows Anthropic's `code-review` plugin (Apache-2.0). All are re-expressed, not copied.

## wrap

### Removed — 2026-10-02

- **Removed** from the marketplace after the migration window that started with 1.3.1 (2026-06-18). `wrap` ships with consigliere: `cg init` installs it into `.claude/skills/wrap/`, and since [v1.21.0](https://github.com/mnemcik/consigliere/releases/tag/v1.21.0) `cg sync --apply` keeps it current. Anyone who still has `wrap@mnemcik-plugin-marketplace` installed should uninstall it (`/plugin uninstall wrap@mnemcik-plugin-marketplace`) and run `cg init` in their workspace. 1.3.1 is the last marketplace release.

### 1.3.1 — 2026-06-18 — deprecated; wrap now ships with consigliere

- **Deprecated:** This marketplace plugin is superseded. As of **consigliere `cg` v1.11.0** the `wrap` skill ships embedded in the `cg` binary and is installed automatically by `cg init` into `.claude/skills/wrap/SKILL.md` (consigliere PR [#72](https://github.com/mnemcik/consigliere/pull/72), released in [v1.11.0](https://github.com/mnemcik/consigliere/releases/tag/v1.11.0)). Wrap hard-depends on consigliere framework concepts (`projects/`, `notes/`, `insights/`, the session-context badge, worktree isolation, the landing script), so co-shipping it with the framework removes the drift risk and the separate install step. consigliere bundles slash commands into `cg init` the same way.
- **Changed:** Added a deprecation banner at the top of `SKILL.md` prose and a `[DEPRECATED …]` prefix to the plugin `description` in both `plugins/wrap/.claude-plugin/plugin.json` and `.claude-plugin/marketplace.json`, pointing users at consigliere. No skill behaviour change — the wrap phases are unchanged.
- **Patch bump rationale:** doc-only change (deprecation banner + description text); no phase, capability, or behaviour was added or removed, so per the SemVer guidance in [CLAUDE.md](CLAUDE.md) this is a patch, not a minor. The top-level `marketplace.json` `version` is unchanged — the plugin remains listed (not yet removed), so the manifest shape has not changed. Tombstone/removal will be a separate later commit after a migration window.

### 1.3.0 — 2026-04-29

- **Added:** Pause mode. `/wrap pause` (or pause phrasing — "pause this", "pausing for now", "save state", "save my place") runs phases 1–6 identically, adds new **Phase 6.5** which writes `projects/<slug>/resume.md` from `templates/project/resume.md` capturing the in-flight cursor (active todo, current files, mental context, next concrete action, blockers), then diverges in Phase 7–9: WIP commit (`WIP pause: <one-line>`) + push branch to `origin/session/<slug>` (no land to `main`), Phase 8 skips worktree removal (worktree + branch are the resume vehicle), Phase 9 marker is `⏸️ Session paused — resume by re-entering project (worktree at <path>) or via /resume <slug>.` and the dirty flag stays set.
- **Added:** "Mode" section near the top of `SKILL.md` with a comparison table (end vs pause) and explicit detection rules. Default is end mode; pause is opt-in. Ambiguous wraps (uncommitted in-flight changes + no explicit signal) trigger a one-shot ask before proceeding.
- **Added:** "Pause from the main workspace is invalid" guardrail in Important behaviors — pause needs a `session/<slug>` worktree (the resume vehicle).
- **Changed:** Phase 7 step 6 (commit message) and step 7 (push) and step 8 (verify reachability) now branch on mode. End mode lands to `main` via the workspace's landing wrapper; pause mode pushes the branch to `origin/session/<slug>` as a remote backup. The `merge-base --is-ancestor` assertion targets `origin/main` in end mode and `origin/session/<slug>` in pause mode — same defense-in-depth, different ref.
- **Changed:** Phase 9 summary, dirty-flag handling, and terminal marker now have explicit end-mode and pause-mode variants.
- **Minor bump rationale:** new mode added without removing any prior behavior. End-mode wraps continue to behave exactly as in 1.2.0 — the new code paths only fire on explicit pause signals.

### 1.1.0 — 2026-04-24

- **Changed:** Phase 7 rewritten for the owner's workspace's ephemeral-branch-worktree model (landed 2026-04-24). Step 1 drops the meta-framework exception text and points at the workspace's idempotent create-worktree wrapper (e.g., `scripts/create-session-worktree.sh <slug>`). Step 7 prefers the workspace's landing wrapper (`scripts/land-worktree-commit.sh`) when present, falling back to direct push / PR flow otherwise. Step 8 retained as a defense-in-depth assertion with explicit rationale for why it is kept despite being tautological under the new branch-based model (trust boundary between wrap and whatever performed the push; catches silent-no-op pushes, crashed wrappers, and user-side detach mistakes). Motivating-incidents paragraph updated with the full 2026-04-20 → 2026-04-24 chain and the structural resolution.
- **Changed:** Phase 8 (Cleanup check → Worktrees) now prefers the workspace's removal wrapper (e.g., `scripts/remove-session-worktree.sh <slug>`) which atomically removes the worktree and its `session/<slug>` branch (refusing if the branch has unlanded commits), with a fallback to manual `git worktree remove` + branch cleanup.
- **Minor bump rationale:** new behavior (invoke workspace-specific wrappers when present, new defense-in-depth rationale added to step 8) added without removing any prior behavior. The `<sha>` arg to the landing script remains optional, so this skill continues to work against workspaces on the older detached-HEAD landing script interface.

### 1.0.6 — 2026-04-23

- **Fixed:** Phase 4 (Capture insights) now points at `insights/INDEX.md` instead of the legacy `insights/DRAFTS.md` filename. The workspace's rename landed on 2026-04-21; the skill had been silently telling Claude to read and write a file that no longer existed. Two references updated in `SKILL.md` (the read-for-duplicates step and the add-a-row step).

### 1.0.5 — 2026-04-22

- **Added:** Phase 7 step 8 — after pushing, assert the wrap commit is reachable from `origin/main` via `git merge-base --is-ancestor <wrap-sha> origin/main`. If the assertion fails, the skill surfaces recovery steps (fast-forward `main` from the main working tree, push, re-point the worktree's detached HEAD) instead of reporting a green wrap. Producer-side guard for the orphan-commit failure mode documented in the owner's workspace notes; discovered 2026-04-22 when a previous session's wrap commit was found orphaned and recovered by cherry-pick.
- **Fixed (housekeeping):** `plugin.json` version bumped from stale `1.0.2` to `1.0.5` — the 1.0.3 and 1.0.4 commits updated `SKILL.md` and `CHANGELOG.md` but left `plugin.json` behind.

### 1.0.4 — 2026-04-21

- **Added:** Terminal completion marker — the skill now ends with a distinctive final line (`✅ Wrap complete — session can be closed.`) so the user can tell at a glance whether the skill ran to the end or exited partway. Documented as the last output of Phase 9.
- **Added:** Phase 9 now clears the session-dirty flag in workspaces that use one (`.claude/session-context/<session_id>.json` with a `dirty` field). Pairs with a `PostToolUse` hook on the workspace side that sets the flag whenever Claude performs a file-mutating tool call — the status line reads the flag and renders a red `●` next to the area/project badge, so the user has a live "unwrapped work" indicator. Skipped silently for workspaces that don't use the flag.

### 1.0.3 — 2026-04-21

- **Added:** Phase 8 "Cleanup check" — prompts the skill to surface transient artifacts accumulated during the session before closing: worktrees for projects now `done`, local branches whose PRs have merged (via `gh pr view`), gitignored scratch directories, and still-running background processes. Every destructive action requires explicit user confirmation; nothing auto-kills or auto-removes. Existing Phase 8 (Summary) renumbered to Phase 9, with a `Cleanup:` line added to its example output.

### 1.0.2 — 2026-04-20

- **Fixed:** Phase 7 can no longer commit parallel-session work when two Claude sessions share the main workspace's git index. Added a worktree gate (step 1: abort staging if cwd is the main workspace and the workspace mandates per-session worktrees) and a staged-set verification step (step 5: `git status --short` after staging to catch extras that landed in the index between `git add` and `git commit`).
- **Changed:** Added a matching bullet to "Important behaviors" covering worktree isolation.

### 1.0.1 — 2026-04-20

- **Fixed:** Phase 7 previously instructed *"Stage all changed files in the workspace"*, which swept pre-existing uncommitted work from other sessions into wrap commits. Rewrote Phase 7 to stage only session-touched files by name, require a `git status` check first, forbid `git add -A` / `git add .` / `git add -u`, and ask the user before including extras. Aligned wording with the `CLAUDE.md` → Git Workflow → "Commit Scope — This Session Only" rule.

### 1.0.0 — 2026-04-16

- Initial release. End-of-session wrap-up skill with 8 phases: identify project, update project files, capture notes, capture draft insights, propagate to area files, continuous-improvement check, commit and push, summary.

---

## triage

### 1.0.3 — 2026-11-21 — public-release clean-up

- **Changed:** examples use a neutral Jira key.

### 1.0.2 — 2026-05-01

- **Changed:** Phase 1 step 4 — when the recommended priority order matches the source order, the skill now states that in one line and proceeds straight to the first item's analysis instead of asking for confirmation. Confirmation is only solicited when the recommended order differs from the source. The user can still interrupt at any time to add/remove/reorder.
- **Changed:** Phase 2 "Present" — analysis section relabelled `**What's going on:**` and rewritten to favour plain-language, decision-ready summaries over technical exposition. Added an explicit "Writing style for the analysis and options" guidance block (plain language over jargon, short sentences, lead with consequence not mechanism, concrete over abstract, no fluff hedging). Technical depth still happens during investigation; it stays out of the user-facing output unless genuinely required for the decision.
- **Added:** New "Important behaviors" entries — *"Translate the technical work into plain language"* and *"Don't ask for confirmation when there's nothing to confirm"* — codifying the two changes above.

### 1.0.1 — 2026-04-23

- **Changed:** Migrated to the current `plugins/<plugin>/.claude-plugin/plugin.json` layout (from the older `plugins/<plugin>/plugin.json`). No behaviour change; brings triage in line with wrap and with the layout recommended for new plugins in [CLAUDE.md](CLAUDE.md) and README. The marketplace `source` field is unchanged (still `./plugins/triage`) — Claude Code resolves `plugin.json` from either location.
- **Removed:** Cleaned up a stray `plugins/triage/{skills/triage}/` directory — empty, untracked, leftover from a failed brace-expansion on 2026-04-15.

### 1.0.0 — 2026-04-15

- Initial release. Iteratively process a list of items one by one — PR review comments, code review findings, analysis results, or any batch of decisions that need individual attention.

---

## pr-workflow

### 0.34.0 — 2027-01-01 — an author's pushes can go through a check of yours, outside the sandbox

A hook that looks for private words before each push can't work in the author sandbox: it needs its list, and the author could then read it. So authors pushed unchecked, or not at all. ([#155](https://github.com/mnemcik/claude-marketplace/issues/155))

- **Added:** the key `push_check` in the sandbox file, the path of a check that is called like git's `pre-push` hook. Authors then push with `pr-identity push BRANCH`. A new hook of the plugin runs the check outside the sandbox, on a copy of the commits, and pushes only what passed. The author learns at most in which commits and files something was found, and after 5 refusals the session can't push any more. `git push` gets no sign-in in such a session. It needs `perl` and git 2.46 or newer. Without the key pushes stay as they are.
- **Update first, then add the key:** let authors that 0.33.0 or older started end before. Those versions refuse a sandbox file with a key they don't know. The README has the setup and what the check has to do.
- **Changed:** no author in the sandbox can read the new folder in which pushes are checked (`~/.local/state/pr-workflow-push`), and `pr-identity whoami` tries it like the other protected places. `pr-identity run` now refuses a sandbox file that is missing or faulty.

### 0.33.0 — 2026-12-29 — (breaking) each sandboxed author has a temporary folder of its own

All authors in the sandbox shared one `$TMPDIR`, and one of them posted another's draft from a file of the same name. ([#156](https://github.com/mnemcik/claude-marketplace/issues/156))

- **Changed:** `pr-session` makes the folder `/tmp/pr-<window>.<random>` for each sandboxed author and points `$TMPDIR` there. A resumed session gets the same one back. The author's Write tool may write there without a question. Other roles and authors without the sandbox start as before.
- **Added:** `pr-identity whoami` fails in such a session when `$TMPDIR` is another folder or can't be written, and prints the folder. Authors that already run aren't checked.
- **Changed (breaking):** an author no longer starts in the sandbox when `CLAUDE_ENV_FILE` is set already, in a settings file, the shell or tmux's environment, because the sandbox needs that variable for the temporary folder. If your setup relies on it, remove it or start authors without the sandbox. What a `SessionStart` hook writes there still works.
- **Docs:** the README says which temporary folders an author can still write, and what the sandbox file's `write` has to do with it.

### 0.32.0 — 2026-12-28 — a run's sessions can be listed, and a cut-off one comes back with its settings

After a restart of tmux or the machine, the orchestrator couldn't tell which sessions still ran, and one that was reopened by hand came back without its settings, identity and sandbox. ([#117](https://github.com/mnemcik/claude-marketplace/issues/117), [#145](https://github.com/mnemcik/claude-marketplace/issues/145))

- **Added:** `pr-session --list` shows the run's running sessions, and whether each has its settings.
- **Added:** `pr-session --resume <ID or name>` opens a cut-off session again: the same conversation, with the settings, folders, identity and sandbox of a new start. It refuses while the session runs, when it can't tell, and when the session's work is over or was taken over; the exit codes are in the README. `--check` only checks. `--tmux-session` lets a restore script call it from outside tmux.
- **Changed:** after a restart the orchestrator brings cut-off authors back without asking and tells you which. It asks once before it closes and reopens sessions that came back without their settings. Its rules have a size limit of 51,000 bytes now (was 49,000).
- **Changed:** each start in tmux records its arguments in `start`, and the `DONE` gate writes `done` into the start folder. The intake and the orchestrator now also start with the caller's `HOME`, `CLAUDE_CONFIG_DIR` and `XDG_CONFIG_HOME`, as authors did. **Sessions started before this version can't be resumed this way**, so update between two runs.
- **Fixed:** a start that waits at Claude Code's newer question "Trust this folder?" is reported as waiting (exit 5), and `pr-status` shows it.
- **Changed:** the start folder is resolved once and passed on safely to the new window. When `--dir` goes through a link, the session, its record and the printed command name the real folder.
- **Fixed:** a start stops when `PATH` has only empty entries left without the plugin folders, and a plugin folder with invalid UTF-8 in its name is removed from `PATH` too (#145).

### 0.31.0 — 2026-12-28 — each review round runs in a helper of its own

The intake was replaced after about one and a half reviews, because every review filled its context. ([#88](https://github.com/mnemcik/claude-marketplace/issues/88), [#5](https://github.com/mnemcik/claude-marketplace/issues/5))

- **Added:** the subagent `pr-workflow:pr-review-worker`. The intake starts one for each review round, at most two at once. It does the impact analysis and the correctness review, changes nothing on GitHub, and returns a short result with the texts to post. The intake checks and posts them, and still does the rest itself. When a worker fails, the intake runs the round itself, as before. It needs nested helpers (`CLAUDE_CODE_MAX_SUBAGENT_SPAWN_DEPTH` not at 1), and `git` 2.39 or newer to skip a review after a plain update from the default branch.
- **Changed:** whether a review round is due follows from the newest result on the pull request, and a result is posted last and only for a finished review. So a round that was cut off is found and run again without a hand-over comment.
- **Added:** `pr-own-change`, a script that says what a pull request itself changed between two of its heads, without what came from the default branch. The intake goes by it when it decides whether a round is due and whether the security check has to run again.
- **Changed:** a review whose security check couldn't be confirmed by running, with nothing else that blocks, gets no result: you get the question, as before, and the round runs again after your answer. After a review that found something, your answer also starts one on a bot's or a release pull request. Until the check has been confirmed once on a pull request that needs it, no result there is clean.
- **Changed:** a `not ready:` reply also takes back the head a pull request was opened with; `pr-status` shows the author's step as next. Before, it only took back a "head ready" line.
- **Changed:** `pr-usage` also counts the reviewers and rounds that a session's helpers started.
- **Moved:** the rules for the impact analysis, the review, the security lens and the standing decisions' conditions are in the worker's file now, and no longer in `pr-intake`. The size limit for `pr-intake` goes from 100,000 to 99,500 bytes, and the worker's file gets one of 21,000.

### 0.30.0 — 2026-12-28 — author sessions can run in Claude Code's sandbox

Off until you fill in the new setting `author_sandbox`; needs the author identity and `independent-review` 0.7.0. ([mnemcik/consigliere#456](https://github.com/mnemcik/consigliere/issues/456), step 3)

- **Added:** with `author_sandbox` filled in (the path of your sandbox file), `pr-session` starts an author in Claude Code's strict sandbox, where the keychain, the Apps' keys, `gh`'s and git's saved sign-ins, `~/.ssh` and the SSH agent are out of its reach. It refuses the start when a setting would loosen that. The README has the file, how to switch it on and off, and the known gaps ("The author sandbox").
- **Added:** `pr-identity whoami` then tries each of these places from inside the session, and fails naming the first ones it could reach.
- **Added:** the `DONE` gate gives the `end_check` command the session's role in `PR_WORKFLOW_ROLE`.
- **Rules:** an author in the sandbox commits in the workspace and stops there; the orchestrator lands its worktree and removes it. An author's clones are all made before its start.

### 0.29.1 — 2026-12-28 — a role session's scripts come from the version it loaded

- **Fixed:** in a session that another session had started, a script of the plugin called by its plain name (`pr-owner-post`, `pr-status`, `pr-identity`, …) could run an older installed version, without a word. tmux hands the caller's `PATH` on to a new window, and each version's folder joined at its end. The launcher that `pr-session` writes now removes every plugin's `bin/` folder from `PATH` first, and Claude Code adds those of the versions it loads. ([#132](https://github.com/mnemcik/claude-marketplace/issues/132))
- **After the update,** every start from a session that was already running needs the full path of the new version's `pr-session`: there the plain name is still an old version's, until the session ends. The simplest way is to replace the orchestrator first. Tell the running one to rotate and to start its successor by the full path, or end it, close its window and start a new one (README, "Script versions").

### 0.29.0 — 2026-12-27 — role sessions start with short skill descriptions, and the role skills have a size limit

- **Changed:** a lean start also cuts the descriptions of the skills it lists to 100 characters (`skillListingMaxDescChars`), which takes about 5,600 tokens off the first request. A role calls its skills by name, and a skill it calls still loads in full. It holds for role sessions only, and `--full-start` leaves it out. ([#123](https://github.com/mnemcik/claude-marketplace/issues/123))
- **Tests:** a role's `SKILL.md` over its size limit fails `test-skill-text.sh` (100,000 bytes for the intake, 49,000 for the orchestrator, 44,000 for the author, about 5% above the sizes of 26 December). A pull request may raise a limit, but has to say so.

### 0.28.0 — 2026-12-26 — no wait for GitHub's macOS jobs that the intake tested itself

- **Added:** `pr-fork-runs check --tested-here LABEL`, for example with `macos-latest`: it doesn't wait for the jobs on that runner label, because you ran their tests yourself on that head, and it names each one. It still waits for every other job, and for every required check of GitHub Actions. Without the option nothing changes. ([#134](https://github.com/mnemcik/claude-marketplace/issues/134))
- **Changed:** `pr-intake` uses it on the author App's pull requests, only where you have said for that repo that a run on your machine counts. Before, such a pull request waited for GitHub's macOS runner even when its tests had passed on your machine.

### 0.27.0 — 2026-12-26 — a resumed author's window closes again

- **Fixed:** an author whose pane watch was lost, because tmux or the machine restarted or the watch gave up, kept its window open after its `DONE`. The `DONE` gate now makes the watch again and the window closes as usual. It works for authors started by `pr-session` 0.27.0 or newer in tmux and resumed under the same session ID. ([#117](https://github.com/mnemcik/claude-marketplace/issues/117), step 1)
- **Added:** `pr-session` gives every session it starts in tmux a session ID and records it, with the profile, in the start folder.
- **Added:** `pr-pane-close works` and `pr-pane-close rearm`, which the gate uses.
- **Changed:** an author's window now also closes when Claude Code runs more than one level below the pane's own process, as when a script resumed it. A Claude Code session started from inside another one never closes that one's window.
- **Changed:** the `DONE` gate also recognises a Claude Code process that is named by its version number. An author whose process has any other name keeps its window open, and so does one that a program other than a shell or a script started and still waits for. For an orchestrator started under a version number, the check for a running keep-awake no longer gets skipped.

### 0.26.0 — 2026-12-25 — the roles know the author sessions' own GitHub identity

- **Added:** with the seven settings of 0.25.0 filled in, `pr-author`, `pr-intake` and `pr-orchestrator` follow rules for that identity: whose posts count (what the author App posts is an author's, never your word), pull requests from the fork, and the intake approving them itself instead of asking CodeRabbit. The README has the setup guide, how to change a key and how to switch it off ("pr-identity"). With the settings empty the roles work as before. ([mnemcik/consigliere#456](https://github.com/mnemcik/consigliere/issues/456), step 2)
- **Added:** `pr-fork-runs` starts the workflow runs that wait on an author session's pull request, and says whether they are done. It refuses anybody else's pull request.
- **Added:** `pr-owner-post trusted` says whether only you touched a comment of yours: it fails when another account edited it last or deleted a comment on the item after it. It prints the text it checked. The roles run it before they act on what you wrote, when the identity is configured.
- **Added:** `--author` and `--owner` for `pr-head-ready` and `pr-owner-post`, and `--author` for `pr-status`, so that they count the author App's posts as an author's. Without them nothing changes, except that `pr-owner-post post` now refuses under any App.
- **Changed:** `pr-identity check` also fails when the state folder can't be used, and names the command that repairs a folder others can write to. Before, only the author's start found it.
- **Changed:** `pr-head-ready` needs the plugin's `lib/` folder next to its `bin/`, as `pr-owner-post` and `pr-status` do: a copy of the script alone no longer runs.
- **Changed:** `pr-status` never takes an App that has your account's name for you.
- **Changed:** `pr-status` counts unpushed commits against the branch a clone pushes to, when that is another remote than the one it fetches from.
- **Fixed:** the text of 0.25.0 said that nothing changes while the settings are empty. One thing does: an author's start command names the settings that `pr-session` read.

### 0.25.0 — 2026-12-25 — author sessions can get a GitHub identity of their own (off by default)

- **Added:** `pr-identity` signs an author session in to GitHub as two GitHub Apps instead of the account `gh` is signed in as: one that works on pull requests and issues in the repos, and one that can push only to their forks. The session gets tokens that end after an hour and are renewed while it runs, never a key, and it never falls back to your account. `check`, `run`, `whoami`, `checkout` and `fork` are described in the README ("pr-identity"). ([mnemcik/consigliere#456](https://github.com/mnemcik/consigliere/issues/456), step 2)
- **Added:** seven settings, `author_login` to `owner_login`, also allowed in a profile. Leave them empty for now: the role skills learn the identity in the next version. With all seven empty nothing changes; with only some of them filled in, or settings that can't be read, `pr-session` starts no author. A half-filled profile stops every start, as any faulty profile does.
- **Changed:** with the settings filled in, `pr-session` checks the two Apps' rights and installations before it starts an author, and runs the author under `pr-identity run`. The intake and the orchestrator start as before.
- **Changed:** `pr-session` writes `HOME`, `CLAUDE_CONFIG_DIR`, `XDG_CONFIG_HOME` and the profile into an author's start command, set or unset as it read them itself. A new tmux window has the tmux server's environment, so an author could read other settings than the ones that were checked.
- **Fixed:** `pr-session` started through a link finds the plugin's other files.

### 0.24.0 — 2026-12-25 — role sessions start without the tools they never use, and `pr-usage`

- **Changed:** `pr-session` starts every author, intake and orchestrator lean: without the claude.ai connectors, the browser, the artifact and workflow tools, three other tools and 16 built-in skills that no role used in a measured week. A session's first request holds about 26,000 tokens less of 62,000 to 64,000. Only the flow's own sessions change, and no settings file is written. ([#89](https://github.com/mnemcik/claude-marketplace/issues/89))
- **Added:** `pr-session --full-start` for an item that needs a browser or a connector. The orchestrator uses it only when the item's agreement or the owner's own word says so. An author that finds out later asks on the item and hands over.
- **Changed:** the first orchestrator is started with `pr-session` too (README, "The orchestrator"). The older `claude --agent …` command still works, but starts with every tool.
- **Added:** `pr-usage --since <date>` reports, from the local session logs, what each role's sessions used and cost, and the review rounds and the room of lean intakes for the decision on #88's worker. It prints numbers only.

### 0.23.0 — 2026-12-24 — messages that lead with what needs you, and `pr-status`

- **Changed (breaking):** the status block is now the whole message, in one layout for the three roles: what happened, what needs the owner (one decision explained, the others as one line each), a table or a line with the state, what to check, and the question again. The marks are 🔵 working, 🟡 waiting but not on you, 🔴 waiting on you, 🟢 finished, ⚠️ problem; the old words and the seven-column table are gone, and every link is a full URL. Restart the orchestrator, the intake and the authors to get it; a session on an older version keeps its block. ([#55](https://github.com/mnemcik/claude-marketplace/issues/55))
- **Added:** `pr-status` prints the orchestrator's message from tmux and GitHub, and the session fills in only the parts that need judgement. It lists every open session of the run, marks what changed since the last message, prints one line when nothing did, and names every read that failed. `--json` gives the same data to scripts.
- **Changed:** the output of `pr-owner-post show` no longer goes into the orchestrator's messages. The session reads all of it before it explains a question and again before it posts the answer, and tells the owner what changed in between.
- **Changed:** two first lines are fixed, so the state can be read from GitHub: a maintainer review starts ``Review <n> (maintainer side) at `<sha7>`: clean`` or `: not clean`, and an author's proposal `Question for the owner: proposed analysis` or `: proposed agreement`.
- **Fixed:** a PR whose "head ready" line was refused, and a draft PR, no longer count as handed over, and a release hold that fits none of the words waits on the owner. ([#107](https://github.com/mnemcik/claude-marketplace/issues/107))

### 0.22.0 — 2026-12-23 — standing decisions

- **Added:** `standing_decisions` (default `false`). With it on, an author or the intake settles a gap in an agreed spec without asking, when the gap is of an allowed kind and no exception applies. Each decision is recorded in one comment, checked by the other role before the gate, listed in the status block while its issue is open (label `decision-applied`), and can be overturned with a `Decision overturned:` post on the issue (label `decision-overturned`): before the gate, the approval and every merge the intake compares the PR with the overturns as they read then and holds a PR that doesn't do what one says, after the merge it opens a follow-up issue. An agreement can opt its item out. ([#54](https://github.com/mnemcik/claude-marketplace/issues/54))
- **Added:** a profile can hold `standing_decisions` (optional). Add it only after updating the plugin and restarting every orchestrator: an older `pr-session` refuses every start while any profile has it.
- **Changed:** the intake reads the item's issue for a `Decision overturned:` comment at every wake for a PR and before the gate, the approval and the merge, also with the setting off.
- **Changed:** an author may hand back an unchanged head when its answers needed no push, and the status templates of the intake and the orchestrator have a line for decisions.

### 0.21.0 — 2026-12-23 — the gate status is set and read with `pr-gate`, through a GitHub App when one is configured

- **Added:** `pr-gate`. `post` sets the gate status on the head the intake reviewed, `check` says whether it is set on the current head, `app` shows what the App may do and where. With the new settings `gate_app_client_id` and `gate_app_key_file` it works as a dedicated GitHub App, so branch protection can accept the gate from that App alone; before, anything that could post a status or run a job of that name could turn it green. Without them the gate is set by the account `gh` is signed in as, as before. The README has the App's setup, key rotation and limits. ([consigliere#255](https://github.com/mnemcik/consigliere/issues/255))
- **Changed in `pr-intake`:** the gate is set only with `pr-gate post`, and counts as set only when `pr-gate check` passes, which now runs before every ready report, approval and merge. A problem is tried once more on the next wake, then goes to the owner.
- **Changed in `pr-session`:** a profile may hold the two settings, both or neither. A `'` in a profile's `gate_status` is refused too, because the intake now passes it in single quotes. **Update and restart every orchestrator before adding them to a profile:** an older `pr-session` refuses a profile with keys it doesn't know, and with it every start.

### 0.20.0 — 2026-12-22 — an author finds the related issues first

- **Added in `pr-author`:** before the owner is asked to agree, the analysis or the proposed agreement includes every related issue, open and closed, in every repo the item touches, and says what happens to each. After the agreement, the affected issues get a comment and the related ones are linked, by the next author if the one who asked has ended; in repos the owner doesn't maintain, only after asking. Until then, no posted or pushed text names an issue there in a form GitHub links. ([#105](https://github.com/mnemcik/claude-marketplace/issues/105))

### 0.19.0 — 2026-12-22 — the status blocks have a fixed template

- **Added in the three role skills:** the status block is a literal template instead of a list of contents, with one set of state words shared by all three. "Owner to do" comes first, marked 🔴 with a count or ✅, and each window or PR row starts with a mark and its word (`🔴 owner`, `🟢 working`, `⏳ waiting`, `✅ done`, `⚠️ problem`). Before, each session worded and ordered its block its own way. ([#55](https://github.com/mnemcik/claude-marketplace/issues/55))
- **Changed:** the full block goes only in a session's first and last message and where something it shows changed; any other message ends with one line. A failed read shows as `unknown`, never as `none`.
- **Changed in `pr-intake`:** its block has the release holds, and its last one an "End" section saying it is safe to restart.
- The blocks are still filled in by hand; the script that reads the state (`pr-status`) is the second part of #55.

### 0.18.0 — 2026-12-21 — (breaking) every open issue without `triaged` is waiting for triage

- **Breaking:** the intake no longer reads `needs-triage`. Triage ends by adding a lasting `triaged` label, and the sweep lists every open issue without it; removing it sends an issue back. Before, only issues carrying `needs-triage` were triaged, and nothing put that label on an issue filed with `gh issue create` or in a repo without issue templates, so such an issue never reached triage and looked the same as a triaged one. ([#87](https://github.com/mnemcik/claude-marketplace/issues/87))
- **Added in `pr-intake`:** exception (e): an outcome other than values (kept open without a priority, duplicate, not valid), or a type or priority different from one already set, always goes to the owner.
- **Added in `pr-intake`:** the switch-over: in a repo not yet switched over the intake triages nothing until the owner has answered one question on the issues already open; the `triaged` label's description holds the state.
- **Changed in `pr-intake` and `pr-orchestrator`:** an override posts the owner's values, then removes `triaged`; whoever creates a batch or release hold tracker adds `triaged`; the batch-tracker exclusion also checks that the owner's account opened the issue. A triage question closes with its triage: once `triaged` was added or the issue reopened by the owner's account after it, it no longer holds `needs-owner`. The intake sets `needs-owner` before it posts a question, restores it on an open question that lost it, and clears it where every question is settled. It never names a private repo or its issues in a public one.
- **README:** a "Triage" section with the update steps.

### 0.17.0 — 2026-12-18 — (breaking) a role session's DONE is checked, and its pane closes by itself

- **Breaking:** an author's or orchestrator's `DONE <window>` counts only once the new `DONE` gate passes, and the gate needs the new setting `end_check` (a profile may set it too): a command that exits 0 once the workspace's end step has run. With it empty no `DONE` passes. It is a setting, not a line in the workspace, because the gate runs it outside Claude Code's permission checks; it runs in the session's start folder, so it must not depend on that folder's contents. Sessions started before the update can't pass either (the gate has no record of their start). A rotating orchestrator could end without the workspace's end step, and its window stayed open after `DONE`. ([#65](https://github.com/mnemcik/claude-marketplace/issues/65))
- **Added:** the hook `done-gate.sh` (`SessionStart` records the session's start and folder; `Stop` with a final `DONE <name>` line, and `PreToolUse` on a `SendMessage` whose first line is one, check the end step, and for an orchestrator the `Orchestrator hand-over` comment on the tracker since the start and that no background task, scheduled job or keep-awake it started still runs). Failing items block the stop once and deny the message, with the list; a passed check writes `done` into the session's pane watch, a refused one starts the watch's 15-minute clock.
- **Added:** `bin/pr-pane-close` (create, start, watch, wait, ack, list, supersede, discard, prune): per-pane watches keyed on the tmux pane and the Claude Code process in it; the watcher runs under the tmux server, closes the pane after a gated `DONE`, and otherwise writes a notice (15 minutes after a refused `DONE`, the pane or process gone, 24 hours without a `DONE`); `wait` exits 0 only once the watcher has closed the pane; text a session can write is printed cleaned and quoted as data.
- **Added:** the hook `pane-notices.sh` (`PostToolBatch`): tells an orchestrator of the same profile once about an author pane its watch didn't close.
- **Changed in `pr-session`:** starts a watch for each author it starts in tmux, and for a successor orchestrator on the caller's pane (its first message gets a `predecessor-watch: <id>` line); none in manual mode; the watch is discarded when the start fails.
- **Changed in `pr-orchestrator`:** a successor waits with `pr-pane-close wait` on its predecessor's watch before starting anything, goes to the owner on any other exit and acks the watch after the owner's decision, whatever it is (a predecessor whose rotation the owner calls off acks its own); the rotation runs the end step and stops timers before `DONE`, and the gate's items are listed; author windows are no longer closed by hand; at cold start and after a compaction, open orchestrator watches go to the owner, and nothing re-arms on its own.
- **Changed in `pr-session`:** a profile may hold `end_check` (a string without control characters), passed to the run like the other settings; without it the run gets an empty one.
- **Changed in `pr-author`:** the end names the gate and the `end_check` setting; in the last message the `DONE` line stays the last line; after `DONE` the session acts on nothing.
- **README:** "Ending a session", a `pr-pane-close` section, the hooks paragraph, the test commands.

### 0.16.0 — 2026-12-18 — "head ready" is posted only when every thread and review is answered

- **Added:** `bin/pr-head-ready` (`check` and `post`). `post` is how an author posts its *"head `<sha>` ready"* line: it refuses (exit 2) while a review thread isn't resolved and has no comment after its first one from an account that isn't a bot, or while a submitted review with text (any state and reviewer, review bots included) is neither acked by an earlier line nor named with `--ack <review id>`. It posts the line for the PR's current head with a last line `<!-- pr-head-ready acked: <ids> -->`; only that marker, on a "head ready" comment by the authenticated account, acks a review. `--head <sha>` refuses when the PR's head isn't the pushed commit; thread data in an unexpected shape fails (exit 1) rather than counting as an answer. An author once posted the line while CodeRabbit's review had no answer, and the maintainer side spent a round on a head that wasn't ready. ([#92](https://github.com/mnemcik/claude-marketplace/issues/92))
- **Changed in `pr-author`:** "Hand each head back" posts the line only with `pr-head-ready post`, never with `gh pr comment`, and never writes the marker by hand; the update-from-default-branch and continuing-author lines name the command.
- **Changed in `pr-intake`:** step 2 runs `pr-head-ready check --line <comment id>` once before a round on a "head ready" line by its own account, counting only what came up to that line (later CodeRabbit findings stay under the existing rules); on exit 2 it replies `not ready:` with what is open and starts no round, and on a line the check refuses (one that doesn't start with ``head `<sha>` ready``) it replies `not ready: post the line with pr-head-ready post` and starts no round.
- **README:** the roles paragraph and a `pr-head-ready` section; the test command.

### 0.15.0 — 2026-12-11 — a role session reading the plugin's own files doesn't stop at a permission dialog

- **Added:** the `PreToolUse` hook `cache-read-guard.sh` (Bash, `if: "Bash(sed *)"`). It denies a `sed` subcommand one of whose file arguments names a path with `/plugins/cache/<marketplace>/pr-workflow/` (also after `cd … &&`, a `VAR=` prefix or the wrappers `command`, `builtin`, `exec`, `env`, `nice`, `nohup`, `noglob`, `stdbuf`, `timeout`, quoted or not, with `~/` and `$HOME/` expanded, relative to the call's working directory; an output redirection target, `&>` included, counts), every time, with a reason that names the Read tool and the path. Claude Code checks `sed` as a possible write; through a config folder linked into a `.claude` folder that is a "sensitive file" dialog no allow rule or working directory clears, and a role session once waited at one for about nine hours. Quoted words of other commands (`gh … --body`), heredoc bodies, shell comments, the `sed` script and `-e` values, a BSD in-place suffix (`-i ''`), fd numbers (`2>`), input redirection, and `cat`/`ls`/`diff`/`bin/` commands pass. It never allows anything and fails open (commands over 128 KiB pass unchecked). ([#73](https://github.com/mnemcik/claude-marketplace/issues/73))
- **Changed in the three role skills:** cross-references to another role skill's section or the README give the file's path (`${CLAUDE_SKILL_DIR}/../<skill>/SKILL.md`, `${CLAUDE_SKILL_DIR}/../../README.md`), and a "Reading the plugin's files" sentence says to read them with the Read tool, never a shell command.
- **README:** "Separate domains" notes linked plugin caches; the hooks paragraph describes the new hook.

### 0.14.0 — 2026-12-11 — the intake and the orchestrator rotate on a context threshold, told by a hook (breaking)

- **Changed (breaking) in `pr-intake` and `pr-orchestrator`:** "Long sessions: compaction first" becomes "Rotating the session" (the orchestrator's section 10 follows it). The intake and the orchestrator drain from 50% and rotate by 70% of the context budget (200,000 and 280,000 tokens by default) instead of carrying on through compaction. From the drain level the intake starts no new review round and leaves anything that isn't one step to its successor (without `--handled`); from the rotation level it rotates right after the step in progress, even mid-wake; after a compaction it rotates at the next boundary; from the drain level an exit 4 isn't restarted. The orchestrator starts no new author from the drain level and rotates right after the step in progress from the rotation level. ([#81](https://github.com/mnemcik/claude-marketplace/issues/81))
- **Added:** the `PostToolBatch` hook `context-level.sh`. It reads the session's last main-thread API usage from the transcript and tells an intake or orchestrator session (`agent_type`, so sessions started with `--agent`) its level, as a statement, at 50% and every 5 points above, again after a drop. A role session that gets no reading is told so once, at its third batch in a row without one. Other sessions get nothing.
- **Added:** the `context_budget_tokens` option (a number, default 400,000): the size the levels are measured against; the hook takes a whole number from 100,000 to below 10^12, anything else as 400,000. **In `pr-session`:** a profile file may hold it (a whole number from 100,000 to below 10^12); a profiled run always gets it in its `pluginConfigs`, the profile's value or 400,000, never the user-scope value.
- **Added in `pr-intake`:** the `Intake hand-over` comment, one per open PR the intake holds unpublished state for, bound to the PR's head. A fresh session reads it only as things to check again, and only from the owner's account, then closes it with `nothing left`. Its items are carried over when a successor rotates in turn. **In `pr-orchestrator`:** the `Orchestrator hand-over` lists the signals not yet acted on, the armed idle notices, the questions shown but unanswered and the starts waiting on a trigger.
- **Changed:** Claude Code 2.1.334 or newer (was 2.1.281). Authors keep compaction first (0.12.0).

### 0.13.0 — 2026-12-09 — per-run profiles for separate domains

- **Added in `pr-session`:** `--profile NAME` runs a session on the profile `${XDG_CONFIG_HOME:-~/.config}/pr-workflow/profiles/NAME.json` (exactly the seven option values, one JSON object read once, named exactly as the folder lists it; refused if a link, not owned by you, writable by group or others, under a folder others can write (each such refusal names the `chmod` where you own the path), or invalid; an empty user settings file counts as no values; profile values with a control character, U+2028 or U+2029 are refused; a profiles path that exists but can't be listed, or that a folder above it or a dangling link on its path hides (a dangling `~/.config` included), refuses every start, and so does a user settings file hidden the same way (while a profile exists); a malformed `pr-workflow@` key in the user settings refuses; a profiled session runs `pr-session` from the plugin cache only and can't choose `--plugin-id`): its values go into the `--settings` JSON as `pluginConfigs` for the plugin (id from the cache path, or `--plugin-id`), the session gets `PR_WORKFLOW_PROFILE=NAME` (per process, never `tmux set-environment`) and a `profile: NAME` line, and `--window` and `--orchestrator` must start with `NAME-`. From a profiled session, another profile or none is refused. While any profile exists, every start refuses intake repos or a resolved tracker shared with another profile or any `pr-workflow@*` entry of the user settings, and the settings deny `Edit` on the profiles and state folders. ([#74](https://github.com/mnemcik/claude-marketplace/issues/74))
- **Fixed in `pr-session`:** each start writes its first message and launcher into a folder of its own (`<state>/prompts/<window>.XXXXXX/`), after every check, so a later or refused start with the same window name never changes an earlier one's files. ([#33](https://github.com/mnemcik/claude-marketplace/issues/33))
- **Added:** the `profile` option (set only by `pr-session --profile`; leave it empty), and a "Profile check" in the three role skills: once at session start, the last `profile:` line, `${user_config.profile}` and `PR_WORKFLOW_PROFILE` must agree, else the session stops.
- **Changed in `pr-orchestrator` and `pr-intake`:** with a profile, every `pr-session` call carries it and window names are qualified (`<p>-orchestrator`, `<p>-intake`, `<p>-<author>`); a first message whose `orchestrator:` line equals its `window:` line is a first start; `DONE` signals name the session's own window. Without a profile, names and behaviour are as in 0.12.0.
- **Docs:** README "Separate domains"; the profile files and `pr-session`'s state folder join the settings agents never change.

### 0.12.0 — 2026-12-06 — long sessions: compaction first, rotation as the fallback (breaking)

- **Changed (breaking) in `pr-intake` and `pr-orchestrator`:** "Rotating the session" becomes "Long sessions: compaction first". The intake and the orchestrator carry on through compaction and re-read their state from GitHub (the orchestrator also from tmux, re-arms its idle notices and its 30-minute check, and tells the intake, which sends its open advisory questions again) after one. The 50% drain, the 70% rotation and the "don't restart the watcher at 50%" rule are gone; a context percentage a session is still told is ignored. Rotation stays, with today's procedures, only when a session can't recover after a compaction or the coordinating side says to rotate. The intake posts the owner's words given only in its session after each exit-0 wake (before `--handled`) and after each exit-3 sweep, without stopping the watcher. The fallback rotation keeps today's procedure, including rotating with no watcher running once `gh` works again.
- **Added in `pr-author`:** "Long items: compaction, not rotation": no context thresholds for authors. At every boundary (each pushed implementation slice included) everything is pushed, every thread answered, and an `Author status` comment in a fixed form goes on the issue where GitHub doesn't already show the next step (none while the author's own question is open). There is a rule for after a compaction, and an early end for an author that can't recover. "Continuing an ended author's work": a continuing author (a `continue: yes` line, or the owner's own words in a session without an orchestrator) posts no claim, carries the branch and its PRs, reviews once at the head and posts "head ready" for commits nothing covered. A claim names its branch as ``branch `<name>` ``.
- **Added in `pr-session`:** `--continue` (needs `--role author` and `--branch`) writes `continue: yes` as the first message's last line.
- **Changed in `pr-session`:** `--branch` must be a name git accepts as a branch and never option-like (not `HEAD`; no leading `-` or `/`; no `..`, `//`, trailing `/` or `.`; no component starting with `.` or ending `.lock`); a flag's value can't start with `--` (`--branch --continue` is refused instead of dropping `--continue`).
- **Added in `pr-orchestrator`:** the fallback continuation (section 8): how the next author for an author that ended early finds and checks the branch (the default or a protected branch, or an open PR's head not opened by the owner's account or not linking the item, goes to the owner), and starts with `--continue`; the "item started" comment of a continuation names its branch; section 9 notices an author that can't recover.
- **Added in the hooks:** after a compaction (not `/clear`), the `SessionStart` hook adds one factual line to the session's context saying that it was compacted and that the role skills have a rule for that.
- **Changed:** the README (long sessions, `--continue`, the hook line).

### 0.11.0 — 2026-12-06 — `pr-owner-post` shows what it checks (breaking)

- **Changed (breaking) in `pr-owner-post`:** for a question in a comment, review or review comment, `show` takes the show time first and prints every non-bot comment, review and review comment created on the item between the question and the show (`later:`, with the inline comments of such a review whatever their own time) and every comment, review or review comment the question links to on the same item (`linked:`; a link not on the item is reported, links to other items aren't followed). Those texts are printed as data: each line prefixed `| `, CRLF and a lone CR as LF, control, line-separator and bidi characters (U+061C included) and a listed set of invisible format characters (U+200B, U+200E–200F, U+2060–2069, the BOM, the soft hyphen, U+180E, U+FFF9–FFFB, tag characters) as U+FFFD, so no comment can print a line that passes for the token. The token gains their ids (`…@TIME~c1,r2,rc3`); a token without the list, from an older `show`, is refused (exit 1) (#59).
- **Changed in `pr-owner-post post`:** newer means created at or after the show, not after the question, so a comment that was printed at the show no longer blocks the answer. It refuses a comment from before the show that the token doesn't list, a listed one that is gone, and an edit of one at or after the show. A hash in the answer may come from a comment the question links to, not from a later one. W4 (the shown review comment's own review counts unless it is an empty `COMMENTED` review), siblings, bot filtering, `--ack` and the closing lines are unchanged; a shown body works as before apart from the token's empty list (#59).
- **Changed:** the README's `pr-owner-post` section; `pr-orchestrator` shows the owner `show`'s whole output; the advisory by-hand route in `pr-orchestrator` and `pr-intake` also shows the comments after the question and those it links to on the same advisory, and accepts a hash from a linked comment (#59).

### 0.10.0 — 2026-12-04 — standing triage

- **Added:** the `standing_triage` setting (boolean, default `false`) beside `standing_merge`. When it is `true`, the intake applies its own type/priority/size proposal to a new issue without asking: it posts a comment starting `Triage applied (intake, standing triage):` with the table, the why and both ways to change it, adds a `triage-applied` label (created if missing), sets the fields, and removes `needs-triage` last. A run cut off midway resumes from its comment, before the exceptions are checked. With `false`, the triage of a new issue is unchanged; issues already carrying `triage-applied` stay listed and can still be overridden (#48).
- **Added in `pr-intake`:** four exceptions still go to the owner with the setting on: priority High, a security-related issue, a field the intake can't settle (with the alternative), and an issue opened by, or with a comment from, an account other than the owner's that isn't a bot (all comments read, paginated). Size alone is no exception. The question names the exception (#48).
- **Added in `pr-intake` and `pr-orchestrator`:** the listing session (the orchestrator under an orchestrator, otherwise the intake) lists the open `triage-applied` issues with their current values in every status block, and removes the label from the issues its last block listed when the owner's next message arrives (nothing if it can't tell which). The override: the owner edits the fields directly, or a session posts his values with `pr-owner-post` as a post for the owner answering the issue itself, first line `Triage override:`, and only then puts `needs-triage` back; the intake checks for it first, applies the newest one posted since `needs-triage` last came off, and removes both labels. A post with a value it can't read is not applied: the owner is asked once (exception (c)); a field the post doesn't name keeps its value. The intake never sets triage fields on an issue without `needs-triage` (#48).
- **Changed:** `pr-intake` "Settings", `pr-author` part 2 and the README settings table name `standing_triage` as a user's setting; flow row 1's hand-over signal mentions the triage comment; `test-skill-text.sh` checks the setting, its `${user_config.standing_triage}` use and the settings lines (#48).

### 0.9.0 — 2026-12-03 — the author's folders are working directories from the start (breaking)

- **Changed (breaking) in `pr-session`:** `--checkout DIR` must be an absolute path to an existing folder (a relative or missing one is refused, exit 1), and it becomes a working directory of the session, so an author's first read in its checkout no longer stops at the "Read outside the working directories" dialog when the user's settings block such reads (#49).
- **Added `pr-session --add-dir DIR`** (repeatable, same checks) for other folders the author works in, such as a per-session folder the workspace's preamble gives it. Each folder is resolved once (links and `..`), and a folder that is `/`, the home folder, an ancestor of it or an ancestor of `--dir` is refused as too wide; a path that isn't valid UTF-8 is refused. The resolved folders, the checkout first, go into `permissions.additionalDirectories` of the settings JSON `pr-session` passes: file access only, so no skills, commands or agents load from a PR branch, and no one-time trust per repo is needed. With no folder the settings are unchanged (#49).
- **Changed:** `pr-session` also exits 5 when the new window shows an added-folder trust prompt ("Adding a new directory"), with its own line; the start-prompt line gains a tail. Both lines still start `TRUST PROMPT in window NAME (ID)` (#49).
- **Changed in `pr-orchestrator` §8:** every folder the author will work in exists before the start and is passed as an absolute path (`--checkout`, `--add-dir`); exit 5 covers both prompts. The README's `pr-session` section gains the new option and a "Trust" paragraph (#49).

### 0.8.0 — 2026-12-01 — `pr-intake` requires the security lens

- **Changed in `pr-intake` step 2:** a PR whose diff touches a path the repo's docs list for extra scrutiny, code (`*.go`, `*.sh`, `*.py`, `*.js`), a dependency manifest or lockfile, or an action pin gets `independent-review`'s security lens in every round; a delta round includes it when the delta touches such a path or an earlier lens finding is open. The README fallback list is read from the default branch, never the PR's head. Docs-only PRs, registry entry-only changes, skill files and agent instructions don't trigger it. A round is clean only when the lens is; a lens whose behaviour wasn't confirmed by running (no container, or missing dependencies) leaves it not clean and goes to the owner (`needs-owner`, naming only a fixed reason). Lens findings block like correctness findings and are posted by class and fix only. A finding on code already on the default branch that the PR doesn't make worse doesn't block and goes on no public PR: the intake drafts a private repository security advisory and asks the owner in an advisory comment, and reads draft advisories on every wake (#30).
- **Changed:** step 2, with the lens where triggered, applies to bot PRs and release PRs: their readiness needs it besides the bot-PR check, their gate status is set once it is clean too, and a finding on a bot PR means no merge and `needs-owner`. Readiness and flow rows 9 and 12 say so. Step 3 (CodeRabbit) is unchanged (#30).
- **Changed in `pr-orchestrator`:** the answer to an intake question asked in a draft security advisory's comment is posted as an advisory comment with `gh api`, in the post-for-the-owner form after freshness checks done by hand (the question or the advisory's description edited, a newer comment, a body that names a commit the question doesn't or already has an `Answers:` or "Posted for the owner" line), since `pr-owner-post` handles issues and PRs only; never on an issue or PR. The intake re-sends `QUESTION` for open advisory questions at the start of each session and after an orchestrator rotation, since an advisory carries no label for the orchestrator's sweep (#30).
- **Changed:** requires `independent-review` 0.4.0 or newer (the dependency now carries the range); the README names the lens.

### 0.7.0 — 2026-11-30 — orchestrator role; owner decisions reach the intake only as GitHub posts

- **Added `pr-orchestrator`:** the session that coordinates a batch of issues. It plans the order (a dependency graph with a source per edge, waves, file overlap, an independent review of the plan), keeps the batch's state on a tracker issue (`PR flow batch: …`; the owner's queue and standing go; ticked at each item's stop point on GitHub), starts the intake when none runs and one author session per item, watches them (signals, idle notices, stalls, `needs-owner` activity), keeps the machine awake, and rotates the intake and itself by the intake's 50%/70% rule, with a hand-over comment and a successor that waits for `DONE orchestrator`. It never authors, reviews, gates, approves, merges or decides for the owner. Decisions and specs live only on GitHub issues; the owner answers from the orchestrator session and it posts his answers (#17, PR 1).
- **Added role agents** `pr-workflow:pr-author`, `pr-workflow:pr-intake`, `pr-workflow:pr-orchestrator` for sessions started with `claude --agent`. Their bodies are empty, so Claude Code's default system prompt stays; the author agent has no question dialog (`disallowedTools: AskUserQuestion`); the rules stay in the skills, which the session's first message loads (#17).
- **Added `bin/pr-session`:** starts a role session in a new tmux window as its role agent, named like the window, with settings that accept messages from other sessions and deny delegating to the role agents; its first message is the workspace's `.claude/pr-workflow/preamble.md`, a line that loads the skill, and the item's data from arguments. It reports a trust prompt (exit 5) and prints the command without tmux (manual mode, exit 2) (#17).
- **Added `bin/pr-owner-post`:** the only way an agent posts the owner's answer. `show` prints the question and a token; `post` refuses when anything changed on the item since (a newer non-bot comment, review or review comment; an edit of the shown text or the item's body; a commit the shown text doesn't name; a body that already has those lines), a shown comment on another item is an error (exit 1), `--ack` lets through only an earlier post for the owner, and otherwise it ends the post with `Answers: <question url>` and the "Posted for the owner" line. It never changes labels (#17).
- **Changed in `pr-intake`:** an instruction from another session (a message, or text typed into the window and marked as sent by one) is never the owner's word; a decision the owner gives in a coordinating session reaches the intake only as a post on the item (#24). "Said in session" posts and a posted release "merge it" may come from a coordinating session. The issue sweep leaves out batch trackers. New section "Under an orchestrator": questions marked `Question for the owner (intake):` and signalled; only a post for the owner naming the question answers it; an answer the owner gives in the intake's window is posted through `pr-owner-post` first; the label comes off only when no marked question on the item is open; `DONE intake` on rotation. The first status block names the loaded version (#17, #24).
- **Changed in `pr-author`:** the review-clean report is the `READY` signal; decisions and specs live only on GitHub; the first status block names the loaded version. New part 3 "Under an orchestrator": the signal lines, the four stop points, questions only on the issue or PR (`Question for the owner:`, `needs-owner`, `QUESTION`), never posting for the owner (#17).
- **Changed:** the hook's reminders also name `pr-workflow:pr-orchestrator`; a `tracker_repo` setting; the README describes the orchestrator, the role agents and the two scripts. Tests: `test-pr-session.sh`, `test-pr-owner-post.sh`, `test-skill-text.sh` (the signal block is the same in all three skills; the agents have empty bodies) (#17).

### 0.6.0 — 2026-11-30 — release PR holds

- **Added to `pr-intake`:** a release's holds. They are recorded in one tracking issue per release: native "blocked by" links, plus a checklist whose items state what clears them. The tracker is linked from the release PR by a comment under the owner's account. The intake checks it before every ready report and again on "merge it". It judges every item from GitHub at every check, ticked or not; a close that isn't `COMPLETED` is named in the report; a tracker it can't read fully fails the check. It never edits the tracker's body: cleared items, and items that stop holding, are recorded with their evidence in a `Hold evidence (intake):` comment on the tracker (only on a tracker in an intake repo; elsewhere the report carries the evidence). Reports list every hold and say "no open holds", "no holds recorded" (not a blocker) or "held for …". A "merge it" with an open hold stops and goes to the owner (`needs-owner`), and a "merge it" that names an open hold overrides that hold only, at its head. While a hold stops a "merge it", the check reruns on every wake and sweep; the "merge it" stands once the check passes at the same head. A "merge it" posted for the owner quotes them verbatim with the head. On GitHub, a release "merge it" is a comment whose first line is `merge it` alone, with one `override: <hold>` line per overridden hold (a hold outside the release PR's repo named as `owner/repo#N` or its URL) and nothing else, and counts only at the head named in the intake's latest hold report on the PR; any other wording is no go (agents never post one except as the posted form, a block quote of the owner's words); a go given in the session counts at the head last reported there. A tracker in any repo is read; one that can't be read in full (an error, a second page, a `null` node, a `totalCount` mismatch) fails the check unless the owner overrides it in an `override:` line (#19).
- **Changed:** the readiness rule, flow row 15 and the release-PR bullet point to the hold check; the rotation and compaction rules point to how a posted "merge it" is quoted; "What counts as the owner's word" points to the release "merge it" form; the README's roles paragraph names the tracker; Watching's exit-3 step names the rerun (#19).

### 0.5.0 — 2026-11-29 — CodeRabbit never waited on; doc-sync edits; the author starts its own review; rotating the intake

- **Changed in `pr-author`:** the author session starts its own independent review, also when an orchestrator coordinates it (the reviewer is a fresh agent, so the code's writer never reviews its own work); a session an orchestrator started reports "PR open, review clean at `<sha>`" in its own output (#18).
- **Added to `pr-author` and `pr-intake`:** keeping other docs in sync with the agreed change is within the agreement. The author makes those edits and lists them in the PR description without asking the owner; the intake treats them as no deviation and its correctness review checks each only restates the agreed behaviour (steps 1, 2 and 4) (#21).
- **Added to `pr-intake`:** a CodeRabbit review is never waited on, whether it is rate-limited or keeps bringing new findings. Once the maintainer's review is clean, the gate is set, CI is green and the head is marked ready (for a bot PR, the bot-PR check passed), the intake judges every deferred or rejected CodeRabbit finding (threads and review bodies) and checks every "fixed" one at the head, answers late threads into the author's follow-up issue for the PR (or one the intake opens for it), resolves the answered threads, dismisses CodeRabbit's CHANGES_REQUESTED reviews with a reason linking the rule, approves and merges as `standing_merge` allows. A finding it judges a blocker or should-fix goes back to the author, or to the owner on a bot PR or after the merge. A refused dismissal or a missing approval goes to the owner. Step 3 points to it (#20).
- **Added to `pr-intake` "Watching":** rotating the intake session by context size, read from its status bar by the coordinating side: below 50% no rotation (a stopped watcher is restarted); at 50% drain (no new PR work, finish the step in progress, post the owner's in-session words) and rotate at the next wake boundary before `--handled`; at 70% rotate at the next wake boundary even mid-drain. The next session rebuilds from GitHub. After a compaction, only owner's words the summary quotes verbatim are posted; the rest is asked again (#5).
- **Changed:** the README's "Settings" section says what the intake's thread resolution and review dismissal need from your permission settings.

### 0.4.0 — 2026-11-29 — the intake sets the gate on bot PRs

- **Added to `pr-intake`:** the bot-PR rule. On each new head of a bot PR the intake sets the gate status itself after the bot-PR check: every non-merge commit is the PR's own bot's (author the PR's opener, committer that bot or `web-flow`, verified signature), and every merge commit is a clean two-parent merge of the default branch (`git show --remerge-diff` empty). A failed check, or any command in it that errors, goes to the owner with `needs-owner`; a gate status a workflow posted doesn't count. Release PRs get the same check on the owner's "merge it". The flow table, the impact analysis, the gate step and the readiness rule say where bot PRs differ. For repos that stop setting the gate for bots in a workflow (mnemcik/consigliere#255).
- **Changed:** the README's `gate_status` row.

### 0.3.0 — 2026-11-26 — one flow, one actor per step

- **Changed (breaking):** the author never requests CodeRabbit reviews, posts `@coderabbitai approve`, asks for an approval, sets the gate status or merges; the approval moves to `pr-intake`, after the intake's own clean review and green required CI (closes #15). The author's independent review is no longer recorded in the PR description, and "mark ready on the user's request" is gone: PRs are never drafts and open only when the work is done.
- **Added to `pr-author`:** start from an agreed issue; what counts as an agreement or spec amendment; spec gaps go to the owner; who starts the independent review; everything said on the PR, with outcome replies (closes #7); the *"head `<sha>` ready"* hand-back after each fix round; a status block.
- **Added to `pr-intake`:** the 15-step flow with one actor per step; issue triage (closes #1); the impact analysis checks the PR against its issue's agreement and asks the owner only on a deviation, no agreement or a release; what counts as the owner's word; CodeRabbit review allocation; the `needs-owner` label; the approval; release PRs (the owner says "merge it", the intake approves and merges); holding merges during a PR's final cycle; an issue sweep on every wake, including an hourly idle exit (`PR_WATCH_MAX_POLLS`, exit 3, now documented for this use; `pr-watch` watches PRs only); a status block. The approval waits for the gate status and required CI (part of the merge step).

### 0.2.1 — 2026-11-21 — public-release clean-up

- **Changed:** neutral SSH alias in the hook test; CodeRabbit review-trigger note no longer states an unsourced threshold.

### 0.2.0 — 2026-11-17 — pr-watch

- **Added:** `bin/pr-watch`, the intake session's watcher. It compares the open PRs of the intake repos against the last *handled* snapshot (kept in the plugin's data folder), so a change between a wake and the restart, or while no session runs, is never lost; `--handled` saves the snapshot that was reported. Each PR's `updatedAt` is part of the snapshot, so edited comments wake it. Zero open PRs is a valid state; a failed API call is a skipped poll, and five in a row exit 4. Replaces the workspace script it grew from.
- **Added:** a "Watching" section in `pr-intake`.

### 0.1.0 — 2026-11-17 — first release

- **Added:** `pr-author` and `pr-intake` skills (habits, author grants, intake rules), the `pr-guard` PreToolUse reminder hook and the `session-reset` SessionStart hook, five `userConfig` options, offline hook tests.

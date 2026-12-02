---
title: "Spec — the security lens of the maintainer's review (#30, #31, consigliere#329, cg-extensions#81)"
created: 2026-12-01
issues:
  - "https://github.com/mnemcik/claude-marketplace/issues/30"
  - "https://github.com/mnemcik/claude-marketplace/issues/31"
  - "https://github.com/mnemcik/consigliere/issues/329"
  - "https://github.com/mnemcik/cg-extensions/issues/81"
base: "claude-marketplace main @ bcca247 (pr-workflow 0.7.0, independent-review 0.3.1); consigliere main @ d960fce; cg-extensions main @ 13e165b; cg-extensions-registry main @ 3e98d40"
version: "independent-review 0.4.0, pr-workflow 0.8.0"
---

# Spec — the security lens of the maintainer's review

The maintainer's correctness review (`pr-intake` step 2) gets a **required security lens** for PRs that change what
runs with privileges or on users' machines. The lens is a **separate security reviewer** that `independent-review`
runs next to the correctness reviewer when the caller asks for it. Each repo's docs say which paths get it and what it
checks.

## Contract

Every rule here comes from these comments on #30. The owner's decisions are on the analysis as proposed, and the trial
rerun settled the mechanism:

- The analysis summary and decisions 1–12:
  https://github.com/mnemcik/claude-marketplace/issues/30#issuecomment-7280221362.
- The owner's decisions, "1–12: as proposed" (decision 9 is the owner's amendment: build on `main` as it is when
  implementation starts): https://github.com/mnemcik/claude-marketplace/issues/30#issuecomment-7280261730.
- The trial rerun decision (revise the probes, `container` mode for the lens, rerun on three targets, prefer the
  separate reviewer on a tie): https://github.com/mnemcik/claude-marketplace/issues/30#issuecomment-7293613994.
- The rerun result (**the mechanism is a separate security reviewer**, decision 2's fallback as escalated by
  decision 11, with the revised probe block and the reviewer side effects listed for #31):
  https://github.com/mnemcik/claude-marketplace/issues/30#issuecomment-7293983874.

| Decision | What it fixes here |
|---|---|
| 1 Trigger | Paths the repo lists for extra scrutiny, code (`.go`, `.sh`, `.py`, `.js`), dependency manifests and lockfiles (`go.mod`, `go.sum`, action pins). Not docs-only PRs, not registry entry-only changes. A delta round runs the lens only when the delta touches a triggered path |
| 2 (escalated by 11) Mechanism | A separate security reviewer; `/security-review` not adopted; CodeRabbit stays optional |
| 3 Checks | Seven path classes: workflows, install and update paths, hooks and settings, release config, code, manifests and schema, dependencies. Extended only when an incident shows a missing class |
| 4 Blocking | Like any correctness finding. Public comments name the class and the fix, never a reproduction. On a bot PR: no merge, and `needs-owner` naming the finding |
| 5 Cost | Roughly twice the review's agent cost on triggered PRs (the rerun measured 42k–58k tokens a security run) |
| 6 Skill files and agent instructions | Not in the trigger |
| 7 Where the rule lives | The generic rule in `pr-intake` step 2; the reviewer and its probes in `independent-review`; the path lists and the kind of check in each repo's docs (consigliere CONTRIBUTING, cg-extensions README, the registry and marketplace READMEs); the maintainer side's path-matching tooling mirrors the lists |
| 9 Base | `main` as it is when implementation starts, line references re-checked then |
| 10 Bot and release PRs | Step 2, and with it the lens, applies to bot PRs; the "Other bot PRs" bullet says so |
| 12 Shipped code | A finding on code already on the default branch doesn't block the PR unless the PR makes it worse; it goes to the owner and a maintainer-drafted private security advisory, not a public PR comment |

## Base and line references

Checked on claude-marketplace `main` @ `bcca247`. The analysis cited 0.4.0 and 0.5.0; 0.6.0 and 0.7.0 have changed and
moved these lines since. The implementation re-checks them on `main` as it is then (decision 9).

| What | File | Line @ `bcca247` |
|---|---|---|
| Flow table, row 9 (correctness review) | `plugins/pr-workflow/skills/pr-intake/SKILL.md` | 30 |
| Step 2, the correctness review | same | 53 |
| Step 3, CodeRabbit ("security-relevant changes") | same | 54 |
| *Ready*: "the maintainer's correctness review is clean at that head" | same | 69 |
| CodeRabbit never waited on; bot-PR finding → no merge, `needs-owner` | same | 72–73 |
| Release PRs | same | 83 |
| Other bot PRs (readiness without step 2) | same | 99 |
| Arguments line; `--tests` modes | `plugins/independent-review/skills/independent-review/SKILL.md` | 20, 32–49 |
| Size check (`--split-lenses`, "security") | same | 67 |
| Step 2, Code: checkout, tests, reviewers, removal | same | 83–92 |
| Coverage block | same | 132–140 |
| Delta rounds; clean | same | 149–158 |
| Caller contract | same | 172–189 |
| Probes; portability probe | `…/templates/code.md` | 16–22, 39 |
| Reviewer rules: "work only inside the checkout"; tests per mode | `plugins/independent-review/agents/code-reviewer.md` | 11, 23 |
| Container name, temp dirs, cleanup trap | `…/scripts/container-test.sh` | 45–52 |
| Requires `independent-review@mnemcik` | `plugins/pr-workflow/README.md` | 77 |
| Safety bullet | consigliere `CONTRIBUTING.md` @ `d960fce` | 182 |
| What runs on users' machines; Safety | cg-extensions `README.md` @ `13e165b` | 110, 113 |
| How a PR gets to merge; Trust model | cg-extensions-registry `README.md` @ `3e98d40` | 43–60, 63–67 |

## Changes

### C1 — `independent-review` 0.4.0: the security reviewer (#31)

1. **How a caller asks for it.** A new argument, `--security` (code targets only), and in caller mode the input
   `security lens: yes`. With it, Step 2 starts **two** reviewers in parallel: the correctness reviewer with today's
   brief, unchanged, and a security reviewer. Both are the same agent type, `independent-review:code-reviewer` (the
   type the trial ran), each in its own detached checkout of the same pinned SHAs.
   - **Run ids.** `<runid>` becomes a fixed-width timestamp plus four random hex digits with no `-` inside
     (`date +%Y%m%d%H%M%S` followed by 4 hex digits). It is unique across the host, not only in one session:
     container names are host-wide, and parallel sessions run reviews. The correctness reviewer uses `<runid>`, as
     today; the security reviewer uses `<runid>-sec`.
   - **Paths.** Each reviewer's checkout (`co-<sha7>-<runid>` and `co-<sha7>-<runid>-sec`) uses its id.
   - **Scratch areas.** Each run that starts a container has a scratch area,
     `<scratchpad>/independent-review/run-<runid>/` or `run-<runid>-sec/`. The skill creates it (`mkdir -p`) before
     the first container run sets `TMPDIR` to it. A reviewer whose run starts no container (the correctness
     reviewer in `host` or `ci` mode) has none.
   - **Without `--security`**, the briefs, reviewers and output are as in 0.3.1. Only the container naming and cleanup
     of item 5 and the checkout check of item 4 apply, to every `container`-mode run.

   The size check (`SKILL.md:67`) says that for a high-stakes **code** target the security split is
   `--security`; `--split-lenses` stays as it is for file targets. The plugin holds no path list. The caller decides
   when the lens is needed.
2. **The security brief**, a new template `templates/security.md`. It has the same header as `code.md` (repo,
   checkout, pinned version, base, description as testimony, claims, tests line, delta block, word cap), and its
   brief is limited to security. Its probes are:
   - the **rerun's probe block, word for word** (the four bullets in the rerun result: workflow trust, filesystem
     handling, untrusted input, confirming behaviour by running it). Callers don't edit it;
   - **the path-class checks of decision 3**, as one list (workflows; install and update paths; hooks and settings;
     release config; code; manifests and schema; dependencies), under the same rule: "for each class, check every
     changed line it applies to" (Q1);
   - `{{CALLER_PATHS}}`: optional. These are the paths the caller's repo lists for extra scrutiny that the diff
     touches, with the kind of check the repo's docs give them. The reviewer reads them as context, not as a limit.

   Its output follows the agent's format. A finding names the class and the fix, never an exploit.
3. **`container` mode for the security reviewer, always.** It runs in `container` mode whatever `--tests` says for the
   correctness reviewer.
   - In `container` mode the skill's own test run is shared by both reviewers.
   - In `host` and `ci` modes the skill also runs a container baseline for the security reviewer: image and prepare
     command as `container` mode would pick them, budget shared with the 10-minute test budget. That reviewer may
     confirm behaviour only through the container command.
   - The security reviewer's command line is fixed by the skill. Its prepare command is `true` (the baseline fetched
     the dependencies), and it keeps `CT_CACHE_KEY=<owner/repo>`, the key of the baseline that filled the cache.
     The volume name hashes the image and the key (`container-test.sh:72`), so another key would give an empty cache
     and offline tests that can't build. A reviewer that re-runs the command therefore never gets network, and it
     sees the cache only read-only (`container-test.sh:110`). The reviewer may change only the test command;
     `code-reviewer.md` says so for the prepare command too. The baseline in `host` and `ci` modes uses the same key.
   - If the container runtime is missing or the run doesn't start, the security reviewer still
   runs, read-only. Its tests line says "tests not run: <why>", and the coverage block says "security lens: behaviour
   not confirmed by running" (what a caller does with that: Q2).
4. **Reviewer files stay out of the host.** The security reviewer writes its probe files **only inside the
   container**: it creates them in the test command it passes to the container command (`printf` to a file under
   `/tmp` in the container; not a heredoc, which the host shell may spill to a temp file), and runs them there. It never writes a file on the host: no Write or Edit
   call, and no file in a scratch or temp directory or in the checkout. `code-reviewer.md`'s read-only rule says this
   for every reviewer in `container` mode, and the security brief repeats it.
   - So no directory on the host is needed. The checkout under review, which is untrusted content, never holds a path
     the reviewer writes to, and the container and everything in it go when the container is removed.
   - After the run, the skill compares the checkout with its pinned tree (`git -C <checkout> status --porcelain
     --ignored`, so the tree's own ignore rules can't hide a file). It records any difference in the coverage block as
     "reviewer wrote in its checkout: <paths>". The checkout is then removed as today.
   - *Why a rule and a check, not a hook:* plugin subagents don't support the `hooks` or `permissionMode` frontmatter
     fields, and Claude Code documents no setting that confines a subagent's writes to one directory
     (https://code.claude.com/docs/en/sub-agents.md, read 2026-12-01). Writes outside the checkout can't be detected
     in general, so the rule carries them.
5. **Containers are cleaned up.** `container-test.sh` gains `CT_NAME_PREFIX`, which defaults to `ir-ct`, so the
   container name becomes `<prefix>-$$-$RANDOM`.
   - This applies to every `container`-mode run, with or without `--security`. Every container the skill starts for
     a review, and every `{{CONTAINER_COMMAND}}` it gives a reviewer, sets a prefix:
     - `CT_NAME_PREFIX=ir-ct-<runid>` for the skill's own test run in `container` mode (shared by both reviewers)
       and for the correctness reviewer's command;
     - `ir-ct-<runid>-sec` for the security reviewer's baseline (item 3) and its command.
   - They also set `TMPDIR` to the matching scratch area (item 1), so the script's snapshot copy and empty home
     directory land where the skill removes them.
   - Once the reviewers have finished, failed or stalled, Step 2's removal step (`SKILL.md:92`) also removes every
     container whose name starts with `ir-ct-<runid>-`, then the scratch areas. The prefix includes the trailing `-`,
     which the script's `-$$-$RANDOM` suffix follows, so it matches both reviewers' containers and no other run's.
   - **Leftovers from an interrupted run.** Step 2.1 (`SKILL.md:84`) clears this session's leftover `co-*` checkouts
     today. It also clears this session's `run-*` scratch areas that no live run is using: for each one, it removes
     the containers under `ir-ct-<that runid>-` first, then the area.
     It lists names with
     `<runtime> ps -a --format '{{.Names}}'`, matches the prefix in the shell (the two runtimes' name filters differ),
     and runs `<runtime> rm -f` on each. It reports any container it had to remove in the coverage block.
   - *Why the script's own trap isn't enough:* a command a reviewer starts can outlive the reviewer's run. A Bash
     command that reaches its timeout moves to the background rather than stopping, and a command a background
     subagent started keeps running after its final response until it exits or is stopped
     (https://code.claude.com/docs/en/tools-reference.md, read 2026-12-01). In the rerun, one run left a container
     blocked on a FIFO.
6. **Rounds and records.**
   - A round with `--security` is clean only when **both** reviewers' findings are clean (after validation, Step 3).
   - A security reviewer that fails or stalls makes the round not clean. A missing review is never read as clean.
   - Delta rounds give each reviewer its own earlier findings to regression-check. In caller mode the caller says
     per round whether the lens runs (Q3).
   - The coverage block gets one line per reviewer: `Reviewers: code-reviewer (correctness); code-reviewer
     (security, container)`. It also gets the security line from item 3 and the cleanup lines from items 4 and 5
     where they apply.
   - The Caller contract (`SKILL.md:172–189`) lists the new input. The result returns the findings piles with each
     finding tagged `correctness` or `security`.
7. **README.** The Arguments line and "What it does" name `--security`. "Limits" says that one security run is a
   sample too: in the trial, each mechanism missed a known class in some runs.

### C2 — `pr-workflow` 0.8.0: `pr-intake` requires the lens (#30)

1. **Step 2 (`:53`)** adds a security paragraph:
   - **Trigger (decision 1).** The PR's diff against its base touches any of:
     - a path the repo's docs list for extra scrutiny (its `CONTRIBUTING.md`, or, where it has none, its README;
       the marketplace's list is the README section "What gets a security look", C2.6);
     - code (`*.go`, `*.sh`, `*.py`, `*.js`) anywhere;
     - a dependency manifest or lockfile (`go.mod`, `go.sum`), or an action pin.

     A docs-only PR doesn't trigger it, and nor does a registry change that only adds or edits entries in its
     `index.json`. Skill files and agent instructions are not in the trigger (decision 6).
   - **Every round.** A triggered PR is reviewed with `independent-review`'s security lens (`security lens: yes`) in
     every round. A delta round includes it when the delta touches a triggered path (and as Q3 says). A round is
     clean only when the lens is clean too. A lens that didn't run or didn't finish leaves the round not clean.
   - **How a finding blocks (decision 4).** A blocker or should-fix keeps the gate off, like any correctness
     finding: it goes to the author as a review comment, and the round repeats until clean. Public comments name the
     class and the fix only, never a reproduction or an exploit.
   - **Code already on the default branch (decision 12).** A finding about code the PR doesn't change, or doesn't
     make worse, doesn't block the PR and isn't posted on it. The intake drafts a private repository security
     advisory for it and asks the owner there (Q5). One the PR makes worse blocks, as above.
2. **Bot and release PRs (decision 10).**
   - The "Other bot PRs" bullet (`:99`) says that step 2 applies to them: ready needs the maintainer's correctness
     review clean at the head, with the lens where triggered, besides the bot-PR check. A Dependabot or Renovate bump
     of a manifest or an action pin triggers the lens.
   - The release-PR bullet (`:83`) says the same for a release PR. A release-please change to release config is a
     triggered path.
   - A blocker or should-fix on a bot PR, where nobody pushes a fix, means no merge, and `needs-owner` with a comment
     naming the finding by class and fix. This is the same handling as for CodeRabbit findings on bot PRs (`:73`).
3. **Readiness (`:69`)** reads "the maintainer's correctness review (with the security lens where step 2 requires it)
   is clean at that head". The flow table's row 9 (`:30`) gets "(with the security lens on triggered PRs)".
4. **Step 3 (`:54`) is unchanged.** CodeRabbit stays an optional extra for security-relevant changes (decision 2).
5. **README** (`plugins/pr-workflow/README.md`):
   - the intake's sentence (`:12`) mentions the lens;
   - "Requires" (`:77`) reads `independent-review@mnemcik` 0.4.0 or newer.
6. **The marketplace's own list (decision 7)** goes in the marketplace `README.md`, in a new section, "What gets a
   security look". The section lists:
   - `.claude-plugin/marketplace.json` and each `plugins/*/.claude-plugin/plugin.json`;
   - `plugins/*/hooks/` (hook scripts and `hooks.json`);
   - `plugins/*/bin/`;
   - every `scripts/` directory under `plugins/`;
   - code anywhere;
   - workflows and `dependabot.yml` under `.github/`, if added (the repo has no `.github/` today).

   Each gets the check of its class from decision 3, by role. Skill files and agent definitions are left out
   (decision 6, Q6).

### C3 — consigliere `CONTRIBUTING.md` (consigliere#329)

The Safety bullet (`:182`) says which paths get extra scrutiny and what the check covers. Each class is written by
role, not as a reproduction. The list:

- **Workflows and actions** (`.github/workflows/`, `.github/dependabot.yml`): the workflow checks of decision 3, with
  action pinning as Amendment 1 states it.
- **The install and update paths**: `install.sh`, and the Go code that downloads, installs or updates (`cg update`,
  extension install). They get the install-path checks.
- **Release config** (`.goreleaser.yml`, `release-please-config.json`, `.release-please-manifest.json`): the
  release-config checks.
- **Hooks and settings** (`templates/**/hooks/`, `templates/**/settings*.json`, the Go code that holds the hook logic
  (Amendment 1: the push-policy gate, the session hook handlers, and the code that writes hook registrations into
  workspace settings), and the Go code that installs git hooks, `internal/githooks/` and
  `internal/extension/githooks.go`): the hooks-and-settings checks.
- **Code**: all Go, shell, Python and JavaScript, `Makefile` and `scripts/` included. Code that writes into users'
  workspaces is named as an example. They get the code checks.
- **Dependencies** (`go.mod`, `go.sum`, action pins): the dependency checks, with action pinning as Amendment 1
  states it.

The required-check-name rule stays. The bot-PR paragraph ("Impact review", "Bot PRs") gets one sentence: a bot PR that
changes a dependency manifest, an action pin or release config also gets this security check before its gate status
is set. Doc-sync edits: none expected beyond these two places (re-checked at implementation).

### C4 — cg-extensions `README.md` (cg-extensions#81)

The impact review's **Safety** point (`:113`) and "What runs on users' machines" (`:110`) say what a security check
covers. As in C3, each path gets decision 3's checks for its class, named by class and stated by role, in full:

- **An extension's `bin/` code, and all code** (`*.sh`, `*.py`, `*.js`, `*.go`), and any file an extension's code
  loads or runs as configuration (Amendment 4): the code checks.
- **Hooks and git hooks** (`*/hooks/`, `*/git-hooks/`): the hooks-and-settings checks.
- **Manifests** (`cg-extension.json`): the manifests-and-schema checks.
- **The repository's workflows** (`.github/workflows/`): the workflow checks, with action pinning as Amendment 1
  states it.
- **Dependencies** (action pins today; any manifest or lockfile an extension adds): the dependency checks, with
  action pinning as Amendment 1 states it.
- **Release config:** none today. The section says that release config, when added, gets the release-config checks.

Its Dependabot/Renovate sentence gets the same bot-PR sentence as C3.

### C5 — cg-extensions-registry `README.md` (decision 7; covered by Q4)

In "How a PR gets to merge" (`:43–60`) the README says that:

- changes to `schema/` (what installs) and to workflows, if any are added, get a security check (the
  manifests-and-schema checks of decision 3);
- an `index.json` entry-only change doesn't get one: its review is the impact review, and the "Trust model" section
  stands, except as Amendment 3 says (an entry edit that moves to a different owner).

### C6 — versions and changelog

Per the marketplace `CLAUDE.md` checklist, three files per plugin go in the same commit:

- **independent-review 0.4.0** (minor: a capability added, old behaviour kept). Bump `plugin.json`, the
  `marketplace.json` entry and a `CHANGELOG.md` entry.
- **pr-workflow 0.8.0** (minor: a required lens for triggered PRs and step 2 stated for bot PRs; no behaviour
  removed). Bump the same three files.

The top-level `marketplace.json` `version` stays at 2.1.0, since the manifest's shape doesn't change. The consigliere,
cg-extensions and registry PRs are docs-only and bump nothing. consigliere's PR title is `docs:`, so release-please
cuts no release for it.

## Docs kept in sync (within the agreement)

- The marketplace `README.md` "Workflow" section (`:99–101`) says "commit directly to `main` — no pull requests
  required". That contradicts the repo's `CLAUDE.md` (changes land through PRs on a protected `main`) and the new
  section in C2.6. It is reworded to the PR flow.
- The `independent-review` `README.md`'s `--split-lenses` sentence under "Limits" now names `--security` for code
  targets.
- Any other line in the four repos that says a security look is optional for these paths is reworded to match. The
  implementation greps for "security" and "scrutiny" in each repo and lists what it found in the PR description.

## Questions for the owner (each with a proposed answer)

- **Q1. Does the security brief carry decision 3's class list as well as the rerun's probe block?** The rerun tested
  only the four-bullet block. Decision 3's install, release-config, manifest and dependency classes aren't in it.
  *Proposed:* yes. The block stays word for word, and decision 3's list follows it as path-class checks. The probe
  block is not reworded, since it is what met the floor.
- **Q2. What happens if the lens can't run in a container (no runtime, or the run doesn't start)?** *Proposed:*
  - The security reviewer still runs read-only, and the coverage block says the behaviour wasn't confirmed.
  - In `pr-intake`, that round is not clean. The intake sets `needs-owner` on the PR, naming "security lens without
    container" (no finding detail), and waits.
  - It never falls back to `host`.
- **Q3. Delta rounds: is "the delta touches a triggered path" the only reason to run the lens again?** *Proposed:*
  the lens also runs on a delta round while an earlier lens finding is open, to regression-check it, even if the fix
  is in a path that isn't triggered.
- **Q4. The registry README (decision 7 names it), with no issue of its own.** *Proposed:* it comes under
  cg-extensions#81, since registry issues are filed in cg-extensions. A registry PR says
  `Part of mnemcik/cg-extensions#81`, and the cg-extensions PR, merged last, says `Fixes #81`.
- **Q5. How a finding on shipped code reaches the owner without public text (decision 12).** *Proposed:*
  - The intake drafts a repository security advisory with
    `gh api --method POST repos/<owner>/<repo>/security-advisories` (it needs an administrator or security manager of
    the repo). It puts the question in an advisory comment (`…/security-advisories/<ghsa_id>/comments`) that starts
    `Question for the owner (intake):`, with the class, the fix and a proposed severity.
  - Under an orchestrator, it sends `QUESTION intake <question comment URL>`, the URL the comment API returns, so the
    answer can cite it. Outside one, its status block names the advisory.
  - An advisory carries no label, so the issue sweep (`pr-intake:48`) doesn't see it. On every wake the intake also
    lists the draft advisories in the intake repos (`gh api --paginate 'repos/<owner>/<repo>/security-advisories?state=draft'`)
    and reads the comments of those with an open question.
  - No label or comment on the public PR mentions it.
  - The owner decides publishing and the fix in the advisory.
  - **The answer:** an advisory comment counts as the owner's answer under the same rule as on an issue or PR
    (`pr-intake` "Under an orchestrator": an owner-account comment whose last two lines are `Answers: <question
    comment URL>` and `Posted for the owner; …`). The orchestrator posts it there by `gh api` in that form, since
    `pr-owner-post` handles issues and PRs only. Without an orchestrator, the owner answers in the advisory or in the
    intake's session. Teaching `pr-owner-post` advisory URLs is a follow-up issue, not part of this unit.

  Facts: https://docs.github.com/en/rest/security-advisories/repository-advisories, read 2026-12-01.
- **Q6. Marketplace agent definitions** (`plugins/*/agents/*.md`): their frontmatter sets tool lists, which works
  like settings. *Proposed:* not on the list for now, per decision 6. Revisit if a tool-list change slips through.
- **Q7. One security run per round, despite the variance the rerun saw?** *Proposed:* yes, one security reviewer per
  round (decision 5's cost). The README's "Limits" names the variance. Repeat runs stay a stand-alone choice, not a
  rule.
- **Q8. `pr-author`.** *Proposed:* no change in this unit. An author may pass `--security` in its own review, but it
  isn't required. The rule of record is the maintainer's (decision 7).

## Calls within the agreement (listed again in each PR description)

- The argument is named `--security`, the caller input `security lens: yes`, the template `templates/security.md`.
- The security reviewer's run id is `<runid>-sec`, and its container prefix is `ir-ct-<runid>-sec`.
- Probe files are written only inside the container (C1.4), not in a directory on the host.
- In `host` and `ci` modes the skill runs a container baseline for the security reviewer. The reviewer's command line
  has prepare `true` and the baseline's cache key (C1.3).
- `<runid>` gains four random hex digits. Every `container`-mode run, with or without `--security`, names its
  containers under `ir-ct-<runid>-` and removes them by that prefix (C1.1, C1.5).
- The new tests live in `plugins/independent-review/tests/` (new directory).
- The path lists in C2.6, C3, C4 and C5 are drawn from each repo's tree on `main` at the base above.

## Acceptance criteria

1. With `--security` (or `security lens: yes`) on a code target, two `code-reviewer` runs start in parallel at the
   same pinned SHAs. The security run's brief comes from `templates/security.md`. Without it, the brief, the
   reviewers and the output are as in 0.3.1. Only the container naming, the cleanup (criterion 5) and the checkout
   check apply to every `container`-mode run.
2. `templates/security.md` contains the rerun's probe block byte for byte (checked by a test against a copy of the
   block in the test file) and decision 3's seven classes.
3. The security run is in `container` mode in all three `--tests` modes. With no runtime it runs read-only, and the
   coverage block says the behaviour wasn't confirmed.
4. The security brief and `code-reviewer.md` say that probe files are written only inside the container, never on the
   host. After the run, the coverage block lists any change in the checkout (`status --porcelain --ignored`).
5. `container-test.sh` honours `CT_NAME_PREFIX` (default `ir-ct`, so today's behaviour is unchanged without it). The
   skill removes the containers under `ir-ct-<runid>-`, and the run's scratch areas, after every `container`-mode
   run and every security run, including a failed or stalled one. Step 2.1 clears an interrupted run's leftover
   scratch areas and containers the same way. It never removes another run's containers. A test
   with a stub runtime shows the prefix reaching the container name.
6. A round with the lens is clean only when both reviewers are. A failed security run leaves the round not clean.
7. `pr-intake` step 2 states the trigger, every round, the delta rule, clean-only-with-the-lens, class-and-fix public
   comments, and the shipped-code path (as Q5 is answered). The bot-PR bullet, the release-PR bullet, readiness and
   flow row 9 say step 2 and the lens apply. Step 3 is unchanged.
8. Versions: independent-review 0.4.0 and pr-workflow 0.8.0, each in its three files in the same commit, with
   changelog entries. `bash plugins/pr-workflow/tests/test-skill-text.sh`, the other tests under `plugins/*/tests/`,
   and the new `plugins/independent-review/tests/` (criteria 2 and 5) pass.
9. consigliere CONTRIBUTING, cg-extensions README and the registry README list their paths and the kind of check for
   each class, by role, with no reproduction. The bot-PR sentence is in consigliere and cg-extensions. Nothing in the
   four repos says otherwise.
10. Nothing private is in any diff, description or commit: no workspace, project, people, hosts, paths, private
    decision numbers or incidents.

## Plan: the PRs, in order

1. **claude-marketplace** (branch from `main` as it is then): C1 + C2 + C6 + the docs kept in sync. `Fixes #30`,
   `Fixes #31`. It goes first: the repo docs below describe a review that exists only once this is merged and
   installed. It touches `plugins/*/scripts/` and code, so it gets the lens. The installed `independent-review`
   (0.3.1) has no `--security` yet, so both the author's review and the intake's run the security reviewer by hand,
   as the trial did: a second `independent-review:code-reviewer` with a brief filled from the branch's
   `templates/security.md`, in `container` mode through the **installed** 0.3.1 `container-test.sh`, never the
   branch's copy, which is under review. 0.3.1 has no `CT_NAME_PREFIX`, so the reviewing session removes that
   run's `ir-ct-*` containers by hand once the reviewer has finished.
2. **consigliere**: C3, `docs:` title, `Fixes #329`. After PR 1 merges.
3. **cg-extensions-registry**: C5, `Part of mnemcik/cg-extensions#81` (Q4). After PR 1.
4. **cg-extensions**: C4, `Fixes #81`. After PR 1, and after PR 3 if Q4 is answered as proposed.

PRs 2–4 don't depend on each other's content and may be open at the same time.

## Out of scope

- The maintainer side's path-matching tooling that mirrors these lists (decision 7). It lives outside these repos and
  is updated by the maintainer side.
- Static analysers and workflow linters in CI (the analysis: a separate, complementary question).
- Changes to `pr-author` (Q8), and anything about who requests CodeRabbit (step 3).
- Repeated security runs per round (Q7).

## Amendments

**Amendment 1** (the owner's answers to the intake's correctness review of the consigliere PR, round 1:
https://github.com/mnemcik/consigliere/pull/330#issuecomment-7326298332). It amends the agreed checks for #30 and
consigliere#329, and applies to the remaining repo-docs PRs (C4, C5) where the classes appear:

1. **Action pinning.** In the workflow and dependency checks, an action referenced by a major-version tag is
   acceptable (Dependabot bumps it). A **new** third-party action, or a change of an action's owner, gets the scrutiny.
   No Dependabot action bump, and no workflow PR that keeps the existing tags, fails the check for its tags alone.
2. **Hook logic in Go.** In consigliere, the Go code that holds the hook logic joins the hooks-and-settings class: the
   push-policy gate, the session hook handlers, and the code that writes hook registrations into workspace settings.
   It gets the hook-specific checks as well as the code checks.

**Amendment 2** (the owner's answer on how far Amendment 1's action-pinning rule reaches in this repo:
https://github.com/mnemcik/claude-marketplace/issues/30#issuecomment-7338401665, answering
https://github.com/mnemcik/claude-marketplace/issues/30#issuecomment-7326396387). In `independent-review` 0.4.1:

- (a) The trial's probe block in `templates/security.md` stays word for word (Q1).
- (b) The Workflows and Dependencies path-class checks there are reworded to Amendment 1's rule: "actions
  referenced by a version: a major-version tag is acceptable; a new third-party action, or a change of an action's
  owner, gets the scrutiny".
- (c) The security brief gains one line: where the repo's docs state a narrower rule for a probe (for example, which
  action references are acceptable), that rule decides whether a finding is reported. Amended by the owner's answer
  to the intake's security review of the marketplace PR
  (https://github.com/mnemcik/claude-marketplace/pull/44#issuecomment-7340044211): the rule comes from the repo's
  docs on the **base** commit (docs changes in the diff are testimony and are themselves checked), and it decides only
  the finding of the check it narrows, never another probe or class.
- (d) The marketplace README's workflows row (C2.6) is aligned to the same rule.

**Amendment 3** (the owner's answers to the intake's correctness review of the registry PR, round 1:
https://github.com/mnemcik/cg-extensions-registry/pull/36#issuecomment-7338589936). It amends C5:

1. **No ref-pinning item for the registry.** The registry's schemas have no ref field and its entries point at a
   branch, so "refs pinned to a tag or commit" is dropped from the registry's manifest and schema checks; as with
   Amendment 1, the checks state the practice the repo follows.
2. **Entry edits that move to a different owner.** An entry edit that changes `repo`, `path` or `manifestUrl` to a
   different owner gets the same who-owns-it check as a change of an action's owner. The README's "Trust model" says
   plainly that the entry review doesn't vet an extension's code or owner beyond that check. As the registry PR
   implements it (the intake's round-2 point, within this answer): this covers any change that points an existing or
   previously listed `name` at a different owner, so removing an entry and adding the same `name` back under another
   owner counts as one such change.

**Amendment 4** (the owner's answer to the intake's correctness review of the cg-extensions PR, round 1:
https://github.com/mnemcik/cg-extensions/pull/83#issuecomment-7343822458). It amends C4: the code class also covers
any file an extension's code loads or runs as configuration (such as `tmux.conf`, which cg's tmux server loads and which
can run commands), so a change to it gets the code checks.

## Review

Independent review rounds (`independent-review`, design template) are recorded below.

**Review 1**: spec @ `47c5a19` (content `161bad8`) · 2026-12-01
- Reviewers: doc-reviewer (builder check, claim check, missed option, hidden constraints, governing rules)
- Findings: 0 blocker, 9 should-fix, 3 nit. All were fixed in the next commit:
  - probe files only inside the container, with no directory on the host (C1.4);
  - the cleanup rationale corrected for background reviewers, and the baseline container named with the prefix;
  - a container baseline in `host` mode too;
  - a per-reviewer run id;
  - Q5 given a route for the owner's answer;
  - C4 names decision 3's classes in full, with Dependencies added;
  - the marketplace list covers workflows if added;
  - how PR 1's own review runs the lens;
  - a fixed prepare command and a per-run cache key for the security run;
  - nits: line reference, section name, runtime-neutral name matching.
- Builder questions: 6, all answered by the fixes (tests directory; git-hook paths in C3).
- Verified true: every line reference but one; decisions 1–12 and the rerun quoted accurately; the Claude Code and
  GitHub facts; nothing private.
- Not verified: Docker/Podman name-filter behaviour (the spec now avoids the filter).

**Review 2**: spec @ `f371e23` (content `ae78e38`) · delta · 2026-12-01
- Reviewers: doc-reviewer (delta; regression check of review 1)
- Findings: 1 blocker, 3 should-fix, 1 nit. All were fixed in the next commit:
  - the security run keeps the baseline's cache key, since a per-run key gives an empty volume and offline tests can't
    build;
  - Q5: the intake polls draft advisories, and `QUESTION` carries the question comment's URL;
  - PR 1's hand-run uses the installed `container-test.sh` and removes its containers by hand;
  - both reviewers' containers are prefixed and removed;
  - nit: `printf`, not a heredoc.
- Regression: round-1 items 1–4, 6, 7 and 9 resolved; 5 and 8 completed by this round's fixes.
- Not verified: whether advisory comments have an HTML URL (the spec uses the URL the API returns).

**Review 3**: spec @ `80841f4` (content `fc25551`) · delta · 2026-12-01
- Reviewers: doc-reviewer (delta; regression check of review 2)
- Findings: 0 blocker, 2 should-fix, 1 nit. All were fixed in the next commit:
  - the scope of container naming and cleanup is stated once (every `container`-mode run), with the scratch areas
    and the shared run's prefix named, and C1.1 and criteria 1 and 5 aligned;
  - `<runid>` is unique across the host, and removal matches `ir-ct-<runid>-` with its trailing separator;
  - nit: the advisory list is paginated.
- Regression: all round-2 items resolved.
- Not verified: whether advisory comments have an HTML URL.

**Review 4**: spec @ `8a2a17e` (content `cbe0dce`) · delta · 2026-12-01
- Reviewers: doc-reviewer (delta; regression check of review 3)
- Findings: 0 blocker, 2 should-fix, 1 nit. All were fixed in the next commit:
  - Step 2.1 also clears an interrupted run's `run-*` scratch areas and the containers under their prefix;
  - the skill creates each scratch area before `TMPDIR` points at it, and only runs that start a container have one;
  - nit: the run id format is fixed, with no `-` inside.
- Regression: round-3 items resolved; no conflict between the baselines; the naming fits the `co-*` layout.

**Review 5**: spec @ `c563003` (content `549b329`) · delta · 2026-12-01
- Reviewers: doc-reviewer (delta; regression check of review 4)
- Findings: 0 blocker, 0 should-fix, 1 nit (which reviewer has a scratch area), fixed in wording in the next commit.
  **Clean.**
- Regression: round-4 items resolved. The fixed-width run id means no run id is a prefix of another.
- Not verified: how Step 2.1 tells a live run from a stale one (inherited unchanged from the `co-*` rule).

# Spec — `analysis` split, acceptance criteria and the item's folder

- **Item:** https://github.com/mnemcik/claude-marketplace/issues/12
- **Size:** L (triage estimate, confirmed: two new plugins and a breaking change to a third, across several skills)
- **Status:** proposed, waiting on the owner's agreement (questions at the end)

## Why

The assignment workflow planned for the `pr-workflow` cg extension
(https://github.com/mnemcik/cg-extensions/issues/50, https://github.com/mnemcik/cg-extensions/issues/45) runs an
analysis, then a review, then a spec, at points it decides itself. Today the `analysis` skill can't serve that:

- it starts `independent-review` itself (step 5, `plugins/analysis/skills/analysis/SKILL.md`), so a caller can't
  decide who reviews, and when;
- it has no acceptance criteria and no proposed change size;
- for an item that changes a repo it writes into the workspace it runs in ("Where the output goes"), not into the
  repo, so the repo's readers (maintainers, reviewers, the implementing agent) never see it;
- an item it finds not valid has no defined end: the closing reply is proposed, never carried out.

## Current state

| What | Where |
|---|---|
| `analysis` 0.3.1: steps 0–8; step 5 runs `independent-review` in caller mode; "Sizes" = Short / Full (depth of the analysis) | `plugins/analysis/skills/analysis/SKILL.md`, `templates/analysis.md` |
| `independent-review` 0.3.1: caller mode, design template with an `{{EXTRA_LENSES}}` slot | `plugins/independent-review/skills/independent-review/SKILL.md`, `templates/design.md` |
| `triage` 1.0.3 | `plugins/triage/` |
| Plugin dependencies already in use: `pr-workflow` declares `"dependencies": ["independent-review"]` | `plugins/pr-workflow/.claude-plugin/plugin.json` |

Plugin `dependencies` (Claude Code docs, read 2026-11-29: https://code.claude.com/docs/en/plugins-reference,
https://code.claude.com/docs/en/plugin-dependencies):

- an entry is `"name"`, `"name@marketplace"` or `{ "name", "marketplace", "version" }`; bare names resolve in the
  plugin's own marketplace; `version` is a semver range (`>=1.4`, `~2.1.0`);
- installing a plugin also installs and enables its dependencies at the same scope; enabling one enables installed
  but disabled dependencies (and fails if one isn't installed); disabling a plugin another enabled plugin needs is
  refused;
- a version range resolves against git tags `<plugin>--v<version>` in this repo; with no matching tag, a plugin from
  a relative path installs the marketplace's current copy and the range is checked when the plugin loads; this repo
  has no such tags today;
- auto-update is off by default for marketplaces like this one, so installed copies change when their users update;
- a missing, disabled or out-of-range dependency keeps the dependent plugin from loading, with an error in `/plugin`;
- a dependency from another marketplace isn't installed unless the root marketplace allows it
  (`allowCrossMarketplaceDependenciesOn`); all dependencies here are in this marketplace;
- a manifest with only `name` and `dependencies` is a valid plugin ("publish a plugin whose manifest contains a
  `name` and a `dependencies` array").

## Scope

In scope, exactly the issue's Needs:

1. The split: `analysis` (a part) and a new `verified-analysis` plugin (a composition).
2. A new `assignment-workflow` composition plugin.
3. An acceptance-criteria section.
4. A proposed change size with one line of why.
5. Writing `analysis.md` into the item's folder for an item that changes a repo, with a private-context check.
6. The not-valid path.
7. A review lens for the criteria.

Out of scope:

- The assignment workflow itself (cg-extensions#50, #45).
- Explaining the item's context before the decisions (#13; it touches the same template, see the plan).
- `independent-review` and `triage`: unchanged (the lens is passed by the caller through `{{EXTRA_LENSES}}`).
- A mechanical scanner for private context (the check here is a checklist the agent applies).
- Other places that still describe direct pushes to `main` (`README.md` "Workflow", the `CHANGELOG.md` convention
  line): unrelated to this change.

## Design

### 1. `analysis` becomes a part (0.4.0, breaking)

It produces the analysis and stops at **ready for review**. It runs no review and declares no dependencies.

- Keeps steps 0–4 (intake, recon and validate, framing check, evidence, options) and the document template.
- Steps 5–8 (review, present, record, hand-off) move to `verified-analysis`.
- New last step, **Ready for review**: the document (Full, or any depth for a repo item, §5) or scratch file (Short,
  other items) is written with
  `verdict: pending review`, the private-context check (§5) has run on its current content (from PR 2 on; see the
  plan), and the skill reports the path, the content hash (`git hash-object`), the draft verdict, the open decisions
  and "not reviewed: for a reviewed analysis use `verified-analysis` (install it if it's missing)". It ends there. It
  never presents a recommendation as reviewed.
- Its description no longer carries the natural-language triggers ("analyse this", "pick up <item>"); it says it is
  the unreviewed part and points to `verified-analysis` (Q3).
- The "Sizes" table (Short / Full) is renamed **Depth**, and the template's frontmatter field `size:` becomes
  `depth:`, so neither is confused with the change size in §4 (Q9). Behaviour unchanged.
- The "Never" list keeps "implement" and "post to the source"; "present a recommendation without the review" becomes
  "present a draft as reviewed".

### 2. `verified-analysis` (new, 0.1.0)

A composition: it holds only how `analysis` and `independent-review` work together.

- `plugin.json`: `"dependencies": [{ "name": "analysis", "version": ">=0.4.0" }, "independent-review"]` in PR 1;
  PR 2 raises the range to `>=0.5.0`, since it relies on the sections `analysis` 0.5.0 adds (Q2).
- One skill, `verified-analysis`, user-invocable, with the triggers `analysis` had: "/verified-analysis", "analyse
  this idea/issue", "prepare an analysis of …", "pick up <backlog item>"; same "do not use" list.
- Order:
  1. Run `analysis` (Skill tool, `analysis:analysis`) on the item, to ready for review.
  2. **Review:** run `independent-review` in caller mode on the path from step 1, with the lenses `analysis` step 5
     passes today plus the criteria lens (§7); delta rounds until `clean`, no round limit; the composition applies
     the fix pile to the document (it is the caller and owns the target), re-runs the private-context check after
     each fix, and writes each returned coverage block into the document's `## Review` section. The "only owner's
     findings left" exit and the Short-depth rules (scratch file, coverage line with content hash, the
     "no independent review: <why>" skip) carry over unchanged from today's step 5 for items that aren't repo
     items; a repo item's coverage goes into its `analysis.md` at either depth (§5).
  3. **Present** (today's step 6), with the change size (§4) added to the summary, and "needs clarification"
     forced by the same three conditions as today.
  4. **Record** (today's step 7).
  5. **Hand-off** (today's step 8), plus §5's publishing and §6's not-valid path.
- A defensive check: if either part isn't available as a skill in the session, it stops and says which, before
  doing anything. (Normally Claude Code doesn't load `verified-analysis` at all when a dependency is missing.)
- A not-valid verdict is reviewed too, before anything is published or closed (Q5).

### 3. `assignment-workflow` (new, 0.1.0)

A bundle for workspaces that install the `pr-workflow` cg extension: enabling it installs and enables the parts the
extension's roles use.

- `plugin.json` only: `name`, `version`, `description`, `author`, and
  `"dependencies": ["verified-analysis", "independent-review", "triage"]` (`analysis` comes through
  `verified-analysis`; `independent-review` is listed because the extension uses its reviewers directly).
- No skills, agents or hooks (Q1). A `README.md` says what it bundles, who it is for, and the settings snippet to
  enable it.
- No dependency on the `pr-workflow` plugin (that plugin is to be retired in favour of the extension, #8).

### 4. Acceptance criteria and change size (in `analysis`)

- New template section **Acceptance criteria** after **Options**, for the recommended option: WHEN / THEN scenarios,
  one per behaviour, each checkable by a test or a stated manual check. For a bug, also **current**, **expected** and
  **unchanged** behaviour (what must keep working). At Short depth they are listed inline in the ready-for-review
  output, and for a repo item also in its `analysis.md`.
- These are the proposed criteria; a spec written later takes them over and is authoritative from then on (Q4).
- New frontmatter field `change_size` and summary line **Change size:** `S | M | L` with one line of why, using (Q9): **S** a few
  lines, no new behaviour beyond the criteria, easy to undo; **M** one milestone, one review can cover it; **L**
  several milestones, or new behaviour across components. When the item already carries an estimate (from triage),
  the line says "confirmed" or "proposed change from <estimate>". The skill never edits the tracker's size field.

### 5. Item folder and private-context check (in `analysis`)

**An item that changes a repo** is an issue in that repo's tracker, or any item the owner says changes a given repo.
Ideas and workspace projects keep today's locations.

- `analysis.md` goes in `specs/<tracker>-<id>-<slug>/` on the item's branch, named the same as the folder.
  Tracker prefixes: `gh` (GitHub), `fj` (Forgejo), and for a Jira key its lower-cased key (`proj-123-<slug>`) (Q6).
  If the branch exists, use it and its slug; otherwise create it from the default branch, with a short slug from the
  item's title. Use a checkout of that repo, never the workspace the session runs in; if there is none, ask.
- This applies at both depths (Q8) and in a cg workspace too. For a repo item everything the analysis records (open
  decisions, the Q→A log, the review's coverage blocks, the owner's answers) goes into `analysis.md`; the workspace
  keeps only a link and whatever log line its own rules ask for.
- **Written for that repo's readers:** evidence is the repo's files, its issues and PRs, and public sources. Private
  context (another workspace's records, unpublished decisions, people, employers, internal systems) is never cited.
  Where it matters to the recommendation, it becomes a question to the owner in **Open decisions**, phrased without
  the private detail.
- **Private-context check**, before the document is first published (pushed, posted or shared) and again after any
  change to it: re-read the whole document against a checklist (names of private workspaces, projects and people;
  paths outside the repo; links that need a login the repo's readers don't have; identifiers from private records,
  such as decision numbers; anything quoted from a source that isn't public). Fix what it finds. The result is
  reported, not written into the document (writing it would change the hash it names): `Private-context check:
  passed at <content hash>` in the ready-for-review output and, in `verified-analysis`, in the decision table.
  Order before publishing: last coverage block written into the document → check on that content → publish.
  Publishing requires a passed check on the document's current content hash.
- The skill writes the file and never commits or pushes it. Publishing is `verified-analysis`'s hand-off, on the
  owner's go (Q7).

### 6. Not-valid path (in `verified-analysis`)

When the reviewed verdict is "not valid" ("don't proceed"), the decision table lists, as separate lines the owner
agrees to:

1. post the analysis on the item as a comment (the document's text, with the private-context check passed at its
   current hash);
2. close the item as not planned;
3. delete the item's branch (local, and remote if it was pushed).

Only the lines the owner agreed to are carried out, in that order, and the result of each is reported. The analysis
never merges.

### 7. Review lens (in `verified-analysis`)

Passed to `independent-review` as an extra lens: **Acceptance criteria.** Every criterion is testable (a WHEN that
can be set up, a THEN that can be observed) and together they cover the item: each behaviour the item asks for has a
criterion, and for a bug the unchanged behaviour is named. Also: the change size fits the criteria.

## Acceptance criteria

- WHEN `analysis` runs on an item, THEN it ends at ready for review with `verdict: pending review`, the content hash
  and "not reviewed", names `verified-analysis` as the way to a reviewed analysis, and starts no review.
- WHEN `analysis`'s `plugin.json` is read, THEN it has no `dependencies`.
- WHEN a user asks "analyse this issue" with both plugins installed, THEN `verified-analysis` is the skill that
  matches, and the result has at least one coverage block from `independent-review`.
- WHEN `verified-analysis` is installed from the marketplace, THEN `analysis` and `independent-review` are installed
  and enabled with it.
- WHEN the installed `analysis` is below the range `verified-analysis` requires, THEN `verified-analysis` doesn't load
  and `claude plugin list` names the version conflict.
- WHEN a review round returns findings in the fix pile, THEN `verified-analysis` applies them to the document and
  runs a delta round, until a round is `clean` or only owner's findings remain.
- WHEN `assignment-workflow` is installed, THEN `verified-analysis`, `analysis`, `independent-review` and `triage` are
  installed and enabled, and `claude plugin validate` passes on it.
- WHEN a Full analysis, or a Short analysis of a repo item, is written, THEN it has an **Acceptance criteria** section of WHEN / THEN scenarios for the
  recommended option, and for a bug also current, expected and unchanged behaviour.
- WHEN an analysis is written, THEN it has a change size (S, M or L) with one line of why, and says whether it
  confirms or changes an existing estimate.
- WHEN the item is an issue in a repo's tracker, at either depth, THEN `analysis.md` is written to `specs/<tracker>-<id>-<slug>/` on
  the branch of the same name in a checkout of that repo, and nothing is committed or pushed by `analysis`.
- WHEN the item is an idea file or a workspace project, THEN the output location is unchanged from 0.3.1.
- WHEN the document is about to be published, THEN a private-context check passed on its current content hash is
  reported, or it isn't published.
- WHEN the reviewed verdict is "not valid" and the owner agreed to some of the three listed lines, THEN exactly those
  are carried out, in order, and nothing else.
- WHEN `verified-analysis` briefs the reviewer, THEN the brief includes the acceptance-criteria lens.
- Unchanged: WHEN a short analysis of an idea runs in a cg workspace, THEN it still goes into the idea's Notes; WHEN
  the analysis is presented, THEN the three conditions that force "needs clarification" still apply.

## Questions for the owner (each with a proposed answer)

1. **`assignment-workflow` as a pure bundle?** The issue names the plugin and its dependencies but not its content;
   the workflow's own steps live in the extension. **Proposed:** a manifest with dependencies plus a README, no
   skill. (A plugin with only `name` and `dependencies` is valid per the docs.)
2. **Version ranges on dependencies, and tags.** The issue says only "`dependencies` on both". Without a range, a
   session could pair `verified-analysis` with `analysis` 0.3.1, which still runs its own review, so every analysis
   would be reviewed twice. A range resolves against `<plugin>--v<version>` tags, which this repo doesn't create;
   without them the range is still checked when the plugin loads. **Proposed:** `verified-analysis` requires
   `analysis >=0.4.0` (PR 1), then `>=0.5.0` (PR 2); every other dependency stays a bare name; no release tags (the
   load-time check is enough; tagging can be its own issue).
3. **What `/analysis` means after the split.** Today `/analysis` gives a reviewed analysis; after the split it would
   give an unreviewed draft. **Proposed:** `analysis` stays user-invocable (a part is usable alone), but only the
   explicit `/analysis` reaches it; all natural-language triggers move to `verified-analysis`; the changelog and
   both READMEs say `/verified-analysis` is the reviewed one.
4. **Criteria in the analysis and in the spec.** The issue puts an acceptance-criteria section in the analysis; the
   spec written afterwards also carries criteria. **Proposed:** the analysis holds the proposed criteria for the
   recommended option; once a spec exists it takes them over and is authoritative, and the analysis isn't kept in
   sync after that.
5. **Review on a not-valid verdict.** Today a not-valid verdict skips straight to presenting. With the not-valid path
   the analysis is published and the item closed. **Proposed:** the review runs on a not-valid verdict too, scoped
   to the validity question and the evidence.
6. **Folder prefix for Jira items.** The issue says `<tracker>-<id>`; GitHub is `gh` and Forgejo `fj`. **Proposed:**
   the lower-cased Jira key (`proj-123-<slug>`).
7. **Who pushes the item's branch.** Publishing to a public repo is outward-facing. **Proposed:** `analysis` writes
   only; `verified-analysis` commits and pushes the analysis on the owner's go, listed as a line in the decision
   table, after the private-context check on the current hash. In the assignment workflow, the extension's claim
   step may push the branch earlier (its own rule, not this plugin's).
8. **Short depth for a repo item.** Today a Short analysis lives only in the conversation and a scratch file, but a
   repo item's analysis has to be on the branch to be linked or posted. **Proposed:** a repo item always gets
   `specs/…/analysis.md`, at both depths; at Short depth it is the short form (the sections that apply, one decision).
9. **Names and definitions this spec adds.** The issue asks for "a proposed size (S / M / L)" but doesn't define the
   tiers or say how it relates to the skill's existing Short / Full sizes. **Proposed:** the definitions in §4, and
   the rename of Short / Full to "Depth" (`depth:` in the template's frontmatter, a breaking rename of `size:`).
10. **Which plugin keeps the name `analysis`.** Existing installs of `analysis` lose the reviewed analysis on update
   (nothing pulls in `verified-analysis`); only the changelog, the READMEs and the ready-for-review line tell them.
   Keeping the name `analysis` for the composition and giving the part a new name would avoid that, but the issue
   names the plugins the other way round. **Proposed:** keep the issue's names; the 0.4.0 changelog entry carries an
   explicit migration line ("install `verified-analysis` for a reviewed analysis").

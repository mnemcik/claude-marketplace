# Plan — `analysis` split, acceptance criteria and the item's folder

Implements [spec.md](spec.md) for https://github.com/mnemcik/claude-marketplace/issues/12. Starts only after the
owner's agreement on the issue (spec and plan at an agreed commit); answers to the spec's questions are applied to
the spec first, under a new agreement.

## Pull requests

Two PRs, in order. One PR would mix a move of existing text (steps 5–8 out of `analysis`) with new behaviour, which
is hard to review as one diff.

### PR 1 — the split (behaviour kept, parts rearranged)

Spec §1 (its Ready-for-review step without the private-context check, which arrives with §5 in PR 2), §2 (without
the criteria lens, publishing and the not-valid path), §3.

| File | Change |
|---|---|
| `plugins/analysis/skills/analysis/SKILL.md` | Steps 5–8 removed; new "Ready for review" step; description without the natural-language triggers; "Sizes" renamed "Depth"; "Dependencies" section removed; "Never" list adjusted |
| `plugins/analysis/skills/analysis/templates/analysis.md` | frontmatter `size:` → `depth:` |
| `plugins/analysis/README.md` | It is the unreviewed part; points to `verified-analysis`; no longer requires `independent-review` |
| `plugins/analysis/.claude-plugin/plugin.json` | `0.4.0`; description updated |
| `plugins/verified-analysis/.claude-plugin/plugin.json` | new, `0.1.0`, dependencies per spec §2 |
| `plugins/verified-analysis/skills/verified-analysis/SKILL.md` | new: order, review loop (today's step 5 text, moved), present, record, hand-off |
| `plugins/verified-analysis/README.md` | new |
| `plugins/assignment-workflow/.claude-plugin/plugin.json` | new, `0.1.0`, dependencies per spec §3 |
| `plugins/assignment-workflow/README.md` | new, with the settings snippet |
| `.claude-plugin/marketplace.json` | `analysis` → `0.4.0`; two new `plugins[]` entries; top-level `2.1.0` → `2.2.0` (plugins added) |
| `CHANGELOG.md` | `analysis` 0.4.0 (breaking: review moved out; migration line "install `verified-analysis` for a reviewed analysis"); new `## verified-analysis` and `## assignment-workflow` sections with 0.1.0; marketplace 2.2.0 entry |
| `README.md` | plugins table and install snippet gain the two plugins; `/analysis` described as the unreviewed part |
| `CLAUDE.md` | "Plugin Layout" list of plugins on the newer layout gains the two new plugins (keeps it in sync) |

The `analysis` split and `verified-analysis` must ship together: alone, the split leaves no reviewed analysis.

### PR 2 — new behaviour

Spec §4–§7 and the not-valid path in §2.

| File | Change |
|---|---|
| `plugins/analysis/skills/analysis/SKILL.md` | change size; item folder and branch; written for the repo's readers; private-context check; "Where the output goes" gains the repo-item case |
| `plugins/analysis/skills/analysis/templates/analysis.md` | `change_size` frontmatter; Acceptance criteria section |
| `plugins/analysis/README.md`, `.claude-plugin/plugin.json` | `0.5.0` (breaking: repo items move to the item's folder) |
| `plugins/verified-analysis/skills/verified-analysis/SKILL.md` | criteria lens; review on a not-valid verdict; publishing on the owner's go; the not-valid path |
| `plugins/verified-analysis/README.md`, `.claude-plugin/plugin.json` | `0.2.0`; dependency raised to `analysis >=0.5.0` (it relies on the new sections) |
| `.claude-plugin/marketplace.json` | both versions; top-level unchanged (no shape change) |
| `CHANGELOG.md` | `analysis` 0.5.0, `verified-analysis` 0.2.0 (with "update `analysis` to 0.5.0 too": updating a plugin installs missing dependencies but doesn't upgrade installed ones) |

## Shipping rules (repo `CLAUDE.md`)

- Every changed or new plugin: the version in its `plugin.json`, its `marketplace.json` entry and a `CHANGELOG.md`
  entry, in the same commit; commit message starts `<plugin> X.Y.Z — …` (one commit per plugin where practical).
- New plugins use the `.claude-plugin/` layout and are added to `marketplace.json`; the top-level manifest version
  bumps once for the shape change (PR 1).
- Below 1.0.0 a breaking change bumps the minor and the changelog marks it "(breaking)".
- No version is named in `SKILL.md` prose today; check again before committing.

## In flight

https://github.com/mnemcik/claude-marketplace/pull/25 (`pr-workflow` 0.4.0) is open, and a further `pr-workflow`
PR will follow. Both touch `.claude-plugin/marketplace.json` and `CHANGELOG.md` (other plugins' entries). Each PR
here updates from `main` when they merge, and resolves those two files by rebuilding the entries, then checks that
`marketplace.json` parses and every plugin's three versions agree. #13 (context before decisions) changes the same
skill and template; whichever lands second takes the other's text in and bumps above it.

## Testing

No CI runs skills, so each PR is checked by hand and the PR description says what was and wasn't run.

- `claude plugin validate` on every new or changed plugin.
- Add the branch checkout as a local marketplace (`/plugin marketplace add <checkout>`) in a throwaway config and
  confirm: installing `assignment-workflow` installs and enables the parts; disabling `independent-review` while
  `verified-analysis` is enabled is refused; then, in the throwaway checkout only, set `analysis`'s `plugin.json`
  and its marketplace entry to `0.3.1`, run `/reload-plugins`, and expect `verified-analysis` to stay disabled with
  `Requires "analysis@…" >=0.4.0, installed 0.3.1` in `claude plugin list` (if no conflict shows, run
  `claude plugin update analysis@<local marketplace>` and `/reload-plugins` again, since the docs don't say which
  version record the load check reads). `claude --plugin-dir` only for load
  smoke tests (it doesn't check version ranges).
- One run of `analysis` alone and one of `verified-analysis` on a real closed issue of this repo (output to a
  scratch checkout, nothing pushed), checked against the spec's acceptance criteria. PR 2 adds a not-valid dry run
  (no posting, closing or branch deletion; the decision table only).
- `jq` check that the three versions agree for every plugin.

## Review

Independent review (the `independent-review` plugin, code template) before each PR is opened and after each
substantive push, until a round is clean.

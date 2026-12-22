# Claude Code Plugin Marketplace

Personal plugin marketplace for custom Claude Code skills and MCP plugins.

## Available Plugins

| Plugin | Skill | Description |
|---|---|---|
| `triage` | `/triage` | Iteratively process a list of items one by one — PR review comments, code review findings, analysis results, or any batch of decisions |
| `verified-analysis` | `/verified-analysis` | Pick up one backlog item with a **reviewed**, decision-ready analysis: runs `analysis`, then `independent-review` until a round is clean, and lists every open decision; publishes a repo item's analysis or closes a not-valid item only on the owner's go; once the owner has decided, related issues get comments and links (after asking, in trackers the owner doesn't maintain). Never implements |
| `analysis` | `/analysis` | The unreviewed part: a draft analysis (validated problem, cited evidence, a recommendation with alternatives, acceptance criteria and a change size, every open decision listed; for a repo item in its `specs/` folder), ending at ready for review. Use `/verified-analysis` for a reviewed one |
| `pr-workflow` | `pr-workflow:pr-author`, `pr-workflow:pr-intake`, `pr-workflow:pr-orchestrator` | Rules for agents working on issues and pull requests (author role, maintainer intake, an orchestrator that starts and watches their sessions, one actor per step), configured per repo, with a reminder hook |
| `independent-review` | `/independent-review` | Independent, fresh-context review of a PR, branch, design or document, with a pinned version, validated findings, a coverage record and delta re-review |
| `assignment-workflow` | — (a bundle) | For workspaces with the `pr-workflow` cg extension: installs and enables `verified-analysis`, `analysis`, `independent-review` and `triage` through plugin dependencies |

`wrap` was removed on 2026-10-02: it ships with [consigliere](https://github.com/mnemcik/consigliere) (`cg init` installs it, `cg sync` keeps it current).

See [CHANGELOG.md](CHANGELOG.md) for version history and per-plugin release notes.

## Usage

### Adding the marketplace

**Option 1 — Interactive (once per machine):**

```sh
/plugin marketplace add mnemcik/claude-marketplace
```

**Option 2 — Settings file** (add to `~/.claude/settings.json` or project `.claude/settings.json`):

```json
{
  "extraKnownMarketplaces": {
    "mnemcik": {
      "source": {
        "source": "github",
        "repo": "mnemcik/claude-marketplace"
      }
    }
  }
}
```

### Installing plugins

After adding the marketplace, enable plugins in settings:

```json
{
  "enabledPlugins": {
    "triage@mnemcik": true,
    "independent-review@mnemcik": true,
    "analysis@mnemcik": true,
    "verified-analysis@mnemcik": true,
    "assignment-workflow@mnemcik": true
  }
}
```

### Using a skill

Once installed, invoke with:

```sh
/triage
```

Or use natural language — "let's go through these one by one", "triage these review comments", etc.

## Adding a New Plugin

1. Create a directory under `plugins/` using the current layout:
   ```
   plugins/my-plugin/
   ├── .claude-plugin/
   │   └── plugin.json
   └── skills/
       └── my-skill/
           └── SKILL.md
   ```

2. Write `plugin.json` with plugin metadata (include `"version": "1.0.0"`)
3. Write `SKILL.md` with skill instructions
4. Add the plugin to `.claude-plugin/marketplace.json` — the `version` field **must match** the plugin's own `plugin.json`
5. Add a `## my-plugin` section to [`CHANGELOG.md`](CHANGELOG.md) with an initial `1.0.0` entry
6. Bump the top-level `version` in `.claude-plugin/marketplace.json` (adding a plugin changes the manifest shape — see [CLAUDE.md](CLAUDE.md) for the policy)
7. Open a pull request

## Releasing a New Version of an Existing Plugin

A plugin's version is duplicated in **three files** that must move together. Missing any one causes drift (historical examples: wrap 1.0.3, 1.0.4, 1.0.5). Use this checklist on every bump:

1. ☐ `plugins/<plugin>/.../plugin.json` — new `version`
2. ☐ `.claude-plugin/marketplace.json` — the `plugins[]` entry's `version` for that plugin
3. ☐ `CHANGELOG.md` — new `### X.Y.Z — YYYY-MM-DD` entry under the plugin's section
4. ☐ If `SKILL.md` (or any other file) prose mentions the version, update it too
5. ☐ `git status` — confirm all the above files are staged
6. ☐ Commit message starts with `<plugin> X.Y.Z — <one-line summary>`

See [CLAUDE.md](CLAUDE.md) for the full rule (including SemVer guidance and the top-level `marketplace.json` version policy).

## Workflow

Changes land through pull requests on a protected `main`; there are no direct pushes. Every version-bump commit must still add an entry to `CHANGELOG.md` under the relevant plugin section; if a change isn't worth a changelog line, it isn't worth a version bump.

## What gets a security look

The maintainer's review of a pull request adds a separate security review (`independent-review`'s security lens, required by `pr-workflow`'s `pr-intake`) when the pull request changes any of these paths. Each gets the checks of its class:

| Path | Class | What the check covers |
|---|---|---|
| `.claude-plugin/marketplace.json`, `plugins/*/.claude-plugin/plugin.json` | manifests and schema | what installs and runs without the user typing a command (hooks, `bin/`, dependencies between plugins); changes that loosen what installs; where each plugin's `source` points |
| `plugins/*/hooks/` (hook scripts and `hooks.json`) | hooks and settings | when they run and on what input; tool-call input treated as data (no `eval`, quoted expansion); fail-open or fail-closed as the hook's purpose needs; no widened permissions; no network or writes outside the workspace without saying so |
| `plugins/*/bin/`, every `scripts/` directory under `plugins/`, and code anywhere (`*.sh`, `*.py`, `*.js`, `*.go`) | code | file and directory creation modes; links and special files; check-then-use races; paths taken from configuration, manifests or archives; commands built from untrusted strings; files a cloned repository can plant; secrets and transcripts on disk; untrusted content handed to an agent without a data notice |
| Workflows and `dependabot.yml` under `.github/`, if added (the repository has none today) | workflows; dependencies | triggers that run with secrets or a write token on untrusted refs; explicit, minimal `permissions:`; untrusted event fields kept out of `run:`; actions referenced by a version (a major-version tag is acceptable; a new third-party action, or a change of an action's owner, gets the scrutiny); secrets kept out of logs, artifacts and caches; job names that collide with required checks; for dependency updates: the new version comes from the same upstream owner, no new install-time or build-time scripts, and a new dependency is named and justified |

Skill files (`SKILL.md`, templates) and agent definitions (`plugins/*/agents/*.md`) are not on the list. Docs-only pull requests get the usual review only. Findings are named by class and fix, never as a reproduction; a problem in code that is already released is handled privately, in a repository security advisory (outside reporters can use private vulnerability reporting).

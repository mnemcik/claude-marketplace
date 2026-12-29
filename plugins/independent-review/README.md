# independent-review

Independent, fresh-context review as one repeatable step.

```
/independent-review <PR | branch | A..B | uncommitted | path> [--baseline <path|url>] [--split-lenses] [--security] [--tests host|container|ci]
```

**What it does:**
- **Pins** the exact version under review (commit SHA, stash snapshot, or content hash plus a snapshot copy).
- **Briefs** a reviewer that never saw the conversation, using the template for the target type:
  - **code:** a claims check against the PR description, the repo's own rules as they are on the base commit, probes for this change, tests;
  - **design:** builder check, claim check, missed option, hidden constraints, governing rules;
  - **document:** claim check, omissions against the original, governing rules, audience.
- **Security lens** (`--security`, code targets; `security lens: yes` from a calling skill): a second, separate reviewer with a brief limited to security (workflow trust, filesystem handling, untrusted input, and checks per path class: workflows, install and update paths, hooks and settings, release config, code, manifests and schema, dependencies). It always runs in a container, so it can confirm behaviour by running it; without a container runtime it reviews read-only and the record says so. A round with the lens is clean only when both reviewers are.
- **Validates every finding** before acting, then sorts the findings and builder questions.
- **Records** what each round covered and what it didn't verify.
- **Re-reviews only what changed** until a round is clean, with no round limit (a calling skill can set one).
- **Keeps the record out of PR descriptions:** for a PR it stays in the conversation (or the caller's own record).

**What a reviewer knows:** its brief and the target. It starts without the rule files of the workspace, the project and the user: `CLAUDE.md`, `CLAUDE.local.md`, `AGENTS.md`, `.claude/rules/` (`omitClaudeMd`, needs Claude Code 2.1.271; an older version ignores it and loads them). Managed policy files still load, and so do a subfolder's `CLAUDE.md` and path-scoped rules that match a file it works with. The brief names the rule files of the repo under review. A personal rule in your own `CLAUDE.md` reaches a reviewer only when the brief states it. The security brief names no rule files: its reviewer looks up narrower rules in the repo's docs on the base commit, and the correctness reviewer checks the repo's rules.

**Read-only:**
- `doc-reviewer` is read-only by its tool list. It opens only what one field of its brief lists: snapshots, and the folders it may search. `scripts/may-open.sh` decides which paths those are.
- A local file outside the target's repo or workspace that the target names (a source it cites, for example) is not opened and is recorded as not checked, unless you name the file, its folder or its repo. The home folder can't be named. A path in a pasted or linked text doesn't count as named by you.
- `code-reviewer` works in a throwaway detached checkout at the pinned commit. In `container` mode it writes nothing on the host; the skill checks the checkout after the run and removes the run's containers by their name prefix, with the container script's own clean-up call.
- `scripts/container-test.sh` is the one command that needs the container runtime. In a sandboxed session, exclude it from the sandbox by its exact installed path (`<path>/container-test.sh *`): it takes everything as options, so a call is one plain command that such an entry matches. It copies the folder it is given into the container and refuses one without a `.git` at its top. It needs Python 3, which makes that copy: links are copied as links, every `.git` in it is left out, and a folder or file that goes or changes its kind meanwhile stops the run. The copies lie in `~/.local/state/independent-review/snapshots/` (below `$XDG_STATE_HOME` if that is set), which has to be a folder that the container runtime can share, as Podman's machine and Docker Desktop do for the home folder. A run removes its copy at its end; what a killed run left goes with `--clean-up` or, after three to four days, with a later run. The path holds the plugin's version, so the entry needs a change after each update. The script, the folder with the copies, the folders above these two and every folder in its `PATH` must not be writable from inside the sandbox, or a session could replace what runs. The same goes for what these lead to: every program the script calls, with the installation that its entry in `PATH` leads to (`git`, `podman` and `docker` are often links into a package manager's folder, `python3` into an installation of its own), git's own support files, and the container runtime's folders in the home folder: configuration, helpers, plugins, and its data (the image and container store, and the data of its virtual machine). A session that sets out to misuse the script still can: it runs outside the sandbox.
- For code in the session's own repo, the built-in `/code-review` adds a second opinion. It takes no brief, so it isn't run when the change relies on local paths outside the repo (a system or temporary path that the code merely uses aside).

**Caller mode:** another skill can run it and get back the findings, the open questions and the coverage block, without its own target being edited.

**Limits:**
- One reviewer is a sample, not a sweep. Repeated runs on the same target find overlapping but different sets. Use `--split-lenses` for high-stakes file targets, and `--security` for code targets that need a security look.
- One security run is a sample too: in the trial that chose it, each mechanism missed a known class in some of its runs.
- Untracked files aren't in an uncommitted snapshot.
- `/code-review` is only used for targets in the session's own repo.

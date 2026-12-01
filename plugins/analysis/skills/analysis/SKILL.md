---
name: analysis
description: The unreviewed part of an analysis. It turns one backlog item (an idea file, a GitHub or Jira issue, a pasted problem) into a draft analysis (validated problem, cited evidence, one recommendation with credible alternatives, every open decision listed) and stops at "ready for review" without reviewing, presenting or implementing anything. Use only on the explicit "/analysis" command or when another skill calls it. For a reviewed analysis ("analyse this idea", "analyse this issue", "prepare an analysis of …", "pick up <backlog item>") use `verified-analysis` instead.
user-invocable: true
---

# Analysis

Turns one backlog item into a **draft analysis, ready for review**:
- the problem restated;
- what's true today, with evidence;
- a recommended solution plus any credible alternatives;
- every decision left for the owner.

**It is the unreviewed part.** It runs no review, presents no recommendation as reviewed, and never starts implementing: no code edits, no issue comments, no tickets. It ends at step 5, *Ready for review*. The `verified-analysis` skill (plugin `verified-analysis` from the same marketplace) runs this skill, has the draft independently reviewed, presents it and records the owner's decisions; use it for a reviewed analysis.

## Arguments

`/analysis <item>`, where `<item>` is a path to an idea or project file, a GitHub or Jira issue (URL or key), or a problem pasted as text.

## Workspace detection

A **Consigliere (cg) workspace** is a directory with a `.cg.json` at its root. Find it from **the item's location**, not the cwd:
- an idea file or project path → walk up from the file to the directory holding `.cg.json`;
- an issue URL or key, or pasted text → ask once which workspace or repo it belongs to, **unless** the cwd is a cg workspace with a project that matches the item.

In a cg workspace, read its `CLAUDE.md` first. **Its rules govern where the analysis lives**: the session-start rule (project and area), the project structure, the worktree workflow and the idea lifecycle. The steps below are this skill's own and don't change.

## Depth

Propose a depth in step 0. The owner can override it.

| | Short | Full |
|---|---|---|
| When | One decision and no load-bearing assumption | Anything else |
| Steps | 0–5, inline | All, with an analysis document |
| Evidence (step 3) | Citations for load-bearing claims | Same |
| Draft (step 5) | The analysis text saved to a scratch file (`<scratchpad>/analysis/<slug>.md`), so a review can pin it | The analysis document ([template](templates/analysis.md)) |
| **Move up to full** | As soon as a second open decision or a load-bearing assumption appears | — |

## Where the output goes

These are the analysis's homes. This skill writes only the draft (the document, or a short analysis's scratch file); the decisions, the log line and a short analysis's final home are written when the owner's decisions are recorded, which `verified-analysis` does.

- **In a cg workspace:** an analysis is meaningful work, so the workspace's session-start rule applies and the analysis belongs to a project.
  - **Full:** use the matching project, or propose one and create it through the workspace's project-creation workflow once the owner agrees. The document goes in `projects/<slug>/analysis.md` (`analysis-<topic>.md` when the project has several), decisions in `decisions.md`, and a line in `log.md`.
  - **Short analysis of an idea** while the idea is `exploring`: in the idea file's Notes. No project needed.
- **Outside cg:** ask once per repo where to save a full analysis (default `docs/analysis/YYYY-MM-DD-<slug>.md`), and remember the answer for the rest of the conversation only. A short analysis stays in the conversation; its decisions are listed in the final message when they are recorded.
- **On the source** (an issue or Jira comment): never by this skill. `verified-analysis` posts there only when the owner asks: it is outward-facing, and an issue thread is a poor home for a long, revised analysis.

## Step 0 — Intake

1. Read the item in full: the idea file, the issue with its comments, or the pasted text.
2. Resolve the workspace (above). In cg, settle the project and worktree as the workspace's rules require before writing anything.
3. **Restate the problem** in two or three sentences: the observable behaviour or gap, and who it affects.
4. **State whether it's a "whether" or a "how" item.** A hunch or "should we …" settles *whether* before any *how*. State the classification; don't ask for it.
5. **Propose the depth** (Short or Full) with one line of why.

## Step 1 — Recon and validate

**Recon.** Read the code, configuration, docs and records until you can describe today's behaviour. For a change, write down **current / expected / unchanged** behaviour. Look for existing solutions:
- **internal:** this repo or workspace, and the environment's own tooling: the plugins and skills installed in this session, the framework and its extensions, and the owner's own plugin and extension repos;
- **external:** established tools.

**Never ask what the sources answer.**

**Record what recon checked:** each source, and what it turned up or "nothing found". A miss then shows in the analysis. Full: in the document's Current state. Short: one line in the draft.

**Validate the item itself. Never skipped: a report is a claim, not evidence.** Answer each question with evidence:
- **Does the problem exist?** Bug: reproduce it or trace it (a reproduction or trace, a hypothesis with evidence, one alternative ruled out). Feature: is the gap real, or is it already covered?
- **Is the expected behaviour right?** Does it work as intended? Is the intended behaviour documented?
- **Is it still current?** Already fixed, duplicate, stale, overtaken by other work?
- **Is it the right problem?** Symptom or cause? The asked-for solution, or the need behind it?

**Validity verdict:**
- **valid** → continue;
- **partly valid** → restate the real problem and continue with that;
- **not valid** → skip step 4 and go to step 5 with the draft verdict "don't proceed" and the evidence. Propose a closing reply for the source in the draft; never post it.

Effort is proportional. A clear-cut case takes a few lines, but the verdict is always stated.

## Step 2 — Framing check

- **Framing open** (a capability may be missing, a constraint hasn't surfaced yet): present the findings in prose with **one candidate framing**, and invite a reframe. **No menu, no `AskUserQuestion`.** Wait for the answer.
- **Framing settled, but a question blocks the analysis:** ask at most 3, **one at a time**. Each leads with a recommended answer that "yes" accepts.
- **Nothing blocks:** skip the step.

## Step 3 — Evidence

- Every load-bearing claim is **cited** (`file:line`, or a URL with its date or version), or tagged **assumption** with a confidence of high, med or low. A claim is load-bearing if it justifies the recommendation, would flip it if false, or will be quoted elsewhere.
- **Verify external, time-sensitive claims at the source** (vendors, pricing, licences, versions, project status), not from memory.
- "Couldn't verify" is stated as such, never reported as fine.
- In a cg workspace whose records carry an `authority:` field (`own`, `mirror`, `observed`), check it. Re-verify `mirror` and `observed` records at their source. A record with no `authority:` is unclassified, not `own`.

## Step 4 — Options

- **One recommendation.** Add **0–3 alternatives**, only credible ones. One recommendation is enough when it clearly dominates.
- Consider **"smallest thing that works"** and **"do nothing"**, and include them when they are credible.
- Each option gets its **trade-off**, **when it's the wrong choice**, and its **rabbit holes**.
- An option that adopts a third-party tool also carries its **durability facts**, each with a source: who owns it, licence, hosted or self-hosted, cost on the owner's plan, and the exit path if the vendor changes terms.
- The runner-up gets **"wins instead if …"**.
- Then the **hidden-constraints check**: reversibility, failure mid-operation, data and compliance, security, performance, dependencies, operations, and who else is affected.

For a full analysis, write the document now from [templates/analysis.md](templates/analysis.md), so a review has a file to pin. Leave `verdict` as `pending review`.

## Step 5 — Ready for review

The last step. Nothing is reviewed, presented as reviewed, or recorded as decided here.

1. **Write the draft:** the analysis document (full), or the scratch file (short), with `verdict: pending review`. Leave the `Review` and `Verdict` sections as the template has them: the review's coverage and the final verdict are written by whoever reviews and presents the draft.
2. **Report**, then end:
   - the draft's path and its content hash (`git hash-object <path>`);
   - the draft verdict (proceed / needs clarification / don't proceed) and its validity verdict;
   - the open decisions, in a table (decision, recommended answer, status);
   - the line *"Not reviewed: for a reviewed analysis use `verified-analysis` (install it if it's missing)."*

When `verified-analysis` called this skill, it takes over from here. Run alone, the owner decides what to do with the draft.

## Never

- Implement, edit code, or open a PR during the analysis.
- Post to the source issue or ticket.
- Present a draft as reviewed.
- Turn an assumption into a decision stated as fact.
- Ask what the sources already answer.

## Attribution

"Look before you ask" and the builder check follow obra/superpowers `brainstorming` (MIT). The question shape (one at a time, a recommended answer first) follows GitHub spec-kit `clarify`, and the citation-or-assumption tags, the "smallest thing that works" and "do nothing" options, rabbit holes and the proceed / needs clarification / don't proceed verdict follow the spec-kit `assess` bundle (both MIT). The runner-up's "wins instead if …" follows BMAD-METHOD `bmad-deep-recon` (MIT per its docs). All are re-expressed here, not copied.

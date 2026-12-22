# analysis

The unreviewed part of an analysis: one backlog item turned into a draft, ready for review.

```
/analysis <idea file | project path | GitHub or Jira issue | pasted problem>
```

**For a reviewed analysis, use [`verified-analysis`](../verified-analysis/)** (`/verified-analysis`, or "analyse this issue", "pick up <item>"). It runs this skill, has the draft independently reviewed, presents it and records the owner's decisions. Since 0.4.0 this skill no longer reviews: only the explicit `/analysis` command (or another skill) reaches it.

**What it does:**
- **Validates the item** before anything else: does the problem exist, is the expected behaviour right, is it still current, is it the right problem. A report is a claim, not evidence.
- **Finds the related issues first** (since 0.6.0), open and closed, in every repo the item touches, and includes each one that has something in common with the item: the options are weighed against it, and the analysis says what happens to it. It doesn't ask whether to include one.
- **Gathers evidence:** every load-bearing claim cited or tagged as an assumption with a confidence; time-sensitive external claims checked at the source.
- **Recommends one option**, with 0–3 credible alternatives, each with its trade-off, when it's the wrong choice and its rabbit holes, plus a hidden-constraints check.
- **Proposes acceptance criteria** for the recommended option (WHEN / THEN scenarios; for a bug also current, expected and unchanged behaviour) and a **change size** (S / M / L) with one line of why.
- **Stops at ready for review:** reports the draft's path and content hash, the draft verdict, the change size and the open decisions (and, for a repo item, the private-context check's result), marked "not reviewed". It reviews nothing, presents nothing as reviewed and never implements.

**Depth:** short (one decision, inline, with a scratch file a review can pin; a repo item's short form goes in its `analysis.md`) or full (an analysis document from `templates/analysis.md`).

**Where the output goes:**
- **An item that changes a repo** (an issue in its tracker, or an item the owner says changes it), since 0.5.0: `specs/<tracker>-<id>-<slug>/analysis.md` on the item's branch in a checkout of that repo, at either depth, written for that repo's readers (no private context cited), with a private-context check at ready for review and after each review fix (it must pass on the current content before anything is published). This skill only writes the file; `verified-analysis` commits and pushes it on the owner's go.
- In a [Consigliere](https://github.com/mnemcik/consigliere) workspace (detected by `.cg.json`): the project's `analysis.md` (full). The decisions, log line and a short analysis's place in the idea file's Notes are written when the decisions are recorded (`verified-analysis`).
- Elsewhere: for a full analysis, asks once per repo (default `docs/analysis/YYYY-MM-DD-<slug>.md`).
- Never on the source issue.

**Requires:** nothing.

**Install:**

```
/plugin install analysis@mnemcik
```

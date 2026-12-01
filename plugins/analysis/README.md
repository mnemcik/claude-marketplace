# analysis

The unreviewed part of an analysis: one backlog item turned into a draft, ready for review.

```
/analysis <idea file | project path | GitHub or Jira issue | pasted problem>
```

**For a reviewed analysis, use [`verified-analysis`](../verified-analysis/)** (`/verified-analysis`, or "analyse this issue", "pick up <item>"). It runs this skill, has the draft independently reviewed, presents it and records the owner's decisions. Since 0.4.0 this skill no longer reviews: only the explicit `/analysis` command (or another skill) reaches it.

**What it does:**
- **Validates the item** before anything else: does the problem exist, is the expected behaviour right, is it still current, is it the right problem. A report is a claim, not evidence.
- **Gathers evidence:** every load-bearing claim cited or tagged as an assumption with a confidence; time-sensitive external claims checked at the source.
- **Recommends one option**, with 0–3 credible alternatives, each with its trade-off, when it's the wrong choice and its rabbit holes, plus a hidden-constraints check.
- **Stops at ready for review:** reports the draft's path and content hash, the draft verdict and the open decisions, marked "not reviewed". It reviews nothing, presents nothing as reviewed and never implements.

**Depth:** short (one decision, inline, with a scratch file a review can pin) or full (an analysis document from `templates/analysis.md`).

**Where the output goes:**
- In a [Consigliere](https://github.com/mnemcik/consigliere) workspace (detected by `.cg.json`): the project's `analysis.md` (full). The decisions, log line and a short analysis's place in the idea file's Notes are written when the decisions are recorded (`verified-analysis`).
- Elsewhere: asks once per repo (default `docs/analysis/YYYY-MM-DD-<slug>.md`).
- Never on the source issue.

**Requires:** nothing.

**Install:**

```
/plugin install analysis@mnemcik
```

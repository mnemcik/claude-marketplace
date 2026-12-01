# verified-analysis

Pick up one backlog item with a **reviewed**, decision-ready analysis.

```
/verified-analysis <idea file | project path | GitHub or Jira issue | pasted problem>
```

Also on "analyse this idea", "analyse this issue", "prepare an analysis of …", "pick up <backlog item>".

A composition of two parts from this marketplace. It holds only how they work together:

1. **[`analysis`](../analysis/)** writes the draft: validated item, cited evidence, one recommendation with alternatives, open decisions, ending at ready for review.
2. **[`independent-review`](../independent-review/)** reviews the draft in caller mode, with delta rounds after each fix until a round is clean (no round limit). This skill applies the fixes and writes each coverage block into the analysis.
3. **Presents** the verdict (proceed / needs clarification / don't proceed) and every open decision in a table, then **stops** for the owner's decision.
4. **Records** the owner's answers (Q→A log, decisions record) and **proposes** the hand-off. It never implements.

**Requires:** `analysis` 0.4.0 or newer and `independent-review`, declared as plugin dependencies: installing this plugin installs and enables them. If a part is missing or out of range, Claude Code doesn't load this plugin and names the problem in `/plugin` (Errors) and `claude plugin list`. Coming from `analysis` 0.3.x: update `analysis` first (in a shell: `claude plugin update analysis@mnemcik`, then `/reload-plugins`), since installing this plugin doesn't upgrade a dependency that is already installed.

**Install:**

```
/plugin install verified-analysis@mnemcik
```

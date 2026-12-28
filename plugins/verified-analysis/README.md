# verified-analysis

Pick up one backlog item with a **reviewed**, decision-ready analysis.

```
/verified-analysis <idea file | project path | GitHub or Jira issue | pasted problem>
```

Also on "analyse this idea", "analyse this issue", "prepare an analysis of …", "pick up <backlog item>".

A composition of two parts from this marketplace. It holds only how they work together:

1. **[`analysis`](../analysis/)** writes the draft: validated item, cited evidence, one recommendation with alternatives, its acceptance criteria and change size, open decisions, ending at ready for review. An item that changes a repo gets its `analysis.md` in the item's folder in that repo.
2. **[`independent-review`](../independent-review/)** reviews the draft in caller mode, with two extra lenses (acceptance criteria, and whether the search for related issues missed any) and delta rounds after each fix until a round is clean (no round limit). A not-valid verdict is reviewed too, scoped to the validity question. This skill applies the fixes, re-runs a repo item's private-context check, and writes each coverage block into the analysis.
3. **Presents** the related issues it includes and what happens to each, the verdict (proceed / needs clarification / don't proceed), the change size and every open decision in a table (its first row is always "Which option"), then **stops** for the owner's decision. The table also lists, for the owner to agree to line by line: publishing a repo item's analysis (commit and push its branch), and for a not-valid item posting the analysis on it, closing it as not planned and deleting its branch.
4. **Records** the owner's answers, carries out only the agreed lines, in order, comments on the related issues a decision affects and links the related ones (since 0.3.0, without a separate question in trackers the owner maintains, after asking in any other), and **proposes** the hand-off. It never implements.

**Requires:** `analysis` 0.6.0 or newer and `independent-review` 0.6.0 or newer, declared as plugin dependencies: installing this plugin installs and enables them. If a part is missing or out of range, Claude Code doesn't load this plugin and names the problem in `/plugin` (Errors) and `claude plugin list`. Coming from an older `analysis` or `independent-review`: update it first (in a shell: `claude plugin update analysis@mnemcik` or `claude plugin update independent-review@mnemcik`, then `/reload-plugins`), since installing this plugin doesn't upgrade a dependency that is already installed.

**Install:**

```
/plugin install verified-analysis@mnemcik
```

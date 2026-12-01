# assignment-workflow

A bundle for workspaces that install the `pr-workflow` [Consigliere](https://github.com/mnemcik/consigliere) extension, whose roles carry an assignment (an issue or another tracker item) from analysis to a landed change. Enabling this plugin installs and enables the skills those roles use:

| Plugin | Why |
|---|---|
| [`verified-analysis`](../verified-analysis/) (with [`analysis`](../analysis/)) | the reviewed analysis of the item |
| [`independent-review`](../independent-review/) | the review of specs and code, used directly by the roles |
| [`triage`](../triage/) | going through review findings and decisions one by one |

It has no skills, agents or hooks of its own: its manifest declares only the dependencies. The workflow's steps live in the extension.

**Install:**

```
/plugin install assignment-workflow@mnemcik
```

Installing it installs and enables the dependencies at the same scope. To keep it enabled for a project, add it to that project's `.claude/settings.json` (or to `~/.claude/settings.json` for every project):

```json
{
  "enabledPlugins": {
    "assignment-workflow@mnemcik": true
  }
}
```

Uninstalling it leaves the dependencies it installed in place until `claude plugin prune`.

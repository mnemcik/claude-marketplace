# Spec — every open issue without `triaged` is waiting for triage (#87)

- **Item:** https://github.com/mnemcik/claude-marketplace/issues/87
- **Analysis:** [analysis.md](analysis.md). It recommended keeping `needs-triage` as a second way in; the owner decided
  otherwise (below), so its text on `needs-triage` is superseded.
- **Agreed first:** https://github.com/mnemcik/claude-marketplace/issues/87#issuecomment-7843367757: decisions 1 and
  3–7 as proposed; decision 2 changed: `needs-triage` does not stay, an open issue without `triaged` is waiting for
  triage, new or sent back.
- **Agreed:** https://github.com/mnemcik/claude-marketplace/issues/87#issuecomment-7929498103: this spec and the plan at
  `9390521`, with the five points of
  https://github.com/mnemcik/claude-marketplace/issues/87#issuecomment-7929293178 as proposed.
- **Amended:** https://github.com/mnemcik/claude-marketplace/issues/87#issuecomment-7930115326: in section 1.2 a
  `reopened` event counts only when the owner's account did it (section 1.3 and criterion 11 say the same).
- **Size:** M. Two PRs: A in `mnemcik/claude-marketplace`, B in `mnemcik/consigliere`.

Line references are to `main` at `bb07599` (`pr-workflow` 0.17.0).

## 1. PR A — `pr-workflow` 0.18.0 (breaking)

### 1.1 The record and the sweep (`pr-intake` "Issues", `:54`, `:69`, flow row 1)

- `triaged` is the only record that an issue was assessed. Triage ends by adding it, last of all writes on the issue.
- The sweep lists every open issue in an intake repo that lacks `triaged`, from
  `gh issue list --state open --limit 1000 --json number,title,author,labels` filtered in `jq`. No `--search`: the
  search index can lag a label just set. Labels are read again right before acting on an issue.
- Left out: issues whose title starts `PR flow batch:` **and** that the owner's account opened. No other tracker test.
- A type or priority already set is the starting proposal, never proof of triage.
- An issue whose triage question is open waits; no second question is asked.
- A leftover `needs-triage` means nothing and is taken off when `triaged` is added.

### 1.2 What counts as this triage (`:57`, `:65`)

A question, answer, triage comment or override post counts only if it is newer than the issue's last triage end: the
later of its latest `labeled` event for `triaged` and its latest `reopened` event by the owner's account (with neither,
everything counts). It was the latest `unlabeled` event for `needs-triage`. `reopened` is there because a closed duplicate never gets
`triaged`; without it, an old "close it" answer would close the reopened issue again.

- **Resume** (standing triage, cut off midway): a triage comment that counts is applied without a new one:
  `triage-applied`, the fields, `triaged` last. A field that already holds another value keeps it, because decision 3
  forbids replacing a value found set.
- **Override:** the session that hears the owner posts his values, then removes `triaged` (it used to add
  `needs-triage`). The intake applies the newest `Triage override:` post that counts, removes `triage-applied`, adds
  `triaged` last.
- **Sent back by hand** (the label removed, no post): triaged afresh, with its values as the starting proposal.
- The intake never sets triage fields on an issue carrying `triaged`, so the owner's direct edits stay.

### 1.3 Exception (e) and outcomes other than values

Asked whatever the setting says: kept open without a priority, duplicate, not valid, or a type or priority different
from one already set. Kept open: `triaged`, no priority, the owner's answer on the issue is the record. Duplicate or not
valid: the owner closes it, or answers "close it" and the intake closes it with a comment linking the answer; it gets no
`triaged`, so an issue the owner reopens is assessed again, and the old question no longer counts.

### 1.4 The switch-over, as a rule in `pr-intake`

Without a guard, the first sweep after the update would triage every open issue (219 on 2026-12-21). The state is kept
in the description of each repo's `triaged` label:

| Description | State | The intake |
|---|---|---|
| no label, or any other text | not asked | asks one question, then sets the label's description to the next row |
| `Switch-over asked: <owner/repo>#<n>, comment <id>` | asked | waits; once answered, does what the answer says, then sets the next row |
| `Assessed by triage; an open issue without it is waiting for triage` (exactly) | switched over | sweeps |

- The question covers all public repos together; a private repo gets its own, on its own issue. It names the repos it
  covers, and only those are attached to it. It lists: (1) issues with
  both a type and a priority, to get `triaged` as they are; (2) open batch and release hold trackers, to get `triaged`
  and no values; (3) the rest, proposed in a triage table. An issue still carrying `needs-triage`, or with an override
  post not yet applied, goes to list 3 with the posted values, so no override is lost.
- The answer applies to the issues it lists. A type or priority changed since the question stays, and the issue still
  gets `triaged`. One that was closed or got an override post since is left to the sweep.
- An issue already carrying a label named `triaged` counts as assessed; the question says so if there are any.
- A repo with no open issue but batch trackers needs no question.

It is a rule rather than a one-time errand because the same happens in any repo added to `intake_repos` later. Decision
4 said "before or with the release"; this does it right after the update, and the guard is what makes that safe.

### 1.5 Trackers

`pr-orchestrator` section 4 and `pr-intake` "A release's holds" (`:110`): whoever creates a tracker adds `triaged` if
its repo has that label, and never creates the label. The label exists from the moment the switch-over question is
posted, so a tracker created later carries it, and one created earlier is on the question's lists.

### 1.6 README, tests, version

- README: the intake's role sentence, and a "Triage" paragraph with the update note (restart the intake and the
  orchestrator together; the switch-over question comes first).
- `tests/test-skill-text.sh`: the sweep command, `triaged` last in each path, exception (e), the switch-over, the
  tracker rules, the override's removal of `triaged`; `needs-triage` appears in the skills only in the "means nothing"
  sentence and the switch-over.
- 0.18.0 in `plugin.json`, `marketplace.json`, `CHANGELOG.md`. Breaking: a session or template that adds `needs-triage`
  to send an issue in or back no longer has any effect.

## 2. PR B — `mnemcik/consigliere` issue templates and `CONTRIBUTING.md`

**Templates.** Delete the line `labels: needs-triage` from the front matter of both files, and nothing else. They add no
`triaged`:

- `.github/ISSUE_TEMPLATE/bug_report.md` (keeps `type: Bug`)
- `.github/ISSUE_TEMPLATE/feature_request.md` (keeps `type: Feature`)

**`CONTRIBUTING.md`**, which describes the old label (`main` on 2026-12-21, lines 94 and 141; no other file in
`consigliere`, `cg-extensions` or `cg-extensions-registry` was found naming it):

| Section | Now | Becomes |
|---|---|---|
| Type | "In this repository the issue templates set the type and add `needs-triage`, which stays until the maintainer has triaged the issue. cg-extensions has no issue templates. In either repository, an issue with no type or no priority hasn't been triaged yet." | "In this repository the issue templates set the type. cg-extensions has no issue templates. In either repository, an open issue without the `triaged` label hasn't been triaged yet, even if it has a type." |
| Triage, "Keep it" | "…, and remove `needs-triage`." | "…, and add `triaged`. An issue can also be kept open without a priority; it still gets `triaged`." |

Line 129 ("An issue that hasn't been triaged has no priority yet and isn't in the queue") stays: it describes the queue.

## 3. Order: A merges first, then B

- **Why:** with A first, an issue filed through a template in between still carries `needs-triage`, which means nothing
  under A; it lacks `triaged`, so it is swept, and the leftover label comes off when it is triaged. With B first, such an
  issue would carry no label while the intake still looks for `needs-triage`, and would be missed until A is installed.
- **In between:** an intake still running 0.17.0 keeps working as today, since B hasn't removed the label it looks for.
- **After A is installed**, the intake and the orchestrator restart together, before the switch-over is answered, and
  the switch-over question comes first. It doesn't wait for B. B merges once the intake runs 0.18.0.
- **Mixed versions:** an override given while only one of the two sessions runs 0.18.0 isn't applied at once, but the
  switch-over's list 3 picks it up. An orchestrator left on 0.17.0 after the switch-over is finished would add
  `needs-triage`, which does nothing: hence the restart first.
- **Closing #87:** A says `Part of #87`; B says `Fixes mnemcik/claude-marketplace#87`.

## 4. Acceptance criteria

1. WHEN an open issue lacks `triaged`, however filed and whatever its other labels or fields, THEN the next sweep of a
   switched-over repo handles it.
2. WHEN an issue carries `triaged`, THEN the intake changes none of its triage fields.
3. WHEN a triage is cut off at any point before `triaged` is added, THEN the issue stays in the sweep, and an existing
   triage comment, answer or override post is applied without a second one.
4. WHEN `Triage override:` is posted and `triaged` removed, THEN the posted values are applied and `triaged` is added.
5. WHEN the intake would propose a type or priority other than one already set, or an outcome other than values, THEN
   it asks under (e) and changes nothing until the answer.
6. WHEN the owner keeps an issue open without a priority, THEN it gets `triaged` and isn't listed again.
7. WHEN a repo isn't switched over, THEN no issue there is triaged before the owner answers the switch-over question,
   and no second question is asked while one is open.
8. WHEN the switch-over is cut off, THEN the next session finishes it before sweeping.
9. WHEN an account other than the owner's opens an issue titled `PR flow batch: …`, THEN it is swept.
10. WHEN an issue is filed through a consigliere template after B, THEN it has its type and no label.
11. WHEN the owner reopens an issue closed as a duplicate, THEN it is triaged afresh and its old answer isn't applied.
12. WHEN an override was posted but not applied before the switch-over, THEN the switch-over proposes its values.

Unchanged: exceptions (a)–(d), the triage comment's form, `triage-applied` and its listing, the form of an override post.

## 5. Limits

- An issue the owner triages by hand without adding `triaged` is swept once more; its values stay (exception (e)).
- Anyone who can label can hide an issue by adding `triaged`; in these repos that is the owner's account only.
- Triage in a repo stops from the update until the owner answers its switch-over question, overrides and issues filed
  through a template included.
- The `needs-triage` label itself stays defined in each repo; the owner can delete it once B is merged.

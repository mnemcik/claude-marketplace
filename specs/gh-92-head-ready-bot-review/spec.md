# Spec — "head ready" only when every thread and review is answered (#92)

- **Item:** https://github.com/mnemcik/claude-marketplace/issues/92
- **Analysis:** [analysis.md](analysis.md) (options, evidence from #405, limits)
- **Agreed:** https://github.com/mnemcik/claude-marketplace/issues/92#issuecomment-7843099895: options A and D, no
  hook; the thread rule; review bodies acked once by REST id, recorded in a marker; `pr-workflow` 0.16.0, not breaking.
- **Gap answered:** https://github.com/mnemcik/claude-marketplace/issues/92#issuecomment-7843575395: the intake's
  check counts only reviews submitted, threads opened and markers posted at or before the line it checks
  (`check --line <comment id>`); later ones stay under the existing rules; `post` is unchanged.
- **Size:** S

Line references are to `main` at `115f040` (`pr-workflow` 0.15.0).

## 1. `bin/pr-head-ready`

```text
pr-head-ready check OWNER/REPO NUMBER [--line COMMENT_ID]
pr-head-ready post OWNER/REPO NUMBER [--ack REVIEW_ID]... [--head SHA] [--dry-run] [--] BODY_FILE
```

Bash, `gh` and `jq`, in the style of `pr-owner-post`. Exit codes: **0** clean (`check`) or posted / would post
(`post`, `--dry-run`); **1** usage, a bad BODY_FILE, a PR that isn't open, or any failed GitHub call (nothing posted);
**2** open items, or an `--ack` naming no such review (nothing posted).

**Reads** (all of them before deciding; any failure exits 1):
- the authenticated login: `gh api user`;
- the PR: `gh api repos/R/pulls/N` (`state` must be `open`; `head.sha`);
- the PR's comments: `gh api --paginate repos/R/issues/N/comments`;
- the PR's reviews: `gh api --paginate repos/R/pulls/N/reviews`;
- the PR's review threads: GraphQL `pullRequest.reviewThreads`, 100 a page, following `endCursor`; each thread's
  `isResolved` and its first 100 comments' author `__typename`. A thread with more comments that has no answer in its
  first 100 is paged on (GraphQL `node(id:)` on the thread, `comments(after:)`).

**Markers.** A comment counts as a hand-over with acks when all hold: its author is the authenticated login; its
first line starts ``head `<7–40 hex>` ready``; its last non-empty line (trailing whitespace and CR ignored) is
exactly `<!-- pr-head-ready acked: <ids> -->`, `<ids>` empty or comma-separated decimal numbers. The **acked set** is
the union of those ids over all such comments.

**Reviews needing an answer:** each review with a `submitted_at` (pending reviews have none) whose body has a
non-whitespace character, whatever its state (dismissed included) and author, whose `id` isn't in the acked set.

**Thread data** must have the expected shape (every comment node an object with an `author` key, a non-null author
with `__typename`, no `errors` in the response); otherwise exit 1. A thread's time for `--line` is its first comment's
`publishedAt` (or `createdAt`).

**`--head SHA`** (7–40 hex) on `post`: exit 1 unless the PR's head starts with it.

**Open threads:** each thread with `isResolved` false that has no comment after its first one whose author is not a
`Bot` (a null author, a deleted account, counts as not a bot).

**`check --line ID`** (the intake's check of one "head ready" comment): `ID` must be a decimal number (leading zeros
ignored) naming a comment on the PR by the authenticated account whose first line starts ``head `<hex>` ready``
(otherwise exit 1). Only reviews whose `submitted_at`, threads whose first comment's `publishedAt` (or `createdAt`), and marked
comments whose `created_at` is at or before that comment's `created_at` count (same second counts: the times are whole
seconds, and counting errs toward "not ready").

**`check`** prints one line per finding and exits 2 if there is any, else prints `clean: <repo>#<n> @ <sha7>` and
exits 0:
```text
open thread: <url of the thread's first comment>
review needs an answer: <review html_url> (<login>, <state>) — pass --ack <id>
```

**`post`:**
1. BODY_FILE must exist and hold a non-whitespace character, and must not contain `<!-- pr-head-ready`; otherwise exit
   1 (`BODY_FILE contains the pr-head-ready marker`, `BODY_FILE is empty`).
2. Each `--ack ID` must be a decimal number (otherwise exit 1, a usage error) naming a review with a `submitted_at`
   and a non-blank body (otherwise exit 2, `--ack <id>: no such review`). One already in the acked set is accepted and noted:
   `--ack <id>: already acked in <comment url>`.
3. Open threads and reviews needing an answer that no `--ack` names are printed as in `check`, with `REFUSED:` first;
   exit 2.
4. Otherwise the comment is:
   ```text
   head `<sha7>` ready: <BODY_FILE, trailing newlines dropped>

   <!-- pr-head-ready acked: <the --ack ids, sorted, unique, comma-separated> -->
   ```
   `--dry-run` prints `OK (dry run): would post on <repo>#<n>:` and the comment, and exits 0. Otherwise it posts
   (`POST repos/R/issues/N/comments`) and prints `posted: <url>`.

## 2. Skill and README text

- **`pr-author` "Hand each head back"** (`:43`): the line is posted only with `pr-head-ready post <owner/repo> <n>
  [--ack <review id>]… <file>` (the file holds "fixed …; replied on …"; the command adds ``head `<sha>` ready:`` and
  the marker), never with `gh pr comment`, and the marker is never written by hand. A refusal lists what is open:
  answer it on the PR (a review body's findings in a PR comment), then name each review read and answered with
  `--ack`, and run it again.
- **`pr-author` update from the default branch** (`:44`) and **continuing author** (`:66`): "post the 'head ready'
  line" / "posts 'head `<sha>` ready'" say "with `pr-head-ready post`".
- **`pr-intake` step 2** (`:74`): before a round on a "head ready" line by its own account (marked or not), run
  `pr-head-ready check <owner/repo> <n> --line <that comment's id>` once. Exit 2: reply on the PR `not ready:` with the lines it printed, and
  start no round until a new "head ready" line. Exit 1 refusing the line itself (`no "head ready" comment by …`): reply
  on the PR `not ready: post the line with pr-head-ready post` and start no round until a new "head ready" line (owner's
  answer on the PR, issuecomment-7844680093). Any other exit 1: run it again on the next wake. A line by another account
  keeps today's rule (the outside-contributor sentence).
- **README:** the roles paragraph's author sentence says the line is posted with `pr-head-ready`; a `### pr-head-ready`
  section after `### pr-owner-post` (usage, what it checks, the marker, exit codes, the limits from the analysis); the
  test command in "Tests".

## 3. Tests — `tests/test-pr-head-ready.sh`

Offline, a stubbed `gh` serving fixtures (REST paths as files, GraphQL by query kind and cursor). Cases:
1. Clean PR: `check` 0; `post` posts the exact comment (head sha7, body, empty marker list).
2. An unresolved thread with only a bot comment → exit 2 naming its URL; with a later non-bot reply → clean; with a
   later bot reply only → open; resolved → clean; a deleted-account reply → clean.
3. A non-blank review un-acked → exit 2; `--ack` it → posts with its id in the marker; blank and pending reviews never
   listed; a dismissed one is.
4. `--ack` of an unknown id, of a blank review, of a non-number → exit 2 / 1 as in §1.
5. An earlier marked comment by the login acks its ids; the same marker by another login, an unmarked "head ready"
   line, a marker not on the last line, a marker with a non-numeric id ack nothing; re-acking notes "already acked".
6. BODY_FILE with the marker prefix, or blank → exit 1, nothing posted.
7. A failed read (each of user, PR, comments, reviews, threads) → exit 1, nothing posted; a closed PR → exit 1.
8. Thread paging (two pages) and a thread whose answer is past its first 100 comments.
9. `--dry-run` posts nothing.
10. #405 replay: the 21:57 state (two reviews, five CodeRabbit threads with one comment each) → refused; the 22:07
    state with `--ack` of the three non-blank reviews and the replies → posts.

`tests/test-skill-text.sh`: `pr-author` names `pr-head-ready post` in "Hand each head back"; `pr-intake` step 2 names
`pr-head-ready check`; README has the section and the test line.

## 4. Version

`pr-workflow` 0.16.0 in `plugin.json`, `marketplace.json` and `CHANGELOG.md` (minor: a new command, nothing removed).
The marketplace's top-level version is unchanged.

# Plan — `pr-owner-post`: `show` prints what `post` checks

Implements [spec.md](spec.md) for https://github.com/mnemcik/claude-marketplace/issues/59. Starts only after the
owner's agreement on the issue (spec and plan at an agreed commit).

## Pull request

One PR, `pr-workflow` 0.11.0 "(breaking)" (or the next minor, spec "Version").

| File | Change |
|---|---|
| `plugins/pr-workflow/bin/pr-owner-post` | Header comment rewritten for the new rules. New helpers: `linked_ids` (shown text → `c<id>`/`r<id>`/`rc<id>` for same-item links, spec §2: one `grep -oE` for the URL forms, then each match's owner/repo compared with `$repo` through `lower` and its number with `$num` as strings, never by putting `$repo` into a regex, where `.` would be a wildcard); `shown_set` (lists JSON + Q + T + exemptions + linked ids → JSON array of entries, each with `tag` and `linked`), used by both `show` and `post` so the two compute the same set. `show`: T first; for a non-body shown thing, `get_all` (its review-comment list also feeds the siblings, replacing the second read at `:151`), one `edited` call over the shown set's node ids for the "last edited" part, print the shown set and the not-found links (spec §1); token with `~LIST`. `post`: token checks in the spec §3.1 order; `since=$t0` for every kind; the newer set becomes (non-bot, not exempt, `created_at >= T`) **joined with** the shown review comment's own review when it isn't an empty-bodied `COMMENTED` review, selected without any time filter (W4, spec §3.2: keeping today's `:205` select after a `>= T` filter would drop an own review submitted before T); recompute the shown set, compare with `LIST` (not shown / no longer on the item), add its node ids to the `edited` call and refuse edits at or after T; hash check over the shown text plus the linked entries' bodies |
| `plugins/pr-workflow/tests/test-pr-owner-post.sh` | Moves and new tests below |
| `plugins/pr-workflow/README.md` | `pr-owner-post` paragraph (spec §5) |
| `plugins/pr-workflow/skills/pr-orchestrator/SKILL.md` | §17 passage: show the whole output; advisory route per spec §4 |
| `plugins/pr-workflow/skills/pr-intake/SKILL.md` | `:71` advisory passage per spec §4; `:57` and `:167` checked for contradictions |
| `plugins/pr-workflow/.claude-plugin/plugin.json` | `0.11.0` |
| `.claude-plugin/marketplace.json` | `pr-workflow` entry `0.11.0`; top-level version unchanged (no shape change) |
| commit message | `pr-workflow 0.11.0 — pr-owner-post: show prints what post checks (#59)` (CLAUDE.md checklist step 6) |
| `CHANGELOG.md` | `### 0.11.0 — <date>` under `pr-workflow`, marked "(breaking)": `show` prints the comments after the question and those it links to, the token carries their ids, `post` refuses only what changed after the show, hashes may come from a linked comment, older tokens are refused |

The implementing session greps the plugin for `pr-owner-post`, `token` and `newer comment` and fixes any text that
contradicts the spec (listed in the PR description).

## Tests (`test-pr-owner-post.sh`, same stub `gh`)

**Existing tests that move** (their newer comment sits between the question, 10:00, and the show, 11:00; it moves to
11:30 so they keep testing the same refusal):

- `:87-89` "refuses a newer comment", `:134-137` newer review, `:138-141` newer review comment;
- `:175-177` "a comment in the question's second is newer" becomes "a comment in the show's second is newer" (11:00);
  a new test keeps the question's second as **later** (criterion 2);
- the five `--ack` tests `:116-131` (their comments move after the show; the "covers only the named comment" second
  comment too).

`:162`, `:185` and `:216` (W4: own review at 10:05 or 10:00, before the show) stay as they are and must keep
failing the post; they prove the separate own-review select. Every token in the file gains its `~LIST` (`~` for an
empty set); the `TOK` and `ST` constants change once. The token tests that check only an exit code (`:221` future
time, `:222` newline, `:239` bad id, `:240` bad repo, `:246` `nonsense`) get a `~` so they still reach the check they
test, and each greps its own message (`in the future`, `bad token`, `bad id`, `bad OWNER/REPO`, and for `nonsense~`
`bad token`), so none passes on the old-token refusal.

**New tests**, one per criterion where the existing ones don't cover it:

| Criterion | Test |
|---|---|
| 1 | comment at 10:30: `show` prints `later: comment …issuecomment-11 by owner` and its text; token ends `~c11`; `post` with it succeeds |
| 2 | comment at 10:00 (question's second): printed and listed; `post` with the token succeeds |
| 3 | comment at 11:30: `post` with T 11:00 refuses naming it; `show` (real clock, after the fixtures) prints it as `later:` and lists `c11`; `post` with the hand-made token `…@2026-11-30T12:00:00Z~c11` succeeds |
| 4 | comment at 10:30, token `~` (empty): refused `not shown` naming it |
| 5 | token `~c11`, comment 11 absent from the list: refused `no longer on the item`, exit 2 |
| 6 | comment 11 at 10:30 listed, edited 11:10: refused naming it |
| 7 | token `…@T~c10/../x`: exit 1, `bad token`, and `calls` holds no API call |
| 8 | token without `~`: exit 1, message says show again |
| 9 | question text links `$U/issues/5#issuecomment-8`, comment 8 at 09:50 names `def5678`: `show` prints `linked:`; body naming `def5678` posts. Same for `$U/pull/5#pullrequestreview-…`, `#discussion_r…` and `/pull/5/files#r…` on a PR |
| 10 | linked comment 8 (09:50) edited at 11:10: refused |
| 11 | comment 11 at 10:30 (later, not linked) names `def5678`: body naming it refused |
| 12 | question links `$U/issues/7#issuecomment-70` and `https://github.com/o/other/issues/5#issuecomment-8`: neither printed; hash only there refused |
| 13 | question links `$U/issues/5#issuecomment-404` (not in the list): `show` prints `linked comment not found:`, token lists nothing for it |
| 14 | existing W4 tests; plus: an empty COMMENTED own review isn't printed as `later:` |
| 15 | item body linking `$U/issues/5#issuecomment-11` (comment 11 at 10:30): `show … body` ends in `~` and prints no `later:`/`linked:`; `post` with `…:body@11:00~` succeeds; a body naming a hash only comment 11 has is refused; `…:body@11:00~c11` is `bad token` |
| 20 | PR: review 22 submitted 10:30 (in the later set) with inline comment 32 created 09:00: `show` prints `later: review-comment …discussion_r32` and lists `rc32`; a token listing `r22` only is refused `not shown` naming it; a token `~r22,rc32` posts |
| linked sibling | the shown review comment's text links its sibling 31: `show` prints it once (`same review:`), the token lists `rc31`, and a hash only in 31 is accepted; with 31 removed from the list after the show, `post` refuses `shown rc31 is no longer on the item` |
| linked own review | the shown review comment's text links its own review 21 (empty, `COMMENTED`): `show` prints it once (`its review:`), the token lists `r21`, `post` succeeds |
| pending | a pending review 23 (no `submitted_at`) with inline comment 33: created 10:30 → printed as `later:` and listed `rc33`, review 23 neither printed nor listed, `post` with `~rc33` succeeds; created 11:30 → `post` refuses it as newer |
| 16 | bot comment at 10:30: not printed, not listed, `post` succeeds |
| 17 | existing sibling tests with `~` tokens; `show` prints siblings as `same review:` and not as `later:` |
| 18 | moved `--ack` tests |
| 19 | `test-skill-text.sh` unchanged unless it checks the edited passages (checked while implementing) |

All tests run with `bash plugins/pr-workflow/tests/test-pr-owner-post.sh` and the other test files in the folder,
on macOS bash 3.2 and in a Linux container (bash 5), as the existing tests do.

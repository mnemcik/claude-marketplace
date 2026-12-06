# Plan — `pr-owner-post`: `show` prints what `post` checks

Implements [spec.md](spec.md) for https://github.com/mnemcik/claude-marketplace/issues/59. Starts only after the
owner's agreement on the issue (spec and plan at an agreed commit).

## Pull request

One PR, `pr-workflow` 0.11.0 "(breaking)" (or the next minor, spec "Version").

| File | Change |
|---|---|
| `plugins/pr-workflow/bin/pr-owner-post` | Header comment rewritten for the new rules. New helpers: `linked_ids` (shown text → `c<id>`/`r<id>`/`rc<id>` for same-item links, spec §2, one `grep -oiE` per form, the repo matched case-insensitively against `$repo`, the number against `$num`); `shown_set` (lists JSON + Q + T + exemptions + linked ids → JSON array of entries, each with `tag` and `linked`), used by both `show` and `post` so the two compute the same set. `show`: T first; for a non-body shown thing, `get_all` and print the shown set and the not-found links (spec §1); token with `~LIST`. `post`: split on the last `~`, refuse a token without one, validate `LIST`; `since=$t0` for every kind (W4's own-review select kept as is); recompute the shown set, compare with `LIST` (not shown / no longer on the item), add its node ids to the `edited` call and refuse edits at or after T; hash check over the shown text plus the linked entries' bodies |
| `plugins/pr-workflow/tests/test-pr-owner-post.sh` | Moves and new tests below |
| `plugins/pr-workflow/README.md` | `pr-owner-post` paragraph (spec §5) |
| `plugins/pr-workflow/skills/pr-orchestrator/SKILL.md` | §17 passage: show the whole output; advisory route per spec §4 |
| `plugins/pr-workflow/skills/pr-intake/SKILL.md` | `:71` advisory passage per spec §4; `:57` and `:167` checked for contradictions |
| `plugins/pr-workflow/.claude-plugin/plugin.json` | `0.11.0` |
| `.claude-plugin/marketplace.json` | `pr-workflow` entry `0.11.0`; top-level version unchanged (no shape change) |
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

`:162` and `:185` (W4) stay as they are. Every token in the file gains its `~LIST` (`~` for an empty set); the `TOK`
and `ST` constants change once.

**New tests**, one per criterion where the existing ones don't cover it:

| Criterion | Test |
|---|---|
| 1 | comment at 10:30: `show` prints `later: comment …issuecomment-11 by owner` and its text; token ends `~c11`; `post` with it succeeds |
| 2 | comment at 10:00 (question's second): printed and listed; `post` with the token succeeds |
| 3 | comment at 11:30: `post` refuses naming it; `show` again (stub time can't move, so the test checks the second `show` prints it and lists it) and `post` with a token carrying a later T and its id succeeds |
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
| 15 | existing shown-body test with the `~` token; `show … body` ends in `~` and prints no `later:` |
| 16 | bot comment at 10:30: not printed, not listed, `post` succeeds |
| 17 | existing sibling tests with `~` tokens; `show` prints siblings as `same review:` and not as `later:` |
| 18 | moved `--ack` tests |
| 19 | `test-skill-text.sh` unchanged unless it checks the edited passages (checked while implementing) |

All tests run with `bash plugins/pr-workflow/tests/test-pr-owner-post.sh` and the other test files in the folder,
on macOS bash 3.2 and in a Linux container (bash 5), as the existing tests do.

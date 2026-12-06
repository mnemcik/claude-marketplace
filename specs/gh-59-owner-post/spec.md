# Spec — `pr-owner-post`: `show` prints what `post` checks

- **Item:** https://github.com/mnemcik/claude-marketplace/issues/59
- **Analysis:** [analysis.md](analysis.md) (the evidence, the reproduction and the alternatives; not repeated here)
- **Owner's decisions:** 1–6 as recommended,
  https://github.com/mnemcik/claude-marketplace/issues/59#issuecomment-7458488074
- **Size:** M (triage estimate, confirmed by the analysis)
- **Status:** proposed, waiting on the owner's agreement

Line references are to `main` at `52583ea` (`pr-workflow` 0.10.0).

## Why

`pr-owner-post post` refuses any non-bot comment created after the question, including comments that already existed
when `show` ran and that `show` never printed, so a new `show` can't clear the refusal. It also accepts a hash in the
answer only when the question's own text names it, not when the proposal the question links to does. Both block
answers and agreements the flow needs, and once left no way to answer a question at all (#59).

The fix closes the gap between what `show` prints and what `post` checks: `show` prints everything after the
question and what the question links to, and `post` refuses only what changed **after the show**.

## Terms

- **Shown thing:** what `SHOWN` names: the item's body, a comment, a review or a review comment.
- **Q:** the shown thing's `created_at` (a review's `submitted_at`), whole seconds.
- **T (`t0`):** the show time, whole seconds, taken by `show` before it reads anything else.
- **Lists:** the three paginated lists `get_all` reads (`pr-owner-post:109-117`): the item's comments, and on a PR its
  reviews and review comments. Every set below comes from these lists; no comment is fetched by id.
- **Exempt:** the shown thing itself; the shown review's, or the shown review comment's review's, other inline
  comments (the siblings, `:148-156`, `:198-202`); and the shown review comment's own review (handled by W4).
- **Later set:** every entry of the lists from a non-bot account (`user.type != "Bot"`), not exempt, with
  `Q <= created_at < T`; plus every inline comment (non-bot, not exempt) of a review in that set, whatever its own
  `created_at` (an inline comment drafted before Q and submitted with a later review would otherwise be neither
  printed nor blocking). A review comment is placed by its own `created_at` whatever its review's state, as
  today (`:114`, `:204`): a comment of a pending review, if GitHub's list returns it, is in the later set before T and
  newer at or after T. A pending review itself has no time (`:113`) and is in no set, as today.
- **Linked set:** every entry of the lists that the shown thing's text links to (below), whatever its author or time,
  except the shown thing itself. A linked sibling or a linked own review is in the linked set (listed, its hashes
  count) but isn't printed a second time.
- **Shown set:** the later set and the linked set together (one entry each). **For a shown body the shown set is
  always empty, in `show` and in `post`**: no lists are read for it in `show`, and the body's own links don't count.

## Behaviour

### 1. `show`

1. Takes T first (`now | todate`), before reading the item (today it is taken after, `:138`).
2. Prints what it prints today, unchanged: title, URL, the shown thing with its times, a review comment's own review,
   the siblings.
3. For a shown comment, review or review comment (not the body), reads the lists and prints, after the siblings, each
   entry of the shown set, oldest first, as:

   ```text
   later: <kind> <url> by <user>, <created_at>[, last edited <time>]
   <full body>
   ----
   ```

   with `linked:` instead of `later:` for an entry of the linked set (an entry in both prints once, as `linked:`).
   `<kind>` is `comment`, `review <STATE>` (`review APPROVED`, `review COMMENTED`, …) or `review-comment`. The
   "last edited" part appears when the entry was edited (one `edited` call over the shown set). Bodies are printed in
   full, never shortened.
4. For each link in the shown text whose id isn't in the lists, prints `linked comment not found: <url>` and leaves
   it out of the shown set.
5. Prints the token: `token: OWNER/REPO#N:KIND[:ID]@T~LIST`, where `LIST` is the shown set's ids, sorted, comma
   separated, each `c<id>` (comment), `r<id>` (review) or `rc<id>` (review comment); empty when the set is empty (the
   line then ends in `~`). For a shown body, `LIST` is always empty and no lists are read for it.

### 2. Links (the linked set)

A link counts when it is in the shown text and is a URL of the same item: `https://github.com/OWNER/REPO/issues/N`
or `…/pull/N` (owner and repo case-insensitive; `issues` and `pull` are the same item, as `parse_shown` treats them),
followed by one of:

- `#issuecomment-<id>`: a comment;
- `#pullrequestreview-<id>`: a review;
- `#discussion_r<id>`: a review comment;
- `/files#r<id>` (after `/pull/N` only): a review comment.

A link to another item, another repo, the item itself without an anchor, or any other form doesn't count and isn't
printed. Links inside later or linked comments aren't followed (one level only).

### 3. `post`

1. **Token.** Checks in this order, all before any API call, each exit 1: a control character → `bad token` (as
   today, `:174`); no `~` → `token from an older show; run show again`; `LIST` (after the last `~`) not matching
   `^((c|rc|r)[0-9]+(,(c|rc|r)[0-9]+)*)?$` → `bad token`; then today's parsing and checks of the part before the
   `~` (`:176-181`), unchanged; finally a shown body with a non-empty `LIST` → `bad token`.
2. **Newer comments.** For a shown comment, review or review comment, the cut-off is T, not Q (`:194`): a non-bot
   entry, not exempt, counts as newer when `created_at >= T`. A sibling counts as newer when `created_at >= T`, as
   today. **W4 stays as it is:** the shown review comment's own review counts as newer whenever it approves, requests
   changes or has a body, **whatever its time**. Today that works because the cut-off Q precedes the own review; with
   the cut-off at T, the own review must be selected separately (by id, state and body, without the time filter) and
   added to the newer entries, not filtered by `created_at >= T` first. For a shown body, nothing changes (cut-off T,
   as today).
3. **The shown set.** `post` recomputes the shown set from the lists with the same rules and T (empty for a shown
   body), and refuses (exit 2),
   naming each entry:
   - an entry in the recomputed set and not in `LIST`: `not shown: <kind> by <user> at <time>: <url>` (`<kind>` as `show` prints it; GitHub's
     lists hadn't returned it at the show, or it is a linked comment that wasn't found then);
   - an id in `LIST` and not in the recomputed set: `shown <id> is no longer on the item` (deleted);
   - an entry of the set edited at or after T: `a shown comment was edited at <time>, at or after the show (T): <url>`.
4. **Hashes.** A hash in the body (7–40 hex characters with a letter, by its first 7, as today `:241-245`) is accepted
   when it appears in the shown text **or in an entry of the linked set**; not when it appears only in the later set.
   For a shown body, only the body's text counts, as today.
   The refusal names where it wasn't found: `the body names <h>, which neither the shown text nor a comment it links
   to does`.
5. **Unchanged:** `--ack` (accepts one newer post for the owner; it now applies only to entries newer than T), bot
   filtering, the edit checks of the item body, the shown text and the siblings, the future-time check, the refusal of
   a body that already has the closing lines, the closing lines themselves, exit codes, and no label calls.

### 4. Advisory by-hand route (decision 5)

The advisory route in `pr-orchestrator` (`SKILL.md:17`) and `pr-intake` (`SKILL.md:71`) follows the same rules by
hand: when showing the question, also show every non-bot comment on the advisory after the question and every comment
on the same advisory the question links to; note the newest comment's id at that moment; just before posting, a newer
non-bot comment or an edit after the show means show again and ask again; a hash the answer names must appear in the
question or in a comment on the same advisory it links to.

### 5. Docs kept in sync

- The script's header comment (usage, the refusal list, the token form).
- `README.md` `pr-owner-post`: `show` also prints the comments after the question and the comments it links to on
  the same item; `post` refuses what changed after the show; tokens from an older `show` are refused.
- `pr-orchestrator/SKILL.md:17`: show the owner `show`'s **whole** output, the later and linked comments included,
  never summarised; the advisory passage per section 4.
- `pr-intake/SKILL.md:71` (advisory passage, section 4) and `:57` if its "comments posted before the show" wording no
  longer matches (it stays true for a shown body).

Any other text in the plugin that contradicts this spec is fixed in the same PR and listed in its description.

## Version

`pr-workflow` 0.11.0, marked "(breaking)" in `CHANGELOG.md` because tokens from an older `show` are refused; the
version in `plugin.json`, `marketplace.json` and `CHANGELOG.md` together. If another `pr-workflow` version lands on
`main` first, this PR takes the next minor instead (still marked breaking).

## Acceptance criteria

Times: question at second Q, show at second T.

1. WHEN a non-bot comment was created at or after Q and before T, THEN `show` prints it (`later:`, author, time,
   text), its id is in the token, and `post` with that token doesn't refuse for it.
2. WHEN a non-bot comment is created in second Q, THEN it is in the later set (printed, not blocking).
3. WHEN a non-bot comment, review or review comment is created in second T or later, THEN `post` refuses naming it; a
   new `show` prints it, and `post` with the new token succeeds.
4. WHEN a comment created before T is missing from the token's list, THEN `post` refuses naming it (`not shown`).
5. WHEN a listed comment is deleted between `show` and `post`, THEN `post` refuses (exit 2) naming its id.
6. WHEN a comment of the shown set is edited in second T or later, THEN `post` refuses naming it.
7. WHEN the token's list is malformed (for example `~c10/../x`), THEN `post` exits 1 with `bad token` and makes no API
   call with it.
8. WHEN the token has no `~`, THEN `post` exits 1 and says to show again.
9. WHEN the shown text (of a comment, review or review comment) links to a comment, review or review comment on the same item (`/issues/N` or `/pull/N`, each
   anchor form of section 2), THEN `show` prints it as `linked:`, and a body naming a hash that appears only in it is
   accepted.
10. WHEN the shown text links to a comment created before Q, THEN it is printed and listed; an edit of it at or after
    T refuses.
11. WHEN the body names a hash that appears only in a later (not linked) comment, or nowhere `show` printed, THEN
    `post` refuses.
12. WHEN the shown text links to a comment on another item or repo, THEN it isn't printed and its hashes don't count.
13. WHEN the shown text links to an id that isn't on the item, THEN `show` prints `linked comment not found: <url>`,
    the token doesn't list it, and its hashes don't count.
14. WHEN a shown review comment's own review approves, requests changes or has a body, THEN `post` refuses, whether it
    was submitted before or after the show (W4, unchanged); an empty `COMMENTED` own review is neither printed in the
    later set nor blocking.
15. WHEN the shown thing is the body (even one that links a comment on the same item), THEN `show` prints no later
    or linked comments, the token ends in `~`, and `post` behaves as today (comments before the show neither printed
    nor blocking; hashes only from the body's text); a body token with a non-empty list is `bad token`.
20. WHEN a review submitted between Q and T carries an inline comment whose `created_at` is before Q, THEN `show`
    prints that comment as `later:` and lists it, and `post` refuses a token that doesn't list it.
16. WHEN a bot comments after the question, THEN it is neither printed nor listed nor blocking.
17. WHEN siblings exist, THEN they print as today (`same review:`), aren't in the later set, and follow today's rules.
18. `--ack` accepts a newer post for the owner as today, and refuses anything else as today.
19. The advisory passages in `pr-orchestrator` and `pr-intake` state the rules of section 4.

**Unchanged:** bot filtering, W4, the sibling rules, edits of the item body and the shown text, the closing lines, the
`--ack` rule, exit codes, no label changes; the existing tests keep their meaning (moves in the plan).

## Out of scope

- Links to other items or repos (decision 4).
- Telling an agent's comment from the owner's own words: an agent's reply can change the answer, so it is shown, not
  skipped.
- Moving `is_owner_post` into a shared file (#55's analysis); whichever change lands second rebuilds on the other.
- The shown-body route beyond the token format (#54's overturn uses it unchanged).
- Siblings the shown text doesn't link, hit by list lag or deleted after the show: they stay exempt as today (a
  review is submitted as one unit). A linked sibling is in the linked set, so its deletion refuses (§3.3).

## Questions

None open: decisions 1–6 are the owner's (link above). Calls made within them, listed again in the PR: the output
labels `later:` / `linked:` / `linked comment not found:` and the kind names; one entry printed once when both later
and linked; inline comments of a later review join the later set whatever their own time; a linked sibling or own
review is listed but not printed twice; the token check order; the old-token refusal is exit 1 (a usage error:
nothing on the item changed); the "next minor" fallback for the version.

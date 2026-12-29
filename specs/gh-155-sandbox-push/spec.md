# Spec: an author in the sandbox pushes by itself, and the local check runs outside (#155)

- **Item:** https://github.com/mnemcik/claude-marketplace/issues/155
- **Version:** `pr-workflow` 0.33.0. Size: **M**, one pull request.
- **Based on:** `main` at `81db627` (0.32.0). Paths are under `plugins/pr-workflow/`.

## Cause

A `pre-push` hook runs inside the session's sandbox, as part of the session's `git push`. The check it starts can't read
its private list there, so it refuses. The list must stay hidden, so the check has to run outside the sandbox, on commits
that the author hands over as data.

`pr-identity run` already has a process outside the sandbox for each author: the helper that renews the App tokens. It
starts before Claude Code, holds the push credential, and ends with the session. It gets one more duty.

## What changes

**R1. A new key in the sandbox file: `push_check`.** The absolute path (or `~/…`) of an executable that is called like
git's `pre-push` hook: the remote's name and address as arguments, one line per ref on standard input, in a git repository
that has the commits. Exit 0 lets the push through; anything else refuses it. Without the key nothing changes: authors
push with `git push` as today.

**R2. The start is refused** when the check isn't a regular file of the owner's or root's that can be run, when others can
write to it, or when the start folder, the checkout, an added folder or a `write` entry meets it or a link on the way to
it. It is compared in the same way as the plugin's own code is today.

**R3. `pr-identity push BRANCH`,** run by the author in its checkout, is the only way to push while `push_check` is set.
It writes one request, a plain file with the repo, the branch and a git bundle of the branch's commits, into the session's
request folder, waits for the answer and prints it. Exit 0: pushed. Exit 1: not pushed, with the reason. It can only
create a branch or move it forward. It never forces, and it pushes no tag. A branch in the fork is deleted with
`pr-identity fork -- gh api -X DELETE …`, which sends no content.

**R4. The request folder** is made by `pr-session` for each start, for the owner only, beside the plugin's state folder and
not in a temporary folder. It is the one folder this adds to what the session can write. The answers go into the
identity's folder, which the session can read and not write.

**R5. The helper treats a request as data from a stranger.** For each one:

1. It accepts only a regular file, no link and no pipe, copies it once into a folder that the session can't write, up to
   100 MB, and works from the copy.
2. The repo must be one of the author or intake repos, and the branch a valid name. The address is built from the settings
   (`fork_owner`), never taken from the request.
3. It makes an empty repository of its own, with no template and no hook, and with none of the machine's or the user's git
   settings. It fetches the repo's default branch and the fork's branches from GitHub, then the one branch from the
   bundle, with git's object checks on. No git command runs in the author's checkout, and nothing is read from it: no
   hook, setting, attribute or script.
4. It runs `push_check` there, without a token, and with a clean environment: only `HOME`, `PATH`, the locale and
   `XDG_CONFIG_HOME`, as they were when the session started.
5. Only on exit 0 it pushes exactly the commit that was checked, with the push App's token, to that branch of the fork.

A failure at any step, a time limit included (5 minutes for the check), refuses the push. A request is handled beside the
token renewal, so one that hangs can't stop it.

**R6. What the author sees of a refusal.** The check's standard output, at most 10 lines of 200 printable characters, and
the number of further lines. Its error output is never shown, only that there was some. The README states the contract: a
check prints to standard output only where something was found and of what kind, never the text that matched or the entry
it matched. A hook that prints its findings to the error output, as most do, therefore gives away nothing by default.

**R7. git itself gets no push credential** while `push_check` is set: the credential helper refuses every request, and the
file that it read the token from isn't written. A plain `git push` then fails also in a clone that has no hook. Fetching
isn't affected, because the repos are public.

**R8. Texts.** `whoami` prints `push: pr-identity push BRANCH` when this session was started with a check. `pr-author` part
4 says to push that way when that line is there, and how to delete the branch after the merge. The README describes the
key, the contract, the setup and the known limits below.

## Does it change what an author can read, or who pushes?

Stated plainly, because the triage makes the owner's look at the spec depend on it
(https://github.com/mnemcik/claude-marketplace/issues/155#issuecomment-8163656218):

- **What an author can read:** no file or folder becomes readable. But the author **learns** something new: whether the
  check refused, and where. For text it wrote itself, a place tells it that this text is on the list.
- **Who pushes, with which identity:** the same push App, with the same token and rights, to the same forks. What changes
  is the process: the helper runs `git push`, no longer the session.
- **Exceptions from the sandbox:** no command of the session gets one. But a process outside now acts on what the session
  hands it. The agreement on the sandbox says that the work stops and comes back to the owner when anything besides the
  container script needs an exception (https://github.com/mnemcik/consigliere/issues/456#issuecomment-8130917169). By the
  letter this isn't one. It is close enough that whoever decides should know.

## Acceptance criteria

- **AC1.** WHEN `push_check` is set and exits 0, THEN `pr-identity push` puts exactly the checked commit on the fork's
  branch.
- **AC2.** WHEN it exits with anything else, is missing, can't be run or takes too long, THEN nothing is pushed, and the
  author gets exit 1 with a reason.
- **AC3.** WHEN the checkout has hooks, git settings, attributes or filters that would run a program, THEN none of them
  runs outside the sandbox.
- **AC4.** WHEN the request is a link, a pipe, too large, not a bundle, holds another ref, or names another repo or a bad
  branch, THEN it is refused, and the answer holds no content of any file.
- **AC5.** WHEN the check writes to its error output, or prints control characters or more than 10 lines, THEN the author
  sees none of the first and only the cleaned, cut form of the second.
- **AC6.** WHEN the check lies in, or is reached through, a folder that the session can write, THEN no author starts.
- **AC7.** WHEN `push_check` is set, THEN a plain `git push` to the fork gets no credential.
- **AC8.** WHEN `push_check` isn't set, THEN pushes, the credential helper and `whoami` are as before.
- **AC9.** WHEN a request hangs, THEN the tokens are still renewed, and the next request is handled after the time limit.
- **AC10.** WHEN the fork's branch has moved, THEN the push is refused with that reason, and nothing is forced.
- **AC11.** By hand, before the merge: one real author session in the sandbox pushes this way, and one push with a made-up
  listed word is refused. A session in the sandbox can't start another one, so the maintainer side does this.

AC1 to AC5 and AC7 to AC10 are test cases beside those of `pr-identity`; AC6 is in `tests/test-author-sandbox.sh`.

## Known limits (into the README's "Known gaps")

- **It guards against mistakes; it is no wall.** `pr-identity fork -- gh …` still needs the push App's token, so the
  session can read that token and could push with it on purpose, past the check.
- **A session can probe the list:** it can push guesses and see which are refused. The limit of 10 lines slows that down.
  Any check whose verdict the author sees has this.
- **What the check loads is up to the owner.** Libraries or lists in a folder that authors can write can be changed by
  them; the launcher looks only at the file named in `push_check`.
- Each push fetches the repo anew.

## Setup after the release

1. Put the check, and everything it loads, in a folder that no author can write: not in the workspace that authors start
   in, nor in a checkout.
2. Name it in the sandbox file as `push_check`.
3. Authors started after that push by themselves. Those that run already go on as they began.

## Not taken

- **A second command that runs outside the sandbox,** like the container script. It is a new exception, and the script would
  have to defend itself against the arguments and the environment that the session gives it. The helper gets nothing from
  the session but one file.
- **Letting the check read its list inside the sandbox:** it hands the list to the session.
- **Fetching from the author's checkout outside the sandbox:** git then reads that repository's settings outside. A bundle
  is only data.
- **The orchestrator pushes, for good:** each push waits for it, and an author without one can't push.

## Related issues

Searched: the titles of all open issues and of those closed in the last 90 days in `mnemcik/claude-marketplace`,
`mnemcik/consigliere`, `mnemcik/cg-extensions` and `mnemcik/cg-extensions-registry`; all their issues for the words of this
item (pre-push, private data, push token, sandbox push, exclusions); and the links to and from this issue. No other tracker
was searched.

| Issue | In common | What happens to it |
|---|---|---|
| mnemcik/consigliere#456, open: author sessions with their own identity, in the sandbox | this item closes a gap of its step 3; until then the orchestrator pushes | own item; the interim way ends once this is installed and set up |
| mnemcik/claude-marketplace#27, open: text posted to the repos isn't checked | the same kind of check, for posts instead of pushes; its hook has to deal with the same hidden list | own item; it can use the same contract for the output |
| mnemcik/claude-marketplace#148, open: what the sandbox knowingly leaves open | same launcher, and its list of known gaps | own item; a hard link to a protected file, handed over as a request, is refused because it is no bundle |
| mnemcik/claude-marketplace#153, open: switching the sandbox on stops running authors | `whoami` reads the settings fresh there | own item; here `whoami` goes by how the session was started, so a later change of the key stops nobody |
| mnemcik/claude-marketplace#156, open: authors share one temporary folder | request files could collide there | own item, next; the request folder isn't in the temporary folder and is made for each start, so nothing here has to be undone |
| mnemcik/claude-marketplace#157, open: gaps in reading the start folders | same script | own item; no file in the start folder changes its meaning |
| mnemcik/claude-marketplace#152, open: the container script takes over `GIT_*` variables | git outside the sandbox with a caller's variables | own item; R5 starts git without them |

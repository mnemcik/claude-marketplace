# Spec: an author in the sandbox pushes by itself, and the local check runs outside (#155)

- **Item:** https://github.com/mnemcik/claude-marketplace/issues/155
- **Version:** the next minor version of `pr-workflow`, 0.34.0 as things stand. Size: **M**, one pull request.
- **Based on:** `main` at `74a4647` (0.33.0). Paths are under `plugins/pr-workflow/`.

## Cause

A `pre-push` hook runs inside the session's sandbox, as part of the session's `git push`. The check it starts can't read
its private list there, so it refuses. The list must stay hidden, so the check has to run outside the sandbox, on
commits that the author hands over as data.

`pr-identity run` already has a process outside the sandbox for each author: the helper that renews the App tokens. It
starts before Claude Code, holds the push credential, and ends with the session. It gets one more duty.

## What changes

**R1. A new key in the sandbox file: `push_check`.** The absolute path (or `~/…`) of an executable that is called like
git's `pre-push` hook: the remote's name and address as arguments, one line per ref on standard input, in a git
repository that has the commits. Exit 0 lets the push through; anything else refuses it. Without the key authors push
with `git push` as today.

**R2. The check is out of the author's reach.** The start is refused when it isn't a regular file of the owner's or
root's that can be run, when others can write to it, or when the start folder, the checkout, an added folder or a
`write` entry meets it or a link on the way to it. It is compared in the same way as the plugin's own code is today. The
Edit tool gets a deny rule for it, as written and by its real path, because the sandbox holds commands only.

**R3. `pr-identity push BRANCH`,** run by the author in its checkout, is the way to push while `push_check` is set.

- It writes one request, waits for the answer and prints it. A request is one plain file: a line with the repo, the
  branch and the commit, then a git bundle of the branch's commits that the repo's default branch, as last fetched,
  doesn't have. When there are none, as in a claim before any work, there is no bundle.
- Exit 0: the branch in the fork is at that commit, also when it was there already, so a push that was cut off can
  simply be repeated. Exit 1: it isn't, with the reason. Exit 2: nobody can tell yet, because the connection or the time
  ran out during the push, or the wait ended before the answer; the author repeats the push with the same commit before
  it changes anything. When the branch is there already, no check runs, so a repeat costs nothing.
- It can only create a branch or move it forward. It never forces, and it pushes no tag. A branch in the fork is deleted
  with `pr-identity fork -- gh api -X DELETE …`, which sends no content.
- The helper has 8 minutes for a request, from when it takes it. The command waits up to 9 minutes from writing it, and
  the author calls it with a time limit of 10. Stopping the wait takes back a request that wasn't taken yet; one that
  was taken runs to its end. Taking and taking back are each one rename, so only one of them can succeed.

**R4. Two folders for each start and each resume,** made by `pr-session` for the owner only, beside the plugin's state
folder and not in a temporary folder:

- **The request folder** is the one folder this adds to what the session can write.
- **The work folder** holds everything the helper and the check write while they handle a request: the request's copy,
  the repository, the check's temporary files and all of its output. No author in the sandbox can read it, whether or
  not its own sandbox file has the key: the folder that holds all work folders is denied to commands and to the Read
  tool, and `whoami` tries it like the protected places. Unlike those, it is never searched for links at a start,
  because what lies in there comes from requests and checks, and must not stop or change another author's start.

`pr-identity run` gets both paths and the check's path from the launcher, also in the printed command, and reads
`push_check` from the sandbox file itself. It refuses to start when the two don't agree, when the key is set and a
folder is missing, or when a running session uses the folders already; which one does is noted in the work folder, where
no session can change it. The launcher's hint after a failed start fits that. The answers go into the identity's folder,
which the session can read and not write. A request and what was made for it are deleted once it is answered, both
folders when the session ends. A later start removes folders older than a day whose session doesn't run, so a printed
command is good for a day.

**R5. The helper treats a request as data from a stranger.** For each one, in order, one at a time:

1. It takes only names of a fixed form. It first moves the request into the work folder, where the session can't put
   another file in its place, and then takes only a regular file, no link and no pipe. It copies it once, up to 100 MB,
   and works from the copy. Whatever it can't use gets the same answer and is deleted, a folder with closed
   subfolders too; what can't be moved or deleted is passed over from then on.
2. The repo must be one of the author or intake repos, the branch a valid name, and the commit a full hash. The address
   is built from the settings (`fork_owner`), never taken from the request.
3. It makes an empty bare repository of its own, with no template and no hook. Its git has an empty home and config
   folder, no machine-wide settings and none of the caller's `GIT_*` variables. It keeps the usual proxy and certificate
   variables of the environment (`HTTPS_PROXY`, `NO_PROXY`, `SSL_CERT_FILE` and the like), which are never shown. It
   fetches the repo's default branch (`refs/remotes/origin/…`) and the fork's branches (`refs/remotes/fork/…`) from
   GitHub, without tags, then from the bundle, which must hold exactly one ref, that one to `refs/heads/BRANCH`, with
   git's object checks on for the bundle only. The commit has to be there then. No git command runs in the author's
   checkout, and nothing is read from it: no hook, setting, attribute or script.
4. It runs `push_check` there with `fork` and the fork's address, and the line git would give it (zeros for a new
   branch). The check gets no token and a clean environment: only `HOME`, `PATH`, the locale and `XDG_CONFIG_HOME`, as
   they were when the session started, `GIT_DIR` for the bare repository, and a `TMPDIR` in the work folder.
5. Only on exit 0 it reads the push App's current token and pushes exactly the commit that was checked to that branch of
   the fork. When the push fails, it looks up where the fork's branch is: exit 0 when it is at the commit, exit 1 only
   when git or GitHub rejected the push, else exit 2, because GitHub may still finish it.

Every step has a time limit (the check 5 minutes), at which all processes of the step are ended; those that a finished
step leaves behind are ended too. A process that moves itself out of the step's process group isn't found, but the
answer doesn't wait for it. A failure at any step refuses the push. Requests are handled beside the token renewal, so
one that hangs can't stop it. When the session ends, a request that is still going is ended before the tokens are
revoked.

With `push_check` set, no author starts without `perl`, which ends a step's processes, or with a git older than 2.46,
which skips the object checks for bundles without a word.

**R6. What the author learns of a refusal** is only that something was found, and in which commit and file.

- The check may name places on its standard output, one per line: a commit, a tab, and a path or the word `message`. The
  helper shows a line only when it names a commit of this push, and a path that this commit changes. Everything else,
  and all of its error output, is dropped. So also a check that prints the words it found gives none away.
- **A commit of this push** is one that no fetched branch of the repo or the fork has. A merge commit changes the paths
  that differ from all its parents. A path with a control character is never shown.
- At most 10 places are shown. **Every refusal by the check ends with the same sentence,** that there may be more, so it
  doesn't tell whether there are. Only the first megabyte of the output is looked at.
- **After 5 refusals by the check, the session can't push any more:** the helper refuses every request without running
  it, and the author asks the orchestrator, or without one the owner. They look at the commits outside the sandbox and
  push them, or start a new author. Nothing in the session can reset the count.
- **A check counts as a refusal from the moment it starts,** and only exit 0 takes that back. So one that runs out of
  time, is ended or can't be run counts too, and an author can't use such an end to learn more without it being counted.

**R7. git itself gets no push credential** while `push_check` is set: the credential helper refuses every request, and
the file that it read the token from isn't written (the helper reads the token where `gh` does). A plain `git push` then
fails also in a clone that has no hook. Fetching isn't affected, because public repos ask for no sign-in, and private
ones don't work with this identity anyway.

**R8. Texts.** `whoami` prints `push: pr-identity push BRANCH` when this session was started with a check. `pr-author`
part 4 says to push that way when that line is there, with which time limit, what to do after a refusal, and how to
delete the branch after the merge. The README describes the key, the contract, the setup and the known limits below.

## Does it change what an author can read, or who pushes?

Stated plainly, because the triage makes the owner's look at the spec depend on it
(https://github.com/mnemcik/claude-marketplace/issues/155#issuecomment-8163656218):

- **What an author can read:** no file or folder becomes readable. But the author **learns** something new: whether the
  check refused, and in which commit and file. For text it wrote itself, that tells it that something in this file is on
  the list, and a push that goes through tells it that nothing in it is. With fewer than 10 places shown, the files that
  aren't named are ruled out too.
- **Who pushes, with which identity:** the same push App, with the same token and rights, to the same forks. What
  changes is the process: the helper runs `git push`, no longer the session.
- **Exceptions from the sandbox:** no command of the session gets one. But a process outside now acts on what the
  session hands it. The agreement on the sandbox says that the work stops and comes back to the owner when anything
  besides the container script needs an exception
  (https://github.com/mnemcik/consigliere/issues/456#issuecomment-8130917169). By the letter this isn't one. It is close
  enough that whoever decides should know.

## Acceptance criteria

- **AC1.** WHEN `push_check` is set and exits 0, THEN `pr-identity push` puts exactly the checked commit on the fork's
  branch.
- **AC2.** WHEN it exits with anything else, is missing, can't be run or takes too long, THEN nothing is pushed, and the
  author gets exit 1 with a reason.
- **AC3.** WHEN the checkout has hooks, git settings, attributes or filters that would run a program, THEN none of them
  runs outside the sandbox.
- **AC4.** WHEN the request is a link, a pipe, too large, damaged, holds a malformed object, holds another ref or
  commit, or names another repo or a bad branch, THEN it is refused, and the answer holds no content of any file; for a
  file that can't be used it is always the same.
- **AC5.** WHEN the check prints a word it found, on either output, or a commit or path that isn't in the push, THEN the
  answer holds none of it. WHEN it names 10 places or more, THEN 10
  are shown, and the answer is the same for 10 and for 11.
- **AC6.** WHEN the check lies in, or is reached through, a folder that the session can write, THEN no author starts;
  and the session's settings deny the Edit tool the check's file.
- **AC7.** WHEN `push_check` is set, THEN a plain `git push` to the fork gets no credential.
- **AC8.** WHEN `push_check` isn't set, THEN pushes, the credential helper and `whoami` are as before, but for
  the one place more that `whoami` tries.
- **AC9.** WHEN a request hangs, THEN the tokens are still renewed, and the next request is handled after the time
  limit.
- **AC10.** WHEN the fork's branch has moved, THEN the push is refused with that reason, and nothing is forced.
- **AC11.** WHEN the branch has no commit of its own yet, THEN it is created in the fork. WHEN the commit is there
  already, THEN the answer is exit 0.
- **AC12.** WHEN the token is renewed while the check runs, THEN the push uses the new one.
- **AC13.** WHEN the check has refused 5 times in a session, THEN every further request is refused without running it. A
  check that ran out of time or was ended counts.
- **AC14.** WHEN a check leaves a process behind, THEN the answer still comes within the time limit.
- **AC15.** WHEN the check writes a temporary file or prints a word, THEN that lies only in the work folder, the
  session's settings deny commands and the Read tool the folder above it, and `whoami` fails when it can be read.
- **AC16.** WHEN GitHub took the push and the step still failed, THEN the answer is exit 0. WHEN the time or the
  connection ran out and the branch isn't at the commit, or the fork can't be read, THEN it is exit 2.
- **AC17.** WHEN the folders are missing or in use, or the key changed after the launcher looked, THEN `run` starts
  nothing.
- **AC18.** WHEN a work folder holds links, closed folders or files that come and go, THEN another author still starts,
  with the same protected places as without them.
- **AC19.** By hand, before the merge: one real author session in the sandbox pushes this way, and one push with a
  made-up listed word is refused. A session in the sandbox can't start another one, so the maintainer side does this.

AC1 to AC5, AC7 to AC14, AC16 and AC17 are test cases beside those of `pr-identity`; AC6, AC15 and AC18 are in
`tests/test-author-sandbox.sh`.

## Known limits (into the README's "Known gaps")

- **It guards against mistakes; it is no wall.** `pr-identity fork -- gh …` still needs the push App's token, so the
  session can read that token and could push with it on purpose, past the check.
- **A session can still probe the list, within limits:** with guesses in separate files, 5 refused pushes confirm at
  most 50 guesses, a push that goes through rules out everything in it, and so does a refusal with fewer than 10 places
  for what it doesn't name. A resumed or new session counts from the start. Any check whose verdict the author sees has
  this.
- **What the check loads is up to the owner.** Libraries or lists in a folder that authors can write can be changed by
  them; the launcher looks only at the file named in `push_check`.
- **What the check starts and what it writes elsewhere** is up to the owner too: a list entry in an argument, or in a
  file outside its `TMPDIR`, may be seen by other processes. The contract in the README forbids both.
- **A proxy or certificate named only in git's settings** isn't used for these pushes; the variables are.
- Each push fetches the repo anew.

## Setup after the release

1. Put the check, and everything it loads, in a folder that no author can write: not in the workspace that authors start
   in, nor in a checkout.
2. Name it in the sandbox file as `push_check`.
3. The check's output has to name places as in R6; one that prints something else still refuses, but the author then
   isn't told where.
4. Let authors that `pr-workflow` 0.33.0 or older started end before the key is added. Those versions refuse a sandbox
   file with a key they don't know, so the authors would stop at their next compaction, and they aren't kept out of the
   work folders. Authors of the new version go on as they began.

## Not taken

- **A second command that runs outside the sandbox,** like the container script. It is a new exception, and the script
  would have to defend itself against the arguments and the environment that the session gives it. The helper gets
  nothing from the session but one file.
- **Letting the check read its list inside the sandbox:** it hands the list to the session.
- **Fetching from the author's checkout outside the sandbox:** git then reads that repository's settings outside. A
  bundle is only data.
- **The orchestrator pushes, for good:** each push waits for it, and an author without one can't push.

## Related issues

Searched: the titles of all open issues and of those closed in the last 90 days in `mnemcik/claude-marketplace`,
`mnemcik/consigliere`, `mnemcik/cg-extensions` and `mnemcik/cg-extensions-registry`; all their issues for the words of
this item (pre-push, private data, push token, sandbox push, exclusions); and the links to and from this issue. No other
tracker was searched.

| Issue | In common | What happens to it |
|---|---|---|
| mnemcik/consigliere#456, open: author sessions with their own identity, in the sandbox | this item closes a gap of its step 3; until then the orchestrator pushes | own item; the interim way ends once this is installed and set up |
| mnemcik/claude-marketplace#27, open: text posted to the repos isn't checked | the same kind of check, for posts instead of pushes; its hook has to deal with the same hidden list | own item; its answers to a session meet the same question of what a refusal may tell |
| mnemcik/claude-marketplace#148, open: what the sandbox knowingly leaves open | same launcher, and its list of known gaps | own item; a hard link to a protected file, handed over as a request, is refused because it is no bundle |
| mnemcik/claude-marketplace#153, open: switching the sandbox on stops running authors | `whoami` reads the settings fresh there | own item; here `whoami` goes by how the session was started, so adding the key later stops no author of the new version; older ones have to end first (Setup, 4) |
| mnemcik/claude-marketplace#156, closed: authors share one temporary folder | request files could collide there | done in 0.33.0; the two folders of R4 aren't in the temporary folder, and nothing there changes |
| mnemcik/claude-marketplace#157, open: gaps in reading the start folders | same script | own item; no file in the start folder changes its meaning |
| mnemcik/claude-marketplace#152, closed: the container script takes over `GIT_*` variables | git outside the sandbox with a caller's variables | done in `independent-review` 0.8.0; R5 starts git without them |

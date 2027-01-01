# Spec: an author in the sandbox pushes by itself, and a hook runs the local check outside (#155)

- **Item:** https://github.com/mnemcik/claude-marketplace/issues/155
- **Version:** the next minor version of `pr-workflow`, 0.34.0 as things stand. Size: **M**, one pull request.
- **Based on:** `main` at `74a4647` (0.33.0). Paths are under `plugins/pr-workflow/`.
- **Replaces** the text agreed in https://github.com/mnemcik/claude-marketplace/issues/155#issuecomment-8261634746. The
  owner chose the hook in https://github.com/mnemcik/claude-marketplace/issues/155#issuecomment-8265836871, on the
  analysis beside this file (`analysis.md`).

## Cause

A `pre-push` hook runs inside the session's sandbox, as part of the session's `git push`. The check it starts can't read
its private list there, so it refuses. The list must stay hidden, so the check has to run outside the sandbox, on
commits that the author hands over as data.

Claude Code runs a plugin's hooks outside the sandbox. A hook that runs after a Bash command can take what the command
left in the author's temporary folder, check it, push it and add its answer to the command's output. A trial in a real
sandboxed session showed that this works (below, "The trial").

## What changes

**R1. A new key in the sandbox file: `push_check`.** The absolute path (or `~/…`) of an executable that is called like
git's `pre-push` hook: the remote's name and address as arguments, one line per ref on standard input, in a git
repository that has the commits. Exit 0 lets the push through; anything else refuses it. Without the key authors push
with `git push` as today.

**R2. The check is out of the author's reach.** The start is refused when it isn't a regular file of the owner's or
root's that can be run, when others can write to it, or when the start folder, the checkout, an added folder or a
`write` entry meets it or a link on the way to it. It is compared in the same way as the plugin's own code is today. The
Edit tool gets a deny rule for it, as written and by its real path, because the sandbox holds commands only.

**R3. `pr-identity push BRANCH`,** run by the author in its checkout, is the way to push while `push_check` is set. The
command only hands over; the hook of R4 checks and pushes, once the command has ended.

- The command writes one plain file, `pr-push.<ID>`, into the author's `$TMPDIR`: a line with the repo, the branch and
  the commit, then a git bundle of the branch's commits that the repo's default branch, as last fetched, doesn't have.
  When there are none, as in a claim before any work, there is no bundle. The ID is 16 random hex
  digits, new each time.
- It prints one line with the ID, then: nothing is confirmed yet; if no answer of the hook follows, push again, with
  this command alone in its call and not in the background. Its exit code only says whether the file was written.
- The hook's answer starts with one of three texts:
  - **`pushed:`** the branch in the fork is at that commit, also when it was there already.
  - **`not pushed:`** with the reason. A push that got as far as asking GitHub says this only when it has read where the
    fork's branch is.
  - **`not known yet:`** the fork couldn't be read, or the push had begun and then the connection or the time ran out.
    The author repeats the push with the same commit before it changes anything. When the branch is there already, no
    check runs, so a repeat costs nothing.
- **No answer** counts as `not known yet`. When somebody stops the session with `Esc`, the author sees neither an answer
  nor the command's own text, so the skill text says this too (R8).
- A push can only create a branch or move it forward. It never forces, and it pushes no tag. A branch in the fork is
  deleted with `pr-identity fork -- gh api -X DELETE …`, which sends no content.

**R4. The hook,** `PostToolUse` on `Bash` in the plugin's `hooks.json`, with a time limit of 10 minutes.

- **When it acts.** It ends at once, without output, in every session that wasn't started with a check, and after every
  command that neither is `pr-identity push BRANCH` nor printed the line of R3.
- **One exact form.** It takes a push only when the command is exactly `pr-identity push BRANCH`, with spaces around it
  at most. When the line is there but the command is anything else, combined with others for example, the answer is
  `not pushed:` the command has to stand alone in its call. It doesn't try to understand other forms.
- **Only the file of this command.** It takes the file with the ID that this command printed. So a file that was left
  behind is never pushed by a later command. In the background the hook runs at the start, before there is any output:
  the answer is `not pushed:` push again, not in the background.
- **One work folder** for the plugin, for the owner only, beside its state folder and not in a temporary folder. It
  holds everything the hook and the check write. No author in the sandbox can read or change it, whether or not its own
  sandbox file has the key: it is denied to commands and to the Read and Edit tools, and `whoami` tries it like the
  protected places. Unlike those, it is never searched for links at a start, because what lies in there comes from
  pushes and checks, and must not stop or change another author's start.
- **A part of it for each start and each resume.** The launcher makes it, under a new random name, also for a printed
  command. `pr-identity run` notes in it what the hook goes by: the check's path, the identity's folder, the author's
  temporary folder, the repos and `fork_owner` from the settings, the count of refusals (R6), and the environment as it
  was when the session started: `HOME`, `PATH`, `XDG_CONFIG_HOME`, the locale, and the proxy and certificate variables.
  It starts nothing when the check's path that the launcher looked at isn't the one in the sandbox file, or when the
  part is missing or was used by an earlier start. What a push needs lies in a folder inside the part, which is emptied
  after each push and before the next one. A start deletes parts older than a day whose session doesn't run, so a
  printed command is good for a day.
- **What the hook goes by** is the path of that part alone, and everything else it reads there, never from its own
  environment or the settings. It starts the watcher and every step with a cleaned environment and the noted `PATH`. The
  launcher sets the path in the `env` of its `--settings`, where it wins over the settings files that a session might
  change, as 0.33.0 does for `CLAUDE_ENV_FILE`. Without a check it is set to nothing. When something noted is missing,
  nothing is pushed.
- **One push at a time for each session.** A lock is held by the hook and by the watcher of its current step (R5), never
  by the step itself or by what it starts, so it ends with the last of the two. It lies in the part, outside the folder
  that is emptied. A push that finds it taken waits for it.
- **When the session ends,** the helper that `pr-identity run` leaves behind for the tokens first notes the end in the
  part. It notices the end within seconds. From then on no step starts, and the watcher ends the current one. The helper
  takes the lock, deletes the part and then revokes the tokens. It waits 10 seconds at most for the lock; after that it
  only revokes them, and a later start deletes the part.

**R5. The hook treats the file as data from a stranger.** For each push, in order:

1. The ID must have exactly the form of R3, and the temporary folder must be the owner's and no link; otherwise no file
   is touched. It opens the file once, following no link and waiting for no pipe, and goes on only with a regular file
   of up to 100 MB. It copies it into the work folder, deletes the original and works from the copy. Whatever it can't
   use gets the same answer.
2. The repo must be one of the author or intake repos, the branch the one in the command and a valid name, and the
   commit a full hash. The address is built from the settings (`fork_owner`), never taken from the file.
3. It makes an empty bare repository of its own, with no template and no hook. Its git has an empty home and config
   folder, no machine-wide settings and none of the session's `GIT_*` variables. It keeps the usual proxy and
   certificate variables noted at the start (`HTTPS_PROXY`, `NO_PROXY`, `SSL_CERT_FILE` and the like), which are never
   shown. It fetches the repo's default branch (`refs/remotes/origin/…`) and the fork's branches (`refs/remotes/fork/…`)
   from GitHub, without tags, then from the bundle, which must hold exactly one ref, that one to `refs/heads/BRANCH`,
   with git's object checks on for the bundle only. The commit has to be there then. No git command runs in the author's
   checkout, and nothing is read from it: no hook, setting, attribute or script.
4. It runs `push_check` there, called as git does for a push to an address: the fork's address as both arguments, and
   the line git would give it (zeros for a new branch). With the name `fork`, a check would compare with that remote's
   branches and look at far more commits when the fork is behind. The check gets no token and a clean environment: only
   `HOME`, `PATH`, the locale and `XDG_CONFIG_HOME`, as noted at the start, `GIT_DIR` for the bare repository, and a
   `TMPDIR` in the work folder.
5. Only on exit 0 it reads the push App's current token and pushes exactly the commit that was checked to that branch of
   the fork. When the push fails, it looks up where the fork's branch is: `pushed` when it is at the commit,
   `not pushed` only when git or GitHub rejected the push, else `not known yet`, because GitHub may still finish it.

**Time limits.** The hook gives itself 9 minutes in all, waiting for the lock included, so it answers before Claude Code
ends it. The check has 5 minutes and the push 1. The check starts only when both still fit; otherwise it doesn't
start, nothing is counted, and the author is asked to push the same commit again: with `not pushed:` when the fork was
read, else with `not known yet:`. The same goes for a repo or fork that can't be fetched.

**A watcher for each step.** Each step runs in a process group of its own, under a watcher that leaves the hook's
session (`setsid`). At the step's limit the watcher ends the whole group, and also what a finished step leaves behind. A
process that moves itself out of the group isn't found, but the answer doesn't wait for it.

**When the hook is cut off,** by `Esc` or by a message sent with `Ctrl+Enter`, no further step starts, and the current
one ends by itself or at its limit. At the end of the session it is ended early (R4). So nothing unchecked is ever
pushed; at most a push that had begun after a passed check still arrives. A failure at any step refuses the push.

With `push_check` set, no author starts without `perl`, which the watcher and the lock need, or with a git older than
2.46, which skips the object checks for bundles without a word.

**R6. What the author learns of a refusal** is only that something was found, and in which commit and file.

- The check may name places on its standard output, one per line: a commit, a tab, and a path or the word `message`. The
  hook shows a line only when it names a commit of this push, and a path that this commit changes. Everything else,
  and all of its error output, is dropped. So also a check that prints the words it found gives none away.
- **A commit of this push** is one that no fetched branch of the repo or the fork has. A merge commit changes the paths
  that differ from all its parents. A path with a control character is never shown.
- At most 10 places are shown. **Every refusal by the check ends with the same sentence,** that there may be more, so it
  doesn't tell whether there are. Only the first megabyte of the output is looked at.
- **After 5 refusals by the check, the session can't push any more:** the hook refuses every push without running
  it, and the author asks the orchestrator, or without one the owner. They look at the commits outside the sandbox and
  push them, or start a new author. The count lies in
  the session's part of the work folder and is replaced in one step. When it is missing or can't be written, no check
  runs and nothing is pushed. A commit that is in the fork's branch already is still answered with `pushed:`, because
  that is looked up before the count.
- **A check counts as a refusal from the moment it starts,** and only exit 0 takes that back. So one that runs out of
  time, can't be run, or whose hook was cut off counts too. An author can't use such an end to learn more without it
  being counted; an owner who stops a session during a check uses up one of the 5.

**R7. git itself gets no push credential** while `push_check` is set: the credential helper refuses every request, and
the file that it read the token from isn't written (the hook reads the token where `gh` does). A plain `git push` then
fails also in a clone that has no hook. Fetching isn't affected, because public repos ask for no sign-in, and private
ones don't work with this identity anyway.

**R8. Texts.** `whoami` prints `push: pr-identity push BRANCH` when this session was started with a check. `pr-author`
part 4 says, when that line is there: push that way, alone in its call and not in the background; go by the hook's
answer, not by the exit code; without an answer nothing is confirmed, so push the same commit again; after three tries
without a clear result, or when it was refused and the author can't fix it, ask the orchestrator, or without one the
owner; and how to delete the branch after the merge. The README describes the key, the contract, the setup and the
known limits below.

## The trial

On 2026-12-31 the maintainer side ran a small hook of this kind in a real author session in the sandbox (0.33.0, Claude
Code 2.1.358, macOS), with a made-up check and a list that the session can't read:

| Case | Result |
|---|---|
| A push | The hook ran after the command had ended, reached GitHub and pushed exactly the checked commit, in about 5 seconds. The session got its answer |
| A refusal | Nothing pushed. The session saw the commit and the file, not the word. The command combined with another was refused |
| Cut off during the check, once with `Esc`, once by closing the window | The hook was gone within 2 seconds. Nothing was pushed, and the step ended at its limit. After `Esc` the session saw only Claude Code's notice that the call was stopped |
| In the background | The hook ran once, at the start, without the command's output. Nothing was pushed |

Not tried there: a cut-off during the push itself, Linux, a hook that comes from the plugin's `hooks.json`, and a
command that fails. AC9 covers the first with a test, AC22 the third by hand; the fourth needs no hook, because a push
command that fails has handed nothing over and says so. On Linux only the plugin's tests run.

## Does it change what an author can read, or who pushes?

Stated plainly, because the triage makes the owner's look at the spec depend on it
(https://github.com/mnemcik/claude-marketplace/issues/155#issuecomment-8163656218):

- **What an author can read:** no file or folder becomes readable. But the author **learns** something new: whether the
  check refused, and in which commit and file. For text it wrote itself, that tells it that something in this file is on
  the list, and a push that goes through tells it that nothing in it is. With fewer than 10 places shown, the files that
  aren't named are ruled out too.
- **Who pushes, with which identity:** the same push App, with the same token and rights, to the same forks. What
  changes is the process: the plugin's hook runs `git push`, no longer a command of the session.
- **Exceptions from the sandbox:** no command of the session gets one. But a process outside now acts on what the
  session hands it. The agreement on the sandbox says that the work stops and comes back to the owner when anything
  besides the container script needs an exception
  (https://github.com/mnemcik/consigliere/issues/456#issuecomment-8130917169). By the letter this isn't one. It is close
  enough that whoever decides should know.

## Acceptance criteria

"Handed over" means: by `pr-identity push BRANCH`, alone in its call, in a session started with `push_check`.

- **AC1.** WHEN a branch is handed over and the check exits 0, THEN exactly the checked commit is on the fork's branch,
  and the answer starts `pushed:`.
- **AC2.** WHEN the check exits with anything else, is missing, can't be run or takes too long, THEN nothing is pushed,
  and the answer is `not pushed:` with a reason.
- **AC3.** WHEN the checkout has hooks, git settings, attributes or filters that would run a program, THEN none of them
  runs outside the sandbox.
- **AC4.** WHEN the file is a link, a pipe, too large, damaged, holds a malformed object, holds another ref or commit,
  or names another repo, another branch than the command, or a bad one, THEN it is refused, and the answer holds no
  content of any file; for a file that can't be used it is always the same. WHEN the printed ID has another form, `..`
  in it for example, or the temporary folder is a link, THEN no file is opened or deleted.
- **AC5.** WHEN the check prints a word it found, on either output, or a commit or path that isn't in the push, THEN the
  answer holds none of it. WHEN it names 10 places or more, THEN 10 are shown, and the answer is the same for 10 and for
  11.
- **AC6.** WHEN the check lies in, or is reached through, a folder that the session can write, THEN no author starts;
  and the session's settings deny the Edit tool the check's file.
- **AC7.** WHEN `push_check` is set, THEN a plain `git push` to the fork gets no credential.
- **AC8.** WHEN `push_check` isn't set, THEN pushes, the credential helper and `whoami` are as before, but for the one
  place more that `whoami` tries, and the hook does nothing and prints nothing.
- **AC9.** WHEN the hook is ended during the check or during the push, THEN no later step starts, the current one ends
  by its limit, and the next push of the same commit works once that step has ended. WHEN the session ends then, THEN
  the step is ended before the tokens are revoked.
- **AC10.** WHEN the fork's branch has moved, THEN the push is refused with that reason, and nothing is forced.
- **AC11.** WHEN the branch has no commit of its own yet, THEN it is created in the fork. WHEN the commit is there
  already, THEN the answer is `pushed:` and no check runs.
- **AC12.** WHEN the token is renewed while the check runs, THEN the push uses the new one.
- **AC13.** WHEN the check has refused 5 times in a session, THEN every further push is refused without running it. A
  check that ran out of time, or whose hook was cut off, counts. WHEN the count is missing, THEN nothing is pushed.
- **AC14.** WHEN a check leaves a process behind, THEN the answer still comes within the time limit, and the
  next push isn't held up, also when the process left its group.
- **AC15.** WHEN the check writes a temporary file or prints a word, THEN that lies only in the work folder, the
  session's settings deny commands and the Read and Edit tools that folder, and `whoami` fails when it can be read.
- **AC16.** WHEN GitHub took the push and the step still failed, THEN the answer is `pushed:`. WHEN the time or the
  connection ran out and the branch isn't at the commit, or the fork can't be read, THEN it is `not known yet:`; a clear
  rejection by git or GitHub is `not pushed:` also when the fork can't be read afterwards. WHEN too little time is left
  for the check and the push, or the repo can't be fetched, THEN the check doesn't start and nothing is counted; the
  answer is `not pushed:` only when the fork was read.
- **AC17.** WHEN the key changed after the launcher looked, or the session's part is missing or used, THEN `run` starts
  nothing. WHEN `perl` is missing or git is older than 2.46, THEN no author starts with a check. WHEN the hook's own
  environment has other values than those noted at the start, `XDG_CONFIG_HOME` or `PATH` for example, THEN neither it
  nor the check uses them. The settings that the launcher makes name the part.
- **AC18.** WHEN the work folder holds links, closed folders or files that come and go, THEN another author still
  starts, with the same protected places as without them.
- **AC19.** WHEN the push command is combined with others in one call, or runs in the background, THEN nothing is
  pushed; where the hook sees the command's line or its exact form, the answer says why. WHEN a file was left behind,
  THEN no later command pushes it. WHEN two pushes of one session come at once, THEN the second waits for the first.
- **AC20.** WHEN the check runs, THEN it gets the fork's address as both arguments, the line git gives for that push,
  and only the variables of R5.4, without a token.
- **AC21.** WHEN a push has ended, THEN nothing of it is left in the work folder. WHEN the session ends, THEN its part
  is gone, and a start deletes what a crash left, once it is older than a day.
- **AC22.** By hand, before the merge: in one real author session in the sandbox, with the plugin's own hook, a push
  goes through, a push with a made-up listed word is refused, and a push stopped with `Esc` goes through when it is
  repeated, also when the start folder's settings name another part in their `env`. A session in the sandbox can't start
  another one, so the maintainer side does this.

AC1 to AC5, AC7 to AC14, AC16, AC17 and AC19 to AC21 are test cases beside those of `pr-identity`, with the hook called
as Claude Code calls it; AC6, AC15, AC18 and what the launcher does in AC17 and AC21 are in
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
- **It relies on how Claude Code runs hooks:** outside the sandbox and after the command. If that changes, or hooks are
  switched off, no answer comes and nothing is pushed. Settings that a machine's administrator manages win over the
  launcher's; they can switch hooks off or name another part.
- **A password in a proxy variable** lies in the session's part of the work folder until the session ends, after a crash
  until a later start deletes it. Only the owner can read it there.
- Each push fetches the repo anew.

## Setup after the release

1. Put the check, and everything it loads, in a folder that no author can write: not in the workspace that authors start
   in, nor in a checkout.
2. Name it in the sandbox file as `push_check`.
3. The check's output has to name places as in R6; one that prints something else still refuses, but the author then
   isn't told where.
4. Let authors that `pr-workflow` 0.33.0 or older started end before the key is added. Those versions refuse a sandbox
   file with a key they don't know, so the authors would stop at their next compaction, and they aren't kept out of the
   work folder. Authors of the new version go on as they began.

## Not taken

- **A second command that runs outside the sandbox,** like the container script. It is a new exception, and the script
  would have to defend itself against the arguments and the environment that the session gives it. The hook gets
  nothing from the session but one file and the command's text and output.
- **Letting the check read its list inside the sandbox:** it hands the list to the session.
- **Fetching from the author's checkout outside the sandbox:** git then reads that repository's settings outside. A
  bundle is only data.
- **The orchestrator pushes, for good:** each push waits for it, and an author without one can't push.
- **A second process beside the token renewal,** which waits for requests: the text agreed before. It needs a queue
  beside the token renewal, a folder that the session can write besides its temporary one, waiting times inside one
  another, and a way to take requests back. The hook needs none of these. A folder for each start and a clean end of the
  session are needed either way.
- **One watcher for the whole push,** which would finish it after the hook is cut off: a push that somebody stopped with
  `Esc` would then still go out.

## The code that is there

Commit `a7630ff` on this branch holds unfinished code for the text agreed before. What takes the file, checks and pushes
is taken over, and so are the checks at the start. The second process, the waiting and the request folders go. Its tests
ran once, with 66 of 153 checks failing; what is taken over counts as done only when its tests pass.

## Related issues

Searched: the titles of all open issues and of those closed in the last 90 days in `mnemcik/claude-marketplace`,
`mnemcik/consigliere`, `mnemcik/cg-extensions` and `mnemcik/cg-extensions-registry`; all their issues for the words of
this item (pre-push, private data, push token, sandbox push, exclusions); and the links to and from this issue. No other
tracker was searched.

| Issue | In common | What happens to it |
|---|---|---|
| mnemcik/consigliere#456, open: author sessions with their own identity, in the sandbox | this item closes a gap of its step 3; until then the orchestrator pushes | own item; the interim way ends once this is installed and set up |
| mnemcik/claude-marketplace#27, open: text posted to the repos isn't checked | the same kind of check, for posts instead of pushes, and its agreed design is a hook too | own item; the trial shows that a hook can read the hidden list. Its answers to a session meet the same question of what a refusal may tell |
| mnemcik/claude-marketplace#148, open: what the sandbox knowingly leaves open | same launcher, and its list of known gaps | own item; a hard link to a protected file, handed over in a push, is refused because it is no bundle |
| mnemcik/claude-marketplace#153, open: switching the sandbox on stops running authors | `whoami` reads the settings fresh there | own item; here `whoami` goes by how the session was started, so adding the key later stops no author of the new version; older ones have to end first (Setup, 4) |
| mnemcik/claude-marketplace#156, closed: authors share one temporary folder | the files that are handed over lie there | done in 0.33.0, so no other author's command writes there by chance |
| mnemcik/claude-marketplace#157, open: gaps in reading the start folders | same script | own item; no file in the start folder changes its meaning |
| mnemcik/claude-marketplace#164, open: four small gaps in `pr-session` and the README | same script | own item; nothing here changes it |
| mnemcik/claude-marketplace#152, closed: the container script takes over `GIT_*` variables | git outside the sandbox with a caller's variables | done in `independent-review` 0.8.0; R5 starts git without them |

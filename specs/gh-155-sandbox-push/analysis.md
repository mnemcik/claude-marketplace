---
title: "Analysis — how an author in the sandbox pushes when a local check needs a hidden file"
created: 2026-12-31
item: "https://github.com/mnemcik/claude-marketplace/issues/155"
depth: full
change_size: M
verdict: proceed
---

# Analysis — how an author in the sandbox pushes when a local check needs a hidden file

## In short

- **The problem is real, but smaller than it sounded.** Authors can't push by themselves. The orchestrator does it for
  them, and that works: a push waits about one minute, not several.
- **The agreed spec would solve it.** Its core is right: hand the commits over as a file, check them in a clean
  repository outside the sandbox, push from there. But it runs this in a second process beside the session, with folders
  for requests, waiting times and clean-up after crashes.
- **Recommended: keep the core and the safety rules, and let a hook of the plugin start it.** Claude Code runs hooks
  outside the sandbox already, and a hook can answer the author directly. The second process goes away. About a quarter
  of the unfinished code goes with it; the rest is taken over.
- **Try the hook first,** with a small trial in a real session, before the spec is rewritten. If it doesn't work there,
  leave things as they are and only write today's way down.

## Question

An author session in the sandbox can't push from a clone with a local check before the push, when that check reads a
list the sandbox hides. The check refuses, as it should. How can such an author push by itself, with the check still
running on every push and its list still hidden? This is a "how" item. A spec for it is agreed
(https://github.com/mnemcik/claude-marketplace/issues/155#issuecomment-8261634746), but no analysis had compared the
ways to do it, so "is it worth building" is asked here too.

## Current state (evidence)

**Current.** git runs the check as part of the session's `git push`, so inside the sandbox, where its list can't be read.
Since 2026-12-28 the orchestrator fetches the commit into a clean clone outside, runs the check there and pushes
(https://github.com/mnemcik/consigliere/issues/456#issuecomment-8163593570). Neither the skills nor the README mention
this way.

**What it costs today.** Measured from the forks' activity lists: the time from a commit to its push.

| Pushes | Number | Half took at most | 9 of 10 took at most |
|---|---|---|---|
| before the sandbox (26 to 28 December, 20:00 UTC) | 137 | under 0.1 min | 2.5 min |
| with the orchestrator pushing (from 28 December, 21:00 UTC) | 86 | 1.1 min | 5.1 min |

The times include whatever the author did between commit and push, so the wait for the orchestrator is at most this. The
hour of the change is left out (7 pushes). A few of the 86 may still be an author's own. 79 of them fell into 15 hours.
Each one is also a turn of the orchestrator, the session that is meant to coordinate (its token cost wasn't measured).
And an author without an orchestrator can't push at all.

The check also depends on each clone: `pr-identity checkout` installs no git hook, so a clone that nobody gave the hook to
pushes unchecked.

**What already runs outside the sandbox**
- Claude Code's own documentation: "Command hooks and local MCP servers run outside the sandbox, with the same access you
  have" (https://code.claude.com/docs/en/sandboxing, read 2026-12-31). The README says the same under "Known gaps", 2.
- The plugin has such hooks for author sessions: `hooks/pr-guard.sh` runs before `gh` commands and can refuse one with a
  reason that the author reads; `hooks/done-gate.sh` keeps records in Claude Code's own folder, which is not among those
  the session may write. This session's record is there.
- The agreed spec doesn't name this option. The author before this one noted it
  (https://github.com/mnemcik/claude-marketplace/issues/155#issuecomment-8261890153).

**Tried for this analysis** (macOS, git 2.54, inside the sandbox, in throwaway folders)
1. **The check that is in use here works in a fresh, bare repository** with a clean environment and made-up words: it let
   a clean commit through and refused one with a listed word. Its output held the place and never the word. Setting up
   the repository from GitHub took 2.5 seconds. This was open until now.
2. **Reading an author's clone from outside is safe from programs, but not from redirection.** git's fetch from a hostile
   clone started none of the 15 or so programs its settings and hooks named. But a clone can borrow the objects of another
   repository on the machine, and those commits came along. So the hand-over by a file, as in the agreed spec, is the
   better way: the session makes the file inside the sandbox, so it can hold only what the session can read itself.

**Two flaws in the agreed spec, found on the way**
- It calls the check with the name `fork`. The check in use then skips only commits that some branch of the fork has.
  The fork's `main` is 12 commits behind the repo's today. When no other branch there has them, a push with one new
  commit checks 13 (tried), and it can be refused for a commit that is already public in the repo, and the author sees
  no place, because the spec hides places outside its own commits. Calling it with the address in place of the name
  avoids this: git itself does so for a push to an address, and the check then skips what any remote has.
- The check in use prints its places in another form than the spec wants, so the owner needs a small wrapper around it
  in any case. The spec's setup steps say so, but only in general.

**Couldn't be verified here:** a hook that checks and pushes in a real sandboxed author session, because a session can't
start another one. That it works follows from the documentation (assumption, high). The documentation doesn't say what
happens to a hook's own processes when it is cut off, or when a hook runs for a command in the background. The trial
(under "Options") tries both.

**Expected.** The author pushes with one command, gets the answer there, and learns no more than agreed.
**Unchanged.** Authors without the check push as today. The list stays hidden. The same App pushes to the same forks.

**Recon checked:** the plugin's `pr-identity`, `pr-session`, `author-sandbox.sh`, all hooks and the README; the agreed
spec and the unfinished code at `a7630ff`; the output and the options of the check in use; `independent-review`'s
container script, the one command that runs outside today; the documentation of Claude Code and git. External tools:
GitHub runs no check of the owner's before it accepts a push to a github.com repository, so nothing there replaces a
local one (assumption, high).

## Related issues

**Searched 2026-12-31:** every title of the open issues and of those closed in the last 90 days in
mnemcik/claude-marketplace (85 open, 41 closed), mnemcik/consigliere (160, 88), mnemcik/cg-extensions (49, 26) and
mnemcik/cg-extensions-registry (1, 1); the text of all their issues for "pre-push", "private data", "push token", "sandbox
push", "word list", "hook outside sandbox", "pr-identity" and "private word"; and the links from and to this issue.
Trackers not visible here: searched.

| Issue | What they have in common | What happens to it |
|---|---|---|
| https://github.com/mnemcik/consigliere/issues/456, open: author sessions with their own identity, in the sandbox | This closes a gap of its step 3. It also says that work stops when anything besides the container script needs an exception from the sandbox. | Stays its own item. By the letter a hook is no such exception, because hooks run outside already and no command of the session does. It is close to one, as the agreed spec says of its own way; decision 1 names it. The orchestrator pushes until this is installed. |
| https://github.com/mnemcik/claude-marketplace/issues/27, open: text posted to the repos isn't checked | The same kind of check with the same hidden list, for posts. Its agreed design is a hook of this plugin. | Stays its own item. With the recommendation both use the same way out of the sandbox, so its hook can read the list too. What a refusal may tell an author stays as agreed here. |
| https://github.com/mnemcik/claude-marketplace/issues/148, open: what the sandbox knowingly leaves open | Same list of known gaps; what lies in a folder that the session can write | Stays its own item. A hard link or a link to a protected file, put in place of the hand-over file, is refused because it holds no commits. |
| https://github.com/mnemcik/claude-marketplace/issues/153, open: switching the sandbox on stops running authors | A new key in the sandbox file stops authors of older versions in the same way | Stays its own item. The setup step stays: let older authors end first. |
| https://github.com/mnemcik/claude-marketplace/issues/164 and https://github.com/mnemcik/claude-marketplace/issues/157, open: small gaps in `pr-session` | The agreed spec changes the same launcher | Stay their own items. The recommendation changes the launcher less, and none of their points. |
| https://github.com/mnemcik/claude-marketplace/issues/156, closed: authors share one temporary folder | Hand-over files of two authors could collide in a shared folder | Done. The file goes into the author's own temporary folder, which came with this issue. |
| https://github.com/mnemcik/claude-marketplace/issues/152, closed: the container script takes over `GIT_*` variables | git outside the sandbox with a caller's variables | Done. Its lesson limits the design here: git starts with a clean environment. |

**Looked at, left out:** https://github.com/mnemcik/claude-marketplace/issues/62 (an analysis should try its riskiest
assumption first; the trial here follows that, nothing in the design depends on it);
https://github.com/mnemcik/consigliere/issues/550 and the other "Push check" issues there (they
decide which branch a `git push` may go to, not what it contains); https://github.com/mnemcik/consigliere/issues/500
(git hooks in the sandbox, fixed, another cause); https://github.com/mnemcik/claude-marketplace/issues/8 and
https://github.com/mnemcik/cg-extensions/issues/45 (they would move the whole plugin, this included).

## Validity

| Question | Answer | Evidence |
|---|---|---|
| Does the problem exist? | Yes | the refused push of the first sandboxed author, and the owner's decision that the orchestrator pushes since |
| Is the expected behaviour right? | Yes | the check must run, and its list must stay hidden; the owner decided both |
| Is it still current? | Yes | nothing released since changes it |
| Is it the right problem? | Yes, but smaller than described | the wait is about a minute; what remains is the orchestrator's extra work and authors without one |

**Verdict:** valid

## Options

### Recommended — a hook of the plugin checks and pushes

- **What happens at a push:**
  1. The author runs `pr-identity push BRANCH` in its clone. Inside the sandbox, the command writes the branch's new
     commits into one file in the author's temporary folder.
  2. When the command has ended, the plugin's hook starts outside the sandbox. It takes the file, builds a clean
     repository, runs the check there and, if it passes, pushes exactly that commit to the fork, as the same App.
  3. The hook adds its answer to the command's output: pushed; refused, with the places; or "nobody can tell yet, push
     again".
  4. If the hook didn't run or was cut off, the author still sees the command's own text: nothing is confirmed, the
     command has to stand alone in its call, push again. A repeated push first looks whether the commit is there already.
- **No old file by mistake:** the command prints an ID for its file, and the hook takes only the file with the ID in the
  output it was called for. So a later command never pushes an old file, and a command in the background, whose output
  isn't there yet, should push nothing.
- **The weak point: the hook is cut off,** because somebody interrupts the session or it ends. Claude Code decides that,
  not the plugin. Whatever happens then, nothing unchecked goes out, because the push starts only after the check has
  passed. What can happen is that a checked commit arrives late. To keep a step from running on without a limit, its
  watcher has to be separate from the hook, which the unfinished code doesn't do yet. The next push waits until the old
  step is gone. When the session ends, a step still under way ends by its limit or because its token is revoked.
- **The trial, before anything is built:** the maintainer side runs a small hook in a real sandboxed author session. The
  hook has the separate watcher, and its list of made-up words lies where the sandbox hides it. Four cases: a push, a
  refusal, a hook cut off in the middle of a step (once with `Esc`, once by ending the session), and a command in the
  background. It works when the first two give the right answer, and in the other two nothing unchecked is pushed and
  nothing runs on past its limit.
- **What stays from the agreed spec:** the key `push_check` and the rules for where the check may lie (R1, R2); the file
  as hand-over, only for the author and intake repos, no forced push, no tags (R3); everything about treating the file
  as a stranger's data, with its size limit, git's object checks, time limits and ended processes (R5); what the author
  learns, with 10 places and 5 refusals (R6); no sign-in for a plain `git push` (R7); one work folder that no author can
  read (R4).
- **What goes:** the second process and its queue beside the token renewal, the request folder, taking requests back,
  the nested waiting times, a pair of folders for each start and resume with their clean-up, and the rules for sessions
  that use the same ones.
- **What changes:** the count of refusals lies in a file in the identity's folder, which the session can read and not
  write. It goes up before a check starts and down only when it passes, and pushes of one session run one after the
  other. The check is called with the fork's address in place of the name `fork`.
- **The unfinished code:** the part that takes the file, checks and pushes is taken over (about 100 lines), and so are
  the checks at the start. About a quarter goes: the second process, the waiting and the folders. Its new tests ran
  once, with 66 of 153 checks failing for reasons nobody has looked into.
- **Trade-off:** a new text to agree. The push happens only after the command has ended, so nothing in the same call can
  build on it: the command has to stand alone, and the hook refuses any other form. The answer comes as text, not as an
  exit code. Most of the hard parts of the agreed spec stay: the work folder, the count, the unclear answer, the time
  limits. And that a hook works all the way in a real session isn't proven yet.
- **Wrong choice when:** the hook can't reach GitHub or the list in a real session. The trial shows it.
- **Rabbit holes:** reading every way to write the command. One exact form is taken, all others are refused.

### Alternative — leave it as it is, and write it down (runner-up)

- **What:** the orchestrator goes on pushing. The skills and the README describe it.
- **Trade-off:** almost no work and nothing new outside the sandbox. But each push stays a turn of the orchestrator, and
  an author without one can't push.
- **Wrong choice when:** many authors run at once, or authors are started by hand.
- **Rabbit holes:** none.
- **Wins instead if:** the trial shows that the hook doesn't work, or the owner wants no more code for a wait
  of about a minute.

### Alternative — build the agreed spec

- **What:** the helper process that renews the tokens also takes requests, checks and pushes.
- **Trade-off:** nothing has to be agreed anew, it relies on nothing undocumented, and the command's exit code tells the
  result. But it has more parts that can be left half done: a second process, two folders for each start, requests under
  way when a session ends, and rules for who may use which folder. The hook needs only a smaller form of one of them: a
  step that is under way when it is cut off.
- **Wrong choice when:** something with fewer parts protects as well, as here.
- **Rabbit holes:** crashes in the middle of a request, two sessions using one folder.
- **Wins instead if:** the hook doesn't work in a real session and the owner still wants authors to push by themselves.

### Not proposed

- **A second command that may run outside the sandbox,** like the container script: it is the exception that
  https://github.com/mnemcik/consigliere/issues/456 sends back to the owner, and it gives nothing that the hook doesn't.
- **A local MCP server of the plugin:** it runs outside the sandbox too, and its tool would return the answer directly.
  But it is one more process for each session, needs a program that speaks that protocol, and the plugin has none today.
- **A hook that reads the author's clone directly,** without a file: one step less, but it would read whatever
  repository the clone points to, also one the sandbox hides.
- **Letting authors read the list,** or pushing without the check: the owner decided against both.

## Acceptance criteria

For the recommended option. A new spec takes them over.

- WHEN the check passes, THEN exactly the checked commit is on the fork's branch and the author reads that.
- WHEN the check refuses, is missing, can't run or takes too long, THEN nothing is pushed and the author reads a reason.
- WHEN the hook didn't run or was cut off, THEN the author reads that nothing is confirmed, never that it was pushed.
- WHEN the connection or the time ran out during the push, THEN the answer is "nobody can tell yet". WHEN the push is
  repeated and the commit is there, THEN the answer says so, without a new check.
- WHEN the push command is combined with others in one call, or runs in the background, THEN nothing is pushed. In one
  call, the author reads that it has to stand alone, also when the other command fails.
- WHEN an earlier hand-over file was left behind, THEN no later command pushes it.
- WHEN the hook is cut off during the check or the push, THEN what it started ends by its time limit, and the next push
  works.
- WHEN the clone has hooks or settings that start programs, THEN none of them runs outside the sandbox.
- WHEN the file is a link, too large, damaged, holds something else than one branch, or names another repo, THEN it is
  refused, and the answer holds no content of it.
- WHEN the check prints a word it found, THEN the author doesn't see it; at most 10 places are shown.
- WHEN the check has refused 5 times in a session, THEN every further push is refused without running it. A check that
  ran out of time counts. Several pushes at the same moment don't get past the limit.
- WHEN a push is checked, THEN the check is called with the fork's address as name and address, and git's line for the
  branch.
- WHEN the fork's branch has moved, THEN the push is refused and nothing is forced.
- WHEN the check lies where the session can write, THEN no author starts.
- WHEN `push_check` is set, THEN a plain `git push` gets no sign-in.
- WHEN the check writes a temporary file, THEN no author can read it.
- WHEN a step has ended or its time is up, THEN none of the processes it started in its group is left.
- By hand, before anything is built: the four cases of the trial. Again before the merge: a real author session in the sandbox pushes this way, and a
  push with a made-up word is refused. The maintainer side runs it.
- **Current:** the author's push is refused; the orchestrator pushes.
- **Expected:** the author pushes with one command.
- **Unchanged:** without `push_check`, pushing, `whoami` and the start of an author are as before.

**Change size:** M: one hook, one command, a few checks at the start, with tests, texts, version and changelog; one pull
request. Confirmed.

## Hidden constraints

- **Undoing it:** empty the key, and the orchestrator pushes again.
- **Cut off in the middle:** GitHub either has the commit or not, and a repeated push asks first. A push that is still
  under way can arrive a little later, hence the answer "nobody can tell yet".
- **Security:** the hook acts on one file that the session wrote, and treats it as a stranger's. It never touches the
  clone. The command's permission is settled before the hook runs, because the hook comes after the command. What an
  author can learn stays as agreed.
- **Time:** a few seconds and the check. The hook gets a limit of 10 minutes, the check one of 5. `Esc` in
  the session stops a hook at once, and a message sent with `Ctrl+Enter` leaves it 10 seconds
  (https://code.claude.com/docs/en/hooks, read 2026-12-31). Such a push may have to be repeated.
- **Older versions:** they refuse a sandbox file with an unknown key, so authors started by them end first.
- **Others affected:** authors only. The orchestrator stops pushing for them.

## Open decisions

| # | Decision | Recommended answer | Status |
|---|---|---|---|
| 1 | Which option: the hook, tried first, leaving it as it is, or the agreed spec? With the hook, as with the agreed spec, something outside the sandbox acts on what a session hands it. By the letter that is no exception from the sandbox, but close to one. | The hook. First the trial with its four cases, on the maintainer side. If it works, the agreed spec is rewritten for it and shown to the owner before anything is built. If not, stop and leave things as they are. | decided: as recommended |

## Review

**Review 1**, content `cd2b3423`, 2026-12-31. One independent reviewer, who read the text, the code and the evidence; ran
nothing.
- 1 blocker, 5 should-fix, 3 nits, all worked in. The blocker: the hook was to read the author's clone directly and could
  have published a repository that the session can't read. Now a file is handed over.
- Verified: where hooks run, the test results, the counts and times, the related issues by title.

**Review 2**, content `e7cd2210`, 2026-12-31. Another reviewer, on the changes.
- No blocker, 4 should-fix, 1 nit, all worked in: the push comes after the command; what happens when the hook is cut off
  or a file is left behind; an unsupported sentence about the agreed spec; the MCP server as an option.
- All findings of review 1 confirmed as resolved.

**Review 3**, content `43725b52`, 2026-12-31. Another reviewer, on the changes.
- No blocker, 4 should-fix, 1 nit, all worked in. All four are about a hook that is cut off or a call that fails: the
  trial's cases, the separate watcher, the end of a session, the advice after a failed call.

**Review 4**, content `435c87d5`, 2026-12-31. Another reviewer, on the changes.
- No blocker, 1 should-fix, 1 nit, both worked in: what the trial's hook must have, and the 10 seconds after an
  interruption.

**Review 5**, content `98edf3aa`, 2026-12-31. Another reviewer, on the changes and on whether all parts agree. **Clean:** no
blocker, no should-fix. 1 nit, worked in afterwards: the two ways to interrupt.
- Not verified by any round: how a hook behaves in a real sandboxed session; the check's own script, which is private.

## Verdict

proceed: the item is valid, the owner chose the recommended option, and the trial it rested on worked in all four cases.
It was "needs clarification" until then. The spec beside this file is authoritative from here on.

## Q→A log

- **Which option?** The hook, tried first
  (https://github.com/mnemcik/claude-marketplace/issues/155#issuecomment-8265836871, 2026-12-31).
- **Does a hook work in a real session?** Yes, tried by the maintainer side on 2026-12-31 on macOS; the results are in
  `spec.md`, "The trial". One thing is different from what is written above: after `Esc` the author doesn't see the
  command's own text, only Claude Code's notice that the call was stopped. So the skill text has to say that nothing is
  confirmed then. Not tried: a cut-off during the push itself, Linux, a hook from the plugin's own `hooks.json`.

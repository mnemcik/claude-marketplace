# Spec: the snapshot copy lies in a folder of the script's own

- **Version:** `independent-review` 0.8.0, marked breaking: Python 3 is needed, and the container runtime has to share another folder. Size: **S**, one pull request.
- **Based on:** `main` at `81db627`. The script is `skills/independent-review/scripts/container-test.sh`.
- **Related:** #42 (point 2 is solved here), #14 (one symptom, a copy that stays behind, is solved
  here), #152 (solved here).

## What changes

**R1. The place.** The snapshot copy, its git repository and the empty home lie in `independent-review/snapshots` below
`$XDG_STATE_HOME`, if that is an absolute path, else below `~/.local/state`. The folder is made with mode 700. Each run has a
folder of its own there, `<container name>.<random>`, with the copy in `src` and the empty home in `home`.

**R2. Refusals,** with exit 2 and before the runtime is called: no absolute base folder, or one with a `..` in its path; the folder or the one above it is a
link, isn't the user's, or can be written by others; its path holds a comma, a quote or a control character; it can't be made or
checked; it lies in the checkout. A refused run makes no folder that it would then refuse.

**R3. `--scratch` and `TMPDIR`** no longer say where anything goes. `--scratch` is accepted and prints that it has no effect.

**R4. The copy** is made by a small Python program instead of `tar`:
- every entry is reached through its opened parent folder, on both sides, never through a link and never through `..`;
- it goes by what was opened, not by what was listed, and opening never waits;
- links are copied as links; files and folders below the top keep their permissions (not setuid, setgid and sticky) and times; pipes, sockets and devices are left out;
- every entry of the copy is new: two names that the disk takes for one stop the run;
- a file is read up to the size it had when it was opened;
- an entry that goes or becomes another kind of file meanwhile stops the run;
- every `.git` is left out, at the top and below, so the copy's own repository is the only one in it; one that is spelled
  differently and that the disk takes for a `.git` stops the run.

**R5. Python 3** is needed on the host. It is looked up once, from `/`, and called by its full path. Without it the script exits 3, as without a runtime.

**R6. Cleaning up.** A run removes its folder at its end. `--clean-up` removes a run's containers, then its folders, and prints
each. A folder older than three to four days, longer than any run can take, goes at the next run. A read-only folder in a copy
no longer keeps it there. A folder is renamed before it is removed, so a run that still uses it stops instead of going on with a
part of its copy. A run whose folder is gone exits with 2, at whatever step, and whatever the tests said. `--clean-up` removes the folders also when the runtime is missing or doesn't answer, and then exits with 3 or 1.
No link is followed, and only folders with the script's own form of name are touched.

**R7. In the copy, the host's git runs only `init`, `add` and `commit`,** with its automatic housekeeping off, so no git process
outlives the commit, and without the caller's `GIT_*` variables (#152).

**R8. Texts.** The skill passes no `--scratch` and makes no scratch areas. The README names the folder and Python.

## Why this place

It is out of the way of everything else that uses the temporary folders, only this script writes there, and it lies below the home
folder, which Podman's machine and Docker Desktop share by default. The system doesn't clear it, so the script does (R6).

## Acceptance criteria

1. With `--scratch`, `TMPDIR`, both or neither, the copy lies in the own folder and nothing is made elsewhere.
2. Each refusal of R2 exits 2 and doesn't call the runtime.
3. A folder or file that becomes a link, a pipe or another kind between the look at it and its opening stops the run, and the
   copy holds nothing but the checkout's own files. The test makes the change at a fixed point.
4. A copy has the checkout's files, links, permissions and times, as far as R4 says.
5. Nothing stays behind after a run, and `--clean-up` takes only its own run's folders.
6. The suites pass on macOS (bash 3.2) and in a Debian container, and a real container run works.

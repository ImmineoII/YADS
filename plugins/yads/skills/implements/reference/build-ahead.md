# Build ahead: features of a later group that start now

Read by `implements` in a run of several groups, after `run-branch.md`. The groups are still tested, reviewed and joined one after another; only the building of their features overlaps. *Step*, *arrow* and *heavy overlap* are those of `batch-steps.md`.

## Which features are ready

Before the claim, draw the arrows of `batch-steps.md` (*Plan the steps*, points 2 and 3) once over **all** the picked features. A heavy overlap between two groups points from the earlier group to the later one, whatever the ids.

A feature of a later group is **ready** when all of this holds:

- every feature with an arrow into it is on the run branch, or has left the run and was only an overlap;
- it changes no schema and needs no other file generated on the main checkout (a schema copy, a lockfile): those wait for their group, because the tests hold the main checkout and migrations must stay in order;
- its design is settled: no UI change, or a record that `design-check.md` accepts as it is (its case *a*; with `design: none`, the approved written spec);
- nothing about it must be asked first (an ambiguous spec, a `project-skills` gap).

Print the result with the plan: the features that start now, then those that start after each group, and the reason for each one that waits.

## When they start

- **At the start of the run**, in the same message as the first step of the first group; then each time a build subagent ends, and each time a group is joined, because that makes others ready.
- **At most 4 build subagents at once in the whole run**, or the number the user gives. The current group goes first, then the ready features in run order, those that others wait for before the rest.
- **Not** while a question about a feature on the run branch or on the current group's branch is open.

The current group never waits for a feature of another group: when a report arrives, save it (below), start the next ready feature and go back to the group.

## Build one

1. **Its record**, before its worktree: `<main checkout>/.project/worktrees/ahead-F<n>.md`, git-ignored, by that absolute path.

   ```markdown
   # F392 built ahead
   - run: feat/run-F382, group C
   - branch: feat/F392-…, worktree .project/worktrees/F392-…
   - step base: <full sha of the head of the run branch when it started>
   - state: building | built | waiting (<question, or the file it needs generated>)
   - expected overlaps: <features not joined yet and files, or none>

   ## Report
   <the subagent's whole report: after a compaction it exists only here>
   ```
2. **Its worktree** from the head of the run branch, which is its step base (`batch-steps.md`, *Build a step*).
3. **Its prompt** is that of `batch-steps.md`, *Each prompt*, and says as well: it never borrows the main checkout, and when it turns out to need a generated file it commits what it has, stops and says so; which features being built now, or joined before it, change the same files, so its change there stays small; it runs no test, also when it is the only feature of its group.
4. **When it ends**, check that its worktree is clean and on its branch, save the report, and set the state. An open question is asked at the next pause of the current group, at the latest when its own group starts; the other features go on.

The `in-progress` status is written when its group writes its own (`batch-branch.md`, *Before step 1 is joined*).

## When its group starts

The group starts from the head of the run branch, as always, and its batch record lists the feature with its **own** step base and state. The other features of the group are built as usual; one still `building` is waited for like any other. A step whose features are all `built` is joined at once.

1. **See what moved under it:**

   ```
   comm -12 <(git diff --name-only --no-renames <step base>..<head of the run branch> | sort) <(git diff --name-only --no-renames <step base>..<feature branch> | sort)
   ```

   Leave `.project/` out. Write the files in the record as overlaps, and read what the joined groups changed in them. Look too for a route, type, component or translation key that the feature uses and a joined group renamed or removed (`git grep`).
2. **Join it** as `batch-branch.md`, *Join a step*, says: its step base is an older commit of the same line, so nothing is moved first. What point 1 found is adapted right after the check of the joining, in a fix commit with its `Feature:` trailer.
3. **Test it** with its step. When point 1 listed files, also run the test files that proved the joined features in them.

**The only feature of its group** has no batch branch. In its worktree, with a clean tree, move its commits: `git rebase --onto <head of the run branch> <step base> <feature branch>` (a conflict: the rule of *Join a step*, with the commands of a rebase), and write that head as its step base. Adapt it as above, then run Phase B, starting with the tests of its report.

Delete `ahead-F<n>.md` when the feature is on the run branch.

## When the run does not go as planned

- **The run branch is rebuilt** because a feature left (`run-branch.md`, *Deliver*): start nothing, and let the subagents that are running commit and end. A feature whose step base is then no longer in the run branch is moved when its group starts (`batch-stuck.md`, *A feature that goes on late*, points 2 and 3).
- **The run is held, or delivered without this group:** let the running subagents commit and end, start no other. Branches, worktrees and `ahead-F<n>.md` files stay, and the report names them.
- **A later run finds `ahead-F<n>.md`** for a feature it builds, and no run is using it: the feature counts as built. When its step base is not in the run base (a merge gives commits new hashes), move its commits first: `git rebase --onto <run base> <step base> <feature branch>`, and write the new step base. Then it is joined and tested as above; alone in its run, it goes on with Phase B.
- **State `building` with no subagent** (an interrupted session): a new one finishes it in the same worktree, from its commits.

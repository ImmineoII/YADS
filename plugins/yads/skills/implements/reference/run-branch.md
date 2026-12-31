# Run branch: several groups, one PR

Read by `implements` when the user picked more than one group, and when a record of such a run exists (*Record*); `pr-manager` reads it for a group it reviews and for the run branch it delivers. A run of one group has no run branch and does not need this file.

**The flow:** build group A → test and review it, fix the findings → join it to the run branch → finish building group B from there → test, review, fix, join → … → last group joined → push once, one PR, one CI run. Meanwhile, features of the later groups that nothing holds back are already being built: `build-ahead.md`, read together with this file.

**Nothing is pushed, no PR is opened and no CI runs before the last group is joined.** Until then the local tests and the review of each group are the only checks.

**One claim for the whole run.** Its text names every picked group: `"<ids> in .project/worktrees/<folder>, then <ids>, then <ids>"`. It is never released between two groups, so another session cannot take the run for a dead one.

**The name** is the optional key `branch-run` of `git-flow.md` (`feat/run-<id>` when missing), with `<id>` the lowest feature id of the picked groups. **Its worktree** is `.project/worktrees/run-<id>/`. Right after the claim: `git worktree add --no-track -b <run branch> .project/worktrees/run-<id> <run base>` (`SKILL.md`, *The run base*). When the branch or the folder already exists, stop: see *Resume*.

## Record

`<main checkout>/.project/worktrees/run-<id>.md`, git-ignored, with the `<id>` of the run branch. Write it right after the claim, update it after every action below, read it again after a compaction, and delete it at the clean-up. An earlier run whose PR waits for CI still needs its own file: never write to, rename or delete the record of another run. When a file of this name already exists, stop: see *Resume*.

```markdown
# Queue of this run
- run branch: feat/run-F360
- base: <sha the run branch was created from; after a rebase, the new one>
- head: <sha of the run branch after the last action>
- state: building | delivering | held | merged
- PR: <number, or none>

| Order | Group | Ids | State | Branch | From | Joined head | Reviewed |
|---|---|---|---|---|---|---|---|
| 1 | A Folder access | F360 F361 | waiting, building, joined, held or not built | feat/batch-F360-F361 | <sha> | <sha> | <base>..<head>, reviewers, blocking findings with fix commits and verdicts, follow-ups, layers left to CI |
```

*From* is the head of the run branch when the group started. The *Reviewed* cell can point to a list below the table; it is what the PR's `## Review` section is written from.

## Build a group

- **Its run base is the head of the run branch**, for the first group as for the others. Everything that says "the run base" (the plan, the queue, the step base of step 1, the review range) means that commit: a feature of an earlier group is then already finished there, with its code and its records. The run branch does not move while a group is built. A feature that was built ahead keeps the older head it started from as its step base.
- **Its branch** is the usual one: a batch branch, or the feature branch of a group of one feature. Phases A and B are unchanged, except that a build subagent builds each feature, also the only one of a group; that one then goes through Phase B in its own worktree, starting with the tests of its report.
- **A batch already started, picked with other groups,** is the first group. The run branch is then created from the base in its batch record, so that it can fast-forward. When it already has a PR, finish and merge it as a run of its own first, and make the run branch for the other groups after that.
- **A dependency outside the run with an open PR** cannot be built in a run of several groups, because its branch is not the run base: that feature is not built, and the report says so.
- **A defect in the code of an earlier group** is fixed on the branch of the group being built, in a commit of its own with the trailer `Feature: F<n>` of the feature it serves. The review of this group covers it.

## Review and join a group

1. Start no reviewer yourself. Hand the group's branch to `pr-manager` as a **group of a run** (its *A group of a run*), with the range `<From>...HEAD`, the full runs still owed and the records to write. It does its step 1 on that range (review beside the full tests, fixes), then the **re-check of the fixes at once** (reading their patches, no `code-review`), because no gate will run beside it, then its step 2 for the features of the group (Phase C), and stops: no push, no PR, no merge, no clean-up. It returns the reviewed base and head, the findings with their verdicts, the follow-ups and the layers left to CI, for the record.
2. **Join only what passed:** every blocking finding is `fixed` or accepted by the owner, and no test fails. A finding still open, or a stuck feature, is asked first, as for any batch.
3. In the run worktree, with a clean tree and `HEAD` at the recorded head: `git merge --ff-only <group branch>`. The group started from this head, so it always fast-forwards: no merge commit (the PR is a rebase merge, which refuses one), no conflict, and the joined code is exactly the code that was tested and reviewed, so it is not reviewed a second time. When git refuses, something moved the run branch: stop, show it and ask. Never use another kind of merge.
4. Put the main checkout back, write the joined head and the review in the record, and set the group's batch record, if any, to `joined`. Its branches, worktrees and batch record stay until the PR has merged.
5. Start the features that are ready now (`build-ahead.md`, *When they start*). Print a report of a few lines, then `main-checkout.sh step implement "<ids>: planning"`, `git fetch origin` and the plan of the next group. Read again the files under `.claude/` and `.project/facts/` that the joined group changed and this conversation had already read, from the run worktree; after a compaction, load again the skills a phase needs.

The integration branch may move meanwhile. The run branch is rebased once, before its push, never between two groups.

## When a group cannot be joined

- **A feature is blocked or left out:** the group is joined without it (`batch-stuck.md`), and in later groups only the features that depend on it are not built. A group with nothing left to join is `not built`, and the run goes on.
- **The group is held:** build no further group, and start nothing more ahead. Ask: **deliver the groups already joined** now (the held group keeps its branches and record, and waits for a later run), or **hold the whole run** (state `held`, nothing pushed, the claim released, the report gives the command that resumes). With no group joined, only the second is left. After delivering without it, the held group still stands on the old hashes of the joined ones: once the PR has merged, and before its next step, move its branch with `git rebase --onto origin/<integration> <From> <group branch>` and rewrite the base, the head and the commits of its batch record. Its report gives this command with the values filled in.

## Deliver

After the last group, the run branch goes to `pr-manager` as one branch, from the run worktree. It skips its steps 1 and 2 and starts at step 3, once for the whole branch; the `## Review` section is written from the record:

- **No second review.** Each group's review covers its own range, and together they cover `<base>..<head>`. Check that the ranges follow each other without a gap; a commit outside them is reviewed on its own patch (`pr-manager/reference/review-rounds.md`, *Coverage before merge*).
- **Tests.** A layer that ran in full for one group and was changed by a later one without a full run is recorded `full suite: CI`, so its CI job must succeed before the merge.
- **Rebase, push, PR, gate, merge:** once, as `pr-manager` steps 3 to 7. Opening the PR starts the first CI run. After the rebase, rewrite the base and the head in the record.
- **Title:** `<type>(<scope>): <summary> (F<a>, F<b>, …)`, the type chosen as for a batch. **Description:** one line per group with its features and their state, one short section per delivered feature, then one `## Review` with a part per group.
- **A red CI job** is fixed on the run branch through `ci-fix`, with the `Feature:` trailer.
- **A feature that must leave after its group was joined:** `batch-stuck.md`, *Leave a feature out*, applied to the run branch, with the base of the run and the commits of all the groups. The commits of a group of one feature carry no trailer: they are known by their range, *From* to *Joined head*. The rebuild starts from the recorded base and the review follows point 9 there. No other group may be building, and the features built ahead follow `build-ahead.md`, *When the run does not go as planned*.

The claim is released when the PR is open and the main checkout is put back, as for any run.

**The report** starts with the PR of the run branch and one line per group (delivered, held or not built, and why).

## A record found before planning

There can be several: a run whose PR waits for CI keeps its file beside that of the next run. The claim belongs to the file whose groups it names; show that one with the question about the claim (`SKILL.md`, *Before planning*, point 1):
- **continue:** as *Resume*, below, says, under the same claim;
- **abandon:** delete that file, and no other, together with the claim. The run branch, the branches of its groups and those built ahead, with their `ahead-F<n>.md`, are kept and named in the report, because that work exists only there.

A file that no claim names is a held run, one whose PR waits for CI (`delivering`: leave it to the session that watches it, and plan this run as usual), or an interrupted ending. For the first and the last, ask whether to go on with it (claim it first) or to abandon it.

## Resume

1. Compare the record with the branches: the run branch is at `head`; each joined group's head is an ancestor of it (after the rebase before the push, compare the patches with `git range-diff`). When anything disagrees, or a run branch exists with no record, stop and ask. Never guess, recreate or delete.
2. `held` or `building`: a group with commits or a batch record goes on from its first step not done (`batch-branch.md`, *Resume*); one that was reviewed and not joined is joined; then the `waiting` groups. The `ahead-F<n>.md` files that name this run say which of their features are already built.
3. `delivering`: go on from the PR.
4. **A record with no run branch** (`implement-queue.md`, an older format with one PR per group): its `merged` groups are finished; finish the one marked `building` as a single run, with its own PR, and leave the `waiting` ones to a new run.

A batch record with the state `joined` is never resumed by itself: its group is on the run branch.

## Clean up after the merge

From the main checkout, with the command of `pr-manager/reference/merge.md`, *7. Clean up after each merge*: the run branch, and each group's branch at its *Joined head* (for a batch, also its delivered feature branches at theirs): `<run branch> <group branch>=<joined head> <feature branch>=<joined head>...`. When the run branch does not pass, nothing is removed.

Delete the batch records of the joined groups, then the record of this run, once all these branches are gone. What was kept is reported, and its record stays.

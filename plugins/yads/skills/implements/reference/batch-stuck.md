# Batch: a stuck feature, one that goes on late, one left out

Read only when a feature of a batch is stuck, is left out, or is taken up again. The normal course of a batch is in `batch-branch.md`; a section named here and not found below (*Batch record*, *Join a step*, *Results*, *Before step 1 is joined*, *Hold the batch*) is there.

## A stuck feature

A feature is stuck when it cannot be built, its conflict cannot be resolved within the specs, its test still fails after the fix pass, a blocking finding on it is still open after the review's re-check, a CI job stays red because of it, or it raises a question only the owner can answer.

Record it (`open question`). **When to ask:**

- **It is not on the batch branch:** the features that do not depend on it go on, in later steps too. The ones that depend on it wait, unbuilt. Ask at the end of the build: after the last step that can run is `tested`, before the tests of the whole batch. **Ask earlier** when its migration is on a dev database: before the first later step, or test, that uses that database (*A dev database ahead of the batch branch*). Besides the options below, offer to reset the database and go on, with the feature still stuck.
- **It is on the batch branch and later steps remain:** ask at once, because the later steps are built on it. Start and join nothing more. Features of the next step that started early finish and commit in their own worktrees, and wait there for the answer:
  - left out: one that depends on the stuck feature goes with it, and its branch is kept like that of a left-out feature; any other is joined after the rebuild, once its own commits are moved (*Join a step*, point 2.1);
  - held: they stay as they are, `built` in the record.
- **After the build** (review, CI): finish what does not depend on it, then ask.

Put the main checkout back, then ask with `AskUserQuestion`. Name the feature and the reason, and offer at least:

- **Leave it out and deliver the rest.** The option's text says, when it applies:
  - every feature that depends on it, directly or through another one, and so goes with it;
  - "the pushed batch branch is rewritten with `--force-with-lease`", once the batch branch has been pushed;
  - "the dev database `<name>` is reset and seeded again", when *A dev database ahead of the batch branch* asks for it.

  The answer is then the permission for exactly these.
- **Hold the whole batch.**

When only an answer is missing, offer the possible answers too, with the same line about the dev database when the feature has a migration there (*A feature that goes on late*). After a re-check that left a finding open, the options of `review-rounds.md` (*Fix pass and re-check*) stay and "leave it out" joins them. **Nothing is left out or held without that answer.**

## A feature that goes on late

A stuck feature that is **not on the batch branch**, and whose question is answered so that it can go on, gets a new last step. The features that waited for it are planned again into the steps after that one (`batch-steps.md`, *Plan the steps*). One that is already on the batch branch is simply fixed there.

1. When its migration is on a dev database, bring that database back first (*A dev database ahead of the batch branch*).
2. In its worktree, with a clean tree, move its own commits onto the head of the batch branch: `git rebase --onto <head of the batch branch> <step base> <feature branch>`. A conflict is resolved, or not, by the rule of *Join a step*, but with the commands of a rebase: `git rebase --continue` once it is resolved, `git rebase --abort` when it cannot be, and the feature is stuck again.
3. Write that head in the record as its new step base.
4. A migration it had written is removed, committed, and generated again from the new commit, so that it sorts after the ones of the batch. Never rename or edit the old one.
5. A build subagent finishes it in the same worktree; then it is joined and tested like any step.

## A dev database ahead of the batch branch

It matters when a feature is stuck and not on the batch branch, is left out, or goes on late, and **its migration is already applied to a dev database that a later step, or a test still to run, uses**: the next migration would be generated, or the tests run, against tables the branch does not have. It matters too when a migration was removed and generated again after a joint replay failed (`batch-branch.md`, *Tests of a step*, point 2). The record says which migrations are applied where.

- Before that step or test starts, borrow the head of the batch branch, reset that database, apply the migrations of the batch branch and seed it again, with the project's own commands (`layers.md`, `seed.md`). This deletes dev data, so it needs the answer that names the database. Without that permission, hold the batch.
- When the facts give no way to reset it, say so in the question and do not improvise: the user resets it, or the batch is held.
- A scratch database that its recipe drops and creates again needs no permission.
- When no later step uses the database, do not touch it: name the applied migration in the report.

## Leave a feature out

What leaves is the feature **and every feature that depends on it**, directly or through another one. The ones not started yet are not built. A feature that was only placed after it (heavy overlap) stays.

When none of them was ever joined, only points 6, 7 and 8 are needed; before the batch branch exists, point 6 is written in the record (*Before step 1 is joined*). If fewer than two features are left then and there is no batch branch, none is made and the remaining feature is delivered alone. Otherwise, rebuild the batch branch from its base, in the batch worktree.

1. **Prepare.** Clean tree there. Note the old head (`git rev-parse HEAD`) in the record. List the old commits in order, `git log --reverse --format='%H %s | %(trailers:key=Feature,valueonly,separator=%x2C)' <base>..HEAD`, and sort them:
   - **keep**: the commits of the other features and the fixes that serve only them;
   - **adapt**: a fix that serves a left-out feature and a remaining one;
   - **drop**: the commits of the left-out features, the fixes that carry only their ids and every results commit.
2. **Rebuild on the same base**, not on a newer one: `git switch -C <batch> <base>`, then, for each commit to keep or adapt, in the old order, `git cherry-pick --allow-empty <sha>` (the message comes with it).
   - A conflict means the commit was built on a left-out feature. Resolve it so that nothing of that feature remains. When that cannot be done without changing what the commit's own spec asks, that feature is stuck too: `git cherry-pick --abort`, `git reset --hard <old head>`, and ask again, naming both.
   - A commit to adapt is checked even when it applies cleanly: remove what only the left-out feature needed, and amend its trailer to the remaining ids.
   - A kept commit with nothing left to change is skipped (`git cherry-pick --skip`) and noted.
3. **Check.** `git range-diff <base>..<old head> <base>..HEAD` shows only the expected commits missing or changed. `git grep` finds nothing that only a left-out feature introduced. Its folder is not in `done/`, and `git diff --name-only <base>..HEAD` lists no `done/` folder yet.
4. **Replay the migrations**, when a schema change was left out and a later migration stays, before any other test: on an empty scratch database, on the borrowed head, apply every migration of that folder and compare the result with the schema. The commands are the `migrate deploy` and `migrate diff` of the layer's `*.migrate` recipe, or the same two with its database address on a new empty database. Both must hold: every migration applies, and the difference is empty (after a migration that failed, the difference can be empty too and proves nothing). Otherwise remove the later migration, generate it again (never edit it), commit that as a fix of its feature, and replay again.
5. **Give the fixes back:** every dropped fix goes onto a kept branch, in its worktree (`git -C <worktree> cherry-pick <sha>`): the branch of its feature, or, when it serves several left-out features, the branch of the one in the latest step, which is built on the others. A fix that was adapted is given back the same way, as it was before the change. If one does not apply there, abort it and write its patch and the reason in the report. The branch and its worktree are kept, not pushed.
6. **Record it as blocked**, in a results commit on the batch branch: status `blocked` in `backlog.md` for the feature and for every feature that depends on it, and the reason in the feature's `result.md`, which stays in `active/` and says that its branch is kept. When the spec came from the spec branch, the rebuild dropped its folder and row with the feature: take the folder from the kept branch (`git checkout <feature branch> -- <folder>`) and add the row. For a feature built in step 2 or later it also gives the command of *Take a left-out feature up again*. The same commit sets the remaining features `in-progress` again, because the rebuild dropped that change too.
7. **Rewrite the batch record**: new head and commits, the features `left out` or `not built`, the question closed. The step bases stay as they are.
8. **Bring the dev database back**, when *A dev database ahead of the batch branch* asks for it: before the tests of the next point and before the next step.
9. **Test and review again, only what changed.** Run the scoped tests of the remaining joined features. When steps remain, the next one starts from the new head. An earlier full run no longer counts for a layer a left-out feature had touched: record that layer as `full suite: CI (batch rebuilt)`, so `pr-manager` needs its CI job to succeed (with `ci: none`, its full checks run again). When the full runs are still to come, they come as planned. A commit the range-diff of point 3 marks `=` keeps its review; one whose patch changed is reviewed on its own patch (`review-rounds.md`, *Coverage before merge*).
10. **Write the results again** for the remaining features only: everything of the *Results* row in `batch-branch.md`. Go through the dropped commits one by one (`git show <sha>`), so that no `pending.md` item, decision, review follow-up or documentation line of a remaining feature is lost. No text on the branch, and with `docs: markdown` no page, says that a left-out feature is done.
11. **If the branch had been pushed**, push once with `git push --force-with-lease origin <batch>`, and rewrite the PR's title and description for the remaining features. If the push is refused by a permission rule, stop and tell the user.

When no feature remains, there is nothing to deliver: close the PR if there is one, say so, and keep the branches.

### Take a left-out feature up again

The kept branch of a feature built in step 2 or later also contains commits of the batch, under hashes that the merge replaces. Once the batch is merged, this command moves only its own commits. Run it in the feature's worktree, after `git fetch origin`:

```
git rebase --onto <target> <step base> <feature branch>
```

- `<target>` is `origin/<integration>` when everything it depends on is delivered. Otherwise it is the kept branch of the left-out feature it depends on, moved first.
- `<step base>` is the recorded one, written out in full.
- Several commands are given in dependency order. The report and each feature's `result.md` give them with every value filled in. A migration of its own is generated again afterwards.

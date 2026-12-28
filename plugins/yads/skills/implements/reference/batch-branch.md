# Batch branch: two or more features become one branch and one PR

Read by `implements` when a group has two or more features, and when a batch record names an id it was started with; `pr-manager` reads it for the branch it delivers. It is the single place for the batch record, joining, the commit message, the tests, holding, resuming, delivery and cleanup. A stuck feature, and leaving one out, are in `batch-stuck.md`, read only when it happens. How the steps are planned, and which agent builds what, is in `batch-steps.md`.

**The flow:** build step 1 → join it → its tests, and step 2 is built on the joined head at the same time (`batch-steps.md`, *Early start*) → join step 2 once step 1 is `tested` → … → last step → open questions → tests of the whole batch and one review, at the same time → one PR.

**In a run of several groups** the batch branch has no push and no PR of its own: after its review and fixes it joins the run branch, which is delivered once for all the groups. `run-branch.md` says how, and wins over *Deliver* and *Clean up after the merge* below.

**What joins.** The features of the plan that start from the run base or from the batch branch. A feature stacked on the open PR of a dependency outside the batch does not join: it is delivered alone after the batch, as a single feature is. When the plan has fewer than two features that join, there is no batch branch, and each one is delivered as a single feature. A batch branch that exists is delivered as a batch, also when only one feature is left on it.

**A feature delivered alone** was still built in a worktree by a worker that ran no tests. It stays in that worktree. When its turn comes (after the batch, if there is one), check that the worktree is clean, `cd` there and run Phases B to D on it as for a single feature, starting with the tests its worker reported. It leaves the batch record, which is deleted when it holds no other feature.

**The name** is the optional key `branch-batch` of `git-flow.md`, with `<ids>` the ids of all the features that join, in ascending order, joined by `-` (`feat/batch-F280-F281`). When the key is missing, use `feat/batch-<ids>` and go on. The name stays the same when a feature is left out.

**Its worktree** is `.project/worktrees/batch-<ids>/`. Joining, fixes, review, results, leaving out, resuming and delivery happen there; go there with `cd` and check `git branch --show-current` before the first merge, test, fix or commit. The main checkout is only borrowed for the tests (layer-skill contract, *Worktrees and the main checkout*).

**What never happens:** a feature branch is not pushed, has no PR and runs no test suite, and it is not rebased (one exception: *A feature that goes on late*). The batch branch holds no merge commit, because a rebase merge refuses a branch that contains one.

## Batch record

`<main checkout>/.project/worktrees/batch-<ids>.md`, always by that absolute path, also from a worktree: git-ignored, never committed, because the branches it describes are local too. Write it before the first worktree is created, update it after **every** action below, and delete it at cleanup.

```markdown
# Batch F280 F281 F285
- batch branch: feat/batch-F280-F281-F285
- base: <sha of the run base that step 1 and the batch branch start from; when it is not on origin/<integration>, also the PR or the run branch it belongs to>
- head: <sha of the batch branch after the last action>
- steps: 1: F280 F281 (tested) · 2: F285 (building; depends on F280)
- current step: 2, building
- state: building | review | joined (on the run branch) | delivering | held | merged
- last finished action: <one line>
- reviewed: <no, or: base <sha>, head <sha>; blocking findings with their fix commits and verdicts>
- PR: <number, or none>
- expected overlaps: <features and files, or none>
- overlaps found, conflicts resolved: <features and files, or none>
- layers with a failed scoped run: <layer and step, or none>
- migrations applied to a dev database: <database, feature and migration name, or none>
- open question: <feature and reason, or none>
- changes waiting for the batch branch: <pending.md items done or added, blocked features and reasons, or none>

| Feature | Step | Step base | Branch | Joined head | Batch commit | State |
|---|---|---|---|---|---|---|
| F280 | 1 | <sha> | feat/F280-… | <sha> | <sha> | planned, building, built, joined, stuck, left out, not built or delivered |

## Fix commits
| Commit | Features | Findings |
|---|---|---|
```

- **A step** is `planned`, `building`, `joining`, `testing` or `tested`, with the reason when it is not step 1. With an early start two steps are open at once, one `testing` and the next one `building`: *current step* then names both.
- *Step base* is the commit the feature's branch was created from. It is **never rewritten**, not even after a rebuild or a rebase of the batch branch: only it tells the feature's own commits from the ones it was built on. It changes only when the feature branch itself is moved (*A feature that goes on late*).
- *Joined head* is the head of the feature branch when it was joined. *Batch commit* is its commit on the batch branch. After a rebuild or a rebase, rewrite the base, the head and every batch and fix commit with their new values.

**Before step 1 is joined there is no batch branch to edit tracked files on**, and the main checkout is never edited. The `in-progress` status, the backlog row and the decisions that come with a spec from the spec branch (`SKILL.md`, *The spec travels with the feature*), a `pending.md` item cleared at the start of the run and a feature already blocked are kept in the record only (*changes waiting for the batch branch*). The first memory commit, right after the check of step 1's joining, writes them on the batch branch. When no batch branch is made, they go in the memory commit of the feature delivered alone; when nothing is delivered, they stay in the record and the report says so.

## Join a step

Start when the previous step is `tested`, every feature of the step is built, its worktree is clean, and lint and typecheck passed where the worktree could run them. A feature that cannot get there is stuck (*A stuck feature*); the others of the step are joined without it.

**When every feature of a step is stuck** and a later step can still run, the step joins nothing and counts as `tested`. In step 1, point 1 below is done all the same, so the later step has a batch branch to start from, and the first memory commit follows at once.

1. **Step 1:** in the main checkout, whatever its state: `git worktree add --no-track -b <batch> .project/worktrees/batch-<ids> <base>`, and `cd` there. The base is the recorded one; when the integration branch has moved since, the rebase before the first push takes care of it. If the branch or the folder already exists, stop: see *Resume*. **A later step:** `cd` there; the tree is clean and `HEAD` is the recorded head.
2. Note the head before the step. Then the features that change a schema, by id, and after them the others, by id. For each one:
   1. `git merge-base --is-ancestor <step base> HEAD`. When it fails, the batch branch was rebuilt under this feature and a merge would bring back what was left out: move its own commits first (*A feature that goes on late*).
   2. `git merge --squash <feature branch>`.
   3. **Conflict:** when both sides can be kept without changing what either spec asks, resolve it, check that no conflict marker is left, and note the files in the record and in the `result.md` of the features involved. Otherwise the feature being joined is stuck: undo with `git reset --merge` (`git merge --abort` does not work on a squash) and go on with the others. A conflict with a fix made while the feature was being built (early start) does not make it stuck by itself: keep the fix and adapt the feature's change to it.
   4. Commit with the message below, from a file in the scratchpad (`git commit -F <file>`).
   5. Record the joined head (`git rev-parse <feature branch>`) and the new commit.
3. **Check:** `git log --oneline <head before the step>..HEAD` shows exactly one commit per joined feature, and `git rev-list --merges <base>..HEAD` prints nothing. No other commit is made before this check.

**Commit message.** It must describe the whole feature, because the commits it replaces are lost when the feature branch is deleted:

```
<type>(<scope>): <what the feature does> (F<n>)

<what changed and why, a few lines, per layer touched>

Replaces:
- <subject of each commit: git log --reverse --format='- %s' <step base>..<feature branch>>

Feature: F<n>
<attribution lines>
```

`Feature:` and the attribution lines are one block, with no blank line between them: git reads only the last paragraph as trailers. Check with `git log -1 --format='%(trailers:key=Feature,valueonly)'`.

## Tests of a step

Once per step, right after its joining. The next step is built meanwhile, and joined only on code that passed:

1. Borrow the main checkout at the batch branch's head (`main-checkout.sh borrow <commit> "<ids>"`) and give `test-runner` its folder and that commit. When later steps remain, start the next one now (`batch-steps.md`, *Early start*). When two or more features of the step changed the same database, the replay of point 2 comes before both.
2. **Record the migrations the borrow applied.** A borrow recreates a service whose schema folder changed, and a dev service can apply pending migrations when it starts (`layers.md` says which do). So after every borrow, also one of a worker, write in the record each migration of the borrowed commit that is now on a dev database. If a joined migration is still not on the database that its layer's tests use, apply it there first and record it too. Apply the existing file only (the tool's command that applies existing migrations; with Prisma, `prisma migrate deploy`) and generate nothing: a layer's `*.migrate` line in `layers.md` may be the recipe that creates a migration, so take only its last, applying command. Its `*.test` line says which database the tests use, which can be a scratch one.

   **When two or more features of the step changed the same database**, their migrations were generated without knowing each other: replay them together as soon as the checkout is borrowed, before any test and before applying one by hand, as `batch-stuck.md`, *Leave a feature out*, step 4, says (every migration applies on an empty scratch database, and the difference from the schema is empty). When it does not hold, in this order:
   1. remove the migration of the step that sorts last, generate it again on the scratch database, commit it as a fix of its feature, borrow that new head and replay again;
   2. when the borrow had already applied the removed migration to a dev database, put the main checkout back and ask for the reset, naming that database (`batch-stuck.md`, *A dev database ahead of the batch branch*). Only after the answer, borrow the new head again and reset; without the permission, hold the batch.
3. The scoped tests of the features of this step, with the typecheck and lint of their layers: the test files the workers reported, through `test-runner`, one run at a time. When a feature of this step was built during a fix of the previous one and changes a file of that fix, also the test files that proved the fix. For a test with no row in the table of `layers.md` (a shell test, a mod's tests), give the agent the exact command.
4. **A failure** is given to the feature that causes it: from the test file, the criterion id in the test's name and the files each batch commit changed (`git log --format='%h %s' <base>..HEAD -- <file>`), which can be a feature of an earlier step. Note the layer in the record (it is trigger 6 for the final tests). That feature gets the one fix pass of Phase B, committed as a fix in the batch worktree, and the borrowed checkout is moved to the new head. If the test still fails, the feature is stuck.
5. Put the main checkout back, set the step to `tested`, then start the features of the next step that waited, or the whole step when nothing started early (`batch-steps.md`, *Build a step*), and join it when it is built. After the last step, the main checkout can stay borrowed for the tests of the whole batch when no question is open.

**When the main checkout cannot be borrowed** and later steps remain, "leave the checks to CI" is not offered, and no later step starts: it would be built on code nobody is testing. Ask: wait until it is free, or hold the batch. After the last step the contract's question applies unchanged.

## Tests of the whole batch

Once, after the last step is `tested` and no question about a stuck feature is open, on **one head** of the batch branch, borrowed as above. Points 1, 2 and 4 are done first and their results committed (`result.md`). Point 3 is handed to `pr-manager`, which starts it together with the review on that head (its step 1):

1. After a rebuild that removed a schema change: the replay of *Leave a feature out*, step 4, before anything else.
2. The files that two or more features changed, `.project/` left out. Write them in the record and in each `result.md`:

   ```
   git log --reverse --no-renames --name-only --format='@%(trailers:key=Feature,valueonly,separator=%x2C)' <base>..HEAD -- . ':!.project' |
     awk '/^@/{f=substr($0,2);next} NF&&f{n=split(f,a,/, */);for(i=1;i<=n;i++)if(!s[$0,a[i]]++){c[$0]++;w[$0]=w[$0]" "a[i]}} END{for(p in c)if(c[p]>1)print p":"w[p]}'
   ```
3. Each touched layer that meets a risk trigger of `layers.md`, judged on `<base>...HEAD`, the batch trigger (these files, and the files of a resolved conflict) included: its full suite, **once for the batch**.
4. Every other touched layer: typecheck and lint in full, and the scoped tests of **every** feature, those of the earlier steps too.

A run already made on this same head is not made again. A fix here moves the head: run its failing files again, and again each layer that holds or imports a file the fix changed; the other results stand.

Each feature's `result.md` names the batch branch, its step and step base, the feature's commit on the batch branch, its own scoped runs, the overlaps found, the conflicts resolved, and the full runs of the batch with their triggers.

## Commits after a joining

Two kinds, never mixed in one commit, because a rebuild keeps one and drops the other:

| Kind | Shape | In a rebuild |
|---|---|---|
| Fix | any subject, with the trailer `Feature: F<n>`, or `Feature: F<a>,F<b>` when it serves several features (all of them when it belongs to none in particular, such as a CI fix) | kept when it serves a remaining feature |
| Results | `docs(memory): …`: `result.md` (review follow-ups included), history, decisions, state, archive and backlog moves, `pending.md`, and the pages with `docs: markdown` | dropped and written again |

Fixes are committed on the batch branch only, never on a feature branch. Prefer one fix commit per feature: a commit that serves two makes a rebuild harder.

## When a feature is stuck

A feature is stuck when it cannot be built, its conflict cannot be resolved within the specs, its test still fails after the fix pass, a blocking finding on it is still open after the review's re-check, a CI job stays red because of it, or it raises a question only the owner can answer. **Read `batch-stuck.md` then, before anything else is done with it**: when to ask, what to offer, and how the batch is rebuilt. Nothing is left out or held without the user's answer.

The sections *A stuck feature*, *A feature that goes on late*, *A dev database ahead of the batch branch*, *Leave a feature out* and *Take a left-out feature up again*, named in this file, are in `batch-stuck.md`.

## Hold the batch

Let the build subagents that are running finish and commit in their own worktrees; join nothing more. Commit what is finished (including `in-progress` for the features in the index) on the batch branch, set the record to `held` with the reason, the current step and the last finished action, put the main checkout back if it is borrowed, and release the `implement` claim. While the batch branch does not exist yet, there is nothing to commit: the record alone holds the state. Nothing more is pushed and nothing is merged. Every branch and worktree is kept, and the features stay `in-progress`. The report gives the command that resumes: `/yads:implements <ids of the batch>`.

## Resume

`implements` lists `<main checkout>/.project/worktrees/batch-*.md` before it plans anything. When a record names one of the ids it was started with, the run claims and continues **that whole batch**; the other ids wait for a later run. A record without steps (an older format) is a batch of one step, and its `base` is the step base of every feature.

1. **Compare the record with the branches:** the batch branch is at `head`, and it is based on `base`; every batch commit is on it; each joined feature branch is at its joined head (a left-out one may have moved on); each branch of the current step contains its step base. Until step 1 is joined, only the feature branches and worktrees exist.
2. **If anything disagrees, or a batch branch exists with no record** (`git branch --list '<pattern of the name>'`), stop and ask with what was found. Never guess, recreate or delete.
3. **Go back to the batch worktree.** `cd` there when it exists, and ask when it has uncommitted changes. When only the branch exists, add the worktree again without `-b`: `git worktree add .project/worktrees/batch-<ids> <batch>`.
4. **An open question** that is due (*A stuck feature*, *When to ask*) is asked again first.
5. **Continue from the first step not done.** Within the current step:
   - a joined feature is not built or joined again; a built one is only joined; an unfinished one goes on in its own worktree;
   - a step that is joined and not `tested` is tested before the next one is joined; the next one may already be partly built (early start), and goes on beside those tests;
   - the plan is not made again: the later steps are the recorded ones.

   A review that the record gives as `reviewed` counts, up to that head; without that line the branch is reviewed again.

## Deliver

`pr-manager` handles the batch branch as **one branch**, whatever the number of steps: one review, one push, one PR, one gate, one rebase merge. The merge queue is not used.

- **Order.** Phase B's `result.md` files are committed before the review. The `done` statuses, archive moves and history rows come after it (`pr-manager` step 2), so a feature left out at the review was never written up as done. Write `reviewed` in the record as soon as the review ends, and again after the re-check, which runs beside CI.
- **Results are per feature:** each delivered feature has its own `result.md`, history row, archive move and backlog move, all committed before the push.
- **PR title:** `<type>(<scope>): <summary> (F<a>, F<b>, …)`. The type is `feat` when any feature is a `feat`; otherwise the strongest one among them (`fix`, `perf` or `refactor` before the others).
- **PR description:** first one line per feature of the batch with its step and its state (delivered, left out or not built, with the reason); then one short section per delivered feature (what it does, what is left to check by hand, the link to its `result.md`); then one shared `## Review`.
- **A rebase** (the base moved, or a conflict) follows `pr-manager/reference/bringing-up-to-date.md`. Afterwards rewrite the base, the head and the commits in the record, matching old and new with `git range-diff`. The step bases stay.

## Clean up after the merge

Run it from the main checkout (`cd` there first: a worktree cannot be removed from inside), without switching its branch.

1. `git fetch --prune origin`. `git cherry origin/<integration> <batch>` must print no `+` line. An empty commit carries no change, so it does not count.
2. For each **delivered** feature, of every step, `git rev-parse <feature branch>` must equal its joined head. Do not use `git cherry` on a feature branch: after a squash its commits have no match.
3. When both hold: `git worktree remove <dir>`, then `git branch -D <feature branch>`. Never `--force` a worktree that holds changes. Then `git worktree prune`.
4. Remove the batch worktree the same way, delete the batch branch remotely and locally, and then the record.
5. Any branch that fails a check is kept and reported with the reason, and so is a left-out feature's branch. If the batch branch itself fails step 1, delete nothing and keep the record.

## Report

The steps in order, then one line per feature: its step, and delivered, left out, held or not built, with the reason. Then the PR, the review result, the full runs with their triggers, the branches kept and why, and the commands of *Take a left-out feature up again*.

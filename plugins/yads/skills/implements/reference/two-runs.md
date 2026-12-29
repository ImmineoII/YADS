# Two runs at once: one waits for CI, the next one builds

Read by `implements` when it finds an open PR that an earlier run made, and when a run has released its claim and still has work to do.

## Which base

The PR counts only when an earlier run made it here: `isCrossRepository` is false and the local branch of that name is at `headRefOid`. Any other PR is somebody else's code and never the base.

- **Its gate is running or green:** the run base is the head of that branch, so this run already has its code and its records.
- **Its gate is red, it is left open for the user, or there are two such PRs:** use `origin/<integration>`.

Say which one in the plan, and write its commit in the batch record, or in `result.md` for one feature: the review range and the rebase before the push need it (`pr-manager/reference/pushing.md`, *A branch built on another run's PR*). "The queue" is then read from that commit, and a feature delivered by that PR counts as finished. With several groups this is the base of the run branch, whose head is then the run base of each group (`run-branch.md`).

## After the early release

The claim was released when the PR opened, so another run may have started.

- **Something must still be fixed** (a red gate, an open finding): edit in this run's own worktree and borrow the main checkout only when it is free. A refused `borrow` means the next run is using it: wait for its `return` with one background command, and put nothing back that this run did not borrow.
- **The user starts the next run in this same session:** finish the step in progress when the gate's result arrives, then merge and clean up this PR, then go on.

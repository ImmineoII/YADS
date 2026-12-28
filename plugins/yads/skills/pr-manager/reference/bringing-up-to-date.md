# Bringing a branch up to date

Read by `pr-manager` when a PR conflicts, is out of date, a queued branch must be rebased, or the base moved before a first push (`reference/pushing.md`). The rebase runs where the branch is checked out: its worktree, or the main checkout.

- **Rebase, never merge the integration branch in.** With a rebase-only merge method, the hosting service refuses to merge a branch that contains a merge commit. A merge of the integration branch into the working branch therefore blocks the merge it was meant to unblock. Note the old base and head first: the review coverage is read from them (`reference/review-rounds.md`, *Coverage before merge*).
- **Shared project files conflict mechanically.** For a history log, keep both rows, newest first. For the backlog index (`backlog.md`), keep each row's own status (the merged feature's from the integration branch, this branch's own from the branch); a row the integration branch moved to `backlog-done.md` stays out of `backlog.md`. For `backlog-done.md`, keep both rows, sorted by id, newest first. For a current-state snapshot, take the integration branch's version and re-run the `memory` skill's `refresh` instead of hand-merging it. Leave no conflict markers: search for them before committing.
- **Reconcile the two backlog tables by id after every rebase, clean ones included.** For each id in the branch's diff of either file:
  - a row already in `backlog-done.md` on the base keeps the base's `done` status and `done/` folder; only the branch's other edits to it (its title wording) are carried over, and a row in both files keeps only that archived copy;
  - a row still open on the base takes the branch's status and cells, in `backlog.md`;
  - a row the branch marks `done` moves to `backlog-done.md` at its place by id.

  Then check: `grep -c '| done |' backlog.md` is 0, every id appears in exactly one of the two files, every row of `backlog-done.md` has status `done` and a `done/` folder, and `backlog-done.md` is still sorted by id.
- **Pushing a rewritten branch.** A branch that was never pushed is just pushed. A branch that is already on the remote needs `git push --force-with-lease` after a rebase. The collaboration rules forbid force-pushing unless the user allows it, so ask once ("rebase and force-push with lease the working branches of this run") and, without that, stop and report rather than merging the integration branch in. Never force-push the integration or the protected branch.

# Merge and clean up

Read by `pr-manager` for its steps 5 to 7, once the PR is open and the gate is being watched; and for a request that only merges a PR or cleans up merged branches.

## 5. Merge

With `ci: none`, follow `no-ci.md` (*Merge with no CI*); the points below are for `ci: github-actions`.

- **Gate** (`ci: github-actions`). Merge once the gate check is green on that final head (wait as the layer-skill contract, *Waiting on CI*, says, and read the gate check's own line, not the exit code, which also reflects jobs outside the gate). A red job goes to `ci-triage` and is a finding to fix on the branch, routed through `ci-fix`, never bypassed.
- **A layer left to CI** (recorded `full suite: CI (no risk trigger)` or `full suite: CI (main checkout not free)` in the feature's `result.md`, the fix note or the PR description; with the second, its typecheck and lint were left to CI too, so their job must have succeeded as well): before merging, read that layer's CI test job on the final head (the job named in `layers.md`, *Local full run: risk triggers*). The gate accepts skipped jobs and CI picks suites by path, so a green gate is not enough: the job itself must have **succeeded**. If it was skipped or absent, run the layer's full suite locally through `test-runner` (`scope: layer-full`) before merging; a failure blocks the merge like any red check.
- **Touched layers, again.** Derive the touched layers of that table again from the final diff after fixes and rebases (`git diff --name-only --no-renames origin/<integration>...HEAD`, plus the files `layers.md` counts as touching a layer). A touched layer with neither a local full run on a commit whose later changes leave it untouched nor a deferral record is checked like a layer left to CI. Layers with no row there (no local full command) are left to the gate.
- **Review coverage.** Check that the review covers that head (`review-rounds.md`, *Coverage before merge*).
- **Journeys.** With `e2e: local` and `e2e-local-runs: merge`, also run the PR's journeys on the final head as in *Merge with no CI*, step 5, before merging, because no CI runs them.
- **Merge** the head you verified, with the merge method in `git-flow.md`, in dependency order: `gh pr merge <n> --match-head-commit <sha>`. If the head moved, repeat this step on the new one.

## 6. Watch the merge only

The integration branch is not re-tested after the merge. On a conflict or "head branch is out of date", read `bringing-up-to-date.md` (rebase, never merge the integration branch in; force-push with lease only with the user's permission), wait for the gate again (with `ci: none`, repeat *Merge with no CI*) and go back through step 5 on the new head. If the branch is later found broken, open a `ci-fix` or `debug` run for it.

## 7. Clean up after each merge

One command does it, from the main checkout: `cd` there first (a session that entered the worktree with `EnterWorktree` uses `ExitWorktree` with `keep`); a merged branch that is checked out there is left first, with `git switch <integration>`. Then name the branches this run merged:

`"${YADS_PLUGIN_ROOT:-.claude}/scripts/clean-branches.sh" <branch>...`

It fetches, removes the worktree and the local branch of each one whose changes are all in the integration branch, fast-forwards the local integration branch, and lists what is left. It never pushes and never forces.

- **`kept <branch>: <reason>`:** correct the reason when it is this run's to correct (its own scratch file to delete, a folder to leave; never a commit on the merged branch) and run it again; otherwise the branch stays and goes in the report. Never remove by hand, or with `--force`, what it kept.
- **`still on the remote`:** run the command it prints; when a permission rule refuses it, give it to the user. A merged branch left there blocks the next one of its name.
- **Exit 3:** the integration branch moved but a dev service does not answer: read its log and say so.
- **A batch or a run of several groups:** the branches joined into it are named with the commit they were joined at, `<branch>=<joined head>` (`implements/reference/batch-branch.md` or `run-branch.md`, *Clean up after the merge*).
- **The user asks to clean up, and no branch is named:** run it with no name. It takes the merged branches whose remote is gone and only names those that a session may be using; ask before naming one of these.
- **"No such file":** the session started without the plugin's hook, or the copied setup is old. Say so and leave the branches; do not redo its checks by hand.

**What belongs to another session is never named:** a worktree or branch of a claim or record (`.claude/scripts/main-checkout.sh status`, `.project/worktrees/*.md`), the spec branch and its drafts, the `fix-*` worktrees of other `/yads:debug` runs.

At the end of the run, compare its last list and `git status` with what the run found, and report anything left and why: uncommitted changes, an unmerged branch, a PR waiting on the user. Promoting, tagging and deploying stay manual; reviewing a promotion is the user-started `release`.

# Merge with no CI (`ci: none`)

Read by `pr-manager` step 5 only when `ci` is `none`; other files name it *Merge with no CI*.

With `ci: none`, nothing outside this machine verifies the merge and no branch protection enforces any of this, so these steps are the gate. Never call `gh pr checks` and never route a failure to `ci-fix` or `ci-triage`.

1. **Head on the latest base.** `git fetch origin`, then `git merge-base --is-ancestor origin/<integration> HEAD`. If it fails, rebase and push as in `bringing-up-to-date.md`, then continue from step 2 on the new head.
2. **Reuse a result only when nothing checked has changed.** Take the last full run recorded with its commit (the feature's `result.md`, or the `debug` note) and list `git diff --name-only <commit>..HEAD`. If every file is under `.project/memory/`, `.project/features/` or `.project/work/` (plus `get integrations.docs-dir` with `docs: markdown`), reuse that result. Any other file, from a fix or a rebase, `.project/facts/` included, means running the touched layers again.
3. **Run the full checks** of each touched layer on that head, through the `test-runner` agent (`scope: layer-full`), one layer at a time.
4. **A failing check blocks the merge.** It is a finding for the owning skill (the routing table). After the fix, push and repeat from step 1.
5. **Journeys.** With `e2e: local` and `e2e-local-runs: build`, no journey runs here and the description says journeys were last run during the build. With `e2e-local-runs: merge`, also run the PR's journeys on this head through `test-runner` (`scope: journey`) under the rule of step 2; a failure blocks as in step 4.
6. **Record and merge.** Put the commands and results (or the reused run and its commit) in the PR description with `gh pr edit`, say that no automated check exists for a touched layer with no test, typecheck or lint commands. Once review coverage is checked, repeat step 1's check just before merging, because nothing else stops an untested combination here: if the base has moved, go back to step 1. Then merge with `merge-method`.

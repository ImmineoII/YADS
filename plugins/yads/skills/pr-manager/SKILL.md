---
name: pr-manager
description: >-
  Use when a branch is ready to deliver, or for "open a PR", "ship it", "review this PR", "merge when green", PR status, review comments, a conflicting or stale PR, stacked PRs, cleaning merged branches; also after `implements`, `debug` or `ci-fix`, and for several branches at once. Never touches the protected branch, except through gated PRs when it is the trunk.
argument-hint: "[PR# | branch] (empty = current branch)"
---

# PR manager

A fix branch's PR carries the symptom, root cause and fix. A red gate goes to `ci-fix`, then watching resumes. Promoting to the protected branch is `release` (with `branching: trunk` there is no promotion: PRs merge into the trunk under this skill).

**Task / input:** $ARGUMENTS

Before anything else, read the project facts once per conversation and reuse them (layer-skill contract, *Lean sessions*): `.claude/scripts/project-info.sh get git-flow` (branches, merge method, gate check, allowed pushes), `.claude/scripts/project-info.sh capability` (every capability; rules in the layer-skill contract, *Capabilities*) and the routing table *Which skill owns a finding* in the layer-skill contract. The order is fixed: **review the committed branch (with the full tests still owed beside it) and fix, then memory, then push and open the PR, then the gate with the re-check beside it, then merge.** Nothing here touches the protected branch. With `branching: trunk` the integration branch is the trunk: the PR opens into it and merges under the same gate, and it is never pushed to directly or force-pushed.

**Which folder.** A branch of `/yads:implements`, `/yads:feature-design` or `/yads:release` is checked out in a worktree (the caller names it; `git worktree list` shows it). Work there: every command, edit, review and commit below runs in that folder, "the checked-out branch" and "a clean working tree" mean that worktree, every agent gets its absolute path, and tests and full checks run in the borrowed main checkout (layer-skill contract, *Worktrees and the main checkout*). The branch checked out in the main checkout does not change for such a run. Any other branch is handled in the main checkout, as the user left it: before switching or editing there, check that it is not borrowed, and wait for the user's answer when it is.

**The spec branch** (`branch-spec` of `git-flow.md`) is delivered only when the user asks for it: a spec normally travels with the PR that builds it. It holds specs only, so nothing is reviewed and step 2 does nothing on it.

**A batch branch is one branch** (the optional key `branch-batch` of `git-flow.md`, default `feat/batch-<ids>`; handed over by `implements` with its batch record). It goes through the Process below once, whatever the number of steps it was built in, and never as a merge queue, with the additions of `implements/reference/batch-branch.md`: read it before the review. They are: findings and fix commits name their feature, the memory of step 2 is written per feature, a stuck feature is the user's decision, the record is updated after every step, and the feature branches are cleaned up with their own check.

**A group of a run** (`implements` builds several groups and says so when it hands over the branch; `implements/reference/run-branch.md`, read it first). Do step 1 on the range given, then the **re-check of the fixes at once**, because no gate will run beside it, then step 2 for the features of the group, and stop: no push, no PR, no merge, no clean-up. Return the reviewed base and head, the findings with their verdicts, the follow-ups and the layers left to CI, for the caller's record.

**The run branch** (optional key `branch-run`, default `feat/run-<id>`) arrives when all its groups have joined, each one already reviewed. Skip steps 1 and 2 and start at step 3, once for the whole branch, with *Deliver* and *Clean up after the merge* of that file; the `## Review` section is written from its record. A commit that no group's review covers is reviewed on its own patch before the push.

## Claude review

Claude is the only reviewer: the `code-review` skill and the `security-reviewer`, `privacy-review`, `contract-reviewer` agents (plus the `design-system` review for UI), all run from the checked-out branch's `.claude/`. The range, the class, the reviewers and their triggers, the stop rule and the record are in `reference/review-rounds.md`; read it before the review.

- **A branch with no PR** is reviewed before its PR opens (step 1).
- **A review-only request** ("review this PR", or an open PR with no `## Review` section, for example one opened by hand) runs the same reviewers on that PR's range, as *Range and class* there says. It reports findings without fixing, posting or merging, and changes nothing on the PR.
- **A commit added after the review** is reviewed on its own patch at *Coverage before merge* (step 5), never by a `code-review` run over the PR.

## Process

1. **Review and fix, before anything is pushed.** Read `reference/review-rounds.md` first.
   - **Review.** Fetch the base, require a clean working tree, classify the branch and start every reviewer whose trigger applies together. Reviewers are read-only.
   - **The full tests at the same time.** When the caller hands over full runs still owed (`implements`: the layers and their risk triggers), borrow the main checkout at this same head and start `test-runner` (`scope: layer-full`) in the same message as the reviewers: they read the worktree, the tests run in the main checkout. Edit nothing until all of them have answered, so that one fix pass covers both. When the main checkout is not free, the contract's *When it cannot be borrowed* decides; the review does not wait for it.
   - **Meanwhile**, prepare what does not change the reviewed files: the PR description, and the text of the memory entries of step 2.
   - **Sort the findings.** Only blocking findings and failed tests start the fix pass; the other findings become follow-ups. An open question (ambiguous defect, unclear fix, product or scope tradeoff) goes to the user; never guess.
   - **Fix** each blocking finding and each failed test with the skill that owns it (the routing table), one pass per layer, inline by default, and commit.
   - **Test the fixes.** Run the files that failed again. Run the typecheck and lint of every layer the fix commits touch, also when no test had failed: in a worktree the commit check skips them. Apply the risk triggers of `layers.md` (*Local full run: risk triggers*, `get "layers#Local full run"`) to the fix commits: a layer they newly trigger runs its full suite through `test-runner` now, and its record changes from `full suite: CI` to the local run. Then put the main checkout back. A test that still fails is not pushed: ask the owner (on a batch branch, `batch-stuck.md`).
   - The fixes are re-checked in step 4, beside the gate, not here.
2. **Memory, once, on the reviewed head** (not on the spec branch, above).
   - **Records.** Run the `memory` skill's `log`, unless the branch already carries its history row, and commit it (`docs(memory): ...`) on the branch, so the gate runs **once** on the final head with no follow-up memory PR. The review's follow-ups go in the feature's `result.md` or the fix note in the same commit.
   - **Documentation.** With `docs: hosted` no page is written here: the `Docs to update:` line in `result.md`, the fix note or the history row names the pages, and `/yads:release` writes them all at once (contract, *Documentation impact*). A branch that arrives with neither that line nor `Docs impact: none` gets one now, from its changed files and `get docs-map`; when a fix of the review changed a documented behaviour, correct the line. With `docs: markdown`, run the `docs` skill inline as an orchestrator's trigger and commit the pages on the branch. With `docs: none` the line is `Docs impact: none`.
   - **A batch branch:** this step is `implements` Phase C, for each feature still on the branch.
3. **Push and open the PR, once.** (Several branches ready at once: push and open only the head of the queue, `reference/merge-queue.md`.) No confirmation is needed for the project's own branches.
   - **Push** as `reference/pushing.md` says: rebase on the base when it has moved, then one push. A branch built on the PR branch of an earlier run waits here until that PR has merged (*A branch built on another run's PR*, there).
   - **Head and base.** Head is the working branch, base is the integration branch; a stacked feature targets its dependency's branch until that merges (`reference/pushing.md`, *Stacked PRs*).
   - **Description, short.** What the change does and why, in a few lines (symptom, root cause and fix for a bug); how it was verified and what is left to check by hand; the `Docs to update:` line (or `Docs updated:`, `Docs impact: none`); the link to `result.md` or the note, which holds the criteria, the traceability matrix and the UI checklist and is not copied here; and the `## Review` section of `reference/review-rounds.md`. A batch's title names every feature, and its description has one short section per feature with one shared `## Review` (`batch-branch.md`, *Deliver*).
   - **e2e needs no decision here.** With `e2e: local` or `off` no pull request runs it in CI (journeys at merge: *Merge with no CI*, step 5). With `e2e: ci`, `get tooling.e2e-ci-gate` says which set a pull request into the integration branch runs on its own (trigger paths in `get tooling.ci-workflow`); the full-set label (`get tooling.e2e-full-label`) has no effect there, so do not ask which suites to include and add no e2e label. Never start e2e locally to "check first"; the PR's smoke job is the check, and the full set is proved on the pull request into the protected branch.
4. **Gate, re-check and later commits.** Right after the push, start the watch of the gate (step 5) in the background and, when there was a fix pass, the **re-check** of the fixes, once (`reference/review-rounds.md`, *Fix pass and re-check*). With `ci: none` it runs beside the full checks of *Merge with no CI*. Nothing merges without its verdicts. A blocking finding still open is the owner's decision, not a second pass; ask at once, without waiting for the gate. A red job goes to `ci-triage` and is fixed through `ci-fix`; a conflict or an out-of-date branch is rebased (`reference/bringing-up-to-date.md`). The commits this adds are reviewed on their own patches (`reference/review-rounds.md`, *Coverage before merge*).
5. **Merge.** With `ci: none`, follow *Merge with no CI* below; everything else in this step is for `ci: github-actions`. Never merge a PR whose base is not the integration branch; if it is the protected branch (and not the trunk), stop and tell the user, whatever the `ci` value. If the user asked to review it themselves, leave it open.
   - **Gate** (`ci: github-actions`). Merge once the gate check is green on that final head (wait as the layer-skill contract, *Lean sessions*, says: first until the checks are registered after the push, then one `gh pr checks <n> --watch` with its output in a file, in the background when the harness allows it, and read the gate check's own line, not the exit code, which also reflects jobs outside the gate; no repeated status calls or `sleep` loops). A red job goes to `ci-triage` and is a finding to fix on the branch, routed through `ci-fix`, never bypassed.
   - **A layer left to CI** (recorded `full suite: CI (no risk trigger)` or `full suite: CI (main checkout not free)` in the feature's `result.md`, the fix note or the PR description; with the second, its typecheck and lint were left to CI too, so their job must have succeeded as well): before merging, read that layer's CI test job on the final head (the job named in `layers.md`, *Local full run: risk triggers*). The gate accepts skipped jobs and CI picks suites by path, so a green gate is not enough: the job itself must have **succeeded**. If it was skipped or absent, run the layer's full suite locally through `test-runner` (`scope: layer-full`) before merging; a failure blocks the merge like any red check.
   - **Touched layers, again.** Derive the touched layers of that table again from the final diff after fixes and rebases (`git diff --name-only --no-renames origin/<integration>...HEAD`, plus the files `layers.md` counts as touching a layer). A touched layer with neither a local full run on a commit whose later changes leave it untouched nor a deferral record is checked like a layer left to CI. Layers with no row there (no local full command) are left to the gate.
   - **Review coverage.** Check that the review covers that head (`reference/review-rounds.md`, *Coverage before merge*).
   - **Journeys.** With `e2e: local` and `e2e-local-runs: merge`, also run the PR's journeys on the final head as in *Merge with no CI*, step 5, before merging, because no CI runs them.
   - **Merge** the head you verified, with the merge method in `git-flow.md`, in dependency order: `gh pr merge <n> --match-head-commit <sha>`. If the head moved, repeat this step on the new one.
6. **Watch the merge only.** The integration branch is not re-tested after the merge. On a conflict or "head branch is out of date", read `reference/bringing-up-to-date.md` (rebase, never merge the integration branch in; force-push with lease only with the user's permission), wait for the gate again (with `ci: none`, repeat *Merge with no CI*) and go back through step 5 on the new head. If the branch is later found broken, open a `ci-fix` or `debug` run for it.
7. **Clean up after each merge**, from the main checkout. A branch in a worktree: leave it first (`cd` to the main checkout; a session that entered it with `EnterWorktree` uses `ExitWorktree` with `keep`), then `git worktree remove <dir>`, never with `--force` (when git refuses, keep it and report its files), then delete the branch remotely and locally after the check of *Leave the repository clean*, step 3. A branch in the main checkout: switch off it first, then delete it the same way. Then update the integration branch (*Leave the repository clean*, step 1). A batch branch is cleaned up with the branches and worktrees of its delivered features, after the checks of `batch-branch.md`, *Clean up after the merge*. When the run is over (one PR or a whole queue), finish with *Leave the repository clean*.

## Merge with no CI (`ci: none`)

With `ci: none`, nothing outside this machine verifies the merge and no branch protection enforces any of this, so these steps are the gate. Never call `gh pr checks` and never route a failure to `ci-fix` or `ci-triage`.

1. **Head on the latest base.** `git fetch origin`, then `git merge-base --is-ancestor origin/<integration> HEAD`. If it fails, rebase and push as in `reference/bringing-up-to-date.md`, then continue from step 2 on the new head.
2. **Reuse a result only when nothing checked has changed.** Take the last full run recorded with its commit (the feature's `result.md`, or the `debug` note) and list `git diff --name-only <commit>..HEAD`. If every file is under `.project/memory/`, `.project/features/` or `.project/work/` (plus `get integrations.docs-dir` with `docs: markdown`), reuse that result. Any other file, from a fix or a rebase, `.project/facts/` included, means running the touched layers again.
3. **Run the full checks** of each touched layer on that head, through the `test-runner` agent (`scope: layer-full`), one layer at a time.
4. **A failing check blocks the merge.** It is a finding for the owning skill (the routing table). After the fix, push and repeat from step 1.
5. **Journeys.** With `e2e: local` and `e2e-local-runs: build`, no journey runs here and the description says journeys were last run during the build. With `e2e-local-runs: merge`, also run the PR's journeys on this head through `test-runner` (`scope: journey`) under the rule of step 2; a failure blocks as in step 4.
6. **Record and merge.** Put the commands and results (or the reused run and its commit) in the PR description with `gh pr edit`, say that no automated check exists for a touched layer with no test, typecheck or lint commands. Once review coverage is checked, repeat step 1's check just before merging, because nothing else stops an untested combination here: if the base has moved, go back to step 1. Then merge with `merge-method`.

## Several branches and out-of-date branches

- Two or more unrelated branches ready at once (not the features of one `implements` batch, which arrive as one branch) are delivered **one at a time**: read `reference/merge-queue.md` and follow it.
- A conflicting or out-of-date branch is rebased, never merged into: read `reference/bringing-up-to-date.md`.
- Every push of a PR branch follows `reference/pushing.md`: one push per stage.

## Leave the repository clean

After the last merge of the run, from the main checkout. **What belongs to the other session is left alone**: the worktree and branch that a claim or a batch record names (`.claude/scripts/main-checkout.sh status`, `.project/worktrees/batch-*.md`, `run-*.md`, `implement-queue.md`), the spec branch while it holds specs that are not built, and every open design draft (branches `<spec branch>-draft-*`, worktrees `spec-*`), which only `/yads:feature-design` removes.

1. **The local integration branch.** When the run worked in a worktree: `main-checkout.sh update`, and never a switch. It fast-forwards the branch when it is checked out in a clean main checkout, or nowhere; otherwise (changes there, borrowed, another worktree) it leaves it alone and says why in one line, which goes in the report. Exit 3 means the branch moved but a dev service does not answer: read its log and say so. When the run worked on a branch of the main checkout: `git switch` to the integration branch, then `git pull --ff-only`.
2. `git fetch --prune` drops remote-tracking refs of branches deleted on the remote. Then check that each branch merged in this run is really gone there: `git ls-remote --heads origin <branch>` prints nothing. One that is left (a deletion that failed or was refused) blocks the next branch with its name: when `git cherry origin/<integration> origin/<branch>` prints no `+` line, delete it again, or give the user the command when a permission rule refuses it.
3. List local branches whose upstream is gone (`git branch -vv`, `: gone]`). A rebase merge gives the commits new hashes, so `git branch -d` refuses them as "not merged". For each, check that none of its commits is missing from the integration branch: `git cherry origin/<integration> <branch>` must print no `+` line (an empty commit always shows `+` and does not count). A merged PR under the same name proves nothing (a reused name may have one from an earlier round). Then `git branch -D` it; a gone branch that still has `+` commits is kept and reported, never deleted. The feature branches of a batch have no upstream and always show `+` after their squash: they are handled only by `batch-branch.md`, *Clean up after the merge*.
4. Remove the worktrees of this run's merged branches (`git worktree remove`, never `--force`, then `git worktree prune`) and delete their helper branches if the tool that created them left any.
5. Check that `git worktree list` and `git branch` show only the integration branch, the branch the user has checked out and branches still in progress, those of the other session included, and that `git status` of the main checkout is as the run found it. Report anything left and why: uncommitted changes, an unmerged branch, a PR waiting on the user.

Anything beyond this (promoting to the protected branch, tagging, deploying) is manual; reviewing a promotion is the user-started `release`.

## Output

PR URL, PR class, reviewers run and their findings with resolution (follow-ups recorded, any owner answer), gate state, merge result, cleanup done, late notes not pushed and where they will ride, and the documentation line of step 2. For a batch branch, give one line per feature (`batch-branch.md`, *Report*). For a queue, add the per-branch table and the final state of the local repository (branches and worktrees left, and why). When the user started this skill (not `implements`, `debug` or `ci-fix`), end with one line: run `/clear` before the next batch (what was done is in `.project/memory/`).

## Optional tools (MCP)

GitHub server (`mcp__github__*`): review threads and check details when available; `gh` stays the default and is what this skill's commands use. Which servers exist and their fallbacks: `.claude/scripts/project-info.sh get "integrations#Optional tools"`; a missing server is not a blocker.

## Good practices

- Keep the PR to one logical change with a title in the commit format; a reviewer should be able to say what it does in a sentence. (A batch PR is one change per feature, each with its own section.)
- Put the why and the verification in the description: how it was checked, what to look at, what is out of scope.
- Fix what blocks and record the rest as follow-ups; ask the owner rather than run another round.
- Answer every finding explicitly (fixed, not an issue and why, accepted risk).
- Merge in dependency order and retarget stacked PRs as their base merges.

## Avoid

- Merging with the gate check red, pending or bypassed, or with `ci: none` on a failing or unrecorded local check.
- Reviewing with uncommitted changes in the tree, or the whole repository instead of the branch's own range.
- Force-pushing or rewriting history on a shared branch.
- Merging a PR targeting the protected branch, unless `branching: trunk` makes it the integration branch.
- Leaving merged branches and worktrees behind, removing a worktree with `--force`, or touching those of the other session.
- Switching the main checkout for a run that worked in a worktree.
- Pushing several branches at once so that their CI runs overlap, or starting a PR's CI while another run is in progress.
- Pushing a branch before its review, fixes and memory are committed, or in pieces while the gate runs (`reference/pushing.md`).
- Merging the integration branch into a working branch to resolve a conflict (it blocks a rebase merge); rebase instead.
- Deleting a local branch only because its upstream is gone, without checking that its commits are in the integration branch.
- Starting a fix pass for a non-blocking finding, treating a re-check as a new review of the area, or a second fix pass without the owner's answer.
- Opening a separate branch or PR for memory (that costs a second CI cycle). A late gotcha or decision rides on the next PR; a standalone `chore/<slug>` PR only when no code PR is open or coming.

## Docs impact

Carried by the branch and checked in step 2. Report per the layer-skill contract (`project-info.sh get overview.layer-skill-contract`).

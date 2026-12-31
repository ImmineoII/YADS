---
name: pr-manager
description: >-
  Use when a branch is ready to deliver, or for "open a PR", "ship it", "review this PR", "merge when green", PR status, review comments, a conflicting or stale PR, stacked PRs, cleaning merged branches; also after `implements`, `debug` or `ci-fix`, and for several branches at once. Never touches the protected branch, except through gated PRs when it is the trunk.
argument-hint: "[PR# | branch] (empty = current branch)"
---

# PR manager

A fix branch's PR carries the symptom, root cause and fix. A red gate goes to `ci-fix`, then watching resumes. Promoting to the protected branch is `release` (with `branching: trunk` there is no promotion: PRs merge into the trunk under this skill).

**Task / input:** $ARGUMENTS

Before anything else, read the project facts once per conversation and reuse them (layer-skill contract, *Lean sessions*): `.claude/scripts/project-info.sh get git-flow` (branches, merge method, gate check, allowed pushes), `.claude/scripts/project-info.sh capability` (every capability) and, of the layer-skill contract, the sections not read yet (`get "layer-skill-contract#Lean sessions,Capabilities,Worktrees,Which skill owns"`; the last one is the routing table), and the project's lessons (`"${YADS_PLUGIN_ROOT:-.claude}/scripts/lessons.sh" for pr-manager`; layer-skill contract, *Finding and changing code*). The order is fixed: **review the committed branch (with the full tests still owed beside it) and fix, then memory, then push and open the PR, then the gate with the re-check beside it, then merge.** Nothing here touches the protected branch. With `branching: trunk` the integration branch is the trunk: the PR opens into it and merges under the same gate, and it is never pushed to directly or force-pushed.

**Which folder.** A branch of `/yads:implements`, `/yads:feature`, `/yads:release` or `/yads:debug` is checked out in a worktree (the caller names it; `git worktree list` shows it). Work there: every command, edit, review and commit below runs in that folder, "the checked-out branch" and "a clean working tree" mean that worktree, every agent gets its absolute path, and tests and full checks run in the borrowed main checkout (layer-skill contract, *Worktrees and the main checkout*). The branch checked out in the main checkout does not change for such a run. Any other branch is handled in the main checkout, as the user left it: before switching or editing there, check that it is not borrowed; when it is, wait as the contract says (*In the main checkout itself*).

**The spec branch** (`branch-spec` of `git-flow.md`) is delivered only when the user asks for it: a spec normally travels with the PR that builds it. It holds specs only, so nothing is reviewed and step 2 does nothing on it.

**A branch that `implements` joined** from several features: read its file before anything else, because it changes the steps below.
- **A batch branch** (`branch-batch` of `git-flow.md`, default `feat/batch-<ids>`): one branch, one pass through the Process, never a merge queue. `implements/reference/batch-branch.md`.
- **A group of a run** (`implements` says so when it hands over the branch): steps 1 and 2 only, with the re-check of the fixes between them; nothing is pushed. `implements/reference/run-branch.md`, *Review and join a group*.
- **The run branch** (`branch-run`, default `feat/run-<id>`): its groups are already reviewed, so it starts at step 3. The same file, *Deliver* and *Clean up after the merge*.

## Claude review

Claude is the only reviewer: the `code-review` skill and the `security-reviewer`, `privacy-review`, `contract-reviewer` agents (plus the `design-system` review for UI), all run from the installed plugin, or from the checked-out branch's `.claude/` when the setup was copied there. The range, the class, the reviewers and their triggers, the stop rule and the record are in `reference/review-rounds.md`; read it before the review.

- **A branch with no PR** is reviewed before its PR opens (step 1).
- **A request only to merge an open PR, or only to clean up merged branches:** `reference/merge.md`; a PR with no review is reviewed first.
- **A review-only request** ("review this PR", or an open PR with no `## Review` section, for example one opened by hand) runs the same reviewers on that PR's range, as *Range and class* there says. It reports findings without fixing, posting or merging, and changes nothing on the PR.
- **A commit added after the review** is reviewed on its own patch at *Coverage before merge* (step 5), never by a `code-review` run over the PR.

## Process

1. **Review and fix, before anything is pushed.** Read `reference/review-rounds.md` first.
   - **Review.** Fetch the base, require a clean working tree, classify the branch and start every reviewer whose trigger applies together (a documentation branch gets no `code-review`). Reviewers are read-only.
   - **The full tests at the same time.** When the caller hands over full runs still owed (`implements`: the layers and their risk triggers), borrow the main checkout at this same head and start `test-runner` (`scope: layer-full`) in the same message as the reviewers: they read the worktree, the tests run in the main checkout. Edit nothing until all of them have answered, so that one fix pass covers both. When the main checkout is not free, the contract's *When it cannot be borrowed* decides; the review does not wait for it.
   - **Meanwhile**, prepare what does not change the reviewed files: the PR description, and the text of the memory entries of step 2.
   - **Sort the findings.** Only blocking findings and failed tests start the fix pass; the other findings become follow-ups. An open question (ambiguous defect, unclear fix, product or scope tradeoff) goes to the user; never guess.
   - **Fix** each blocking finding and each failed test with the skill that owns it (the routing table), one pass per layer, inline by default, and commit.
   - **Test the fixes.** Run the files that failed again. Run the typecheck and lint of every layer the fix commits touch, also when no test had failed: in a worktree the commit check skips them. Apply the risk triggers of `layers.md` (*Local full run: risk triggers*, `get "layers#Local full run"`) to the fix commits: a layer they newly trigger runs its full suite through `test-runner` now, and its record changes from `full suite: CI` to the local run. Then put the main checkout back (`return` with the name it was borrowed with: the one the caller gave, else the branch name). A test that still fails is not pushed: ask the owner (on a batch branch, `batch-stuck.md`).
   - The fixes are re-checked in step 4, beside the gate, not here, and never with a second `code-review`: you read their patches yourself.
2. **Memory, once, on the reviewed head** (not on the spec branch, above).
   - **Records.** Run the `memory` skill's `log`, unless the branch already carries its history row, and commit it (`docs(memory): ...`) on the branch, so the gate runs **once** on the final head with no follow-up memory PR. The review's follow-ups go in the feature's `result.md` or the fix note in the same commit.
   - **Lessons.** Run the `learn` skill with `notice: <evidence>` only when this piece of work has some: the user corrected the same kind of thing, a blocking finding or a failed check that can come back in other work, an instruction or fact that was wrong. It adds proposed rows to the same commit and asks nothing. Otherwise do not load it.
   - **Documentation.** With `docs: hosted` no page is written here: the `Docs to update:` line in `result.md`, the fix note or the history row names the pages, and `/yads:release` writes them all at once (contract, *Documentation impact*). A branch that arrives with neither that line nor `Docs impact: none` gets one now, from its changed files and `get docs-map`; when a fix of the review changed a documented behaviour, correct the line. With `docs: markdown`, run the `docs` skill inline as an orchestrator's trigger and commit the pages on the branch. With `docs: none` the line is `Docs impact: none`.
   - **A batch branch:** this step is `implements` Phase C, for each feature still on the branch.
3. **Push and open the PR, once.** (Several branches ready at once: push and open only the head of the queue, `reference/merge-queue.md`.) No confirmation is needed for the project's own branches.
   - **Push** as `reference/pushing.md` says: rebase on the base when it has moved, then one push. A branch built on the PR branch of an earlier run waits here until that PR has merged (*A branch built on another run's PR*, there).
   - **Head and base.** Head is the working branch, base is the integration branch; a stacked feature targets its dependency's branch until that merges (`reference/pushing.md`, *Stacked PRs*).
   - **Description, short.** What the change does and why, in a few lines (symptom, root cause and fix for a bug); how it was verified and what is left to check by hand; the `Docs to update:` line (or `Docs updated:`, `Docs impact: none`); the link to `result.md` or the note, which holds the criteria, the traceability matrix and the UI checklist and is not copied here; and the `## Review` section of `reference/review-rounds.md`. A batch's title names every feature, and its description has one short section per feature with one shared `## Review` (`batch-branch.md`, *Deliver*).
   - **e2e needs no decision here.** With `e2e: local` or `off` no pull request runs it in CI (journeys at merge: *Merge with no CI*, step 5). With `e2e: ci`, `get tooling.e2e-ci-gate` says which set a pull request into the integration branch runs on its own (trigger paths in `get tooling.ci-workflow`); the full-set label (`get tooling.e2e-full-label`) has no effect there, so do not ask which suites to include and add no e2e label. Never start e2e locally to "check first"; the PR's smoke job is the check, and the full set is proved on the pull request into the protected branch.
4. **Gate, re-check and later commits.** Right after the push, start the watch of the gate (step 5) in the background and, when there was a fix pass, the **re-check** of the fixes, once (`reference/review-rounds.md`, *Fix pass and re-check*). With `ci: none` it runs beside the full checks of *Merge with no CI*. Nothing merges without its verdicts. A blocking finding still open is the owner's decision, not a second pass; ask at once, without waiting for the gate. A red job goes to `ci-triage` and is fixed through `ci-fix`; a conflict or an out-of-date branch is rebased (`reference/bringing-up-to-date.md`). The commits this adds are reviewed on their own patches (`reference/review-rounds.md`, *Coverage before merge*).
5. **Merge**, 6. **watch the merge** and 7. **clean up:** once the watch of the gate has started (with `ci: none`, once the PR is open), read `reference/merge.md` and follow it. A green gate alone is not enough: it also checks the layers left to CI, the review coverage and the exact head. In every case:
   - Never merge a PR whose base is not the integration branch; if it is the protected branch (and not the trunk), stop and tell the user, whatever the `ci` value.
   - If the user asked to review it themselves, leave it open.
   - Clean up after each merge, and never touch the worktree or branch of another session.

## Merge with no CI (`ci: none`)

Only with `ci: none`: read `reference/no-ci.md` and follow its steps. They are the gate, because nothing outside this machine verifies the merge. Never call `gh pr checks` and never route a failure to `ci-fix` or `ci-triage`.

## Several branches and out-of-date branches

- Two or more unrelated branches ready at once (not the features of one `implements` batch, which arrive as one branch) are delivered **one at a time**: read `reference/merge-queue.md` and follow it.
- A conflicting or out-of-date branch is rebased, never merged into: read `reference/bringing-up-to-date.md`.
- Every push of a PR branch follows `reference/pushing.md`: one push per stage.

## Output

PR URL, PR class, reviewers run and their findings with resolution (follow-ups recorded, any owner answer), gate state, merge result, cleanup done, late notes not pushed and where they will ride, and the documentation line of step 2. When step 2 proposed lessons, or a stronger place for one that came back, list each (the rule and where it would go) and ask for a yes or no: on the answer, run `learn` to settle them. No answer changes nothing: they stay proposed. For a batch branch, give one line per feature (`batch-branch.md`, *Report*). For a queue, add the per-branch table and the final state of the local repository (branches and worktrees left, and why). When the user started this skill (not `implements`, `debug` or `ci-fix`), end with one line: run `/clear` before the next batch (what was done is in `.project/memory/`).

## Optional tools (MCP)

GitHub server (`mcp__github__*`): review threads and check details when available; `gh` stays the default and is what this skill's commands use. Servers and fallbacks: `.claude/scripts/project-info.sh get "integrations#Optional tools"`; a missing one is not a blocker.

## Good practices

- Keep the PR to one logical change with a title in the commit format; a reviewer should be able to say what it does in a sentence. (A batch PR is one change per feature, each with its own section.)
- Put the why and the verification in the description: how it was checked, what to look at, what is out of scope.
- Fix what blocks and record the rest as follow-ups; ask the owner rather than run another round.
- Answer every finding explicitly (fixed, not an issue and why, accepted risk).
- Merge in dependency order and retarget stacked PRs as their base merges.

## Avoid

- Merging with the gate check red, pending or bypassed, or with `ci: none` on a failing or unrecorded local check.
- Force-pushing or rewriting history on a shared branch.
- Opening a separate branch or PR for memory (that costs a second CI cycle). A late decision or lesson rides on the next PR; a standalone `chore/<slug>` PR only when no code PR is open or coming.

## Docs impact

Carried by the branch and checked in step 2. Report per the layer-skill contract (`project-info.sh get "layer-skill-contract#Documentation impact"`).

# Pushing a PR branch

Read by `pr-manager` and `ci-fix` before every push of a PR branch. Each push starts a CI run and a newer push cancels the running one, so a PR gets **one push per stage**: the first push, each CI fix, each rebase. The commits are pushed as they are: nothing is squashed or rewritten before the push.

## Rebase before the first push

Another session may have merged since the branch was made, so its first push starts from the current base and no force push is needed later. With everything committed and a clean tree:

1. `git fetch origin <base>`: the integration branch, or for a stacked feature its dependency's branch.
2. When `git merge-base --is-ancestor origin/<base> HEAD` fails, note the old base and head, then `git rebase origin/<base>`.

   **A stacked branch** moves only its own commits, also when its dependency has merged and its base is now the integration branch: `git rebase --onto origin/<base> <old dependency head>`, with the commit of the dependency's branch it was built on (its recorded base; else the last commit of `git log HEAD` that is not its own, checked by hand). A plain rebase would bring back what the dependency has dropped or rewritten since.

   Then `git log --oneline origin/<base>..HEAD` must show only the branch's own commits.
3. Resolve conflicts and reconcile the two backlog tables as `reference/bringing-up-to-date.md` says, also after a clean rebase.
4. A commit whose patch changed is reviewed on its own patch (`reference/review-rounds.md`, *Coverage before merge*), and a conflict in code or tests is tested again (`reference/merge-queue.md`, step 5). For a batch branch, rewrite the commits in its record.

**A branch built on another run's PR** (`implements`, *The run base*) is not pushed before that PR has merged: until then it holds commits that are not its own. Wait for the merge with one background command, not by polling. Then rebase only its own commits, with the recorded run base: `git rebase --onto origin/<base> <run base>`, and check that `git log --oneline origin/<base>..HEAD` shows nothing else. When the earlier PR was closed or stays open for the user, ask: wait, or go without its commits (the same command; code that needs them fails its tests, so run them again).

Once the branch has been pushed, a rebase follows *Pushing a rewritten branch* in `reference/bringing-up-to-date.md` (ask once before `--force-with-lease`).

## One push per stage

- **First push** (`pr-manager` step 3): the whole branch, reviewed and fixed, with its memory commit. `implements`, `debug` and `ci-fix` never push a branch before handing it to `pr-manager`.
- **CI fix** (`ci-fix`), a fix after the re-check, or a fix for a commit added later: all the commits of one attempt, then one push.
- **Rebase** (`reference/merge-queue.md`, `reference/bringing-up-to-date.md`): one push.
- **A batch branch rebuilt after a push** (a feature was left out, `implements/reference/batch-stuck.md`, *Leave a feature out*): everything of the rebuild first, then one `git push --force-with-lease`. The user's answer "leave it out" is the permission, for that push only.
- **Late notes.** A follow-up, decision or lesson decided while the gate runs or at merge time is never pushed alone: it rides on the next push of that branch if one is coming, otherwise on the next PR (git-flow, *No docs-only branch*), and the report lists it with where it went.

Fix commits on a batch branch, those of `ci-fix` included, carry the trailer `Feature: F<n>` with the feature they serve, or every id of the batch when they belong to none in particular.

## Stacked PRs

A stacked PR's base is its dependency's branch, which runs no CI. When the dependency merges:

1. Retarget it first: `gh pr edit <n> --base <integration>`. Retargeting alone starts no CI, and a push made before it starts none either.
2. Rebase only its own commits on `origin/<integration>` (*Rebase before the first push*, *A stacked branch*), with the conflict rules of `reference/bringing-up-to-date.md`.
3. Push once, so its first gated run is push-driven (a rewritten branch needs force-with-lease, with the user's permission).
4. If there is nothing to push, make an empty commit `git commit --allow-empty -m "chore(ci): run the gate after retarget"` and push it: exactly one gate run. With `ci: none` there is no gate to start: skip the empty commit and follow *Merge with no CI*.

A queued PR that is already open goes through these steps too (`reference/merge-queue.md`): read its base (`gh pr view <n> --json baseRefName`) before any push.

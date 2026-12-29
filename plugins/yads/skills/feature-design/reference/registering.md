# Register an approved spec

Read by `feature-design` steps 6 and 7. It holds the review of a spec against the backlog, and the way a draft branch reaches the spec branch. `<spec branch>` is `project-info.sh get git-flow.branch-spec`, `<draft branch>` is `<spec branch>-draft-<name>` (`SKILL.md`, *Where this runs*).

## Backlog review

Every spec is reviewed against the other features **before the user approves it**, and again for what changed since when it is registered. The other sessions design at the same time, so what was true when the interview started may not be now.

**Read** (after `git fetch origin`; with `git show <ref>:<path>`, never from the files of the main checkout):

- the rows of `backlog.md` on `origin/<integration>` and on the spec branch, and the `spec.md` of every `draft`, `todo`, `in-progress` and `blocked` feature that touches the same area, data or screens (its Goal, Acceptance criteria, Decisions and Architecture). Pick them from the titles and projects, then search all the specs for the models, routes, shared types and components this one names;
- the features finished since the draft was made (the new rows of `backlog-done.md`), whose code this spec did not see, and the commits of `decisions.md` since then;
- the other open drafts (`git for-each-ref --format='%(refname:short)' 'refs/heads/<spec branch>-draft-*'`): the `spec.md` in each one's worktree, read-only. One with no spec yet is only named to the user.

**Look for:**

| Finding | What to do |
|---|---|
| **Duplicate:** another feature already gives this result, or most of it | ask: merge into one (which one stays), cut this one down, or drop it |
| **Contradiction:** opposite rules, access, limits or behaviour, or two shapes for the same model, route, type or component | ask which one is right, with a recommendation; change this spec, and never the other one without the user's yes |
| **Missing dependency:** this one needs a schema, API or component that another unfinished feature makes | set `Depends`. When that feature is still an open draft it has no id: ask whether to register it first, or to make this one independent |
| **Reverse dependency:** an unfinished feature needs what this one makes | propose the `Depends` for that feature, and write it only after the user's yes |
| **Wrong dependency:** an id that does not exist, or a circle | correct it, or ask when it is not evident |
| **Outdated:** a feature finished since changed what the spec relies on | read the code again and correct the Architecture; ask when a criterion changes |
| **Overlap only:** the same files or a second migration, with no contradiction | no question: one line to the user. Overlap alone is no reason for a `Depends` |

Never call two features free of conflict: say "no conflict found", and which features were compared. A feature that is being built (`implement` claim, batch records) is not changed without asking.

**Show the result** with the spec, in a few lines: the features compared, each finding with its resolution, the overlaps. What was decided goes in the **Decisions** of the spec. Then commit the draft with both commits it was compared with, so that the second review reads only what is new:

```
docs(memory): draft <name>

Reviewed-against: <commit of origin/<integration>> <commit of the spec branch, or "none">
```

## Register

One feature at a time, when the user has approved it. The `design` claim is held only from step 1 to step 5: **never wait for an answer while holding it**. Whenever the user must be asked, put the spec worktree back as it was, release the claim, ask, then start again from step 1.

1. **Commit the draft, then claim.** The draft worktree has no uncommitted file. `.claude/scripts/main-checkout.sh claim design "register <name> in .project/worktrees/spec"`. Refused: another session is registering, which is short. Try again every 10 seconds for up to 2 minutes, in one command. Still refused: show the claim and ask, as the contract says (*One run of each kind*).
2. **Refresh the spec branch** (below).
3. **Review again, only what changed** since the `Reviewed-against` commits: the new rows, specs, finished features and decisions, with the table above. Nothing new, or overlap only: go on. Any other finding: release and resolve it as in the backlog review. When that changes the spec, the user approves it again.
4. **Bring the feature over.** All with `git -C <absolute path of the spec worktree>`, after checking that its `branch --show-current` is the spec branch:
   - **New feature:** the id is the highest across `backlog.md` and `backlog-done.md` there, plus one. `git checkout <draft branch> -- .project/features/active/draft-<slug>`, then `git mv` the folder to `<id>-<slug>`. Replace the temporary name in every file of the folder (the title of `spec.md`, the paths in **Design spec**, the title and `covers` of `uxui.md`): `grep -rnE 'draft-<slug>|F\?' <folder>` must print nothing.
   - **Existing feature** (it has an id): the draft holds the commit its copy was taken from (`Drafted-from`). When `git diff --quiet <that commit> <ref> -- <folder>` fails for the spec branch, or for `origin/<integration>` when the folder is there, somebody changed it meanwhile: release, show the difference and ask. Otherwise `git rm -rq --ignore-unmatch <folder>`, then `git checkout <draft branch> -- <folder>`.
   - **Its row** in `backlog.md` with status `todo` (an existing row is changed, never doubled), its `Depends`, and the decision or gotcha that must be recorded. No history row and no `current-state.md` change.
   - Stage only these paths, look at `git diff --cached --stat`, and commit `docs(memory): define F<n> <slug>`: **one commit per feature**.
5. **Release:** `main-checkout.sh release design`, also after a failure.
6. **Remove the draft**, only when every feature in it is registered. Compare first: `git diff <draft branch>:<draft folder> <spec branch>:<feature folder>` shows only the replaced names. Then, from the main checkout, `git worktree remove .project/worktrees/spec-<name>` (never `--force`) and `git branch -D <draft branch>`. A difference that is not a name is shown to the user, and the draft is kept.

## Refresh the spec branch

Only while holding the `design` claim. The branch is local and is never merged itself: `/yads:implements` takes each spec to the integration branch with the code that builds it. `git fetch origin`, then list its commits, `git log --reverse --format='%h %s' origin/<integration>..<spec branch>`. One is **still waiting** unless its feature is already in `origin/<integration>`: a row in `backlog-done.md`, or a folder there with the same spec.

| Spec branch | Do |
|---|---|
| its worktree has uncommitted files | a registration was interrupted, or somebody edited there: release the claim, show them and ask |
| missing | `git worktree add --no-track -b <spec branch> .project/worktrees/spec origin/<integration>` |
| nothing waiting | in its worktree, `git switch --no-track -C <spec branch> origin/<integration>` |
| every commit waiting | continue there |
| some delivered, some waiting | note the old head for the report, then in its worktree `git switch --no-track -C <spec branch> origin/<integration>` and `git cherry-pick <sha>` of each waiting commit, in order. In a conflict in `backlog.md` or `decisions.md` keep the integration branch's rows and add this commit's own; any other conflict: `git cherry-pick --abort`, `git reset --hard <old head>`, release the claim and ask |

When only the branch exists, add its worktree first: `git worktree add .project/worktrees/spec <spec branch>`. The backlog there then holds every delivered and every waiting feature, so no id is used twice.

Git refuses when the spec branch is checked out somewhere else (the main checkout, for example): release, say where and ask.

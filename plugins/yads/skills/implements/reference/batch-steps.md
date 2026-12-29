# Batch steps: plan and build two or more features

Read by `implements` Phase A when a group has two or more features, and by `suggest-groupings.md` for the planning rules. How each step is joined, tested and delivered is in `batch-branch.md`.

- **Batch:** two or more features of one group (`SKILL.md`, *One batch, one PR*; the ids given in the command are one group, and "run" in the batch rules means the run of one group), also when they change the same files, depend on each other or change the schema, joined on one batch branch and delivered through one PR.
- **Step:** the features of a batch that are built at the same time. A batch has one or more steps, built in order.
- **Overlap:** two features change the same file. **Heavy overlap:** both specs restructure the same component, function or module, or change the same table or enum of a database.

## Plan the steps

Everything here is reading: write nothing, not even the claim, until the plan is complete.

1. **Which features can be built.** Judge every selected feature:
   - Its row is not `todo` (`draft`, `blocked`, `in-progress` with no batch record): not built, its state goes in the report.
   - Each id in `Depends` is looked up as `implements` Phase A step 1 says. "Not in parallel with F<n>" is **not** a dependency: it is judged as overlap (point 3).
   - It depends on an unfinished feature that is **not selected and has no open PR**: not built. The report names the missing feature and gives the `/yads:implements` command that includes it when it is `todo`, or its state otherwise.
   - It depends on a feature that is not selected and **has an open PR**: when that PR's branch is the run base (`SKILL.md`, *The run base*), the dependency counts as finished. Otherwise it is built in step 1 on that PR's branch and delivered alone after the batch (`batch-branch.md`, *What joins*). When it also depends on a feature of this batch, no branch holds both: not built in this run.
   - It depends on a feature that is not built, or that is delivered alone: not built in this run either, with that reason.
   - **A circle** in the dependencies stops the run: name its ids, write nothing, and point to `/yads:feature-design`.

   The features that are left form one batch, whatever their number. One feature left is a run of one feature.
2. **What each one changes.** From the spec's Architecture section: the files and modules it names, the schema changes (which database, which tables and enums), whether it changes shared infrastructure (CI, environment, bring-up). When a spec names an area and not its files, look the files up (Graphify's `query_graph` tool, or a search).
3. **Which pairs cannot share a step.** Draw every dependency as an arrow from the dependency to the feature that needs it. Then take the pairs that have a heavy overlap, in ascending order (by the lower id, then by the other one):
   - a path of arrows already leads from one to the other, directly or through other features: they are ordered, add nothing. This is how the dependencies win over the ids;
   - no path: add an arrow from the lower id to the higher one. The id is only this tie-breaker.

   A plain overlap adds no arrow: those features can share a step. **Neither do two schema changes**, in different databases or in different tables of the same one: only generating the migrations takes turns (*Each prompt*). Two cases on the same database count as a heavy overlap:
   - it has no `*.migrate` recipe in `layers.md` that generates against a database built from the migration history (a tool that generates against the shared dev database would find there the tables of the other feature);
   - both change something that each migration writes whole, such as the list of replicated columns of a publication: the later migration would drop what the earlier one added, and comparing with the schema does not show it.
4. **The steps.** A feature with no arrow into it is in step 1. Any other is in the first step after the steps of all the features with an arrow into it.

   Example: F5 depends on F9, and F7 has a heavy overlap with both. F5 and F7 have no path, so F5 → F7 is added. F7 and F9 now have one (F9 → F5 → F7). The steps are F9, then F5, then F7.
5. **Print the plan**, then start without asking:
   - the steps in order, with their features, and how many are built at once (`3 at once, then 1`); when it is one at a time from start to end, the reason in one line;
   - for each feature not in step 1, the reason: depends on, or heavy overlap (with the component, table or enum), with the other id. "Both change a schema" is not a reason. When the order goes against the ids, say which dependency decides it;
   - the expected overlaps, with the files;
   - the features not built in this run, with the reason;
   - **one warning line** with a better split when the batch has more than 5 features, or when a feature that changes shared infrastructure stands next to application features.

## Build a step

Every feature of a batch is built by a build subagent, also when it is alone in its step: the main session then holds only the reports, not the code of every step. A run of one feature is built in the main session, without one. In a run of several groups, some features of this one may already be built, and features of later groups are built beside it (`build-ahead.md`).

- **Write the batch record first** (`batch-branch.md`, *Batch record*), then create the worktrees of this step only.
- **The step base.** In step 1 it is the run base (`SKILL.md`, *The run base*; usually the fetched `origin/<integration>`), one commit for all of them. In a later step it is the head of the batch branch when the feature starts: with an early start (below) the previous step is joined and its tests are running, otherwise it is `tested` and the main checkout is put back. Write it in the record: it is the commit the feature's own work starts from.
- **Early start.** The next step is built while the tests of the previous one run. As soon as the main checkout is borrowed for those tests (`batch-branch.md`, *Tests of a step*), start `test-runner` in the background and spawn the features of the next step in the same message. When the step needs a joint replay of its migrations (*Tests of a step*, point 2), both wait until it has passed.
  - **A feature waits for the end of the tests** when its spec changes a schema, or needs any other file generated on the main checkout (a schema copy, a lockfile): the tests hold the main checkout. The other features of its step do not wait for it.
  - **Nothing starts early** when the borrow is refused, when a question about a feature already on the batch branch is open, or when the previous step joined nothing.
  - **Only one step ahead:** a step is joined when the previous one is `tested`, never before, and the step after it starts only then.
  - A failure in the running tests is handled in the batch worktree, by the rules of `batch-branch.md`, while the build goes on. When its fix changes a shape, route or type that a feature being built uses, tell that subagent with `SendMessage`; when it has already finished, adapt its code after the joining, as a fix commit of its feature, before the tests of its step.
- **Create the worktrees yourself**, one per feature, as for a single feature (`implements`, *Git branch policy*: the command, a worktree or branch that exists already), with the step base as `<base>`. Check that `git -C <dir> rev-parse HEAD` prints the step base, and that the folder is git-ignored (`git check-ignore -q .project/worktrees/x`, otherwise add `**/.project/worktrees/` to `.git/info/exclude`). The orchestrator stays in the main checkout or moves with `cd`, never `EnterWorktree`.
- **Do not use `isolation: "worktree"`.** It branches from the remote's default branch (`origin/HEAD`), which can be the protected branch with an older layout, and never from the batch branch. The subagent then starts without the skills, the facts or whole folders, and either stops or builds on the wrong code.
- **Spawn all the features of the step in one message** (those that wait for the main checkout follow in a second one) with `Agent` and no `isolation`, at most 4 at once unless the user gives another number: the others start as each one ends. Tell each subagent its absolute worktree directory: it works only there (it borrows the main checkout only to generate a migration or another file, and puts it back at once), starts with `cd <dir>`, and stops if `git branch --show-current` is not its feature branch.
- **When a subagent that borrows ends or fails**, run `main-checkout.sh status`. A borrow still in its name blocks the others: copy the files it generated to its worktree, clean up as the contract's *Generated files* says, then `return` with its name.
- **When they are all built and the previous step is `tested`, join the step** (`batch-branch.md`, *Join a step*).

**Agent per feature kind** (an agent whose capability is off is not spawned: a feature that is only about it should not have been queued, so ask the user)
- `fullstack`: application features (runs the `db`, `backend` and `frontend` skills the spec needs, in order).
- `tooling`: CI, container, environment and e2e-stack features (runs `github-actions`, `docker`, `env-config` and `e2e`).
- `integration-test-writer`: a feature that is about integration tests. `e2e-test-writer`: a feature that is about e2e journeys. They run the `integration-test` and `e2e` skills. Tests that belong to a new development feature are written by `fullstack` with the layer, so Phase B never spawns these two for gap-filling. A test feature that also needs a small stack change goes to `e2e-test-writer` alone; for a larger stack change, `tooling` builds that part first and `e2e-test-writer` works in the same worktree after it, never both at once.
- `mod-author`: Claude Code mods, under `.claude/skills/<mod>/` or in a plugin folder.
- `general-purpose`: otherwise.

**Each prompt** is self-contained and:
- names the skills to invoke with the `Skill` tool in order and, if the `Skill` tool is unavailable to it, tells it to read the `SKILL.md` in full and follow it;
- tells it to locate and assess code with Graphify's `query_graph` tool (see `project-info.sh get "layer-skill-contract#Finding and changing"`), and in a later step to read the source for what the earlier steps added, because the graph does not hold it;
- gives the spec folder path, the project facts to read (`project-info.sh get overview`, `get layers`, `get design`), the design record and pages the spec names (a UI subagent must read the design first, must not call `uxui` for a change the record already covers, and reports back instead of guessing when none is named), its worktree directory and branch name, and the layers to run (as in the inline case);
- **in a later step**, gives the finalized shapes of the features it depends on (from their reports) and says that their code is already in its worktree;
- **with an early start**, says that the tests of that code are still running: it never borrows the main checkout, it reports a defect it finds in that code instead of fixing it, and when it turns out to need a generated file it commits what it has, stops and says so. It goes on in the same worktree once the tests are over;
- **for an expected overlap in the same step**, names the other feature and the files: keep the change there small and leave the rest of the file as it is, so both sides can be kept when the branches are joined;
- **for a schema change**, tells it to generate the migration from its own commit, on the borrowed main checkout, never by hand. Its commit already holds the migrations of the earlier steps. The new migration's name must sort after every other one in the same folder (`ls -d <migrations folder>/*/ | sort | tail -1`; a plain `ls` ends with the lock file). It checks that name **before** it generates. When the clock is behind it, the migration is created without being applied (the recipe or the tool's option that only writes the file; with Prisma, `prisma migrate dev --create-only`), its folder gets the next free timestamp, and only then is it applied (with Prisma, `prisma migrate deploy`). A migration that is already applied is never renamed: the database would run it a second time;
- **when several features of the step change a schema**, names the others and their databases, and says that the main checkout is lent to one at a time:
  - a borrow refused with "already borrowed for" one of them, or with "another main-checkout.sh is working on the main checkout", is not a reason to stop. It waits with one foreground command that asks `main-checkout.sh status` every 10 seconds, for at most 9 minutes, until it prints `borrow: none`, then borrows; it does this again when another one was faster. After three waits, or a refusal for any other reason, it commits what it has and reports back. It never puts back a borrow that is not its own;
  - it borrows only for the commands that generate and check the migration, and returns at once, because the others are waiting;
  - when another one changes the **same database**, it leaves out the last command of the recipe, the one that applies the migration to the dev database: the tests of the step do it, after both were replayed together (`batch-branch.md`, *Tests of a step*). A copy of that schema in another layer is then never pulled from the dev database, which lacks the change: it copies the changed models and enums by hand and runs the project's check of the copy;
- tells it to commit small conventional commits, not touch `.project/` or the docs tool, not push, and **run no test at all**, whatever the skills it loads say: it writes the tests, and they run later on the batch branch (pass this on to each skill as a caller constraint). It runs lint and typecheck where its worktree can (a worktree has no installed dependencies): what cannot run there is reported as `not run: no dependencies in the worktree`, and the step's tests prove it (`batch-branch.md`, *Tests of a step*). It is also told the capabilities that change its work (`design`, `unit-tests`, `integration-tests`, `seed`, `e2e`);
- tells it to do the self-check of `reference/self-check.md` (give it the file's absolute path) on its own feature when its last layer is built, with the step base as the base of the diff, and to report the `Self-check:` lines and any open point;
- asks it to end the report with a `Tests to run:` list (per layer, the test files that cover what it changed, or the exact command of a test that belongs to no layer), any migration it wrote and every database it is now on (its recipe applied it, or a service its borrow restarted did), `AC<n> → test` lines, UI screenshot paths if it changed UI, and a `Docs impact:` line (pages and what changed), and to report branch, commits, files changed, finalized shapes, typecheck/lint results.

Subagents never edit the index or result files.

## What differs in the phases of `SKILL.md`

- **Before planning.** A `pending.md` change is noted in the batch record and written on the batch branch later (`batch-branch.md`, *Batch record*).
- **Phase A.** The base of a feature branch is its *step base*. Each feature branch brings only its folder, and the rows and decisions go in the first memory commit of the batch branch (`batch-branch.md`, *Batch record*). The `in-progress` status stays in the batch record until step 1 is joined. When a step is built, join it and run its tests; after the last one, every later phase works in the batch branch's worktree.
- **Phase B.** **A batch is tested on the batch branch only**, in the borrowed main checkout, because its workers run no tests: the scoped tests of a step after it is joined (a failure there is trigger 6), and at the end, on one head, each triggered layer in full, once for the batch and not once per feature or step, and the scoped tests of every feature in the other layers (`batch-branch.md`, *Tests of the whole batch*). A feature built by a worker but delivered alone (`batch-branch.md`, *What joins*) starts its own Phase B with the `Tests to run:` its worker reported, from its own worktree; a failure there is trigger 6 too. On a batch branch, first name the feature that causes the failure; the fix pass is that feature's. A feature that still fails is **stuck**, and the user decides whether it is left out or the batch is held (`batch-stuck.md`, *A stuck feature*).
- **Phase C.** The `done` features are those still on the batch branch, and one commit there holds the records of all of them.
- **Phase D.** Hand over the batch branch and its record, as one branch and never as a merge queue; a feature stacked on an unmerged dependency is handed over alone, after the batch.
- **When to ask.** A feature that waits on such an answer is **stuck**: it is left out, or the batch is held, only after the user has chosen, and *A stuck feature* in `batch-stuck.md` says when to ask: at once when it is already on the batch branch, otherwise at the end of the build.
- **Report.** It starts with its steps and one line per feature (its step, and delivered, left out, held or not built, with the reason), then gives once what is shared: the PR, the review result, the full test runs, and the branches kept and why (`batch-branch.md`, *Report*); a held batch adds the command that resumes it. A held batch keeps its batch record.

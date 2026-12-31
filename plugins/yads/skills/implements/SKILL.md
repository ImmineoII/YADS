---
name: implements
description: >-
  Builds, tests, documents, reviews and merges approved backlog features by following each spec, one PR per run. Invoked as `/yads:implements` for "build F12", "do the next feature", what can run next, or resuming a blocked feature. Defining features: `/yads:feature`; bugs: `/yads:debug`.
argument-hint: "[all|<id>...] (empty = suggest groupings)"
disable-model-invocation: true
---

# Feature implement

**Task / input:** $ARGUMENTS

This skill only **builds** features, following each `.project/features/active/<id>-<slug>/spec.md` exactly. A spec that is missing or too vague is marked `blocked` with the reason, never improvised.

**Read the project facts first**, once per conversation: `.claude/scripts/project-info.sh get overview`, `get git-flow`, `get "layers#Layers and commands,Rules for running"`, `.claude/scripts/project-info.sh capability` (plan no work for a skill whose capability is off) and `get "layer-skill-contract#Lean sessions,Capabilities,Worktrees"`. Every feature is built in a worktree; the main checkout is only borrowed.

**Invoking skills.** "The `x` skill", "→ `x`" and "run `x`" mean a `Skill` tool call: `skill: "x"`, `args`: the spec path, the layer or criteria in scope, the finalized shapes of the previous layer, and the caller's constraints ("do not log to memory yourself"). Never build a layer, write its tests, docs or memory entries, or open a PR without its skill loaded. One already loaded in this conversation (an earlier call, or the text of a slash command) is followed from there, except `code-review`, `uxui` with a new task and forked skills, which are called each time (contract, *Lean sessions*).

**Input:** feature ids (`F1`, `F2 F4`), or `all`.
- **None:** start nothing and don't assume `all`. Follow `reference/suggest-groupings.md` (groups, `AskUserQuestion`) and wait for the user's pick.
- **`all`:** the same file makes the groups; this run builds the first one, of at most 5 features.

**Phases:** A Development → B Tests → C Records → D PR & review. **One batch at a time:** a run delivers one batch and stops, unless the user picked several groups. What is left waits for the next run (*Report*), which can start while this PR waits for CI (*Phase D*).

**Several groups in one run.** Only when the user picked more than one group in the question of `reference/suggest-groupings.md`; ids given in the command are always one batch. Read `reference/run-branch.md` and `reference/build-ahead.md` before planning such a run: the groups are joined one after another, but features of a later group that nothing holds back are built at the same time as the first ones. Where they differ from this file or the batch files, they win.

**One batch, one PR, in ordered steps.** Two or more features of one group are a **batch**, whatever they change or depend on. Before planning one, read `reference/batch-steps.md` (planning, building, what differs in every phase) and `reference/batch-branch.md` (joining, tests, delivery); where they differ from the phases below, they win. The phases below are for one feature, with its own branch, commits and PR.

**Before planning, in this order:**

1. `.claude/scripts/main-checkout.sh status`. An `implement` claim is held → build nothing, ask as the contract says (*One run of each kind*), and touch nothing until the answer: that run may be using the borrowed checkout.
2. No claim, or the user chose to continue or abandon that run, but the main checkout is still borrowed. By the feature in the record:
   - its PR is open: an earlier run may be fixing its CI there, so ask before touching it;
   - a `fix-…`: `/yads:debug` is using it, so never put it back; wait for its `return` with one background command, and ask after 30 minutes;
   - otherwise: say so, then `main-checkout.sh return "<feature in the record>"`. If it refuses, show why and ask.
3. `git fetch origin`. Until the worktree exists, read the queue from there, never from the files of the main checkout, which may be old: `git show origin/<integration>:<path>` for `.project/features/backlog.md`, `backlog-done.md`, each `spec.md` and `.project/memory/pending.md`.
   - Rows and specs that are only on the spec branch (`get git-flow.branch-spec`, local) are in the queue too: read them the same way from there. A row on both that differs is the integration branch's, unless *The spec travels with the feature* says otherwise.
   - A `design` claim in `status` means that a spec is being registered: wait until it is released (at most 2 minutes, then ask). Design drafts (`<spec branch>-draft-*`) are not in the queue.
4. After the plan (Phase A, steps 1 and 2) and before anything is written: `main-checkout.sh claim implement "<ids> in .project/worktrees/<folder>"` (the folder of the feature, or of the batch), unless this run continues a claim. Then `main-checkout.sh step implement "<phase>"` after each phase, and `release implement` when the run ends, whatever the outcome (*Report*).

**Unfinished runs come first.** Before planning, look in `<main checkout>/.project/worktrees/`:
- `batch-*.md` that names an id of the input: continue that batch (`reference/batch-branch.md`, *Resume*) and build nothing twice.
- `run-*.md`, or `implement-queue.md` (its older name): settle it first (`reference/run-branch.md`, *A record found before planning*).
- `ahead-F<n>.md` for an id of the input: it is already built (`reference/build-ahead.md`, *When the run does not go as planned*).

**Pending first.** Before new work, retry every open item of `.project/memory/pending.md` (as fetched) whose blocker may have cleared (docs tool, credential, runner). Mark it done with `/yads:memory pending done <n>`, or leave it with a fresh note, written in the feature's worktree once it exists.

**No forced gates.** Print the plan and run Phases A–C with no approval pauses. This skill may, without asking, push a feature branch (of a batch or several groups, only the joined branch), open and comment on its PR, and merge it into the integration branch; it never pushes or commits to the integration branch directly. In every phase, **ask the user whenever there is a non-trivial doubt** (*When to ask*).

## Git branch policy

`project-info.sh get git-flow` is the policy. Specific here: each feature has its feature branch (pattern in `git-flow.md`; `<id>-<slug>` is the feature folder name) in its own worktree, where Phases A to D happen: code, tests, `result.md`, memory commit, review, push. The main checkout is never switched to a working branch, and its uncommitted changes are no reason to ask before it must be borrowed.

- **Create it** from the main checkout: `git worktree add --no-track -b <feature branch> .project/worktrees/<id>-<slug> <base>`.
  - The base is the run base (below), or the branch of its `Depends` when that dependency has an open PR, is not part of this run and is not on the run base.
  - If the integration branch does not exist on the remote, ask; with `branching: trunk` there is no separate one, so the base is the trunk and nothing else is created or updated.
  - Check that the folder is git-ignored (`reference/batch-steps.md`, *Build a step*). Then `cd` there, never `EnterWorktree`, and confirm the branch before the first edit, test or commit.
- **The run base** is the fetched `origin/<integration>`, unless an earlier run has pushed its branch and waits for CI. Look for it (`ci: github-actions`): `gh pr list --base <integration> --state open --json number,headRefName,headRefOid,isCrossRepository`. A PR whose branch has the name pattern of a feature, a batch or a run (`git-flow.md`) → read `reference/two-runs.md`, *Which base*, before planning. Any other PR is somebody else's code and never the base: it would run on this machine without a review.
- **It exists already** (an earlier run stopped): use a clean worktree again; when only the branch exists, `git worktree add .project/worktrees/<id>-<slug> <feature branch>`, without `-b`; a worktree with uncommitted changes is a question, with the files listed. Go on from the first step not done.
- **The spec travels with the feature.** `/yads:feature` leaves an approved spec on the spec branch, with no PR of its own.
  - Its folder or row is waiting there when `git log --oneline --cherry-pick --right-only origin/<integration>...<spec branch> -- .project/features/active/<id>-<slug>` prints a commit. A folder that only differs, with no such commit, is an old copy: leave it alone.
  - When the folder is on both and the integration branch changed it too since the two parted (the same command with `--left-only` prints a commit), say what differs and ask which one to build.
  - Otherwise bring it as the first commit of the feature branch, `docs(memory): define F<n> <slug>`: `git checkout <spec branch> -- .project/features/active/<id>-<slug>`, its row in `backlog.md`, and the decisions or lessons its commits there added (`git log -p origin/<integration>..<spec branch> -- .project/memory`). Take nothing of another feature.
  - Change nothing on the spec branch: `/yads:feature` drops what was delivered.
  - An open draft for this id (`git for-each-ref 'refs/heads/<spec branch>-draft-<id in lower case>-*'` prints a branch) means that its spec is being reworked: ask.

Spec, backlog, archive, `result.md` and memory changes ride on the PR that delivers the feature, never on a separate branch.

## Phase A — Development

1. **Check the dependencies.** A `Depends` id that is not in `backlog.md` is looked up in `backlog-done.md`: there, it is finished; in neither, the feature is `blocked` with "unknown dependency <id>" in the report. A single feature whose dependency is unfinished and has no open PR is not built: give the `/yads:implements` command that includes the dependency when it is `todo`, or else its run or block reason.
2. **Plan:** print it and start. When nothing can be built, start nothing and say why. A part of a spec that needs specialist knowledge no available skill has, and that its `Skills consulted` line does not settle: run `project-skills` with `gap: <what is missing>` before building. An unclear base branch is a doubt: ask.
3. **Build.** Create the worktree (*Git branch policy*), set the feature `in-progress` in the index there, read the project's lessons for the layers of the spec (`"${YADS_PLUGIN_ROOT:-.claude}/scripts/lessons.sh" for <layer skills>`), then:
   - **A run of one feature → in this context, no subagent.** One `Skill` call per layer, only the layers of the spec's Architecture section, in dependency order (its `Skills consulted` line gives owner and order), carrying each layer's finalized shapes forward:
     - **data model** → `db`; **API / shared types** → `backend`, against the finalized schema; **frontend** → `frontend`, against the finalized contract and the `uxui` spec named in the spec;
     - **repo tooling** → the skill of each tool the spec lists: `github-actions` (workflows, runners), `docker` (images, compose), `env-config` (variables, bring-up), `e2e` (independent of the app layers, so at any point). A tool whose capability is off is not run (`ci`, `containers`, `e2e`).
     - **Design check**, once per feature, before `frontend`: when the spec has a UI change, follow `reference/design-check.md`, with `design: none` too; `no UI change` skips it.
     - Pass each skill the absolute worktree folder, and "do not log to memory yourself and do not write to the docs tool; just report `Docs impact:`".
     - Tests, typecheck, lint, migrations and browser checks run in the borrowed main checkout: one borrow per layer and its fix loop, not one per command, because each switch reloads the dev servers.
   - **A batch → one build subagent per feature, step by step:** `reference/batch-steps.md`, *Build a step*. **A run of several groups → a build subagent for every feature**, also the only one of its group: `reference/build-ahead.md`. No other case spawns build subagents.
   - **Project skills** that the `Skills consulted` line names run beside the skill of their layer; a build subagent gets their names and paths in its prompt.
   - **Self-check**, once per feature, after its last layer: follow `reference/self-check.md` (the feature's own diff, four questions), fix what it finds and test it. Its `Self-check:` lines go in `result.md`; an open point is put to the user before the feature counts as built.
   - **Done when:** every acceptance criterion is implemented; the self-check is done; lint and typecheck pass; changes are committed (one commit per logical unit, `type(scope): description`); no debug code, dead code, `console.log`s or TODOs remain.
4. Collect per feature: changed files (`git diff --name-only <base>...HEAD`; base = the integration branch, the dependency's branch for a stacked feature, or the step base in a batch), commits, spec path.

## Phase B — Tests and traceability

Tests are written **with each layer** in Phase A: the layer skills report how each criterion is proved, `AC<n> → <test or other proof>`. Phase B closes the gaps. Read what makes a test worth writing (`project-info.sh get "layer-skill-contract#Running tests"`, **The right tests**), look at the feature as a whole, and add only the tests it still needs to be trusted (an error path, an auth boundary, an edge case that matters), and a proof for a criterion that has none, with `unit-test` (pure logic, components), `integration-test` (routes and rules on the real database) and `e2e` (journeys the spec names; their lines read `AC<n> → <file>::<test name>`, because journeys are tagged with features, not criteria). A test that repeats another is merged or removed when this feature added it. A level that is off is not used: its criteria follow the contract's *Disabled test level*.

- **Full runs only where risky, and not here.** After all layers are built, apply the risk triggers of `layers.md` (*Local full run: risk triggers*, `get "layers#Local full run"`, the single source: do not restate them) to each touched layer; one that only consumes a changed shared-code or shared-types file counts as touched.
  - A trigger is met, `ci: none`, or `layers.md` has no trigger table: the layer owes **one** full run (typecheck, lint, tests: the *Full* column). List it with its trigger for `pr-manager`, which starts these runs at the same moment as the review, on the same head (Phase D).
  - None is met: its typecheck and lint run in full, its scoped tests must have passed, and CI runs the whole suite.
- **Every run is borrowed:** commit, `main-checkout.sh borrow <commit> "<ids>"`, run, fix loop, `return "<ids>"` (contract, *Borrow to run*). Never two suites at once: they share one dev DB.
  - Refused for uncommitted files: `get "layer-skill-contract#cannot be borrowed"` has the question to ask.
  - Refused because a `fix-…` has it: `/yads:debug` holds it briefly, so wait for its `return` with one background command, and ask after 30 minutes.
  - Exit 3 of `borrow` or `return`: deal with it before a result counts.
- **Every run goes through the `test-runner` agent**, also for one feature: `scope: files`, `layer-full`, or `journey` with `e2e: local`, with the main checkout's absolute folder and the expected commit. Read its short report; never run a suite inline and read its log (agent unavailable: say so in `result.md`). With `unit-tests` and `integration-tests` both off it runs the typecheck and lint and reports that no tests are enabled, which is not a failure.
- **A failure gets one fix pass** through the owning skill, then the **failing files only** run again (`scope: files`). Apply the triggers again: a failed scoped run is trigger 6, so a layer left to CI now owes a full run. A full run that already happened is repeated only when the fix touched a file outside the failing ones. Still failing: `blocked`.
- **End-to-end follows the `e2e` capability.**
  - `ci`: never locally (none of `get tooling.e2e-never-local`, no approval path). The `e2e` skill verifies a journey with `get tooling.e2e-checks` and its pre-flight helper update; `result.md` lists it as "proved in CI".
  - `local`: `test-runner` (`scope: journey`) runs each journey the spec names; `result.md` records the result as "run locally".
  - `off`: no journey is planned.
- **Write `result.md`** in the feature folder and commit it (the full runs are added in Phase C):
  - branch, commits, test count and results, the UI per-state checklist, deviations from the spec, or the block reason;
  - every test command run, with its duration and the commit borrowed for it, and what was not run because the main checkout was not free (in the contract's words);
  - per touched layer, `full suite: local (trigger: <which>)` with the commit of its last full run (`pr-manager` reuses it with `ci: none`), or `full suite: CI (no risk trigger)` with the triggers checked; and the number of full runs: at most one per triggered layer, a second only when a fix touched files outside the failing ones (say so);
  - **the traceability matrix**, `AC | Proof | Result`, one row per criterion. The proof is a test (`file::name`, which can stand in several rows) or, when a test would show nothing useful, what was checked instead ("visual only, see screenshots"); one whose level is off gets the contract's `AC<n> | manual: <steps> | <result>` row, which does not block `done`; a criterion with no proof does.
- **Done when:** tests are next to the code, the matrix is complete, each touched layer passed its typecheck, lint and scoped tests (or is left to CI by the user's answer), the full runs still owed are listed, and the main checkout is put back. Set the index status `blocked` where it applies, **also on the dependents of a blocked feature**; everything else continues. `done` is set in Phase C, after the review.

## Phase C — Records

**When.** Inside Phase D, as step 2 of `pr-manager`: after the review, the full runs and their fixes, so nothing is archived as done before it passed. Skip it if nothing is `done`.

- **Design in step.** For a feature that changed UI, confirm with the design record's `drift left` line that the `uxui` and `design-system` artifacts match what was built; run `uxui` or `design-system` once to close a gap (not with `design: none`).
- **Documentation.** One line in the feature's `result.md`, enough for somebody who was not there, together with the diff: `Docs to update: <page> (<what changed: route, column, rule, variable, screen>), <page> (…)`, from the `Docs impact:` lines reported and the map in `get docs-map`, or `Docs impact: none` with the reason. `docs: hosted`: write no page now, `/yads:release` writes them all at once. `docs: markdown`: run the `docs` skill inline and commit the pages on the branch. `docs: none`: always `Docs impact: none`.
- **Archive.** For each `done` feature, in one commit: `git mv .project/features/active/<id>-<slug> .project/features/done/<id>-<slug>`, and its row from `backlog.md` to its place by id in `backlog-done.md` (sorted newest id first, so not always the top), with status `done` and the `done/` folder in its `Folder` cell. `blocked` features stay where they are. Then log with the `memory` skill (`log`): one history line that points to `result.md`.
- **One commit** for all of it (`docs(memory): F<n> done`), on the branch being delivered: never pushed on its own, with no branch or PR of its own.

## Phase D — PR & review

No branch is pushed before this point: `pr-manager` makes the first push. Start no review yourself, `code-review` or agent: `pr-manager` decides which ones run, and at what effort. Run the `pr-manager` skill with:
- the branch and its absolute worktree folder, and the name of its borrows (`<ids>`);
- the full runs still owed (Phase B) and the records still to write (Phase C, at its step 2);
- the run base, when it is not `origin/<integration>`;
- that the user flow ends here, so it does not print the `/clear` line itself.

It reviews beside the full runs, fixes, pushes once, opens the PR, re-checks the fixes while CI runs, merges and cleans up. Stacked features target their dependency's branch, with the merge order listed. A red CI job goes through `/yads:ci-fix`, never bypassed; with `ci: none` a failing local check goes to the owning skill as a finding.

**The next batch can start while CI runs** (`ci: github-actions`; with several picked groups, only after the last one, because no PR opens before). As soon as the PR is open and the main checkout is put back, `main-checkout.sh release implement`: only waiting and merging are left. When the queue holds more `todo` features, say so in one line with the command, `/yads:implements <ids>`, for another terminal, where the context is new. That run builds on this branch (*The run base*) and pushes only after this PR has merged. When this run must still fix something after the release (a red gate, an open finding), or the user starts the next run in this same session, first read `reference/two-runs.md`, *After the early release*.

## When to ask

Decide trivial things yourself (naming, file placement, style: follow the surrounding code) and note them in `result.md`. Stop and ask one focused question with a recommended option, not a status report, when:
- the spec is ambiguous or contradicts the code, or needs a product or scope choice it doesn't make;
- two reasonable designs differ in a way the user would care about (data model, API shape, security posture, UX), or the change would reach beyond the spec's layers;
- an action is destructive or hard to reverse (dropping or renaming columns, data migrations on existing rows, deleting files, force-pushing, anything on the protected branch), or touches secrets, production configuration or shared infrastructure;
- tests or typecheck fail for a reason you can't explain or fix with a reasonable attempt, or you'd have to weaken or skip a test to proceed;
- a reviewer reports an open question, or a finding you disagree with or can't fix within the spec;
- the base branch, dependency order or merge target is unclear, a worktree holds changes this run did not make, or the main checkout cannot be borrowed or put back (put it back before any other question);
- you are about to do something you wouldn't be comfortable explaining afterwards.

An unanswered question blocks only its feature: mark it `blocked` with the question, continue with independent features, and list the questions in the report.

## Report

First end the run, whether it merged, was blocked or is held: `main-checkout.sh return "<ids>"` when this run borrowed it, then `release implement`, unless it was released when the PR opened (the claim there is then another run's). When `release` is refused because a `fix-…` has the checkout, wait for that `return`: never put it back yourself. A blocked feature keeps its branch and worktree, named in the report.

Per feature: status, branch, commits, skills invoked (in order), test totals and any criterion proved without a test (the matrix stays in `result.md`), the documentation line, PR URL (base the integration branch), review findings, whether it was merged into the integration branch, blockers. Then the open `.project/memory/pending.md` items and the lessons proposed (`pr-manager`, *Output*), if any; and, when selected features remain that a next run can build (the next group of `all`, or a feature not built together with what it waits for), the command `/yads:implements <ids>`. Last line, only at the end of the whole run: run `/clear` before the next batch (what was done is in `.project/memory/`).

## Good practices

- Read the whole spec and the code it touches before the first edit.
- Work in small vertical steps that each compile and pass, so a failure is cheap to locate.
- Prove a UI path the way a user would: when the dev app is already running, borrow the main checkout and explore it with the `yads:playwright-cli` skill; never start the e2e stack yourself. With no running app, record the check as not done in `result.md`, with its manual steps.
- If a spec needs to change, stop and point to `/yads:feature`; never reshape the feature while building it.
- Write `result.md` and the documentation line from the diff, not from recollection.

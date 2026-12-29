# Layer-skill contract (shared by `db`, `backend`, `frontend`, the tooling skills (`github-actions`, `docker`, `env-config`, `e2e`), `debug`, the test skills, `api-contract`, `dependency-update`, `seed-data`)

One copy of the rules every layer skill repeats, so they cannot drift. It belongs to the setup and is the same in every project; a project extends it in `.project/facts/project-contract.md`, whose sections `project-info.sh` prints after the ones here with the same heading; where the two differ, the project's rule wins. Each layer skill links here instead of restating them. A skill reads the sections it names (`project-info.sh get "layer-skill-contract#<heading words>"`), not the whole file; *Worktrees and the main checkout* only when its branch is in a worktree.

## Lean sessions

The rules that keep a session's context small; each skill points here and does not restate them.

- **One load per skill.** A skill whose instructions are already in this conversation (a `Skill` call, or the text injected by a slash command) is followed from the context; a later step that names it does not call `Skill` again. Call it again only when the instructions are gone (after a compaction), when its invocation does work by itself (`code-review`, `uxui` with a new task, a forked skill), or when it is invoked with a new task and the loaded rules do not cover it. Pass a later task to the loaded skill by following it, not by reloading it.
- **Facts read once.** A fact file or section already read in this conversation is reused, not read again. Read only what a step needs: `project-info.sh get <file>.<key>` for one value, `get <file>#<section>` for a section; never a whole file piped through `head`.
- **Handover only for a batch.** A run of one feature, one fix or one PR is built inline through the layer skills, with no build subagent (`fullstack`, `tooling`, `mod-author`, `integration-test-writer`, `e2e-test-writer`, `general-purpose`). Build subagents are spawned only for the features of a batch (two or more in one `/yads:implements` run), one each, also for a feature that is alone in its step: the main session keeps their reports and not the code of every step. The agents that keep large output out of the context stay: `test-runner`, `ci-triage`, the reviewers (run in parallel) and `docs-writer`, which writes the hosted pages at a release, because docs-tool pages would otherwise stay in the context.
- **Quiet output.** A command whose output can exceed about 50 lines (a test, build, lint or typecheck run outside `test-runner`, `docker compose`, `docker logs`, `git log`/`git diff` of a branch, `gh run view`, a Playwright `--list`) writes to a file in the scratchpad; read back only the summary, the failures or a bounded `tail`/`grep`. `docker logs` always has `--tail`.
- **Waiting on CI** (`ci: github-actions`; with `ci: none`, `pr-manager` runs the checks itself). After a push, first wait (one bounded loop) until `gh pr checks <n>` lists the gate check, since right after a push it can report no checks; then run one `gh pr checks <n> --watch` (in the background when the harness allows it) with its output in a file and read the gate check's line. No other repeated `gh pr checks`/`gh run view` status calls and no open-ended `sleep` loops. A red job goes to `ci-triage`.
- **Review before the PR, fix-only after it.** Claude reviews the committed branch and fixes the blocking findings before anything is pushed; the order is review and fix, then memory, then push and open the PR, then the gate (each commit added later is reviewed on its own patch), then merge.
- **One review, one fix pass, one re-check.** The re-check only verifies the fixes, by the reviewer that raised each one, never a new review of the area. A blocking finding still open after it is the owner's decision. The rules are in `pr-manager/reference/review-rounds.md` (the severity scale is *Review severity* below).
- **One batch at a time in `/yads:implements`, one PR per run.** A run builds one feature or one batch, delivers it and stops. When the user picked several groups, each one is built on the one before, reviewed, fixed and joined to a local run branch, and that branch is pushed once at the end: no push, PR or CI earlier (`implements/reference/run-branch.md`). The features of a batch are built in ordered steps and joined on one batch branch; a step is built while the tests of the previous one run and joined only when they passed, and the branch is reviewed once (`implements/reference/batch-steps.md`, `batch-branch.md`). When features are left, the report names the next command (`/yads:implements <ids>`) before the `/clear` line, so one context carries two batches only by the user's choice.
- **Hosted docs once per release.** A piece of work only names its pages (*Documentation impact*); `/yads:release` writes them all, each page visited once. The `memory` log runs once per piece of work, before its PR opens.
- **End of a flow.** A flow the user started (`/yads:implements`, `/yads:feature-design`, `/yads:debug`, `/yads:ci-fix`, `pr-manager` called by the user) ends its report with one line suggesting `/clear` before the next batch (what was done is in `.project/memory/`). The same skills called by another skill do not print it.

## Capabilities

A project turns parts of this setup on and off in `.project/facts/capabilities.md`. Read a value with `.claude/scripts/project-info.sh capability <key>` (with no key, all of them), once per conversation.

- **Stop line.** A skill or agent whose capability is off does nothing and replies in one line: `<name> is off (<key>: <value>). To enable it, set it in .project/facts/capabilities.md and run /yads:project-init.` Its caller carries on without it, and an orchestrator does not plan work for it.
- **Disabled facts.** A fact of a capability that is off reads as `disabled (<key>: <value>)`. It means "not used here": never an error and never a value to act on.
- **Older facts script.** When the read fails because the script has no `capability` command (a plugin update left an older copy in `.claude/scripts/`), behave as today, say once to run `/yads:project-init`, and do not stop.
- **Invalid value.** The read fails naming the choices: report it and ask the user which value is meant, without guessing.
- **Disabled test level.** No test of that level is written or asked for. A criterion whose only level is disabled is verified by hand: the spec's *Verification* gives the steps, the layer reports `AC<n> → manual: <steps>`, and `implements` carries out what it can and writes `AC<n> | manual: <steps> | <result>` in the matrix. A step only a person can do is recorded `to verify by hand` and repeated in the PR description. This does not block `done`; a criterion with neither a test nor manual steps still does.
- **Trunk.** With `branching: trunk`, the integration branch and the protected branch are one branch, the trunk: every rule about the integration branch applies to it, and a rule against merging into the protected branch does not. Working branches are still merged through PRs under the gate, and skills still never commit or push to it directly or force-push it.

## Branch and commits

- Follow the git policy (`project-info.sh get git-flow`). In short: work on the branch you were put on (a feature, fix or chore branch created from the integration branch), never commit to the protected branch, and do not commit to the integration branch.
- If you are on the protected or the integration branch, stop and ask which branch to use rather than creating one silently.
- Work in the folder you were given: a worktree (then read *Worktrees and the main checkout*, below), or the main checkout after checking that it is not borrowed. Before the first edit there, run `.claude/scripts/main-checkout.sh status`: with `borrow: BORROWED`, change nothing, say for which feature, and wait for the user's answer.
- One commit per logical unit, in the commit format of `git-flow.md`; stage only your own files.
- Branches are pushed and PRs are opened only through the `pr-manager` skill (started by `/yads:implements`, `/yads:debug` or `/yads:ci-fix`); a layer skill invoked on its own commits and stops.

## Worktrees and the main checkout

`/yads:feature-design`, `/yads:implements` and `/yads:debug` work in git worktrees under `.project/worktrees/`, so one build, several fixes and several design sessions can run at the same time. The **main checkout** (the folder that holds `.git`, which the dev containers mount) stays on the user's branch; `/yads:implements` and `/yads:debug` only borrow it to run something, one at a time. `.claude/scripts/main-checkout.sh` holds the steps (`--help` lists them): exit 1 means refused, with the reason and nothing changed, so report it and never do the step by hand instead. If the script is missing, say to run `/yads:project-init` and stop.

- **Where the records are.** The claims, the borrow record and the batch record are in `<main checkout>/.project/worktrees/`. From a worktree, use that absolute path (`main-checkout.sh path` prints the main checkout).
- **Design sessions run in parallel.** Each has its own draft branch (`<spec branch>-draft-<name>`) and worktree (`spec-<name>`), with no claim. The `design` claim protects only the shared spec branch and the ids: it is taken to register an approved spec, for a moment and never through a question to the user, so a session that finds it held waits up to 2 minutes before asking.
- **One run of each kind** holds a claim: one build, one registration. `claim <design|implement> "<ids> in <worktree>"` before anything is written, `step` after each phase, `release` when the run ends, or, for `implement`, as soon as its PR is open and the main checkout is put back, so the next run can build while CI runs (a run of several picked groups keeps one claim, without a gap, until the PR of its run branch is open). When the claim is refused, build and write nothing: show it and ask whether to **continue** that run (only when its session is gone), **abandon it** (`release`; its branch and worktree are kept, and the main checkout is put back first when it is borrowed) or **stop**. Never decide from its age that a claim is dead.
- **Work in the worktree.** `/yads:feature-design`, `/yads:implements` and `/yads:debug` go there with `cd`, never `EnterWorktree`, for two reasons: Claude Code refuses git commands on the main checkout from a session that entered a worktree, and borrowing and the clean-up after a merge need them; and it flags entering a folder outside `.claude/worktrees/` as a permission-root relocation. Edit by absolute path, check `git -C <absolute worktree path> branch --show-current` before the first edit, test or commit, give `git add` and `git commit` the same `-C` (the check says nothing about the folder the session is in, and a plain commit could land in the main checkout), and give every agent the absolute folder.
- **Borrow to run.** For a branch in a worktree, tests, typecheck, lint, a generator and the browser check run in the main checkout, with the commands of `layers.md` unchanged (a worktree has no dependencies and no container mounts it):
  1. commit in the worktree, then `main-checkout.sh borrow <commit> <feature>`;
  2. run there, giving `test-runner` the main checkout's absolute folder and the full commit;
  3. for a fix: edit and commit in the worktree, then `borrow` the new commit;
  4. `main-checkout.sh return`, also after a failure, before any question to the user and before the run ends. When it refuses because of changed files, show them and ask.

  Exit 3 of `borrow`, `return` or `update` means a service does not answer: read its log and fix it before trusting a result (which services, and what is not covered: `layers.md`, *Borrowing the main checkout*). A command that needs neither containers nor installed dependencies, such as a shell test, runs in the worktree. A build subagent of a batch borrows only to generate files (below). When another feature of its step has the checkout, or is just borrowing it or putting it back, it waits for its turn as its prompt says; refused for any other reason, it reports back instead of asking.
- **Borrowed by another run.** The record names who has it: feature ids for `/yads:implements`, `fix-<slug>` for `/yads:debug`. Never `return` what this run did not borrow. Go on with what needs no run, and wait for the `return` with one background command; after 30 minutes, ask. Hold a borrow only while something runs.
- **When it cannot be borrowed** (uncommitted or untracked files, or no branch checked out), nothing there is stashed, committed or discarded. Ask: **continue once it is free**, or **leave the checks to CI** for this run. Under the second one:
  - scoped tests are written and committed but not run: `scoped tests: not run (main checkout not free)`, proved by the layer's CI test job;
  - full suites, typecheck and lint are not run: `full suite: CI (main checkout not free)`, also for a layer that meets a risk trigger; `pr-manager` needs that layer's CI jobs to have succeeded;
  - the browser check becomes manual steps, `to verify by hand`, repeated in the PR description;
  - what CI does not run is listed as not run, with manual steps.

  Do not offer it when a migration or another file must be generated, or with `ci: none`: nothing would prove the work. Do not offer it either while later steps of a batch remain, because they would be built on untested code: the run waits, or the batch is held.
- **Generated files.** A command that writes project files (a migration, a schema copy) runs on the borrowed commit that holds the change it is generated from. Copy each file `git status` then shows to the same path in the worktree, compare the two (`cmp`, `diff -r`), and only then remove the new files there, or `git restore` the changed ones. A file a container wrote belongs to root: remove it through that container (`layers.md`). Commit in the worktree, then `return`.
- **In the main checkout itself** (a skill the user started there, a plain request), work goes on the branch checked out there. Before the first edit or branch switch, run `main-checkout.sh status`: with `borrow: BORROWED`, change nothing, say for which feature it is borrowed, and wait for the user's answer. A commit made there would be on no branch.

## Finding and changing code

- Locate and understand code with Graphify as `.claude/CLAUDE.md` describes (Graphify’s `query_graph` tool, or `graphify query` through Bash for shell-only subagents; no `graphify-out/graph.json` → `Read`/`Grep`).
- Before changing a shared function, type, model, hook or component, check consumers with Graphify (`affected` or `graphify affected "<node ID or file path>"`) and verify references in source.
- Before the first code edit, a one-line fix included, run the `coding-standards` skill with `args` `<skill>: <files you will touch>`: it loads the comment, clean-code and pattern rules and only the language guides those files need (which guides each skill loads: `project-info.sh get "coding-standards#Guides per skill"`). Once per conversation (*Lean sessions*): when it is already loaded, read only the guides not read yet. Its checklists are part of the definition of done.
- Make a single change with `Edit` (or `Write` for a new file), and every change to a protected file: `.env`, `.env.*`, and everything under `.claude/`, `.github/`, `.githooks/` and `.project/facts/`. The same change in several places of other files (a rename, a retag) may go through `sed` or a script in Bash, followed by a look at `git diff`. The Bash guard refuses a command that writes files and names a protected one anywhere, and a write to a literal path outside the project, `/tmp/` and `/dev/`; a command that writes only into `/tmp/` always runs.
- **Checks run at the commit.** With the commit check on (a `pre-commit` hook that runs `.claude/scripts/check-commit.sh`, offered by `/yads:project-init`), an `Edit` or `Write` runs only the `edit` rows of `checks.tsv`, by default none. `git commit` runs the lint and the type check of each touched app once and refuses the commit for an error in its own files; errors in other files are counted, an app without installed dependencies is skipped, and type errors do not refuse while generated files are missing or outdated (the line it prints gives the command that generates them). Without the hook, the type check and the `edit` rows run after each edit, and a failure comes back to you as the hook's message. Fix the errors and commit again; never skip the hook (`--no-verify`, `-n`, another `core.hooksPath`: the guard refuses them).
- **The patch path** applies a unified diff of your own, for a bulk mechanical change. Read its rules first: `project-info.sh get "layer-skill-contract#The patch path"`.

## The patch path

It applies a unified diff of your own: write it to a file of your own in a folder only you can write under `/tmp/` (a generator's stdout redirected there is fine), then, from the repository root (below it, `git apply` changes only that folder's files), run `git apply --check <patch>`, `git apply <patch>`, then the setup's `check-files.sh --trust <project root> --patch <patch>`: `.claude/scripts/check-files.sh` when the setup is copied into `.claude/`, `bash ~/.claude/plugins/cache/yads/yads/<version>/scripts/check-files.sh` when it is the installed plugin (`<version>` from `claude plugin list`). `<project root>` is the session's project directory written out literally (the path you already know you work in, never one read back from the script: `--trust` is needed because Claude Code does not export `CLAUDE_PROJECT_DIR` to Bash, and the script refuses before reading `checks.tsv` when the current repository is not that one). It runs the `checks.tsv` rows for the patched files, prints a `[checks] FAILED (exit N): <command>` line per failing check, then shows `git diff --stat` of the files, new files included, and exits 3 when a check failed. Show that stat to the user and fix any failed check. The Bash guard allows `git apply` only as a command of its own, with `--check`, `--stat`, `--numstat` or `-v` and one absolute patch path under `/tmp/` (no symlink, the file and its folders owned by you and writable by nobody else), and refuses a patch touching a protected file or a symlink.

## Running tests, lint and typecheck

Use the commands in `project-info.sh get "layers#Layers and commands,Rules for running"`; where a layer's notes say host-side tooling is unreliable, use the container command listed there. For a branch in a worktree they run in the borrowed main checkout (*Worktrees and the main checkout*). When suites share one database, never run two at once. The policy, in order:

1. **While building, run only the tests that cover the files you changed** (the *Scoped* command of the layer in `layers.md`). Typecheck and lint of the layer stay (they are fast). Never run the full suite from a layer skill. **A build subagent of a batch runs no test at all**, only the lint and typecheck its worktree can run: it reports the test files, which run on the batch branch after its step is joined.
2. **A full run of a layer's suite (typecheck, lint, tests) happens once, beside the review** of `implements` (for a batch, once on the batch branch, after its last step), and in `/yads:debug` and `/yads:ci-fix` once before the PR, for each touched layer that meets a risk trigger (`layers.md`, *Local full run: risk triggers*). With `ci: none`, or when `layers.md` has no such table, every touched layer runs in full. A layer with no trigger runs its typecheck and lint in full and leaves its suite to CI.
3. **Every run, scoped or full, goes through the `test-runner` agent** (`scope: files`, `layer-full` or `journey`), which returns a few lines instead of the log; read the output inline only when `test-runner` is unavailable, and say so.
4. **After a rebase** re-run locally only when the rebase conflicted in code or tests (then the scoped command); a clean rebase is not re-tested, the PR's checks are the verification (`ci: github-actions`; with `ci: none`, `pr-manager` runs the full checks on the final head).
5. **CI is the full gate before merge** (`ci: github-actions`); it keeps running everything, with the coverage floors. With `ci: none` the gate is the local full run of `pr-manager`, recorded in the PR description.

## Documentation impact

Decide the impact with the "Which page a change touches" map in `project-info.sh get docs-map`. Every report ends with a `Docs impact:` line naming the pages and what changed (route and shape, column, rule, variable, command), or `Docs impact: none`; never skip it silently.

- **`docs: hosted`: written once per release.** The pages describe the released product, and between two releases they may be behind the integration branch. No skill writes them while it builds. The impact is kept in the repository as one line, `Docs to update: <page> (<what changed>), <page> (…)`: in the feature's `result.md`, in the `debug` note, or, for work with neither, at the end of its history row. `/yads:release` collects the lines, writes each page once and turns them into `Docs updated: <URLs>`. The user can ask the `docs` skill to do it earlier, and with `release: off` it is always the user who asks.
- **`docs: markdown`:** the pages are repository files: the `docs` skill runs inline with the change, and the caller commits them on the working branch (`Docs updated:`).
- **`docs: none`:** always `Docs impact: none`.

## Logging

When the work is finished and committed, run `/yads:memory log`. **Skip it when an orchestrator invoked you**: it logs once for the whole piece of work.

## Review severity

The one scale every review uses, before a PR opens and on the commits added after it (the Claude reviewers). Each finding states one severity and a confidence (high, medium or low). A finding that arrives without a severity is rated by the main session with this table, and the rating is written in the review record. Which severities block a merge is decided in `pr-manager/reference/review-rounds.md`, not here.

- **critical**: an exploitable security hole, data loss or a production outage.
- **high**: a security hole, data loss, a broken user flow, a red CI or a wrong merge.
- **medium**: wrong behaviour in a realistic case.
- **low**: an unlikely input or edge case, a style or wording issue, a missing nice-to-have test.

`code-review` reports `important`, `nit` or `pre_existing`: `important` is medium or higher (rate it high or medium with this table when the difference matters, as on a tooling PR), `nit` and `pre_existing` are low.

## Which skill owns a finding

The single routing table. Reviewers, `ci-fix`, `debug` and `pr-manager` refer to it instead of restating it; when a skill is added, split or renamed, this is the only place to change.

| What is wrong or must change | Owner skill |
|---|---|
| Schema, migrations, and keeping the seed running after a schema change | `db` |
| Shared types, routes, auth wiring, server-side rules | `backend` |
| Pages, components, client state, copy and translations | `frontend` |
| Built UI deviates from its approved board | `frontend` (code) or `uxui` (the board is stale or wrong) |
| A missing or weak unit test (pure logic, components) | `unit-test` |
| A missing or weak test of a route, query or auth rule against the real database | `integration-test` |
| A missing or stale user journey | `e2e` |
| Server and client disagree on a shape, code or status; versioning of an endpoint | `api-contract` (then `backend` / `frontend`) |
| Personal data collected, logged, exposed or kept without need | `privacy-review` reports; `db` / `backend` / `frontend` fix |
| A security defect (auth, sessions, secrets, injection, data exposure) | `security-reviewer` reports; the owning layer skill fixes (`backend`, `frontend`, `db`, `github-actions`, `docker`, `env-config`) |
| An upgrade, audit finding or lockfile problem | `dependency-update` |
| Seed or fixture data is missing, unstable or unsafe | `seed-data` |
| A token, component or drift entry in the design system | `design-system` |
| A branch is ready to open, review, merge or clean up | `pr-manager` |
| Workflows, CI jobs, triggers, runners, dependency-update config | `github-actions` |
| Dockerfiles, compose files, image builds | `docker` |
| Environment variables, the env manifest, bring-up scripts | `env-config` |
| Version file, bump script, tags, the version-bump check | `github-actions` |
| The e2e stack, Playwright configuration | `e2e` |
| A documentation page is stale | `docs` |
| Cause unknown, or a behaviour bug across layers | `debug` (it then applies the owning skills) |

Read-only agents: `ci-triage` (CI failure cause and class), `test-runner` (runs suites, returns failures), `contract-reviewer` (contract drift), `security-reviewer` (security), `privacy-review` (personal data). They report; the owning skill fixes. The design review against a mockup is the read-only review mode of the `design-system` skill.

A change that spans layers runs them in dependency order: `db` → `backend` → `frontend`, then the test skills; tooling skills are independent of that order. Which files belong to a layer is in `project-info.sh get "layers#Layers and commands"`.

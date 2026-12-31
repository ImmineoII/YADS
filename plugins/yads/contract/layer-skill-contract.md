# Layer-skill contract (shared by `db`, `backend`, `frontend`, the tooling skills (`github-actions`, `docker`, `env-config`, `e2e`), `debug`, the test skills, `api-contract`, `dependency-update`, `seed-data`)

One copy of the rules every layer skill repeats, so they cannot drift. It belongs to the setup and is the same in every project; a project extends it in `.project/facts/project-contract.md`, whose sections `project-info.sh` prints after the ones here with the same heading; where the two differ, the project's rule wins. Each layer skill links here instead of restating them. A skill reads the sections it names (`project-info.sh get "layer-skill-contract#<heading words>"`), not the whole file; *Worktrees and the main checkout* only when its branch is in a worktree.

## Lean sessions

- **One load per skill.** A skill whose instructions are already in this conversation is followed from there, also for a later task. Call `Skill` again only when they are gone (after a compaction), when the call itself does the work (`code-review`, a forked skill, `uxui` with a new task), or when the loaded rules do not cover the new task.
- **Facts read once.** Reuse a fact or contract section already read. Read one key (`get <file>.<key>`) or section (`get "<file>#<words>"`), never a whole file through `head`.
- **Build subagents only for a run of two or more features** of `/yads:implements`, one each, at most 4 at once. A run of one feature, a fix or a PR is built inline through the layer skills. `test-runner`, `ci-triage`, the reviewers and `docs-writer` (at a release) are always agents, because they keep large output out of the context.
- **Quiet output.** A command that can print more than about 50 lines (tests, build, lint, `docker`, a branch's `git log`/`git diff`, `gh run view`) writes to a file in the scratchpad; read back the summary, the failures or a bounded `tail`/`grep`. `docker logs` always has `--tail`.
- **Waiting on CI** (`ci: github-actions`). After a push, one bounded loop until `gh pr checks <n>` lists the gate check; then one `gh pr checks <n> --watch`, in the background when possible, its output in a file, and read the gate check's line. No other status calls or `sleep` loops.
- **One review, one fix pass, one re-check**, all by Claude: review and fix, memory, push and PR, gate, merge. `code-review` runs once per reviewed range, started only by `pr-manager` (and `/yads:release`) or at the user's request. The re-check only verifies the fixes, by reading their patches, never with another `code-review`; a blocking finding still open after it is the owner's decision (`pr-manager/reference/review-rounds.md`).
- **One PR per run, one log per piece of work, hosted docs once per release** (*Documentation impact*).
- **End of a flow.** A flow the user started ends its report with one line suggesting `/clear` before the next batch (what was done is in `.project/memory/`). A skill called by another skill does not print it.

## Capabilities

A project turns parts of this setup on and off in `.project/facts/capabilities.md`. Read a value with `.claude/scripts/project-info.sh capability <key>` (with no key, all of them), once per conversation.

- **Stop line.** A skill or agent whose capability is off does nothing and replies in one line: `<name> is off (<key>: <value>). To enable it, set it in .project/facts/capabilities.md and run /yads:project-init.` Its caller carries on without it, and an orchestrator does not plan work for it.
- **Disabled facts.** A fact of a capability that is off reads as `disabled (<key>: <value>)`. It means "not used here": never an error and never a value to act on.
- **Older facts script.** When the read fails because the script has no `capability` command (a plugin update left an older copy in `.claude/scripts/`), behave as today, say once to run `/yads:project-init`, and do not stop.
- **Invalid value.** The read fails naming the choices: report it and ask the user which value is meant, without guessing.
- **Disabled test level.** No test of that level is written or asked for. A criterion whose only level is disabled is verified by hand: the spec's *Verification* gives the steps, the layer reports `AC<n> → manual: <steps>`, and `implements` carries out what it can and writes `AC<n> | manual: <steps> | <result>` in the matrix. A step only a person can do is recorded `to verify by hand` and repeated in the PR description. This does not block `done`; a criterion with no proof at all (*The right tests*) still does.
- **Trunk.** With `branching: trunk`, the integration branch and the protected branch are one branch, the trunk: every rule about the integration branch applies to it, and a rule against merging into the protected branch does not. Working branches are still merged through PRs under the gate, and skills still never commit or push to it directly or force-push it.

## Branch and commits

- Follow the git policy (`project-info.sh get git-flow`). In short: work on the branch you were put on (a feature, fix or chore branch created from the integration branch), never commit to the protected branch, and do not commit to the integration branch.
- If you are on the protected or the integration branch, stop and ask which branch to use rather than creating one silently.
- Work in the folder you were given: a worktree (then read *Worktrees and the main checkout*, below), or the main checkout after checking that it is not borrowed. Before the first edit there, run `.claude/scripts/main-checkout.sh status`: with `borrow: BORROWED`, change nothing and do as *In the main checkout itself* says (*Worktrees and the main checkout*).
- One commit per logical unit, in the commit format of `git-flow.md`; stage only your own files.
- Branches are pushed and PRs are opened only through the `pr-manager` skill (started by `/yads:implements`, `/yads:debug` or `/yads:ci-fix`); a layer skill invoked on its own commits and stops.

## Worktrees and the main checkout

`/yads:feature`, `/yads:implements`, `/yads:debug` and `/yads:release` (its release branch) work in git worktrees under `.project/worktrees/`, so one build, several fixes and several design sessions can run at the same time. The **main checkout** (the folder that holds `.git`, which the dev containers mount) stays on the user's branch; `/yads:implements` and `/yads:debug` only borrow it to run something, one at a time. `.claude/scripts/main-checkout.sh` holds the steps (`--help` lists them): exit 1 means refused, with the reason and nothing changed, so report it and never do the step by hand instead. If the script is missing, say to run `/yads:project-init` and stop.

- **Where the records are.** The claims, the borrow record and the records of batches, runs and features built ahead are in `<main checkout>/.project/worktrees/`. From a worktree, use that absolute path (`main-checkout.sh path` prints the main checkout).
- **Design sessions run in parallel.** Each has its own draft branch (`<spec branch>-draft-<name>`) and worktree (`spec-<name>`), with no claim. The `design` claim protects only the shared spec branch and the ids: it is taken to register an approved spec, for a moment and never through a question to the user, so a session that finds it held waits up to 2 minutes before asking.
- **One run of each kind** holds a claim: one build, one registration. `claim <design|implement> "<ids> in <worktree>"` before anything is written, `step` after each phase, `release` when the run ends, or, for `implement`, as soon as its PR is open and the main checkout is put back, so the next run can build while CI runs (a run of several picked groups keeps one claim, without a gap, until the PR of its run branch is open). When the claim is refused, build and write nothing: show it and ask whether to **continue** that run (only when its session is gone), **abandon it** (`release`; its branch and worktree are kept, and the main checkout is put back first when it is borrowed) or **stop**. Never decide from its age that a claim is dead.
- **Work in the worktree.** These skills go there with `cd`, never `EnterWorktree`, for two reasons: Claude Code refuses git commands on the main checkout from a session that entered a worktree, and borrowing and the clean-up after a merge need them; and it flags entering a folder outside `.claude/worktrees/` as a permission-root relocation. Edit by absolute path, check `git -C <absolute worktree path> branch --show-current` before the first edit, test or commit, give `git add` and `git commit` the same `-C` (the check says nothing about the folder the session is in, and a plain commit could land in the main checkout), and give every agent the absolute folder.
- **Borrow to run.** For a branch in a worktree, tests, typecheck, lint, a generator and the browser check run in the main checkout, with the commands of `layers.md` unchanged (a worktree has no dependencies and no container mounts it):
  1. commit in the worktree, then `main-checkout.sh borrow <commit> <feature>`;
  2. run there, giving `test-runner` the main checkout's absolute folder and the full commit;
  3. for a fix: edit and commit in the worktree, then `borrow` the new commit;
  4. `main-checkout.sh return <feature>` with the same name, also after a failure, before any question to the user and before the run ends. When it refuses because of changed files, show them and ask.

  Exit 3 of `borrow`, `return` or `update` means a service does not answer: read its log and fix it before trusting a result (which services, and what is not covered: `layers.md`, *Borrowing the main checkout*). A command that needs neither containers nor installed dependencies, such as a shell test, runs in the worktree. A build subagent borrows only to generate files (below), and never when it builds ahead of its group. When another feature of its step has the checkout, or is just borrowing it or putting it back, it waits for its turn as its prompt says; refused for any other reason, it reports back instead of asking.
- **Borrowed by another run.** The record names who has it: feature ids for `/yads:implements`, `fix-<slug>` for `/yads:debug`. `return` takes that name and refuses any other: never give the name of another run. (`return takes no argument` means that the project's copy of the script is outdated: check with `status` that the borrow is this run's, use `return` alone, and say once to run `/yads:project-init`.) Go on with what needs no run, and wait for the `return` with one background command; after 30 minutes, ask. Hold a borrow only while something runs.
- **When it cannot be borrowed** (uncommitted or untracked files, or no branch checked out), nothing there is stashed, committed or discarded: read `project-info.sh get "layer-skill-contract#cannot be borrowed"` for the question to ask.
- **Generated files.** A command that writes project files (a migration, a schema copy) runs on the borrowed commit that holds the change it is generated from. Copy each file `git status` then shows to the same path in the worktree, compare the two (`cmp`, `diff -r`), and only then remove the new files there, or `git restore` the changed ones. A file a container wrote belongs to root: remove it through that container (`layers.md`). Commit in the worktree, then `return`.
- **In the main checkout itself** (a skill the user started there, a plain request), work goes on the branch checked out there. Before the first edit or branch switch, run `main-checkout.sh status`: with `borrow: BORROWED`, change nothing, because a commit made there would be on no branch: say in one line for which feature it is borrowed, wait for the `return` with one background command, and ask after 30 minutes.

## When the main checkout cannot be borrowed

Because of uncommitted or untracked files, or because no branch is checked out. Nothing there is stashed, committed or discarded. Ask: **continue once it is free**, or **leave the checks to CI** for this run. Under the second one:

- scoped tests are written and committed but not run: `scoped tests: not run (main checkout not free)`, proved by the layer's CI test job;
- full suites, typecheck and lint are not run: `full suite: CI (main checkout not free)`, also for a layer that meets a risk trigger; `pr-manager` needs that layer's CI jobs to have succeeded;
- the browser check becomes manual steps, `to verify by hand`, repeated in the PR description;
- what CI does not run is listed as not run, with manual steps.

Do not offer it when a migration or another file must be generated, or with `ci: none`: nothing would prove the work. Do not offer it either while later steps of a batch remain, because they would be built on untested code: the run waits, or the batch is held.

## Finding and changing code

- Locate and understand code with Graphify as `.claude/CLAUDE.md` describes (Graphify’s `query_graph` tool, or `graphify query` through Bash for shell-only subagents; no `graphify-out/graph.json` → `Read`/`Grep`).
- Before changing a shared function, type, model, hook or component, check consumers with Graphify (`affected` or `graphify affected "<node ID or file path>"`) and verify references in source.
- **Read what the project has learned**, before the first edit: `"${YADS_PLUGIN_ROOT:-.claude}/scripts/lessons.sh" for <area>...`, with the areas you will change (the skill names: `db`, `backend`, `docker`, `unit-test`, …). It prints one line per lesson, or nothing. Each is a rule of this project. After them it names the files of known fixes: open one only when its symptom appears. When a command, test or container fails for no reason you can see in your change, run `lessons.sh find "<distinctive words of the error>"` before investigating. Once per area and conversation; an orchestrator passes the lines it already has.
- **Project skills:** when `.project/skills/README.md` exists, read its table once per conversation and run each skill whose *Use it for* covers the change, beside the owner skill (with `Read` when the session does not list it). It adds knowledge; the rules of this contract win over it.
- Before the first code edit, a one-line fix included, run the `coding-standards` skill with `args` `<skill>: <files you will touch>`: it loads the comment, clean-code and pattern rules and only the language guides those files need (which guides each skill loads: `project-info.sh get "coding-standards#Guides per skill"`). Once per conversation (*Lean sessions*): when it is already loaded, read only the guides not read yet. Its checklists are part of the definition of done.
- Make a single change with `Edit` (or `Write` for a new file), and every change to a protected file: `.env`, `.env.*`, and everything under `.claude/`, `.github/`, `.githooks/`, `.project/facts/` and `.project/skills/`. The same change in several places of other files (a rename, a retag) may go through `sed` or a script in Bash, followed by a look at `git diff`. The Bash guard refuses a command that writes a protected file, and a write outside the project, `/tmp/` and `/dev/`. Reading or naming a protected file beside another write is fine, unless the target cannot be told (a variable, a glob, `xargs`): then the name counts, so write the target out as a plain path.
- **Checks run at the commit.** With the commit check on (a `pre-commit` hook that runs `.claude/scripts/check-commit.sh`, offered by `/yads:project-init`), an `Edit` or `Write` runs only the `edit` rows of `checks.tsv`, by default none. `git commit` runs the lint and the type check of each touched app once and refuses the commit for an error in its own files; errors in other files are counted, an app without installed dependencies is skipped, and type errors do not refuse while generated files are missing or outdated (the line it prints gives the command that generates them). Without the hook, the type check and the `edit` rows run after each edit, and a failure comes back to you as the hook's message. Fix the errors and commit again; never skip the hook (`--no-verify`, `-n`, another `core.hooksPath`: the guard refuses them).
- **The patch path** applies a unified diff of your own, for a bulk mechanical change. Read its rules first: `project-info.sh get "layer-skill-contract#The patch path"`.

## The patch path

It applies a unified diff of your own: write it to a file of your own in a folder only you can write under `/tmp/` (a generator's stdout redirected there is fine), then, from the repository root (below it, `git apply` changes only that folder's files), run `git apply --check <patch>`, `git apply <patch>`, then the setup's `check-files.sh --trust <project root> --patch <patch>`: `.claude/scripts/check-files.sh` when the setup is copied into `.claude/`, `bash ~/.claude/plugins/cache/yads/yads/<version>/scripts/check-files.sh` when it is the installed plugin (`<version>` from `claude plugin list`). `<project root>` is the session's project directory written out literally (the path you already know you work in, never one read back from the script: `--trust` is needed because Claude Code does not export `CLAUDE_PROJECT_DIR` to Bash, and the script refuses before reading `checks.tsv` when the current repository is not that one). It runs the `checks.tsv` rows for the patched files, prints a `[checks] FAILED (exit N): <command>` line per failing check, then shows `git diff --stat` of the files, new files included, and exits 3 when a check failed. Show that stat to the user and fix any failed check. The Bash guard allows `git apply` only as a command of its own, with `--check`, `--stat`, `--numstat`, `-v`, `-R`, `--index` or `--cached` and one absolute patch path under `/tmp/` (no symlink, the file and its folders owned by you and writable by nobody else), and refuses a patch touching a protected file or a symlink.

## Running tests, lint and typecheck

**The right tests.** Write the tests the feature needs to be trusted, no more and no fewer; the number follows from its behaviour and risk, never from the number of acceptance criteria.

- **Each test earns its place:** it would fail if a behaviour that matters broke, and no other test already shows that. Spend them where a mistake is likely or costly: rules, permissions, money, data that can be lost, error paths, boundaries, a bug that happened.
- **One test can prove several criteria**, and one criterion can need several tests. Extend an existing test, or use a table of cases, before adding one that repeats its setup.
- **No test only to tick a criterion:** none that repeats the code, the framework or the type checker, or that asserts what cannot fail.
- **Every criterion is still proved**, and the report says how: `AC<n> → <file>::<test name>` (the same test may stand on several lines), or `AC<n> → <other proof>` when a test would show nothing useful (a screenshot, the type check, a command and its output, steps by hand).
- **Names:** the behaviour and its condition, after the ids of the criteria it proves when there are any (`AC3, AC5: returns 409 when …`). A test that serves no criterion has no id. Journeys are tagged as the `e2e` skill says.

Use the commands in `project-info.sh get "layers#Layers and commands,Rules for running"`; where a layer's notes say host-side tooling is unreliable, use the container command listed there. For a branch in a worktree they run in the borrowed main checkout (*Worktrees and the main checkout*). When suites share one database, never run two at once. The policy, in order:

1. **While building, run only the tests that cover the files you changed** (the *Scoped* command of the layer in `layers.md`). Typecheck and lint of the layer stay (they are fast). Never run the full suite from a layer skill. **A build subagent runs no test at all**, only the lint and typecheck its worktree can run: it reports the test files, which run on the batch branch after its step is joined (or on its own branch, when it is the only feature of its group).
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

**No skill covers it.** A part of the work that needs specialist knowledge no available skill has, also when its layer has an owner (a payment provider's webhook in a route, a tax file format): before designing or building it, run the `project-skills` skill with `gap: <what is missing>`. It decides whether it is a real gap and asks the user: create a skill, look on the web, or go on without. A subagent reports the gap instead. Not for a small one-off, nor for what the code, the facts or a library's documentation answers.

Read-only agents: `ci-triage` (CI failure cause and class), `test-runner` (runs suites, returns failures), `contract-reviewer` (contract drift), `security-reviewer` (security), `privacy-review` (personal data). They report; the owning skill fixes. The design review against a mockup is the read-only review mode of the `design-system` skill.

A change that spans layers runs them in dependency order: `db` → `backend` → `frontend`, then the test skills; tooling skills are independent of that order. Which files belong to a layer is in `project-info.sh get "layers#Layers and commands"`.

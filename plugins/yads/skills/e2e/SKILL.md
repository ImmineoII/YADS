---
name: e2e
description: >-
  Use for anything end-to-end: a browser journey to write, fix or check (sign-in, a cross-app flow, what each role sees, a smoke test), a flaky or failing e2e run, or a change to the e2e stack (compose, scripts, Playwright config, ports). Component logic: `unit-test`; API behaviour: `integration-test`.
argument-hint: "<journey to test, or e2e stack change>"
---

# End-to-end: journeys and stack

**Capability.** `.claude/scripts/project-info.sh capability e2e`: with `off`, do nothing and reply in one line: `e2e is off (e2e: off). To enable it, set it in .project/facts/capabilities.md and run /yads:project-init.` If the command is unknown (an older facts script), behave as `e2e: ci`, say once to run `/yads:project-init`, and do not stop.

**With `e2e: local`**, journeys run on this machine, because the project cannot run them in CI: the `test-runner` agent (`scope: journey`) runs them with `get tooling.e2e-local-command` and reports the result. Wherever this skill says "proved in CI" or "never start the stack", read "run locally through `test-runner`"; a failing journey is reproduced with the same command instead of being read from CI evidence, and `result.md` records "run locally".

**With `e2e: ci`, e2e runs only in CI.** No skill or agent starts the e2e stack or runs Playwright tests on the maintainer's machine, not even the smoke set, and there is no approval path for it: the commands in `project-info.sh get tooling.e2e-never-local` are never called here (they exist for a person to run by hand). What is run locally, with no stack, is `get tooling.e2e-checks`. CI is the gate (`get tooling.e2e-ci-gate`), and a journey written or changed is listed in `result.md` as "proved in CI".

**Task / input:** $ARGUMENTS

Before anything else, read the project facts: `.claude/scripts/project-info.sh get "layers#Tests"` (the shared and e2e *Tests* sections), `get seed` (what journeys may rely on; with `seed: off` each journey builds its own data) and, for a stack change, `get "tooling#End-to-end stack,Shared tool rules,Docs impact"`, `get "layers#Layers and commands,Rules for running"` (running checks: one suite at a time, shared database), `get git-flow` and the layer-skill contract (`get "layer-skill-contract#Capabilities,Branch and commits,Finding and changing,Running tests,Documentation impact,Logging"`; in a worktree also `#Worktrees`). Read the e2e folder's README (`get tooling.e2e-readme`).

Decide which part the task needs: **journeys** (most tasks) or **stack and configuration**. A flaky run can be either: reproduce one failing test and read its trace before deciding whether the journey or the stack is at fault (*Failing or flaky journey*).

## Journeys

1. **Read the spec first** when one is given: each acceptance criterion maps to at least one test.
2. **Read the target fully** and use Graphify’s `affected` tool to find potential callers, then verify the execution path.
3. **Read one existing journey** to match the style, setup and helpers, and run the `coding-standards` skill (`args`: `e2e: <files you will touch>`, once per conversation) before writing.
4. **Decide it earns its place.** A journey exists for a user-visible flow that lower levels cannot show; otherwise extend an existing journey or use a lower-level test.
5. **Take the locators from the code, then check them in the browser**: locate the page and component with Graphify’s `query_graph` tool, read their source and pick role, label and visible-text locators; when the dev app is running, walk the flow there with the `yads:playwright-cli` skill (*Driving the browser*) and confirm each locator with `generate-locator`. When it is not running, list in the report that the locators were not checked in a browser (CI proves them).
6. **Write the journey** as the user would: arrange users and data through the UI or API, act through the UI, assert what the user sees and the effect elsewhere (the other app, the email inbox).
7. **Make it independent**: unique users per run, no reliance on other journeys' data, only the deterministic seed as fixture.
8. **Verify it without a stack**, run `get tooling.e2e-checks` (with the `--list --grep` form for the feature). Never start the stack or run a test, not even smoke; list each journey in `result.md` as "proved in CI" (`get tooling.e2e-ci-gate` says which pull request proves the smoke set and which the full set). Pre-flight: after a model, route or seed change, update the helpers first (grep the e2e tests for the old URLs, API paths and card text; helpers in `get tooling.e2e-support`), because that is what makes a first CI run fail late.

### Failing or flaky journey

You cannot reproduce it locally, so work from the CI evidence.

1. Read the failure in the CI log of the e2e job (the first error, the test name and the line) and, when it matters, the report artifacts (`get tooling.e2e-report-artifacts`); `ci-triage` returns the first real error without the log.
2. Decide the cause from that: selector drift, a renamed label, an async load or transition, data leaking between runs, or the stack. Check the selector against the page source located with Graphify’s `query_graph` tool and, when the dev app is running, replay the failing step there with the `yads:playwright-cli` skill (`snapshot`, `generate-locator`, `console`, `requests`).
3. Fix the journey, check it with `get tooling.e2e-checks`, and let the next CI run prove it. One failure at a time.
4. A purely technical fix (locator, assertion shape) leaves the spec alone. When the app behaves differently from the spec (it changed on purpose, or it regressed), do not loosen the assertion: report the criterion, the spec wording and what the app does, and mark the test `test.fixme` with that reason until the user decides. Never a sleep, a retry or `networkidle` as the fix.

### Driving the browser

Load the `yads:playwright-cli` skill with `Skill` and point it at the **dev app that is already running**: open the page, sign in with a seeded test account (`get seed`), walk the flow, `snapshot` each state and `generate-locator` for the elements the journey uses. This is exploration, not a test run: it never starts the dev or e2e stack and never calls `playwright test` (the commands in `get tooling.e2e-never-local` stay a person's). A person debugging a journey may also attach the skill to a paused test on a stack they started themselves (`get tooling.e2e-hand-stack`); skills and agents do not do that part.

Whatever the browser gives is raw material: rewrite it into the suite's helpers and fixtures with role, label and visible-text locators, and never commit an `aria-ref=` locator or a value that only held for that run.

- **The suite's conventions win over the skill's generic ones:** the feature spec is the test plan (no `specs/*.plan.md`), journeys start from the support fixtures (`get tooling.e2e-support`) and an existing journey (no `seed.spec.ts`), one flow per file with several tests in its `test.describe` (not one test per file), names and tags as in *Reporting*, and nothing is installed in the e2e dir (never `npm init playwright`).

## Stack and configuration

These files run unattended on shared infrastructure, so a wrong edit costs more than in app code: change the least that does the job and prove it with the tool's own check before pushing.

1. State the change and the files it touches (the files listed in the *End-to-end stack* facts section); if it also needs app code, schema or another tool, split that out to the owning skill.
2. Find the code with Graphify’s `query_graph` tool where files are indexed, otherwise read the file and the README section that describes it.
3. Make the minimal edit; match the surrounding style and the `coding-standards` guides (run the skill first, `args`: `e2e: <files you will touch>`, once per conversation).
4. Run the check named in the *End-to-end stack* section that needs no stack (`get tooling.e2e-checks`, and the compose or workflow validation when those files changed) and read its output rather than only its exit code; the stack itself is proved by the CI run.
5. Commit (`test(e2e)`, `ci(e2e)`, `chore(e2e)`), one logical change per commit, on the branch you were given (never the protected branch).

## Reporting

- Name each test `<Area> › <aim>`: the file's `test.describe` is the product area (one of the areas listed in the e2e README), the test title says the behaviour and its condition, without the area or a criterion id. Tag every test, smoke and full, with the features it proves, `test('<aim>', { tag: '@F<id>' }, …)`, chosen by the *Tagging rule* in the e2e README (*Test names and tags*); the naming check in `e2e-checks` must pass.
- After writing, verify the journeys of the feature without a stack (step 8) and report `AC<n> → <file>::<Area> › <aim>` lines, written by naming each test (the `--list --grep` form of `e2e-checks` lists a feature's tests) and a table `AC | test | status`, where the status is "proved in CI" (never "pass": nothing ran), the number of tests added, and any criterion that could not be covered and why (an uncovered criterion is a finding, not a silent gap).
- For a stack change: the result of the checks that need no stack, and that the stack is proved by the CI run.

## Done when (stack change)

- [ ] The check named in the *End-to-end stack* section passed, or its absence is stated with the reason
- [ ] The stack and the journeys are proved in CI (the run is not started locally)

## Optional tools (MCP)

The `yads:playwright-cli` skill is the browser tool: on the running dev app to check locators and replay a failing step (*Driving the browser*), never on the e2e stack. Which tools exist and their fallbacks: `.claude/scripts/project-info.sh get "integrations#Optional tools"`; a missing tool is not a blocker.

## Good practices

- Keep the suite small and fast: a handful of high-value journeys, one flow per file.
- Start from a clean, deterministic state each run (CI starts a fresh stack with a known seed) so failures are reproducible.
- Locate by role, label and visible text; wait on conditions (an element, a response, a health check) and let the framework auto-wait.
- Assert on outcomes the user cares about, not on implementation (class names, internal ids).
- Use helpers for repeated steps (register, sign in) so a journey reads as a story.
- On failure read the evidence in the CI artifact (trace, screenshot, log) before changing anything; a flaky journey is a defect in the journey, the app or the stack, so find the cause.

## Avoid

- Fixed sleeps, and retries that turn a failing test green without a flake ticket.
- Test-only hooks, backdoors or relaxed code paths in the app; relax limits through the stack's configuration instead.
- Journeys that depend on each other's data or on running order, or that share accounts.
- Duplicating at e2e what a unit or integration test already proves.
- Asserting on text that changes with every copy edit without a stable key.

## Rules

- Tested as shipped: the stack runs the same images CI built, with no test hooks in the apps.
- Only the deterministic seed is a fixture; every journey creates its own users.
- Credentials are test-only values bound to 127.0.0.1.
- `.playwright-cli/` (snapshots, screenshots, traces, saved storage state) is git-ignored and may hold session cookies: never commit it, attach it or quote a token or code from it.
- Never weaken a pin, permission, secret rule, coverage floor or audit level to get green; that is `ci-fix`'s rule too.

## Docs impact

A change to the journey list, the stack or the Playwright configuration needs the testing guide named in `project-info.sh get docs-map` (and the *Docs impact* line of the *End-to-end stack* facts section for a stack change); a new assertion alone is `none`. Report per the layer-skill contract (`project-info.sh get "layer-skill-contract#Documentation impact"`).

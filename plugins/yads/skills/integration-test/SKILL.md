---
name: integration-test
description: >-
  Use when a route, query or server rule needs a test, even for "test this endpoint": 401, 403, not-found and conflict paths, a role matrix, an API regression, rate limits, token flows, races, constraints, cascades, backend coverage. Real database, no mocks. Pure logic: `unit-test`; journeys: `e2e`.
argument-hint: "<route, query or service to test>"
---

# Integration tests

**Task / input:** $ARGUMENTS

First, `.claude/scripts/project-info.sh capability integration-tests`: with `off`, do nothing and reply in one line: `integration-test is off (integration-tests: off). To enable it, set it in .project/facts/capabilities.md and run /yads:project-init.` If the command is unknown (an older script), go on as usual and say once to run `/yads:project-init`.

Then read the project facts: `.claude/scripts/project-info.sh get "layers#Layers and commands,Tests"` (commands and the shared and integration *Tests* sections) and the project's lessons (`"${YADS_PLUGIN_ROOT:-.claude}/scripts/lessons.sh" for integration-test`; layer-skill contract, *Finding and changing code*) and, when `.project/skills/README.md` exists, the project skills whose *Use it for* covers this work (same section), and decide which layer the target belongs to.

## Process

1. **Read the spec first** when one is given, then decide which tests the feature needs as the layer-skill contract says (`project-info.sh get "layer-skill-contract#Running tests"`, **The right tests**; once per conversation): not one per criterion.
2. **Read the target fully** and use Graphify’s `affected` tool to find potential callers, then verify the execution path; `graphify affected <file>` suggests related tests; check their coverage before adding new ones.
3. **Read one existing test in the same area** to match the style, setup and helpers; use Graphify’s `query_graph` tool to find a similar function if none exists locally. Then run the `coding-standards` skill (`args`: `integration-test: <files you will touch>`, once per conversation) before writing.
4. **Identify** inputs, outputs, side effects, error paths, auth requirements and invariants.
5. **Cover** what applies, several points in one test where they share a setup:
   - the happy path of each behaviour, not of each criterion;
   - the error paths and status codes that a caller handles differently, with the error body;
   - **auth level of every route**: a protected route gets an unauthenticated request (401) and a wrong-role or other-owner request (403 or 404); a public route gets a test that it answers without a token and does not leak personal data;
   - authorization boundaries (a user can only change their own record), duplicates and concurrency where the rule exists;
   - edge cases: empty, null, boundary and oversized input.
6. **Isolate the data**: each test creates its own rows with unique values and cleans them up, so tests are order-free and can share one database.

## Reporting

- Name each test after the behaviour and condition, with the ids of the criteria it proves, if any (`AC3, AC5: returns 409 when ...`).
- After writing, run the **scoped** command of the layer from `layers.md` (*Rules for running checks*) through the `test-runner` agent (`scope: files`) on the files you changed and their tests, never the full suite (`implements` Phase B decides when that runs), and read the output; report `AC<n> → <file>::<test name>` lines, or the other proof of a criterion, a table `AC | proof | status`, the number of tests added, and any criterion that nothing proves and why (that is a finding, not a silent gap).

## Optional tools (MCP)

Database server (`mcp__postgres__*`): inspect the state a test leaves behind when an assertion on it fails, read-only. Servers and fallbacks: `.claude/scripts/project-info.sh get "integrations#Optional tools"`; a missing one is not a blocker.

## Good practices

- Go through the real HTTP layer (inject or request) and assert the status, the body shape and the stored state.
- Assert side effects: rows written, rows not written on failure, audit entries, emails queued.
- Keep factories small and explicit for users, owners and related rows; name helpers after the state they create.
- Test authorization as a matrix (anonymous, wrong role, other owner, owner, admin) for every mutating route.
- Run migrations before the suite so the schema under test is the one shipped.
- When time matters, set it explicitly (fake clock) and test both sides of the boundary.

## Avoid

- Mocking the database, the ORM or your own modules; that tests the mock.
- Tests that depend on seed data they did not create, or on another test's leftovers.
- Asserting only "status 200" without the body and state.
- Running two suites at once against the same database.
- Sleeping instead of waiting on a condition.

## Docs impact

`none` for new tests; a changed helper, floor or job needs the testing guide named in `project-info.sh get docs-map`. Report per the layer-skill contract (`project-info.sh get "layer-skill-contract#Documentation impact"`).

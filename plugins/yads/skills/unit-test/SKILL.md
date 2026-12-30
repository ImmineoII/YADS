---
name: unit-test
description: >-
  Use when plain code or a component needs a test, even for "cover this": a function, validator, reducer, hook or component, a regression test for a logic bug (dates, sorting, parsing), schema boundaries, loading, error and empty states, a safety net before a refactor, coverage. Routes: `integration-test`; journeys: `e2e`.
argument-hint: "<function, module or component>"
---

# Unit tests

**Task / input:** $ARGUMENTS

First, `.claude/scripts/project-info.sh capability unit-tests`: with `off`, do nothing and reply in one line: `unit-test is off (unit-tests: off). To enable it, set it in .project/facts/capabilities.md and run /yads:project-init.` If the command is unknown (an older script), go on as usual and say once to run `/yads:project-init`.

Then read the project facts: `.claude/scripts/project-info.sh get "layers#Layers and commands,Tests"` (commands and the shared and unit *Tests* sections) and the project's lessons (`"${YADS_PLUGIN_ROOT:-.claude}/scripts/lessons.sh" for unit-test`; layer-skill contract, *Finding and changing code*) and, when `.project/skills/README.md` exists, the project skills whose *Use it for* covers this work (same section), and decide which layer the target belongs to.

## Process

1. **Read the spec first** when one is given, then decide which tests the feature needs as the layer-skill contract says (`project-info.sh get "layer-skill-contract#Running tests"`, **The right tests**; once per conversation): not one per criterion.
2. **Read the target fully** and use Graphify’s `affected` tool to find potential callers, then verify the execution path; `graphify affected <file>` suggests related tests; check their coverage before adding new ones.
3. **Read one existing test in the same area** to match the style, setup and helpers; use Graphify’s `query_graph` tool to find a similar function if none exists locally. Then run the `coding-standards` skill (`args`: `unit-test: <files you will touch>`, once per conversation) before writing.
4. **List the behaviours**: inputs and outputs, branches, invariants, error cases and the boundary values (empty, one, many, maximum, wrong type). Test those where a mistake is likely or costly, not every combination.
5. **Write the tests** next to the source file: one behaviour per test, arranged as setup, action, assertion, with explicit expected values.
6. **For components**, render with realistic props and assert what the user sees and what a click or key press does (text, roles, callbacks), not internals.

## Reporting

- Name each test after the behaviour and condition, with the ids of the criteria it proves, if any (`AC3, AC5: returns 409 when ...`).
- After writing, run the **scoped** command of the layer from `layers.md` (*Rules for running checks*) through the `test-runner` agent (`scope: files`) on the files you changed and their tests, never the full suite (`implements` Phase B decides when that runs), and read the output; report `AC<n> → <file>::<test name>` lines, or the other proof of a criterion, a table `AC | proof | status`, the number of tests added, and any criterion that nothing proves and why (that is a finding, not a silent gap).

## Good practices

- Prefer pure functions: if a unit is hard to test, suggest the minimal refactor that separates logic from effects before writing the test.
- Use table-driven cases for many inputs of the same rule; each row gets a clear name.
- Test the contract (inputs to outputs), so refactors do not break tests.
- For a bug, write the failing test first, confirm it fails for the right reason, then fix.
- Keep a test under a few dozen lines; if setup dominates, extract a small factory with sensible defaults.
- Control time and randomness by injection or fake timers, not by luck.

## Avoid

- Mocking the module under test or what you own; fake only an external, slow or non-deterministic boundary.
- Asserting on private state, call counts of internals or implementation order.
- Snapshot tests of large outputs.
- Shared mutable fixtures between tests and tests that depend on order.
- Weakening or deleting an assertion to turn a run green.

## Docs impact

`none` for new tests; changes to test helpers, coverage floors or tooling need the testing guide named in `project-info.sh get docs-map`. Report per the layer-skill contract (`project-info.sh get "layer-skill-contract#Documentation impact"`).

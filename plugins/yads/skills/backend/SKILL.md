---
name: backend
description: >-
  Use before editing a route handler, shared type, validation schema, auth guard or server lib, even for "add an endpoint" or "return X too": endpoints, response shapes, error codes, rate limits, CORS or cookie rules, role checks, pagination, emails from a handler. Schema changes go to `db` first; the UI is `frontend`.
argument-hint: "<API change>"
---

# Backend

A role or ownership rule ("only the author may edit") lives in the auth hook, not inside the handler. A call to an email, webhook or third-party service is retried, swallowed or reported on purpose, never allowed to break the request.

**Task / input:** $ARGUMENTS

Before anything else, read the project facts: `.claude/scripts/project-info.sh get overview` (layout) and `get "layers#Layers and commands,Rules for running,Backend"` (commands, running rules and the *Backend* rules of each app), and decide which backend layer this task targets.

Start by reading the relevant route/type files and identifying the minimal set of changes needed before touching any code.

You implement the API layer: shared types, route handlers, and auth wiring. You assume the data model is already in its target shape — if it isn't, that's the `db` skill's job, not yours.

## Inputs

- A task description, ticket, or the "API changes" / "Shared types" sections of an approved requirements spec.
- If the `db` skill already ran in this session (e.g. as an earlier step of the same feature), read what it changed — the finalized schema shape — before starting.

## Pre-work

0. Follow the contract's branch rule (*Contract*, below): work on the branch you were given, never the protected branch.
1. Read the schema file and the closest existing route as a pattern reference (paths in `layers.md`) — Graphify’s `query_graph` tool on the concept or symbol finds it, with its callers, faster than guessing from directory structure.
2. Check git log for recent changes to the affected files (`git log -10 -- <file>`) — don't step on in-progress work.
3. Before changing a function or type used elsewhere — especially a shared types package or a shared lib — check consumers of it with Graphify’s `affected` tool and verify references in source.
4. Run the `coding-standards` skill before the first edit (`args`: `backend: <files you will touch>`): comments, clean code, patterns and this skill's language guides, once per conversation (rule in the layer-skill contract).

## Implementation order

1. **Shared types** — add or update shared request/response types first (where the layer has them, see `layers.md`). Frontend and backend depend on these; doing them last causes cascading compile errors.
2. **Route handlers** — implement them in the layer's routes directory. All handlers are async. Auth checks belong in the auth middleware or scope hook — never inline in a route handler.
3. **Write the route's tests with the route** (location and conventions: `layers.md` and the `integration-test` skill): one test per acceptance criterion the route serves, tagged with its criterion id in the test name (see *Traceability*). With `integration-tests: off` (`.claude/scripts/project-info.sh capability integration-tests`) write no integration test and report that criterion as manual (contract, *Disabled test level*); unit tests stay if `unit-tests` is `on`. Verify with typecheck and lint of the layer and the tests of the files you changed: run the **scoped** command of the layer from `layers.md` (*Rules for running checks*) through the `test-runner` agent (`scope: files`) on the files you changed and their tests, never the full suite (`implements` Phase B decides when that runs), before reporting done.

## Development loop

```
read → change → verify → commit
```

One commit per logical unit. Don't batch unrelated changes.

## Commit format

```
type(scope): short description
```

## Definition of done

- [ ] Acceptance criteria met
- [ ] Lint passes with no new warnings
- [ ] Type checker passes
- [ ] The tests of the changed files pass (scoped run; the full suite is `implements` Phase B's)
- [ ] No inline auth checks, no duplicated types, no hardcoded secrets
- [ ] The `coding-standards` checklists pass for the files changed

Report: files changed, the finalized request/response shapes (so the `frontend` skill has a stable contract to build against), and anything deferred.

## Traceability

Report, per acceptance criterion the layer serves: `AC<n> → <test file>::<test name>`, or `AC<n> → manual: <steps>` when its test level is off. `/yads:implements` assembles these into the feature's traceability matrix.

## Docs impact

A new, changed or removed route, request/response shape, error code, rate limit, auth or session rule, shared type, or business rule needs the pages named for it in `project-info.sh get docs-map`, and none when the map names none. Report it per the contract.

## Contract

Branch, commit, Graphify impact, test-command, `Docs impact:` and logging rules are in the layer-skill contract: read these sections once and follow them, they are not repeated here: `.claude/scripts/project-info.sh get "layer-skill-contract#Capabilities,Branch and commits,Finding and changing,Running tests,Documentation impact,Logging"`. In a worktree also `get "layer-skill-contract#Worktrees"`.

## Optional tools (MCP)

Database server (`mcp__postgres__*`): inspect the data a query or route works on, read-only. Which servers exist and their fallbacks: `.claude/scripts/project-info.sh get "integrations#Optional tools"`; a missing server is not a blocker.

## Good practices

- Validate every request at the boundary against the declared type and answer with a stable error shape; internal code then trusts typed values.
- Keep handlers thin: parse, authorize, call a function, shape the response. Business rules live in plain functions that are easy to test.
- Return only the fields the caller needs (an explicit select or mapper): a response type that mirrors the database row leaks columns later.
- Make mutating endpoints safe to retry where the client might (idempotency key, unique constraint, or an upsert) and say how.
- Paginate every list with a bounded page size and a stable sort; unbounded lists are an outage waiting for data.
- Use specific status codes and machine-readable error codes; never put internal messages or stack traces in a response.
- Log with request ids and without secrets or personal data.

## Avoid

- Auth checks inside individual handlers instead of the shared hook or middleware.
- Duplicating a type on both sides of the contract instead of sharing or generating it.
- N+1 queries in list endpoints; load related rows in one query.
- Catch-all try/catch that turns every failure into a 500 or swallows it.
- Trusting client-supplied ids, roles or prices.

## Rules

- Stay in scope — don't touch frontend code or the schema file. If a schema gap blocks you, stop and report it rather than changing the schema yourself.
- If the task turns out to need a schema change you didn't anticipate, stop and say so — don't work around it with an untyped JSON blob or an unstructured field.
- If you hit an ambiguity mid-task, stop and ask.

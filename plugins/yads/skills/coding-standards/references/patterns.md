# Design patterns

The patterns that pay their way in a web stack of this kind (a typed server with an ORM, a component-based client, scripts and CI). Each entry says when to use it, when not, and what it looks like. Before adding one, find the existing instance (Graphify’s `query_graph` tool, and the project's list in `project-info.sh get "coding-standards#Patterns in use"`) and copy its shape.

## Contents

- Structure: thin handler, pure core, factory with closures, facade, plugin or middleware
- Variation: adapter and registry, strategy map, variant prop, data-driven configuration
- Boundaries: parse at the edge, response mapper, allow-list guard, errors translated at the edge, typed control-flow errors
- State: reducer, derived state, URL as state, single source and generator
- Writes: idempotent and atomic writes, guarded side effect
- Test seams: injected dependency with a default, factory with defaults, controlled clock
- Anti-patterns

## Structure

**Thin handler.** A route or event handler parses its input, authorizes through the shared hook, calls a function, and shapes the response.
- Use: every request handler.
- Not: a handler that accumulates business rules; move them into a named function in a library module.
- Looks like: `const body = validateBody(schema, request.body, reply); if (!body) return reply` → a call into a library function → an explicit response object.

**Pure core, thin shell.** Rules, calculations, sorting, mapping and validation are pure functions; the database, network, clock and randomness are called by a thin outer layer that feeds them.
- Use: any rule worth a unit test (an order, a cursor, a permission decision, a state transition).
- Not: one-off glue with no logic in it.
- Looks like: `parseSort(value)`, `paginate(rows, take)`, `reducer(state, action)` in plain modules, called from the handler or hook.

**Factory with closures.** A function keeps private state in closures and returns an object of methods, instead of a class.
- Use: a small stateful utility (counter, limiter, cache, queue) that needs private state and an injectable clock.
- Not: stateless helpers (plain functions) or state whose lifetime the framework manages (a plugin, a provider).
- Looks like: `export function createLimiter(windowMs: number, now = Date.now) { const entries = new Map(); return { hit(key) {…}, reset(key) {…} } }`.

**Facade.** One module is the only door to an external system and hides its transport.
- Use: a frontend's API client, the mailer, a third-party SDK used in several places.
- Not: a wrapper around a library that is already the right abstraction (an ORM client) only to add a layer.
- Looks like: `api.users.disconnectProvider(provider)`; no caller builds URLs or calls `fetch` itself.

**Plugin or middleware.** A cross-cutting concern (authentication, security headers, a shared client, request logging) is registered once on the app or a route scope.
- Use: anything every route of a scope needs, especially access control.
- Not: logic for one route; a check that belongs to the domain rule itself.
- Looks like: a framework plugin that decorates the request (`request.userId`) and a `preHandler`/scope hook that routes opt into or inherit.

## Variation

**Adapter and registry.** Interchangeable implementations of one capability behind one interface, listed in one registry.
- Use: two or more providers (identity, mail, storage, payment), or a second one already planned.
- Not: a single implementation with no second in sight; call it directly.
- Looks like: an interface (`ProviderAdapter`), one module per implementation, `const ADAPTERS = [a, b]` and lookup functions, with the comment that says how to add one.

**Strategy map.** A `Record<Key, Behaviour>` chosen by a key replaces a `switch` that every new case edits.
- Use: sort orders, export formats, per-role or per-status rules, per-kind renderers.
- Not: two cases that will stay two; an `if` reads better.
- Looks like: `const ORDER_BY: Record<SortKey, OrderBy[]> = { recent: […], oldest: […] }`; the key type comes from the shared union, so a missing entry fails to compile.

**Variant prop.** A component that looks different in a few places takes a `variant`, `size` or `tone` prop with a closed union of values.
- Use: one component with two or three looks or densities.
- Not: behaviours so different the props become a tangle; split into two components that share a sub-component.
- Looks like: `variant?: 'default' | 'field'` and a map from variant to classes; never a copied component with one class changed.

**Data-driven configuration.** A table of records drives behaviour (fields, environments, checks, routes) instead of code per case.
- Use: lists that grow by rows; an allow-list that must be reviewed in one place.
- Not: rows that each need their own logic (that is an adapter registry).
- Looks like: a typed array or record of specs (`{ name, kind, nullable, max }`) read by generic code; a manifest file parsed by the scripts.

## Boundaries

**Parse at the edge.** Untrusted input becomes typed values in one place, with one error shape; inside, code trusts the types.
- Use: request bodies, query strings, params, environment variables, files, third-party responses.
- Not: re-validating the same value deeper in.
- Looks like: a schema next to the route, `z.infer<typeof schema>` as the type, a helper that answers `400 { error, field }` and returns null.

**Response mapper.** An explicit function turns a row into the response shape.
- Use: every response built from stored data, especially where a field depends on who is asking.
- Not: returning the row (it leaks every column added later).
- Looks like: `toPublicItem(row, viewerId)` returning only the declared fields, typed by the shared contract.

**Allow-list guard.** A value from outside is accepted only if it is one of a known set; anything else falls back or fails.
- Use: sort keys, enums from query strings, table or column names picked by input.
- Not: free text.
- Looks like: `const SORTS = ['recent', 'oldest'] as const; const sort = SORTS.includes(v) ? v : 'recent'`.

**Errors translated at the edge.** Low-level errors (a unique violation, a missing foreign key, a provider failure) become stable status codes and error codes in the handler.
- Use: every database or remote error a client can cause (409 for a race on a unique key, 404 for a vanished row).
- Not: catching what you cannot translate; let it reach the error handler as a 500.
- Looks like: `if (isUniqueConstraintError(err)) return reply.code(409).send({ error: 'already_exists' })`.

**Typed control-flow errors.** A small `Error` subclass thrown deep inside a transaction aborts it, and the handler maps it to a status.
- Use: a business rule discovered mid-transaction (already processed, stale preview, unknown reference).
- Not: ordinary validation that can run before the transaction starts.
- Looks like: `class AlreadyDone extends Error {}` … `if (err instanceof AlreadyDone) return reply.code(409).send({ error: 'already_processed' })`.

## State

**Reducer.** State with several related fields and transitions lives in a pure reducer with a discriminated union of actions.
- Use: forms and flows with many fields, steps or interdependent flags.
- Not: one or two independent values (`useState`).
- Looks like: `function reducer(state: State, action: Action): State` in a plain module with its own unit test; the hook exposes intent-named functions.

**Derived state.** A value computable from other state is computed when needed, never stored and kept in sync.
- Use: totals, filtered lists, flags such as `canSubmit`, labels.
- Not: an expensive computation shown to be slow (memoize it, still derived).
- Looks like: `const canSubmit = rating > 0 && comment.trim().length >= MIN` in render, not a `useEffect` that sets state.

**URL as state.** Shareable view state (search, filters, sort, page) lives in the URL; the form edits a draft applied on submit.
- Use: anything a user may bookmark, share or reload.
- Not: transient UI state (an open menu, a hover).
- Looks like: pure `fromUrl(params)` and `toQueryString(filters)` functions, a hook that replaces the URL when the applied filters change.

**Single source and generator.** One declarative source produces every derived artefact (example env file, docs table, types).
- Use: facts that must appear in several places.
- Not: a value used once.
- Looks like: a manifest plus a `--gen-docs` command, and a check in CI that fails when the generated files are stale; generated files are never edited by hand.

## Writes

**Idempotent and atomic writes.** A write that may be retried or raced is safe by construction.
- Use: counters, "first time" detection, claims and approvals, anything a double click or a retry can repeat.
- Not: needed when a unique constraint already makes the second attempt a clean conflict.
- Looks like: `INSERT … ON CONFLICT DO UPDATE`, an upsert, `updateMany({ where: { id, status: 'PENDING' } })` then checking `count`, or a row lock (`FOR UPDATE`) before a check-then-write.

**Guarded side effect.** A side effect that must not break the request (an e-mail, a cleanup, a metric) is isolated: it is awaited with its own error handling, or deliberately fire-and-forget with a caught rejection and a comment.
- Use: best-effort work around a request.
- Not: work the response depends on.
- Looks like: `void cleanup().catch(() => {}) // best effort: the next call retries`.

## Test seams

**Injected dependency with a default.** A function takes what it needs from outside (environment, clock, client) as a parameter defaulting to the real one.
- Use: code that reads `process.env`, `Date.now` or a network client and needs tests.
- Not: a framework-wide container; one parameter is enough.
- Looks like: `export function enabledFeatures(env = process.env)`; `createLimiter(windowMs, now = Date.now)`.

**Factory with defaults.** Tests build their data with small factories that fill sensible defaults and take overrides.
- Use: any record a test needs more than once.
- Not: a shared mutable fixture reused across tests.
- Looks like: `makeUser({ emailVerified: false })` creating a unique e-mail per call.

**Controlled clock.** Time-dependent code is tested with a fake clock or an injected `now`, on both sides of each boundary.
- Use: expiries, windows, rate limits, "recent" sorts.
- Not: sleeping in a test.

## Anti-patterns

- **Speculative generality**: interfaces, factories or options with one implementation and no second planned.
- **Repository wrapper over an ORM** that only forwards calls; use the client directly and extract real query functions when they repeat.
- **God module**: one file that knows every route, table or screen; split by feature.
- **Boolean flag arguments** that switch behaviour; two functions or a variant.
- **Inheritance for reuse**: deep class trees to share code; compose functions instead.
- **Global mutable singletons** reached from everywhere; pass the dependency, or own it in one module.
- **Stringly typed state**: free strings where a closed union belongs.
- **Copy-paste variants**: a duplicated component or handler with one change; add a prop, a parameter or a strategy entry.

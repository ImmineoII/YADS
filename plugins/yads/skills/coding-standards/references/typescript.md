# TypeScript

For `.ts` and `.tsx`: compiler settings, modules, types, functions, errors and async, values. Components and hooks also follow `react.md`.

## Compiler and modules

- `strict` stays on. No `@ts-ignore`; `@ts-expect-error` only for a known typing bug in a library, with the reason on the line.
- Code compiled as Node ESM (`module: NodeNext`) writes relative imports with the emitted file's `.js` extension (`'../lib/validation.js'`). Bundled code (Next.js, Vitest) imports without extensions and uses the path aliases (`@/…`) instead of long `../../` chains.
- `import type` and `export type` for anything used only as a type (`isolatedModules` requires `export type` on type-only re-exports; `verbatimModuleSyntax` also requires `import type`, since it keeps every plain import in the output). A package that ships only `.ts` source to a compiled server can be imported there with `import type` alone.
- One module, one purpose. Named exports for libraries, helpers and hooks; a default export only for the single main thing a framework or the folder convention expects (a page, a layout, a component file, a route plugin).
- Imports grouped as the file already groups them (framework and libraries, then aliases, then relative); no unused imports.

## Types

- Let inference type locals. Annotate the parameters and return types of exported functions that form a contract (mappers, public helpers, route return shapes), so a change in the body cannot silently change the API.
- `unknown` for anything untrusted (request bodies, `JSON.parse`, `catch` variables, third-party responses), narrowed by a schema or a type guard. `any` does not appear outside tests.
- A cast (`as`) is a claim the compiler cannot check: fine for `as const` and in test fixtures, never on input (`request.body as Foo`: parse it instead) and never to make an error go away.
- No non-null assertion (`!`) where a check is cheap; where you know better than the compiler, say why in a comment.
- Closed sets are string-literal unions, derived from one source: the shared contract, the ORM's generated enum, or `const SORTS = ['recent', 'oldest'] as const; type Sort = (typeof SORTS)[number]`. No `enum` keyword, never the same list written twice.
- States are discriminated unions (`{ status: 'loading' } | { status: 'error'; message: string } | { status: 'ready'; data: T }`), handled with an exhaustive `switch` whose `default` assigns to `never`.
- `satisfies` checks an object against a type while keeping its literal types (config tables, route return values typed by a shared contract); prefer it to an annotation that widens.
- Derive, do not repeat: `Pick`, `Omit`, `Partial`, `ReturnType`, `z.infer<typeof schema>`, the ORM's payload types. A hand-written copy of a shape drifts.
- `readonly` arrays and properties for inputs a function must not change; `Readonly<Record<K, V>>` for lookup tables.
- Optional (`?`) means the property may be absent; `| null` means it is known to be empty. Choose per field and keep it equal to the contract and the column.
- Object shapes as `interface` or `type`, as the file already does; unions, mapped and conditional types as `type`.

## Functions

- Small, pure where possible, early returns, an options object past three parameters (see the principles in `SKILL.md`).
- Do not mutate arguments: return new objects (`{ ...prev, field }`) and arrays (`[...items, x]`, `[...items].sort(cmp)`).
- `map`, `filter` and `reduce` for transformations; `for…of` for effects, early exits and `await` in sequence. Never `forEach` with an `async` callback: nothing waits for it.
- Classes only where they earn it: `Error` subclasses, or a framework that requires a class. A stateful utility is a factory function returning an object of closures.

## Errors and async

- Every promise is awaited or returned. A promise left running on purpose is written `void work().catch(handle)` with a one-line reason; an unhandled rejection can crash a Node process.
- `try` around the smallest region that fails for a reason you handle. In the `catch`, narrow `err` (`instanceof`, a guard such as `isUniqueConstraintError(err)`) and rethrow what you do not handle.
- Throw `Error` subclasses with a message that names the bad value, never strings or plain objects. A small typed error thrown inside a transaction and mapped to a status in the handler keeps the transaction code clean.
- Independent awaits run together (`Promise.all`); dependent ones stay sequential; large fan-outs are bounded.
- Every outbound call has a timeout (`AbortSignal.timeout(ms)` on `fetch`); retries are bounded and only for idempotent requests.
- One style per function: `await`, not a mix of `.then` chains and `await`.

## Values

- Dates cross boundaries as ISO 8601 strings in UTC (`toISOString()`); a date-only value is `YYYY-MM-DD` computed in UTC. Format for people only at the edge, with their locale.
- Parse numbers explicitly (`Number(x)` then `Number.isFinite`, `Number.parseInt(x, 10)`); a database count may arrive as `bigint`: convert at the boundary.
- `??` for defaults (`||` also replaces `0` and `''`); optional chaining for values that are genuinely optional, not to hide a bug.
- `===` always; `Object.hasOwn` when a lookup key comes from input (`__proto__` and friends).
- Never build SQL, HTML, shell commands or URLs by concatenating input: parameters, escaping APIs, `URL` and `URLSearchParams`.

## Comments

- `/** … */` on exported functions, types and fields whose meaning the name and type do not carry: one sentence first, more only for a constraint or a trap. No `@param` tags that repeat the types; `@deprecated` names the replacement.
- `//` on the line above the code it explains, for the why inside a function.

## Checklist

- [ ] No `any`, no `@ts-ignore`, no unexplained `as` or `!`; untrusted values stay `unknown` until parsed.
- [ ] Closed sets are unions from one source; state is a discriminated union handled exhaustively.
- [ ] Every promise awaited, returned or deliberately voided with a catch; errors narrowed, never swallowed.
- [ ] Type-only imports use `import type`; ESM server imports carry `.js`.
- [ ] Exported contracts are typed and documented where the name is not enough; typecheck and lint pass with no new suppression.

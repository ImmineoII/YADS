# React and TSX

Components, hooks, pages and client state (React with a server-rendering framework such as Next.js). Markup and accessibility: `html.md`; styling: `css.md`; types and async: `typescript.md`.

## Components

- A component does one job and renders from props and state. Fetching and effects live in a hook; pure logic (reducers, mappers, validation, URL ↔ filter mapping) lives in plain `.ts` modules, unit-tested without rendering.
- A page composes: it wires hooks to presentational components and holds little markup of its own.
- Props are a typed interface (`<Component>Props`) destructured in the signature; callback props are `onX`, the handlers inside are `handleX`.
- Variants over forks: a component that looks different in a few places takes a `variant`, `size` or `tone` prop with a closed union and a map from variant to classes; never copy a component to change a class. When the behaviours differ so much that the props tangle, split it into two that share a sub-component.
- Lists use a stable `key` from the data's id, never the index for items that can move, be inserted or removed.
- Conditional rendering with a real boolean: `items.length > 0 && <List />`, never `items.length && …`, which renders `0`.
- When a file mixes concerns or piles up `useState` calls, extract a hook, a reducer or a sub-component (the layer rules set the limits).
- Never define a component inside another component: it remounts on every render and loses its state.

## Server and client components

- Components are server components by default. `'use client'` goes on the component that needs state, effects, event handlers or browser APIs, as low in the tree as possible.
- Client code never imports server-only modules (secrets, the database, server environment); only `NEXT_PUBLIC_*` variables reach the browser, and they are public.
- Pages and layouts declare their `metadata` (title, description, indexing rules); a route's loading, error and not-found states use the framework's files where it provides them.
- Navigation uses the localized router and `Link` when the app is localized, so the locale prefix is kept.

## State and data

- Server data belongs to the data layer: a query library (one key per resource and parameters, invalidated or updated after a mutation) when the app uses one, otherwise a dedicated hook per resource that owns loading, error and stale-response handling. Never copy fetched data into a global store.
- Client state stays local (`useState`, `useReducer`); a global store only for what many distant components share (the signed-in user), kept minimal.
- Derive, do not sync: a value computable from props or state is computed during render (`useMemo` only when measurably expensive), never mirrored into state by an effect.
- Shareable view state (search, filters, sort, page) lives in the URL, through pure `fromUrl(params)` and `toQueryString(filters)` functions; a form edits a draft and applies it on submit. Transient state (an open menu) does not.
- Several related fields or steps go in a reducer (one or two independent values stay `useState`): a pure function in a plain module with a discriminated union of actions, tested on its own; the hook exposes intent-named functions (`setRating`, `submit`), not `dispatch`.

## Effects and hooks

- An effect synchronizes with something outside React (a subscription, a timer, the URL, an imperative widget). It is not for deriving data and not for reacting to a user event: do that in the event handler.
- The dependency list is complete; `react-hooks/exhaustive-deps` is never silenced. Stabilize inputs (one state object, a memoized value) or read an unstable callback (router, translator, parent handler) through a latest-value ref hook.
- An async effect handles its error and ignores a stale result (an `ignore` flag or an `AbortController` aborted in the cleanup); every subscription, listener and timer is cleaned up.
- Custom hooks start with `use`, return a small object (`{ items, loading, error, loadMore }`), and are tested with their timers and promises under control.
- `useCallback` and `useMemo` only where a measured re-render or an effect dependency needs a stable identity.

## Forms

- Each field has a label (`html.md`), its validation message next to it in the user's language, and keeps the user's input when the submission fails.
- Disable the submit control and show progress while submitting; a second click must not send twice.
- Server errors are mapped from their code to a translated message through one map; raw server text is never shown.

## Copy and translations

- No user-facing string in code: text, labels, `aria-label`, `alt`, `title` and placeholders come from the message files, present in every locale, under a namespace named after the component or page.
- Placeholders for values (`'Connected as {email}'`), ICU `plural` and `select` for counts and grammatical gender; never concatenate translated fragments, since word order changes between languages.
- Dates and numbers formatted with the active locale, never by hand.

## Performance

- Paginate or virtualize long lists; load heavy client-only widgets lazily; images with explicit dimensions (through the framework's image component when the project uses its optimizer; the project notes say whether it does).
- Avoid new object or array literals as props of memoized children or as effect dependencies.

## Checklist

- [ ] `'use client'` only where needed; no server-only import in client code.
- [ ] Every data view has loading, empty, error and populated states; async work handles failure and stale results.
- [ ] Effect dependencies complete, cleanups present, no exhaustive-deps suppression.
- [ ] Server data in the data layer, derived values computed, shareable view state in the URL.
- [ ] Every user-facing string is a translation key present in each locale.
- [ ] Component tests assert what the user sees and does (roles, labels, text, events), not internals.

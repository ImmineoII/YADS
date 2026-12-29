---
name: coding-standards
description: >-
  How code is written here: comments, naming, clean code, patterns, errors, one guide per language. Load it before the first code edit of any skill that edits code (pass the skill and the files), and for "is this clean?" or how to name, comment or structure something. Guidance only: the owning skill edits.
argument-hint: "<calling skill>: <files about to change>"
---

# Coding standards

The rules all code here follows, whatever the layer, plus one guide per language. This skill writes, commits and logs nothing: the skill that loaded it keeps the work and its own steps.

**Task / input:** $ARGUMENTS

## Load at need

1. **Pick the guides.** Take the calling skill's row in `.claude/scripts/project-info.sh get "coding-standards#Guides per skill"`, then add any guide the files in the arguments need from the table below. A caller with no row, or a repository without that facts file: use the table alone.
2. **Read only what applies**, from this skill's folder. A small fix (a few lines, no new function, type or component) needs only each guide's checklist: `sed -n '/^## Checklist/,$p' references/<guide>.md`. Anything larger needs the whole guide. Then read the project's notes for the same languages (`get "coding-standards#<Language>"`, e.g. `#TypeScript,Prisma`): they say where this repository adds to or differs from the guide.
3. **Once per conversation.** When this skill is already loaded (an earlier layer of the same task), it is not invoked again: read only the guides, and their project notes, not read yet.
4. **Patterns.** Only when the change adds an abstraction, an extension point or a second variant of something, or a module with no similar one to copy. Look first at the instances in `get "coding-standards#Patterns in use"`. When none fits, read the list in `references/patterns.md` (`sed -n '/^## Contents/,/^## /p'`), then only the section that holds the pattern (`sed -n '/^## <Section>/,/^## /p'`), never the whole file.
5. **No guide** for a language: apply the principles below and the conventions of the surrounding files.

| Guide | When the change touches |
|---|---|
| [typescript](references/typescript.md) | `.ts`, `.tsx`: types, modules, functions, async, errors |
| [react](references/react.md) | components, hooks, pages, client state, translated copy |
| [html](references/html.md) | markup: elements, forms, headings, landmarks, links, images, metadata |
| [css](references/css.md) | classes, design tokens, responsive and state styles, a stylesheet |
| [prisma](references/prisma.md) | the Prisma schema, migrations, Prisma Client queries |
| [sql](references/sql.md) | `.sql`, a raw query, a generated migration to read |
| [bash](references/bash.md) | `.sh`, a workflow `run:` block, a long Dockerfile `RUN` |
| [yaml](references/yaml.md) | workflows, composite actions, compose files, other YAML config |
| [dockerfile](references/dockerfile.md) | `Dockerfile*`, `.dockerignore` |
| [javascript](references/javascript.md) | `.mjs`, `.js`, `.cjs`: Node scripts, tool configs |
| [patterns](references/patterns.md) | a new abstraction, extension point or variant (step 4) |

## Precedence

1. **The project's written rules**: the layer rules (`project-info.sh get layers`), the layer's `CLAUDE.md`, the tooling facts, recorded decisions and the project notes above.
2. **The surrounding code, for style and idiom**: naming, file layout, formatting, comment density, the helper or pattern that already does this job. Find the closest instance with Graphify’s `query_graph` tool and match it.
3. **These guides.**

Consistency never extends to flaws: new code is correct, safe and handles its errors even where a neighbour does not. A flaw spotted nearby is reported as a follow-up, not fixed in the same change, unless the change is about it.

## Comments

A comment says what the code cannot: why it is this way, a constraint, a guarantee, a trap. If it repeats the code, it goes.

- **Why, not what**: the reason for a non-obvious choice, the constraint behind a limit or an order, the invariant a caller relies on, the bug a line prevents ("Not imported as a value: the compiled server cannot load runtime values from the types package").
- **Doc comments on exported API** whose name and type do not say it all: one sentence on what it returns, when it returns null or throws, units, side effects, who may call it. None when the signature already says it.
- **Notes on fields and constants** for what a name cannot carry: a unit, a format (`YYYY-MM-DD`, UTC), a privacy rule ("never returned by the review API"), why a limit has its value.
- **Point to the record** for long reasoning, with its gist so the comment stands alone: "ADR-007: rating sorts run in memory, acceptable at current volume".
- **Extension points say how to extend**: "Adding a provider = one adapter file + one line here."
- **Never**: narration (`// loop over the users`), restated types, commented-out code, change journals (who, when, "fixed"), a bare ticket number, banners, TODO or FIXME (a follow-up goes in the report).
- **Keep them true**: a change that alters behaviour updates or deletes the comment beside it. A stale comment is a bug.
- **Match the file**: the density and tone of the code around it; a script, workflow or compose file opens with a header saying what it does and how to run it.
- **Suppressions carry their reason** on the same line, and exist only when fixing the cause is worse.
- **Nothing sensitive**: no secret, token, personal data, real address or internal hostname.

## Clean code

- **Names** use the domain's words (`effectiveCity`, `isUserVerified`, `MAX_PENDING_PER_USER`): booleans read as questions (`is`, `has`, `can`, `should`), functions as verbs, units in the name when the type lacks them (`timeoutMs`, `ttlDays`). No abbreviation the codebase does not already use.
- **Functions** do one thing at one level of abstraction. Guard clauses and early returns keep the main path flat; past three levels of nesting, extract.
- **Parameters**: more than three, or two of the same type side by side, become an options object; a boolean that switches behaviour becomes two functions or a named variant.
- **Types model states**: a union of states rather than optional flags that can contradict each other; one source of truth for each value, and derive the rest rather than storing copies that drift.
- **Duplication**: two copies are tolerable; extract at the third, or as soon as two copies must change together. Never merge code that only looks alike.
- **Side effects at the edges**: rules and calculations are pure functions; database, network, files, clock, randomness and environment sit in a thin shell around them and are passed in where tests need control. Code that is hard to test asks for this split, not for more mocks.
- **Named constants** for numbers and strings with meaning (limits, page sizes, codes), declared next to their single use or in the module that owns them.
- **Cohesive modules**: one purpose per file; split before it passes a few hundred lines or the layer's own limit.
- **Delete** dead code, unused exports and parameters, retired flags; git keeps the history.
- **Stay in scope**: tidy what the change touches (a rename, an extracted function); a wider cleanup is a follow-up, never mixed into a fix or a feature.

## Design patterns

- **Reuse before inventing**: find the pattern the codebase already uses for this job and follow it; a second way to do the same thing is a cost, not a choice.
- **Solve a present problem**: a pattern earns its place for a second variant, an extension point, a test seam or a rule repeated three times, never for an imagined future.
- **Prefer simple forms**: functions and closures over class hierarchies, composition over inheritance, a data table (registry, map from key to handler) over a growing `if`/`switch` chain.
- **Name it** in a comment when the shape is not obvious, so the next person extends it instead of working around it.

## Good practices

- **Boundaries**: parse untrusted input (request, environment, file, third-party response) once at the edge into typed values, then trust the types. Shape outputs with an explicit list of fields.
- **Errors**: fail fast with a specific error; handle it where something useful can be done (translate, retry, clean up) and let it propagate otherwise. An error ignored on purpose says why. Users see stable codes or translated messages; details go to the logs.
- **State**: immutable by default (`const`, `readonly`, new values instead of mutation).
- **Dependencies point inwards**: shared code knows no app, apps never import each other, a lower layer never imports a higher one.
- **Concurrency**: assume two requests at once; rely on constraints, transactions and atomic statements, not check-then-write.
- **Security**: parameterized queries, no SQL, shell, HTML or URL assembled from input (parameters, argument arrays, escaping APIs), no secret or personal data in code, logs or comments, least privilege.
- **Performance**: measure first; avoid the known traps (N+1 queries, unbounded lists, work repeated on every render); bound everything (page sizes, timeouts, retries, caches).
- **Tools own formatting**: run lint and typecheck; no hand-formatting against them, no style churn in a functional diff, no new suppression to get green.

## Before you commit

- [ ] Names say what things are; no dead code, debug output or commented-out code.
- [ ] Every new comment is true and explains a why; none narrates; no stale comment beside changed behaviour.
- [ ] No new pattern where an existing one does the job; a new one is named.
- [ ] Input parsed at the edge; every error handled or propagated on purpose; nothing swallowed.
- [ ] Each used guide's checklist passes; lint and typecheck are clean with no new suppression.

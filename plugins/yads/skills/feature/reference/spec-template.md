# Spec template

Read by `feature` step 5. Create `spec.md` in the feature folder of the draft. A new feature has no id yet: write `F?`, which registering replaces (`registering.md`):

```markdown
# F1 — Title
- project: a layer or project name from `layers.md`
- depends: F0 (optional; only when it truly needs another feature's schema/API)
- roadmap: R4 (the item of `roadmap.md` it belongs to, or `none`; leave the line out when the project has no roadmap)

## Goal
One sentence — what this does and why.

## Users
Who triggers or benefits.

## User stories
- As a [role], I want to [action] so that [outcome].

## Acceptance criteria
Testable, numbered `AC1`, `AC2`, … (the ids that tests and the traceability matrix refer to; not a list of tests: one test can prove several): "Given [context], when [action], then [result]."

## Out of scope
Explicit list. Keep the spec minimal: no padding, no wishlist.

## Decisions
One line each, or *(none)*: **what was chosen**, why, and what was rejected. Add "(Claude's choice)" when the user left it to you. `/yads:implements` follows them without asking again, unless its *When to ask* applies (the code has changed since and contradicts one, a destructive action).

## Architecture
**Layers affected:** frontend | backend | shared types | DB schema (all that apply)
**Data model changes:** new table / new column `name type` / constraint / migration, or *(none)*
**API changes:** `METHOD /path` new or modified, request/response shape summary, or *(none)*
**Shared types** (the shared types package in `layers.md`): new/modified types, or *(none)*
**Auth & access control:** who can call new endpoints; whether existing middleware covers it or a new guard is needed
**Performance:** slow queries, indexes, pagination, caching
**Security:** inputs needing sanitization, authorization beyond auth, data the response must not expose, PII
**Implementation reference:** closest existing backend route and frontend page to copy patterns from
**Design spec:** path to the `uxui` spec, if any
**Migration & rollback:** backfill needed, reversible or not, deploy order between layers, how to undo; *(none)* if no data model change
**i18n & accessibility:** translation keys for each locale of the layer (or English only), keyboard path, contrast, focus; *(none)* if no UI
**Observability:** what is logged or counted for support (never PII/secrets), or *(none)*
**Verification:** how to check it by hand on the dev stack, the behaviours and risks worth a test, each with its layer (unit, integration, e2e journey if one applies or must be added) and the ACs it proves; for an AC that a test would not usefully prove, what shows it instead; manual steps for an AC whose only test level is off in `capabilities.md`
**Skills consulted:** one line per touched part, `<part> → <owner skill>` in build order (for example `schema → db; routes and types → backend; contract check → api-contract; UI → frontend; tests → integration-test, e2e`), plus any rule from those skills that shaped the spec; `/yads:implements` takes its layer order from this line. A skill of `.project/skills/` is named with the layer it works beside (`payments → backend + stripe-webhooks`), and a gap the user declined as `<subject> → no skill, by choice`.
**Docs impact:** pages from `project-info.sh get docs-map` the change will touch, or *(none)*
```

Every Architecture field is written, with *(none)* where it does not apply.

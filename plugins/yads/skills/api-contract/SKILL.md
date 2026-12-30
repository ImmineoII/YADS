---
name: api-contract
description: >-
  Use when a route's request or response shape, status or error code, filter or shared type changes, when the UI shows undefined data from the API, or for "did we break the API?", "is this backwards compatible?", "the types are out of sync", and a PR's contract-drift check. Fixes drift through `backend` and `frontend`.
argument-hint: "<endpoint or contract change>"
---

# API contract

This skill checks and keeps the contract; `backend` and `frontend` implement it. The usual drift: a field made optional or renamed, an enum value a client switches over, a new error code (or a code moving status, 400 to 422) that a client message map does not cover, a pagination or filter parameter renamed or its default changed, a second consumer copying types by hand.

**Task / input:** $ARGUMENTS

Before anything else, read the project facts: `.claude/scripts/project-info.sh get "release#API contract check"` (the paths that carry the contract and the checks) and `get "layers#Backend,Frontend"` (how types are shared or mirrored per layer), and the project's lessons (`"${YADS_PLUGIN_ROOT:-.claude}/scripts/lessons.sh" for api-contract`; layer-skill contract, *Finding and changing code*).

## Process

1. List every changed or affected contract element: route, method, request type, response type, error codes and statuses. Use Graphify’s `query_graph` tool on the handler and the type to find likely producers and consumers, then verify them in source.
2. Check the producer: what the handler actually returns (including error bodies) matches the declared response type field for field; what it reads from the request is validated against the declared request type.
3. Check each consumer: it uses the shared (or mirrored) type, handles every status the route can answer, and shows translated or mapped messages instead of raw server text; new error codes have an entry in the client's error map.
4. Check the shape of change: is it additive (new optional field, new route) or breaking (removed or renamed field, narrower input, changed meaning)? A breaking change needs a version, a deprecation path or a coordinated deploy, and the reason must be recorded.
5. Report each mismatch with the location on both sides, what breaks at runtime, the minimal fix and the owner (*Which skill owns a finding* in the contract). If it is unclear whether a mismatch is intended, list it as an open question.
6. Apply fixes through the owning skills, one layer at a time, and re-check.

For a read-only pass over a PR or a release range (in parallel with other reviewers), use the `contract-reviewer` agent: it follows this process and reports without editing.

## Output

A list of mismatches (or "no drift"), each with both locations, the runtime effect, the fix and the owner; the change classified as additive or breaking; and the `Docs impact:` line.

## Good practices

- Treat the contract as the product of the server: clients may rely on anything it returns, so changes are additive by default.
- Derive duplicated lists and enums (allowed values, route names, reasons) from one shared union so drift fails to compile.
- Keep error bodies in one stable shape with machine-readable codes; the message text is for humans and may change.
- Validate inputs at the boundary and make the validation the source of the request type where the tooling allows it.
- Document the status codes each route can return; a client can only handle what it knows about.

## Avoid

- Redefining a shape locally in a client or a route file instead of importing or mirroring it from one place.
- Changing the meaning of an existing field, or reusing a code, without versioning.
- Returning more fields than the contract declares (including internal ids, flags or columns).
- Fixing drift by loosening a type to `any` or optional.
- Flagging an intentional new version of an endpoint as drift.

## Docs impact

Any change to routes, shapes, error codes, rate limits or shared types needs the API reference and conventions pages named in `project-info.sh get docs-map`. Report it per the layer-skill contract (`project-info.sh get "layer-skill-contract#Documentation impact"`).

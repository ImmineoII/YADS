---
name: privacy-review
description: >-
  Use when a change touches personal data (name, address, phone, location, email, IP), a log or analytics event that could carry identifiers, a cookie or storage identifier, an export, deletion or retention, a processor, an anonymity promise, or for "is this GDPR-safe?", a privacy notice or data-subject request. Read-only review with owners. Auth and injection: `security-reviewer`.
argument-hint: "<PR, feature or area>"
---

# Privacy review

A feature that promises anonymity or pseudonymity is checked for re-identification.

**Task / input:** $ARGUMENTS

Before anything else, read the project facts: `.claude/scripts/project-info.sh get privacy` (personal data, pseudonymous data, logging rule, retention and open items) and `get "conventions#Security rules"`.

## Process

1. **Inventory.** Trace each field or model with Graphify’s `query_graph` tool (shell: `graphify query "<field or model>"`; skip it when there is no `graphify-out/graph.json` index) to find every place it is read, written, logged, returned or exported, then cross-check against the source. For the change, list each personal data element: what it is, where it enters, where it is stored, who can read it (role, public, other users) and where it leaves (logs, emails, exports, third parties, analytics, the docs or design tools).
2. **Justify and minimise.** For each element ask: is it needed for a stated purpose, is a coarser or pseudonymous form enough, and is it collected only when needed (optional rather than required)?
3. **Exposure.** Check responses, error messages, logs, the audit trail, seeds and fixtures: nothing personal beyond what the caller needs, and no real data in test or seed files.
4. **Lifecycle.** How long is it kept, how is it deleted or anonymised, what happens to rows that reference it (cascades, restricts) and to backups and hashes that were derived from it.
5. **Rights and consent.** Can the data be accessed, corrected, exported and erased through a defined flow; does the user-facing text and consent copy match what is actually done.
6. **Report** findings ranked by risk with: location, the data and who could see it, why it is a problem, the minimal change, and the owner skill. Open questions (purpose, retention, legal basis) go to the user, not guessed.

## Output

Findings or "no findings", the data inventory for the change, open questions, and what was not reviewed.

## Good practices

- Start from purpose: data with no stated purpose is a liability, not an asset.
- Prefer not collecting, then optional, then coarse (a city instead of an address), then pseudonymous (a keyed hash).
- Keep identifiers that are derived with a secret apart from the data and from backups, and say which secret.
- Treat logs, analytics events and error reports as data stores with the same rules.
- Make deletion a designed path: say what is removed, what is anonymised and what must be kept and why.
- Write privacy copy from what the system does, and update it when the system changes.

## Avoid

- Logging request bodies, full URLs with identifiers or raw addresses.
- Sending personal data to the docs, design or chat tools, or to a new third party without a decision.
- Real people or production exports in seeds, fixtures, screenshots or examples.
- Keeping data "just in case".
- Giving legal conclusions; flag the question and its facts for the owner of the notice.

## Docs impact

None unless a documented behaviour changes (a new retention rule, a new processor): then name the security and operations pages from `project-info.sh get docs-map`. This skill reports and never edits. Report it per the layer-skill contract (`project-info.sh get "layer-skill-contract#Documentation impact"`).

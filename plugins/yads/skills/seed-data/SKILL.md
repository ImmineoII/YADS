---
name: seed-data
description: >-
  Use before editing the seed or fixtures: demo data, test accounts, resetting the dev database, "I can't see X in dev", rows in each state for a new feature, invalid seeded rows, a guard against seeding production, a journey broken by a changed record. Keeping the seed running after a schema change: `db`.
argument-hint: "<seed change>"
---

# Seed data

Date-relative data (recent versus old) stays deterministic. Importing real data is the import tooling's job, not the seed's.

**Task / input:** $ARGUMENTS

First, `.claude/scripts/project-info.sh capability seed`: with `off`, do nothing and reply in one line: `seed-data is off (seed: off). To enable it, set it in .project/facts/capabilities.md and run /yads:project-init.` If the command is unknown (an older facts script), behave as today, say once to run `/yads:project-init`, and do not stop.

Then read the project facts: `.claude/scripts/project-info.sh get seed` (entry point, dataset, guards, what e2e relies on) and `get "layers#Database"` for the schema rules.

## Process

1. **Read the dataset and its test** before changing anything; find which journeys and tests rely on specific records with Graphify’s `query_graph` tool and the e2e folder.
2. **Decide the shape.** Add the smallest rows that give the state a page or test needs (an empty list, an anonymous user, a pending change, a hidden item), reusing the builders and naming style. Run the `coding-standards` skill before the first edit (`args`: `seed-data: <files you will touch>`, once per conversation).
3. **Keep it deterministic.** Fixed ids or fixed ordering, fixed dates, no random values or "now"; the same run twice gives the same database.
4. **Keep dependants stable.** Add records at the end rather than reordering; if a record that e2e or tests rely on must change, update those in the same change.
5. **Check safety.** The wipe path stays guarded (environment check and the explicit override); a new table that is seeded is also cleared in the right order.
6. **Prove it.** Run the dataset test, run the seed twice against a clean development database, and verify the journeys that use it as the `e2e` skill says for the project's `e2e` capability (with `e2e: ci`, the no-stack checks only).

## Output

What changed in the dataset, which tests and journeys were checked, and any dependant records that moved.

## Optional tools (MCP)

Database server (`mcp__postgres__*`): verify the seeded records and counts a journey relies on, read-only on the development database. Which servers exist and their fallbacks: `.claude/scripts/project-info.sh get "integrations#Optional tools"`; a missing server is not a blocker.

## Good practices

- Make the seed a map of every UI state: filled, empty, partial, hidden, pending, error-prone values (long names, accents, special characters).
- Generate relations from stable keys so a column rename shows up as a compile error, not a runtime null.
- Keep example addresses on reserved domains and obvious fake names; never derive from production.
- Keep the seed fast; a slow seed slows every CI run and every developer.
- Write the dataset test to assert invariants (unique keys, counts per state, references valid).

## Avoid

- Random or time-based values that make failures irreproducible.
- Reordering or renaming records that tests, journeys or docs mention by position or name.
- Putting secrets, real emails or real people in the data.
- Running the wipe against a non-development database; never remove the guard.
- Relying on seeded ids in application code.

## Docs impact

A change to what the seed provides (test accounts, dev data) needs the local set-up guide named in `project-info.sh get docs-map`; adding rows alone is `none`. Report it per the layer-skill contract (`project-info.sh get "layer-skill-contract#Documentation impact"`).

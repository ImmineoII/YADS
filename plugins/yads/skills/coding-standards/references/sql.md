# SQL (PostgreSQL)

Hand-written queries (an ORM's raw query, a script) and the migration SQL an ORM generates. Schema design and ORM queries: `prisma.md`.

## Safety

- Values are always parameters: the ORM's tagged template (`` $queryRaw`SELECT … WHERE id = ${id}` ``) or `$1`, `$2` placeholders. Input is never interpolated into the SQL text.
- Identifiers (table, column, sort direction) cannot be parameters: code chooses them from a closed set (`kind === 'a' ? 'table_a' : 'table_b'`, a map from an allowed key), quotes them, and input never reaches them.
- The unsafe raw-query variants are only for such a code-chosen identifier, with every value still a placeholder.

## Style

- Keywords upper case; identifiers exactly as in the database: camelCase columns double-quoted (`"createdAt"`), tables as mapped (`orders`, `daily_totals`).
- Explicit column lists in `SELECT` and `INSERT`; no `SELECT *` in application code.
- Explicit `JOIN … ON`; short aliases for long names; columns qualified when more than one table is in scope.
- Anything longer than one line gets one clause per line, indented under the template.
- `--` comments for the why of a non-obvious clause: a lock, a trick (`RETURNING (xmax = 0) AS inserted` tells an insert from an update), a cast.

## Correctness

- `NULL` equals nothing: use `IS NULL` and `IS DISTINCT FROM`; a unique index allows several `NULL`s unless declared `NULLS NOT DISTINCT`.
- Time: `timestamptz` values are UTC instants; bucket by day with an explicit zone (`("createdAt" AT TIME ZONE 'UTC')::date`); ranges are half-open (`>= from AND < to`).
- `COUNT` and `SUM` return `bigint`: convert at the boundary (`Number(n)`) or cast to `int` in SQL when the range is small.
- `INSERT … ON CONFLICT (…) DO UPDATE` is atomic; a read-modify-write in application code is not.
- When a check and the write after it must see the same data, lock the rows first inside the transaction (`SELECT id FROM … WHERE id IN ($1, $2) FOR UPDATE`).
- `ORDER BY` whenever order matters, ending in a unique column; `LIMIT` on anything a user can make grow.
- Casts are explicit where a parameter's type is ambiguous (`${day}::date`).

## Performance

- Predicates the index can use: no function on the indexed column (`lower(email) = …` needs an expression index), no leading-wildcard `LIKE '%x'` on large tables.
- A new or slow query is checked with `EXPLAIN (ANALYZE, BUFFERS)` on realistic data; every index exists for a query that needs it.
- Aggregate in the database instead of fetching rows to count them; fetch only the columns used.

## Reading a generated migration

- Destructive or locking steps: `DROP TABLE`/`COLUMN`, `ALTER COLUMN … TYPE`, `SET NOT NULL` on a populated table, a rename shown as drop + add, a new unique index over existing duplicates. Each is called out, and split into expand, backfill, contract when rows must survive.
- Creating an index on a large, busy table blocks writes while it builds: say so in the report so the `db` skill plans it.
- A backfill is idempotent, batched on large tables, and states whether it can be reversed.

## Checklist

- [ ] Every value is a parameter; identifiers come from a closed set in code.
- [ ] Explicit columns, ordering and limits; `NULL` and time-zone semantics handled; `bigint` converted.
- [ ] Atomic statements or row locks wherever a check precedes a write.
- [ ] New queries checked against an index; generated migrations read and destructive steps flagged.

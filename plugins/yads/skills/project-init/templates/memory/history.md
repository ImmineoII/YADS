---
name: history
description: Chronological log of everything completed in this project, newest first — one row per piece of work. Append via the `memory` skill (`/yads:memory log`).
metadata:
  type: project
---

# Project history

What has been **done**, newest first. One row per completed piece of work (feature, fix, refactor, tooling/process change) — not per commit. Add rows with `/yads:memory log` (see the `memory` skill); old rows are only shortened or corrected by `/yads:memory compact`.

Columns: **Date** (when it landed) · **Title** · **What was done / why it matters** (1–3 sentences) · **Refs** (commits, PR, branch, `features/done/<id>-<slug>`).

| Date | Title | What was done | Refs |
|---|---|---|---|
| {{date}} | Project set up for the Claude skills | `/yads:project-init` created `.project/` (facts, memory, features){{setup-summary}} | {{commit}} |

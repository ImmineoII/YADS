# .project

Everything the Claude setup and the team keep about this project, tracked in git. The generic workflow lives in `.claude/` and reads its project-specific data from here.

| Area | What | Read or write with |
|---|---|---|
| `memory/` | `current-state.md` (read first each session), `history.md`, `decisions.md`, `lessons.md` (what went wrong here and the rule or check that prevents it), `troubleshooting/<topic>.md` once there is one (known fixes, by symptom), `pending.md`, and `deploy-notes.md` once there is something to deploy (what a deployment needs, checks by hand, questions for the owner; read by `/yads:release`) | the `memory` skill (`/yads:memory log`, `decision`, `pending`, `refresh`); `/yads:learn` for the lessons (`list` shows them, `consolidate` shortens all of it) |
| `features/` | `backlog.md` (index of open features), `backlog-done.md` (finished rows, read only to look one up), `active/<id>-<slug>/` (spec, result, uxui), `done/<id>-<slug>/` (finished) | `/yads:feature`, `/yads:implements` |
| `facts/` | layout, layers and commands, git flow, conventions, integrations, docs map, design, release, tooling, security, privacy, seed, and the page registry | `.claude/scripts/project-info.sh get <file>[.<key>|#<heading words>]`, `list`, `sections <file>`, `requirements`; set up with `/yads:project-init`, shortened with `/yads:learn consolidate facts` |
| `skills/` | skills made or imported for this project, each linked from `.claude/skills/`, and their index `README.md` (use, source, version, licence); there once the first is added | `/yads:project-skills` (`list`, `update`, `remove`) |
| `work/` | working notes of skills that have no feature folder (`debug/`, `release/`, `uxui/` when there is no feature) | the skills that write them |

Not tracked: `worktrees/` (git-ignored) in the main checkout holds the git worktrees of branches in progress, one folder per branch: `spec` (approved specs waiting to be built) and `spec-<name>` for every open design draft (`/yads:feature`, which removes it when the spec is registered), `<id>-<slug>` for every feature of `/yads:implements`, `fix-<slug>` for every fix of `/yads:debug`, `batch-<ids>` when it joins several and `run-<id>` when it builds several groups, `release` for the branch `/yads:release` prepares, `lessons` for lessons settled outside a delivery, and `skill-<name>` for a project skill added outside one. `pr-manager` removes each after its merge. Beside them are the records of who is running: `design.claim` and `implement.claim`, `main-checkout.borrow` while the main checkout is borrowed for a test run (all three written by `.claude/scripts/main-checkout.sh`), `batch-<ids>.md` for a batch in progress, `run-<id>.md` for a run of several groups, and `ahead-F<n>.md` for a feature built before its group.

Rules: no secrets or personal data in any of these files; each fact has one owner file; per-feature follow-ups live in the feature's `result.md`, not in `current-state.md`.

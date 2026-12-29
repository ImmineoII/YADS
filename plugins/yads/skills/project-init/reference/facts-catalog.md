# Facts catalog

What each `.project/facts/` file holds, who reads it, and what `/yads:project-init` must ask or detect to write it. Skills read facts as `key: value` lines (`get <file>.<key>`) and as sections (`get "<file>#<words>"`: every heading containing one of the words), so **the key names and the heading words below are a contract**: keep them exactly; the text under them is free. `project-info.sh requirements` lists what the installed skills actually read and is the final check; when it names something this catalog lacks, the skills changed and this catalog should follow.

Write paths, commands and names as they are in this repository. A fact its capability disables is not written at all: it reads as `disabled (<capability>: <value>)`, and `capabilities.md` is how a skill tells "not used" from "not set up". A tool no capability covers and the project does not use still gets its key or section, with `none` and one line of why.

Contents: capabilities · overview · layers · checks.tsv · checkout.tsv · git-flow · conventions · coding-standards · integrations · docs-map and the page registry · design · tooling · release · security · privacy · seed · project-contract · model-routing

## capabilities.md

- **Read by:** every skill and agent, through `project-info.sh capability <key>`; its table is the `capability_table` of that script.
- **Keys:** `branching`, `docs`, `design`, `ci`, `unit-tests`, `integration-tests`, `e2e`, `e2e-local-runs`, `containers`, `env`, `seed`, `release`, every one written, from `templates/facts/capabilities.md`.
- **Ask:** first of all (`project-init` step 2). **Disables** (when off, these are not required and not written):

| Capability | Not required |
|---|---|
| `docs: none` | `docs-map`, `tooling#Docs impact`, and the two keys of the next row |
| `docs: markdown` | `integrations.docs-registry`, `integrations.docs-root-id` (it requires `integrations.docs-dir`) |
| `design: none` | `design`, `integrations.design-*` |
| `ci: none` | `git-flow.ci-gate-check`, `tooling.ci-gate-check`, `tooling.ci-workflow`, `integrations.ci-docs`, `tooling#GitHub Actions`, `tooling#CI failure`, `tooling#Versions` |
| `e2e: off` | `tooling.e2e-*`, `tooling.test-email-domain`, `tooling#End-to-end stack` |
| `e2e: local` | `tooling.e2e-ci-gate`, `tooling.e2e-full-label`, `tooling.e2e-report-artifacts`, `tooling.e2e-never-local` (it requires `tooling.e2e-local-command`) |
| `containers: off` | `tooling#Containers` |
| `env: example` | `tooling.env-manifest` |
| `seed: off` | `seed` |
| `release: off` | `release`, except `release#API contract check`, which `api-contract` and `contract-reviewer` always read |
| `unit-tests`, `integration-tests` and `e2e` all off | `layers#Tests` |

## overview.md

- **Read by:** almost every orchestrator (`implements`, `feature-design`, `release`, `docs`, `backend`).
- **Keys:** `name`, `purpose` (one or two sentences: what the product is and for whom), `default-branch`, `work-notes-dir: .project/work`, `backlog: .project/features/backlog.md`, `backlog-done: .project/features/backlog-done.md`, `feature-specs-dir: .project/features/active`, `feature-archive-dir: .project/features/done`.
- **Sections:** `## Repository layout` (top-level folders, one line each: what lives there), optionally `## Cross-app rule` (how apps may depend on each other).
- **Ask:** name and purpose (prefill from the README). **Detect:** the layout from `project-info.sh detect`.

## layers.md

- **Read by:** every layer and test skill, `implements`, `test-runner`, `coding-standards`.
- **Keys:** `layer-names` (comma list), `layer-conventions` (the per-layer CLAUDE.md or README files), then per layer `<layer>.path`, `<layer>.stack`, and where they apply `<layer>.routes`, `.schema`, `.migrate`, `.pages`, `.components`, `.test`, `.typecheck`, `.lint`, `.compose`, `.package-manager`.
- **Sections (heading words the skills query):**
  - `## Layers and commands`: one `###` per app or package group with the keys above.
  - `## Rules for running checks`: that CI is the full gate; whether suites share one database (then never two at once); a table `| Layer | Scoped (changed files) | Full |` with the exact commands (scoped = the related-files or test-file form, full = the whole suite); where typecheck and lint run; host or container. Every layer skill loads it, so keep it short: what only some runs need goes in the next two sections.
  - `## Local full run: risk triggers`: when a touched layer runs its whole suite locally instead of leaving it to CI, and the CI test job of each layer. With `ci: none`, or with no triggers chosen, one line: `none: every touched layer runs in full`.
  - `## Borrowing the main checkout` (optional, when containers or generators use the main checkout): what `borrow` does to the services, what it does not cover, and how generated files are moved to the worktree.
  - `## Layer rules` with `### Backend — <app>`, `### Database — <app>`, `### Frontend — <app>`, and `### Tests — shared`, `### Tests — unit`, `### Tests — integration`, `### Tests — e2e`: the rules a skill must follow there (framework idioms, where auth lives, i18n, test placement, coverage floors). Skills match the words `Backend`, `Database`, `Frontend`, `Tests`.
- **Ask:** confirm each detected layer (path, stack, package manager); the test, typecheck and lint commands and whether they run on the host or in a container; whether tests share a database; coverage floors. **Detect:** manifests (`package.json`, `pyproject.toml`, `go.mod`, ...), their `scripts`, schema files, compose files.

## checks.tsv

- **Read by:** the setup's edit hook (`lint-and-typecheck.sh`) after every `Edit`/`Write` of a `.ts`/`.tsx` file, and the commit check (`check-commit.sh`) before every commit that holds one, when it is on.
- **Format:** header comment, then one tab-separated row per check, the last two columns optional. Fast checks only (lint of the file, a typecheck); never tests.
  - `path-prefix`, `working-directory`.
  - `command`: `{file}` = one path relative to the working directory, `{files}` = all the files of the commit in one run; with neither, the whole project is checked. Write a plain `npx tsc --noEmit`, so that errors of the commit's files are told from the others.
  - `when`: `edit`, `commit` or `both`. Missing or `-`: `edit` for a row with `{file}`, `commit` for any other.
  - `fresh`: `<generated folder>:<source file or folder>:<command that generates it>`, relative to the working directory, several separated by `;`. Type errors do not refuse a commit while a generated folder is missing or older than its source. A row with `fresh` must write its `when` (or `-`), since an empty column would shift it.
- **Ask:** which checks to run, per layer: offer the layer's lint (`npx eslint {files}`) and its typecheck (`npx tsc --noEmit`), both at the `commit` and with no `edit` row, and `fresh` for a layer with generated code (a database client, a copied folder). Ask in the same question for the commit check (`SKILL.md`, step 4), because a `commit` lint row runs only with it. When the user refuses it, or it cannot be installed, offer the lint at the edit instead (`npx eslint {file}`, `edit`): Claude then gets the errors after each edit, some of them about a change it has not finished. An empty table (header only) disables both.

## checkout.tsv (optional)

- **Read by:** `.claude/scripts/main-checkout.sh`, which `/yads:implements` uses to run the checks of a worktree in the main checkout. Without the file, no service is recreated.
- **Needed when** containers mount the main checkout in a way a branch switch breaks: single-file mounts keep the old file, and a folder copied at start (shared code) stays old.
- **Format:** tab-separated, three columns: `run` + `running`, `sync` or `recreate` + the command, with `{service}`; `health` + a service + the command that succeeds when it answers; `path` + a file, or a folder ending in `/` + the services it concerns.
- **Detect:** the single-file entries under `volumes:` of the dev compose files. **Ask:** the commands, when there is one.

## git-flow.md

- **Read by:** every skill that commits, `pr-manager`, `implements`, `release`, `debug`, `feature-design`.
- **Keys:** `protected-branch`, `integration-branch` (the same branch with `branching: trunk`, different with `two-branch`), `ci-gate-check` (the exact name of the required check, only with `ci: github-actions`), `merge-method` (`rebase`, `squash` or `merge`), `branch-feature` (`feat/<id>-<slug>`), `branch-fix`, `branch-chore`, `branch-spec` (where `/yads:feature-design` commits approved specs; its drafts are on local branches named `<branch-spec>-draft-<name>`), `branch-batch` (optional: the temporary branch that joins the features of one `/yads:implements` run, `<ids>` = their ids joined by `-`; `feat/batch-<ids>` when missing), `branch-run` (optional: the local branch that gathers the groups of one `/yads:implements` run before its single PR, `<id>` = the lowest feature id; `feat/run-<id>` when missing), `commit-format`.
- **Sections:** `## Policy` (what skills may push and merge, the spec branch, spec and memory riding on the work's own PR, the urgent-fix path), `## Permissions the local settings need` (the `allow` and `deny` entries for `.claude/settings.local.json`: pushes to the working branches, the test commands, denying pushes to the protected branch, which on a trunk project is the trunk, and reads of `.env` files).
- **Ask:** the branch names for the `branching` chosen, merge method, branch patterns (offer the defaults above), the gate check name with `ci: github-actions` (detect it from the workflow's aggregate job if there is one).

## conventions.md

- **Read by:** `security-reviewer`, `privacy-review`, every skill that writes notes.
- **Keys:** `docs-rule`, `testing` (where tests live), `commits`, `design` (where design lives), `work-notes` (`.project/work/<skill-name>/YYYY-MM-DD-<slug>.md`).
- **Sections:** `## Security rules` (the always-rules: secrets, input validation, auth checks, logging), `## Skill working notes`.

## coding-standards.md (project notes for the `coding-standards` skill)

- **Sections:** `## Guides per skill` (a table `| Skill | Always | Also, when the change touches |` naming the guides in the `coding-standards` skill's `references/` folder each skill loads), `## Language notes` with one `###` per language the project uses (`TypeScript`, `React`, `HTML`, `CSS`, `Prisma`, `SQL`, `Bash`, `YAML`, `Dockerfile`, `JavaScript`, or others): where this repository differs from or adds to the guide, `## Patterns in use` (the design patterns already in the code, with the file of one instance).
- **Ask:** which languages the project uses (detect from file extensions); patterns can start empty.

## integrations.md

- **Read by:** `docs`, `uxui`, `design-system`, `frontend`, and every skill's *Optional tools* step.
- **Keys:** `docs-tool` (e.g. `Notion (claude.ai connector)`, `Claude Docs`, `repository Markdown under docs/`, or `none`), `docs-registry` (path of the page registry, when the tool has page ids), `docs-map: .project/facts/docs-map.md`, `docs-root-id` (when the tool has one), `design-tool` (`Claude artifacts`, or `none`), `design-system-url`, `design-system-start`, `design-pages-url`, `design-pages-path`, `code-index` (`graphify` or `none`), `ci-docs` (where the CI jobs are documented, e.g. `.github/README.md`), `docs-dir` (the folder of the pages, only with `docs: markdown`).
- **Sections:** `## Code index (Graphify)` when used (setup, upkeep), `## Optional tools (MCP)`: the table `| Need | Use if available | Fallback |` from `tools.md` limited to what the user chose, with the rules line (read-only by default, development database only, no secrets copied), `## MCP servers` (what is in `.mcp.json`, what each developer adds at user scope, how to check).
- **Ask:** the docs tool, the design tool, the code index, each MCP server (see `tools.md`).

## docs-map.md and the page registry

- **Read by:** `docs` (and every skill's *Docs impact* line).
- **docs-map sections:** `## Areas` (the documentation areas, with their page ids when the tool has them), `## Which page a change touches` (one bullet per kind of change: API, data model, UI pattern, configuration, workflow, feature → the page), `## Topics with no page` (pages that were dropped, and where each topic is now) and `## Rules for every page` (format, length), both optional, `## Docs-tool rules` (tool-specific do and don't, and "unreachable → `pending.md`").
- **Registry** (the file named by `integrations.docs-registry`, e.g. `confluence-pages.md`): every page with its id, grouped by area, so the `docs` skill never searches the tool.
- **Ask:** with `docs: hosted`, the root page or link and whether to create the areas now (only with the tool's connector loaded, after the user agrees); with `docs: markdown`, the folder (`integrations.docs-dir`), no registry; with `docs: none`, nothing.

## design.md

- **Read by:** `uxui`, `design-system`, `frontend`, `implements`.
- **Keys:** `design-system-url`, `design-pages-url`, `design-token-source` (the code file of the tokens), `design-page-path` (board path pattern), `design-canvas-index`, `design-copy-source` (the main translation or copy file).
- **Sections:** `## Artifacts are mandatory`, `## Design system context` (component list, page naming, token source), `## Publish pages` (how a board is published), and optional lessons. Skills match `Artifacts`, `Design system`, `Publishing` / `Publish pages`.
- **Ask:** with `design: artifacts`, the two URLs (or create them later with `uxui`) and the token source. With `design: none`, nothing: `uxui` then writes the spec only.

## tooling.md

- **Read by:** `github-actions`, `docker`, `env-config`, `e2e`, `dependency-update`, `ci-fix`, `release`, `pr-manager`, `test-runner`.
- **Keys:** `ci-gate-check`, `env-manifest`, `version-script`, `ci-workflow`, and for e2e `e2e-dir`, `e2e-readme`, `e2e-compose`, `e2e-support`, `e2e-checks` (what can run with no stack: typecheck, name checks, `playwright test --list`), `e2e-never-local` (the commands skills must never run, or `none`), `e2e-ci-gate` (which pull request runs which set), `e2e-full-label`, `e2e-hand-stack` (how a person runs one test by hand), `e2e-report-artifacts`, `test-email-domain` (e.g. `@example.test`), `e2e-local-command` (the command that runs journeys, only with `e2e: local`). Optional, only in the repository that maintains this setup and exports it as a plugin: `plugin-export-repo` (the plugin repository's URL), `plugin-export-owner` (the marketplace owner's name) and `plugin-export-deny` (comma-separated words the export must never carry).
- **Sections:** `## Shared tool rules`; under `## Tools`, `### GitHub Actions`, `### Containers`, `### Environment and bring-up`, `### Versions`, `### End-to-end stack`, `### Dependencies`, each with `Files`, `Check` (the command that proves a change), `Rules`, `Docs impact`; `## Docs impact (all tools)`; `## CI failure classification` (a table `| Symptom (job) | Class | Route |` built from the CI job names, with `infrastructure` and `flaky` as two classes, and below it `### Known causes`, a table `| Signature in the log | Cause | Confirm with | Do | Last seen |` that `ci-fix` fills: written with its header only, or with the causes the user names).
- **Ask:** for the capabilities that are on: the CI workflow, the compose files, the manifest and bring-up script or the example file, versioning, the e2e folder and commands; and the dependency-update bot. A section whose capability is off is not written; the rest of `tooling.md` stays.

## release.md

- **Read by:** `release`, `api-contract`, `contract-reviewer`.
- **Keys:** `version-file`, `version-tags`, `version-script`, `env-check`, `ci-variables-doc`, `images`, `audit-note`.
- **Sections:** `## Release checklist sources`, `## Smoke checklist sources`, `## Rollback`, `## Review areas for a large release diff`, `## API contract check`.
- **Ask:** how a release happens (promotion branch, tags, images, manual deploy), how to roll back. With `release: off`, only `## API contract check`, which stays required.

## security.md

- **Read by:** `security-reviewer`.
- **Keys:** `data-handled`, `auth-middleware`, `types-package`.
- **Sections:** `## Where auth-sensitive code lives`, `## Stack-specific checks`.
- **Ask:** the auth mechanism and where it lives (detect candidates by searching for auth, session, jwt).

## privacy.md

- **Read by:** `privacy-review`.
- **Keys:** `personal-data`, `pseudonymous-data`, `anonymity-option`, `logging-rule`, `retention-open`, `third-parties`.
- **Sections:** `## Where personal data lives`, `## Open items to keep in mind`.
- **Ask:** what personal data the product handles, which third parties receive any, the retention rules. Unknown answers are written as open items, never guessed.

## seed.md

- **Read by:** `seed-data`, `e2e`.
- **Keys:** `seed-entry`, `seed-dataset`, `seed-test`, `seed-password` (where the shared test password is defined, never the value), `seed-guard` (what stops a production seed), `e2e-dependence`, `run`.
- **Sections:** `## Rules`.
- **Ask:** with `seed: on`, how it runs. With `seed: off`, nothing.

## project-contract.md (optional)

- **Read by:** every skill that reads a section of the layer-skill contract: `project-info.sh` prints the section of the same heading right after the contract's, marked as the project's.
- **Format:** `## <heading exactly as in the contract>` (list them with `project-info.sh sections layer-skill-contract`), then only the rules that this project adds or changes, never a copy of the contract. Where the two differ, the project's rule wins. A heading the contract does not have is never read, and `requirements` warns about it.
- **Ask:** nothing at set-up; write it only when the user states a rule that differs from the contract.

## model-routing.md

Generic: copy `templates/facts/model-routing.md`; offer `default` in the Claude agent table when the user prefers the session's model.
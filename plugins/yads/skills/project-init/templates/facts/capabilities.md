# Capabilities

Read by skills through `.claude/scripts/project-info.sh capability <key>`. One `key: value` line per capability; text after the value is a free note (`ci: none (no runners)`). The first choice below is the default. Change a value by hand or with `/yads:project-init`, then re-run `/yads:project-init`: it asks for the facts the change now needs.

Choices:

- `branching`: `two-branch` (protected + integration branch), `trunk` (one branch)
- `docs`: `hosted` (a docs tool with a connector), `markdown` (pages in the repository), `none`
- `design`: `artifacts` (Claude artifacts), `none` (`uxui` writes a spec only)
- `ci`: `github-actions`, `none` (PRs merge after local checks)
- `unit-tests`: `on`, `off`
- `integration-tests`: `on`, `off`
- `e2e`: `ci` (recommended), `local` (for a project that cannot run it in CI), `off`
- `e2e-local-runs`: `build` (journeys run while building), `merge` (also on the final head); read only with `e2e: local`
- `containers`: `on`, `off`
- `env`: `manifest` (manifest and bring-up script), `example` (a plain example file)
- `seed`: `on`, `off`
- `release`: `on`, `off`

branching: {{branching}}
docs: {{docs}}
design: {{design}}
ci: {{ci}}
unit-tests: {{unit-tests}}
integration-tests: {{integration-tests}}
e2e: {{e2e}}
e2e-local-runs: {{e2e-local-runs}}
containers: {{containers}}
env: {{env}}
seed: {{seed}}
release: {{release}}

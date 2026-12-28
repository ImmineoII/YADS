---
name: github-actions
description: >-
  Use before editing a workflow, composite action or Dependabot config: a new, slow, flaky or missing CI job, triggers, schedules, runners, version bumps, release tags, image publishing, required checks, action pinning. Diagnosing a red run: `ci-fix`; containers: `docker`; variables: `env-config`.
argument-hint: "<CI change>"
---

# GitHub Actions

A new gating check is also added to the aggregate gate job.

**Task / input:** $ARGUMENTS

First, `.claude/scripts/project-info.sh capability ci`: with `none`, do nothing and reply in one line: `github-actions is off (ci: none). To enable it, set it in .project/facts/capabilities.md and run /yads:project-init.` If the command is unknown (an older facts script), behave as today, say once to run `/yads:project-init`, and do not stop.

Then read the project facts: `.claude/scripts/project-info.sh get "tooling#GitHub Actions,Versions,Shared tool rules,Docs impact"` (the *GitHub Actions* and *Versions* sections and the shared tool rules), `get git-flow` and `get "layers#Layers and commands,Rules for running"` (running checks), and the layer-skill contract (`get "layer-skill-contract#Capabilities,Branch and commits,Finding and changing,Running tests,Documentation impact,Logging"`; in a worktree also `#Worktrees`). These files run unattended on shared infrastructure and with credentials, so the cost of a wrong edit is larger than in app code: change the least that does the job and prove it with the tool's own check before pushing.

## Scope

Workflows and composite actions, the dependency-update config, the runner image, and the version bump script, tag workflow and bump check, as listed in the *GitHub Actions* and *Versions* sections of `project-info.sh get tooling`. The CI README it names (`get integrations.ci-docs`) describes jobs, stages, runners and versions: update it when a job changes.

## Process

1. State the change and the files it touches; if it also needs app code or schema, or another tool, split that out to the owning skill.
2. Find the code with Graphify’s `query_graph` tool where files are indexed, otherwise read the file and the README section that describes it.
3. Make the minimal edit; match the surrounding style and the `coding-standards` guides (run the skill first, `args`: `github-actions: <files you will touch>`, once per conversation).
4. Run the check named in the *GitHub Actions* section and read its output rather than only its exit code.
5. Commit (`ci(...), chore(...)`), one logical change per commit, on the branch you were given (never the protected branch).

## Good practices

- Make a workflow fail fast and cheap: path filters or a change-detection job, concurrency groups that cancel superseded runs, cached dependencies keyed on the lockfile.
- Give each job the least `permissions` it needs and only the secrets it uses; set them at job level.
- Pin third-party actions to a full commit hash and let the dependency bot update them.
- Build once and pass artifacts or images between jobs rather than rebuilding.
- Keep logic in scripts you can run locally and call them from the workflow; a workflow that is mostly YAML logic cannot be tested.
- One required status check that aggregates the others keeps branch rules stable when jobs change.
- Treat all event data (titles, branch names, bodies) as untrusted input; never interpolate it into a shell line.

## Avoid

- `pull_request_target` with a checkout of the PR head, or secrets in logs and artifacts.
- Long-lived tokens where the job token or short-lived credentials work.
- Matrix and job explosions for little signal.
- Unbounded retries and sleeps that hide flakiness.

## Rules

- Keep action pins, per-job `permissions`, `persist-credentials: false` and the no-`pull_request_target` rule; a change that loosens one is a finding, not a style choice.
- Versions are bumped only with the project's bump script (never by hand, never move a tag), when the *Versions* section says: usually once per release.
- A job that must gate merges goes in the gate check's `needs`; a job that legitimately skips must not block it.
- Never put a secret in a workflow file or a log line; use the repository secrets and variables.
- Never weaken a pin, permission, secret rule, coverage floor or audit level to get green; that is `ci-fix`'s rule too.

## Done when

- [ ] The tool's check passed, or its absence is stated with the reason
- [ ] The gate check's `needs` and the CI README match the jobs
- [ ] No pin, permission or secrets rule was loosened
- [ ] The `coding-standards` checklists pass for the files changed

## Docs impact

Per the *Docs impact* line of the *GitHub Actions* section and the *Docs impact (all tools)* section of `get tooling`, and `get docs-map`. Report per the layer-skill contract (`Docs impact:`, or `none`).

---
name: dependency-update
description: >-
  Use when a dependency changes or is questioned: an upgrade or bump, an advisory or audit finding, a Dependabot PR, a deprecated package, a forced transitive version, a runtime or base-image pin, a lockfile conflict, "can we add this library?", a build broken by an update. The update workflow config is `github-actions`.
argument-hint: "<package, advisory or update batch>"
---

# Dependency update

A new library is weighed first (size, licence, maintenance, overlap with what is installed); an advisory is triaged for reachability before the smallest safe fix.

**Task / input:** $ARGUMENTS

Before anything else, read the project facts: `.claude/scripts/project-info.sh get "tooling#Dependencies,Shared tool rules"` (files, checks, audit policy), `get git-flow` (branches) and `get "layers#Layers and commands"` (commands per workspace), and the project's lessons (`"${YADS_PLUGIN_ROOT:-.claude}/scripts/lessons.sh" for dependency-update`; layer-skill contract, *Finding and changing code*) and, when `.project/skills/README.md` exists, the project skills whose *Use it for* covers this work (same section). Before switching branches or editing, check that the main checkout is not borrowed (layer-skill contract, *Worktrees and the main checkout*).

## Process

1. **Scope.** Name the package, the workspaces that use it and why it changes (advisory, feature need, routine update). Use Graphify’s `query_graph` tool on its imports to see what depends on it.
2. **Read before bumping.** Read the changelog or release notes between the old and new version for breaking changes, removed APIs, engine requirements and peer-dependency changes. Classify the update as patch, minor or major; passing tests do not replace the notes.
3. **Change in the smallest unit.** One package (or one Dependabot group) per change, using the project's package manager and lockfile tooling from the facts; never hand-edit a lockfile, or delete it to "fix" a conflict. Call sites rewritten for a new API follow the `coding-standards` guides of their files (run the skill first, `args`: `dependency-update: <files you will touch>`, once per conversation).
4. **Prove it.** Run typecheck, lint and the tests of every workspace that uses it, then build the affected image when the package affects the build. Read the output, not just the exit code.
5. **Audit.** Re-run the audit for the touched workspace and report the findings before and after; say what remains and why (no fix available, dev-only, not reachable).
6. **Deliver** on a branch of the chore kind (name pattern in `git-flow.md`) with a conventional commit that names the package, versions and the reason; the PR is handled by `pr-manager`.

## Triage of an audit finding

Classify by reachability (production dependency or dev-only, is the vulnerable code path used), severity and fix availability. Fix by upgrading, then by a documented override, then by replacing; record an accepted risk with the reason and a date to revisit. Do not flip the blocking-audit switch while known findings remain.

## Good practices

- Prefer small, frequent updates over large rare ones; the diff is easier to read and the blame is clearer.
- Update a package and its peers together (framework and its plugins), and pin exact versions where the project does.
- Check the runtime and engine versions a new release requires before merging.
- For a major, read the migration guide and search the code for each removed API with Graphify’s `query_graph` tool.
- Keep a transitive override minimal and commented with the advisory it addresses, and remove it when the parent catches up.
- Look at what the update adds: new install scripts, new network access, a changed maintainer.

## Avoid

- Adding a dependency for something a few lines of code or the platform already does.

## Docs impact

Audit policy or update process changes need the CI/CD guide and the infrastructure page named in `project-info.sh get docs-map`; a routine update has `Docs impact: none`. Report it per the layer-skill contract (`project-info.sh get "layer-skill-contract#Documentation impact"`).

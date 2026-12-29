---
name: env-config
description: >-
  Use before adding, renaming or removing an environment variable, and for "what do I put in my env file?", a stack failing on a missing variable, a secret to rotate, keys for an integration, a stale generated example. Maintains the env manifest, bring-up script and example. Compose services: `docker`.
argument-hint: "<env or bring-up change>"
---

# Environment configuration

A renamed or removed variable is followed into every file that mentions it (compose, example file, docs, CI).

**Task / input:** $ARGUMENTS

Before anything else, read the project facts: `.claude/scripts/project-info.sh get "tooling#Environment,Shared tool rules,Docs impact"` (the *Environment and bring-up* section and the shared tool rules), `get git-flow` and `get "layers#Layers and commands,Rules for running"` (running checks), and the layer-skill contract (`get "layer-skill-contract#Capabilities,Branch and commits,Finding and changing,Running tests,Documentation impact,Logging"`; in a worktree also `#Worktrees`). These files run unattended on shared infrastructure and with credentials, so change the least that does the job and prove it with the tool's own check before pushing.

## Scope

The manifest, the bring-up script and the generated files as listed in the *Environment and bring-up* section. The manifest is the single source: the example file, the README variables table and any start-up validation are generated from it.

With `env: example` (`.claude/scripts/project-info.sh capability env`) there is no manifest and no bring-up script: this skill keeps only the example file, edited by hand with every variable the code reads and no real value, and every step below about the manifest or generated files does not apply. If the command is unknown (an older script), go on as usual and say once to run `/yads:project-init`.

## Process

1. State the change and the files it touches; if it also needs app code or schema, or another tool, split that out to the owning skill.
2. Read the file and the README section that describes it (Graphify’s `query_graph` tool finds the code where files are indexed).
3. Make the minimal edit; match the surrounding style and the `coding-standards` guides (run the skill first, `args`: `env-config: <files you will touch>`, once per conversation).
4. Run the check named in the *Environment and bring-up* section and read its output rather than only its exit code.
5. Commit (`chore(env), feat(scripts), fix(scripts)`), one logical change per commit, on the branch you were given (never the protected branch).

## Good practices

- Give every variable a name that says what it is, a type or allowed values, a default or "required", and a one-line description.
- Validate at startup and fail with a message that names the variable; a late failure in a request path is harder to find.
- Prefer a safe default for development and no default for anything dangerous in production.
- Treat renames as migrations: support the old name for one release or fail loudly with the new name.

## Avoid

- Different names for the same setting in different services.
- Booleans as free-form strings without a defined set.

## Rules

- Edit the manifest first, then regenerate with the generator command; never hand-edit a generated file.
- Never read (also not to debug), print or log values from real `.env*` files, and never commit a secret; the example file holds placeholders only.
- A variable that the apps read must also be wired in the compose files (`docker`) and documented in the variables table.
- Never weaken a pin, permission, secret rule, coverage floor or audit level to get green; that is `ci-fix`'s rule too.

## Done when

- [ ] The tool's check passed, or its absence is stated with the reason
- [ ] Generated files are regenerated and the check command passes
- [ ] The shell tests pass
- [ ] The `coding-standards` checklists pass for the files changed

## Docs impact

Per the *Docs impact* line of the *Environment and bring-up* section and the *Docs impact (all tools)* section of `get tooling`, and `get docs-map`. Report per the layer-skill contract (`Docs impact:`, or `none`).

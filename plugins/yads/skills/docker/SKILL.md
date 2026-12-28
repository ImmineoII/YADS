---
name: docker
description: >-
  Use before editing a Dockerfile, compose or ignore file, and for images and containers: a service that won't start, restarts, is unhealthy or can't reach another, a large or slow image, ports, volumes, a new service, a base image bump, a build failing in CI. Workflows: `github-actions`; variables: `env-config`.
argument-hint: "<container change>"
---

# Docker and compose

**Task / input:** $ARGUMENTS

First, `.claude/scripts/project-info.sh capability containers`: with `off`, do nothing and reply in one line: `docker is off (containers: off). To enable it, set it in .project/facts/capabilities.md and run /yads:project-init.` If the command is unknown (an older facts script), behave as today, say once to run `/yads:project-init`, and do not stop.

Then read the project facts: `.claude/scripts/project-info.sh get "tooling#Containers,Shared tool rules,Docs impact"` (the *Containers* section and the shared tool rules), `get git-flow` and `get "layers#Layers and commands,Rules for running"` (running checks), and the layer-skill contract (`get "layer-skill-contract#Capabilities,Branch and commits,Finding and changing,Running tests,Documentation impact,Logging"`; in a worktree also `#Worktrees`). These files run unattended on shared infrastructure and with credentials, so the cost of a wrong edit is larger than in app code: change the least that does the job and prove it with the tool's own check before pushing.

## Scope

Dockerfiles and compose files as listed in the *Containers* section. Environment variables a service needs are declared in the manifest by `env-config` first; a variable added only to a compose file is a bug.

## Process

1. State the change and the files it touches; if it also needs app code or schema, or another tool, split that out to the owning skill.
2. Find the code with Graphify’s `query_graph` tool where files are indexed, otherwise read the file and the README section that describes it.
3. Make the minimal edit; match the surrounding style and the `coding-standards` guides (run the skill first, `args`: `docker: <files you will touch>`, once per conversation).
4. Run the check named in the *Containers* section and read its output rather than only its exit code.
5. Commit (`build(...), chore(...)`), one logical change per commit, on the branch you were given (never the protected branch).

## Good practices

- Order Dockerfile layers from least to most frequently changing so the cache holds; copy manifests and install before copying source.
- Multi-stage builds: compile in one stage, ship only the runtime in the last; run as a non-root user.
- Pin base images by version (and by digest where reproducibility matters) and keep them small.
- One process per container, configuration through environment, logs to stdout, a healthcheck that checks readiness.
- Keep the build context small with an ignore file; never copy secrets or `.git` into an image.
- In compose, declare dependencies with health conditions and keep dev overrides separate from production.
- Name every volume, those an image declares by itself included (`docker image inspect -f '{{json .Config.Volumes}}' <image>`); one whose content can be made again is named `disposable-<project>_<what>`. The exception is a volume that each replica of a service must have for itself: a name would make them share it.

## Avoid

- `latest` tags, build tools and caches left in the final image.
- Secrets in build args, layers or compose literals.
- Publishing ports or binding to all interfaces that only need local access.
- Different images for CI and for what is deployed.

## Rules

- Run `docker compose ... config` on every compose file you touch and build the touched image.
- Test-only credentials stay bound to 127.0.0.1; never bake a secret into an image or a compose literal.
- Keep image names and build contexts consistent with what CI builds and the e2e stack loads.
- Never weaken a pin, permission, secret rule, coverage floor or audit level to get green; that is `ci-fix`'s rule too.

## Done when

- [ ] The tool's check passed, or its absence is stated with the reason
- [ ] Every touched compose file passes `config`; the touched image builds
- [ ] No secret or new variable was added outside the manifest
- [ ] The `coding-standards` checklists pass for the files changed

## Docs impact

Per the *Docs impact* line of the *Containers* section and the *Docs impact (all tools)* section of `get tooling`, and `get docs-map`. Report per the layer-skill contract (`Docs impact:`, or `none`).

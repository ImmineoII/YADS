# Dockerfile

Image definitions (`Dockerfile`, `Dockerfile.dev`) and `.dockerignore`. Compose files: `yaml.md`; scripts copied into images: `bash.md`.

## Build structure

- Multi-stage: a build stage with the toolchain, a final stage with only the runtime and the built output. Stages are named (`AS builder`).
- Base images pinned to a version tag (`node:26-alpine`, better a full `node:26.x.y-alpine`) and, where reproducibility matters, a digest; the same runtime major as CI and the dev images.
- Layers ordered from least to most often changed: package manifests and the lockfile, the install, then the source, then the build. Editing source must not invalidate the install layer.
- Installs are reproducible: a frozen lockfile (`pnpm install --frozen-lockfile`, `npm ci`) and the package manager pinned to the version that wrote the lockfile.
- `WORKDIR` with absolute paths; `COPY` named paths rather than `.` when the context is large; `COPY --from=<stage or build context>` for outputs and extra contexts.
- Related commands chained in one `RUN` with `&&`, caches removed in the same layer (`apk add --no-cache`, `rm -rf /var/lib/apt/lists/*`); a BuildKit cache mount (`--mount=type=cache`) for package caches where the builder supports it.
- `CMD` and `ENTRYPOINT` in exec form (`["node", "dist/server.js"]`) so signals reach the process; an entrypoint script ends with `exec "$@"`.

## Security

- The final stage runs as a non-root user (`USER node` on Node images) that owns only what it must write.
- No secret in `ARG`, `ENV`, a copied file or any layer; build-time secrets through `--mount=type=secret`, runtime secrets through the environment.
- `.dockerignore` excludes `.git`, `node_modules`, env files, test output and local caches; it is also what keeps the build context small.
- Only what runs ships: no compiler, dev dependency or package-manager cache in the final image.

## Runtime

- Configuration from environment variables read at start-up; logs to stdout and stderr.
- A healthcheck (in the image or in compose) that tests readiness, not only that the process exists.
- `EXPOSE` documents the port; publishing it is compose's job.
- Native modules and ORM engines are built or generated for the final image's libc (Alpine is musl): generate them in a stage on the same base.

## Comments

- `#` above an instruction whose reason is not obvious: a file copied from another build context, a package installed for one tool, an order that matters for the cache.

## Checklist

- [ ] Multi-stage, pinned base, cache-friendly layer order, frozen-lockfile install.
- [ ] Non-root final stage (or the gap reported), no secret in any layer, `.dockerignore` up to date.
- [ ] Exec-form command; the final image holds runtime files only; the image builds and starts.

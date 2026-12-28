# YAML: workflows, compose and config

YAML itself, then GitHub Actions workflows and composite actions, then Compose files. The shell inside `run:` blocks follows `bash.md`.

## YAML itself

- Two-space indentation, no tabs; lists indented consistently within the file.
- Quote scalars YAML would reinterpret: `"on"`, `"yes"`, `"no"`, `"off"`, versions (`"3.10"` would become 3.1, `"20.10"` 20.1), times (`"12:30"`), port mappings (`"127.0.0.1:5433:5432"`: `xx:yy` can be read as a base-60 number), and values starting with `*`, `&`, `!`, `%`, `@`, `{` or `[`, or containing `: ` or ` #`.
- Block scalars: `|` keeps line breaks (scripts), `>` folds them (long prose), `|-` drops the final newline.
- Reuse through the tool's own mechanism (reusable workflows and composite actions; compose `x-` fields with anchors, or `extends`) rather than copy-paste; when two files must stay in step, a comment or a check says so.
- `#` comments say why a value is what it is (a timeout, a pin, a permission, a skipped job), on the line above or at the end of the line. A file opens with a header comment: what it runs, when, and how to run it locally.

## GitHub Actions

- Triggers explicit and narrow (`pull_request` with `branches`; path filters or a change-detection job when cheap); `workflow_dispatch` inputs typed, with a `description` and a `default`.
- `permissions` at the top set to the minimum (`contents: read`) and widened per job only where needed.
- A `concurrency` group per ref with `cancel-in-progress: true` for CI; `timeout-minutes` on every job.
- Third-party actions pinned to a full commit SHA with the version in a trailing comment (`uses: actions/checkout@<40-char sha> # v4.2.2`); `persist-credentials: false` on every checkout, unless a later step of that job needs the remote (fetch, push, `ls-remote`); then a comment on the checkout says why the credentials stay.
- Untrusted contexts (`github.event.pull_request.title`, `github.head_ref`, issue and comment bodies, dispatch inputs) never appear inside a `run:` script: map them to `env:` and use `"$VAR"`.
- `${{ … }}` expressions only in value positions (`if:`, `with:`, `env:`, `runs-on:`); `fromJSON` for structured job outputs; `always()` or `!cancelled()` only on purpose, with a comment.
- Job and step `name`s are written for the checks list (follow the project's naming scheme); steps whose outputs are used have an `id`.
- Data between jobs through `outputs:`, files through artifacts; build once and reuse the result.
- Logic lives in scripts the workflow calls, so it can be run and tested locally; the workflow orchestrates.

## Compose

- Services named after their role (`db`, `review-api`, `mailpit`); images pinned by version (and digest where reproducibility matters), never `latest`.
- Ports bound to `127.0.0.1` unless the service must be reachable from outside; services reach each other by service name on the compose network.
- A `healthcheck` on every service others depend on, and `depends_on` with `condition: service_healthy`.
- Configuration through `environment`: `${VAR:?message}` for required values, `${VAR:-default}` for optional ones. No secret literals; throw-away test credentials are marked as test-only.
- Named volumes for data that must survive restarts, `tmpfs` for disposable databases.
- One base file plus per-environment overrides (`-f base.yml -f dev.yml`), or separate files when names must differ; a variable used in compose exists in the env manifest first.

## Checklist

- [ ] Ambiguous scalars quoted, indentation consistent, header comment present.
- [ ] Workflows: minimal `permissions`, SHA-pinned actions with version comments, `persist-credentials: false` (or a comment saying why the credentials stay), timeouts, untrusted data only through `env:`.
- [ ] Compose: pinned images, loopback ports, health-gated dependencies, required variables that fail loudly.
- [ ] The tool's own check passes (the workflow linter, `docker compose … config`).

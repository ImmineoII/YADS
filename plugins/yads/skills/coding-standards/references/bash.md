# Bash

Scripts (`.sh`), the libraries they source, and shell inside workflow `run:` blocks, Dockerfile `RUN` lines and compose `command:` entries.

## Shape of a script

- `#!/usr/bin/env bash`, then a header comment: what the script does, usage lines, exit codes, and the environment variables it reads (test-only overrides marked as such).
- Strict mode on the first code line: `set -euo pipefail`, or the file's established variant (`set -uo pipefail` in a script that checks every status itself).
- Paths relative to the script, never to the caller's directory: `HERE=$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)`.
- Arguments parsed in a `case` loop; `-h|--help` prints the header; an unknown argument prints usage to stderr and exits non-zero.
- Small functions with a one-line comment above each; `local` for every variable inside a function; the main flow at the bottom, after the libraries are sourced.
- Libraries are sourced (`. "$HERE/lib/common.sh"`), never executed; they define functions and constants only, and say so in their first line.
- Exit codes are named constants documented in the header; one `die <code> <message>` helper prints to stderr and exits.

## Safety

- Quote every expansion: `"$var"`, `"${array[@]}"`, `"$(cmd)"`. Leave one unquoted only where word splitting is the point, with a comment.
- Never `eval`, never a command line assembled from input. Data travels as arguments or through the environment (`V="$value" awk 'BEGIN { v = ENVIRON["V"] }'`); argument lists are arrays (`args+=(--flag "$value")`, then `cmd "${args[@]}"`).
- `--` before user-supplied paths and patterns (`grep -- "$pattern" "$file"`, `rm -- "$path"`).
- Temporary files and directories from `mktemp`, removed by `trap … EXIT`; files are written atomically (temp file, then `mv`); files holding secrets are created under `umask 077` with mode 600.
- Secrets are never printed (mask all but the last four characters) and never traced (`set -x` stays off in scripts that handle them).
- Check a required tool before relying on it: `command -v docker >/dev/null 2>&1 || die "$EX_DEPS" "docker is required"`.

## Idiom

- `[[ … ]]` for tests and `(( … ))` for arithmetic in bash; `$(…)`, never backticks.
- `printf '%s\n' "$x"` for data, `echo` only for fixed text; `read -r`; `while IFS= read -r line; do …; done < "$file"` for lines.
- Parameter expansion (`${var#prefix}`, `${var%suffix}`, `${var:-default}`) for small string work instead of spawning `sed` or `cut`, while it stays readable.
- Long pipelines one stage per line; `pipefail` makes a failing stage fail the whole pipeline.
- Know the target bash: bash 4+ features (associative arrays, namerefs, `${var,,}`) are fine on Linux hosts and CI; a script meant for a stock macOS shell stays within bash 3.2 or says it needs a newer bash.
- `shellcheck` clean; a disabled check carries its reason (`# shellcheck disable=SC1090  # path built at run time`).

## Shell in other files

- A `run:` block longer than a few lines becomes a script in the repository that can be run and tested locally; an inline block starts with `set -euo pipefail`.
- Untrusted event data (branch names, titles, bodies, inputs) reaches a `run:` block only through `env:`, then as `"$VAR"`; never `${{ … }}` inside the script text.
- A Dockerfile `RUN` that grows past a few chained commands becomes a script copied into the build stage.

## Testing

- Decision logic in a script gets a shell test that runs it against a throw-away directory (overrides through documented environment variables) and asserts its output and exit code; the logic needs no Docker to be tested.

## Checklist

- [ ] Header with usage, exit codes and variables; strict mode; paths relative to the script.
- [ ] Every expansion quoted; no `eval`; input passed as arguments or environment, never spliced into a command.
- [ ] Temp files removed by a trap; secrets never printed; sensitive files mode 600.
- [ ] `shellcheck` passes; decision logic has a shell test.

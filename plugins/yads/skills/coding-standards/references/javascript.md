# JavaScript: Node scripts and config files

`.mjs`, `.js` and `.cjs`: repository scripts, CI helpers and tool configuration. The rules of `typescript.md` apply, minus the types.

## Modules and runtime

- ES modules (`.mjs`, `import` and `export`); Node built-ins with the `node:` prefix (`node:fs`, `node:path`, `node:child_process`); the Node version CI uses.
- No new dependency for a script: the standard library covers files, processes, URLs, hashing, argument parsing (`node:util` `parseArgs`) and tests (`node:test`, `node:assert/strict`).
- Paths resolved from the module, not the working directory: `path.dirname(fileURLToPath(import.meta.url))`.

## Structure

- A header comment: what the script does, usage lines, the rules it applies, exit codes, and what it never does ("only reads git data; never runs code from the checkout").
- Export the pure functions (parsing, decisions, rendering) and keep a thin `run(argv)` that reads arguments and the environment, calls them and returns an exit code.
- Run it only when the file is executed directly, so tests can import the functions: `if (process.argv[1] && path.resolve(process.argv[1]) === fileURLToPath(import.meta.url)) { … }`. Inside, `process.exit(run(process.argv.slice(2)))`, with an unexpected error caught, printed with the script's name as prefix, and given its own exit code.
- Unknown flags fail with the usage text; required values missing fail with a message naming them.
- Tests next to the script or in the scripts' test folder, written with `node:test`, importing the exported functions and running `run()` against a temporary directory.

## Types without TypeScript

- JSDoc on exported functions whose types are not obvious (`/** @param {string} title @returns {'minor' | 'patch' | null} */`); `// @ts-check` at the top of a script important enough to type-check in the editor.

## Safety

- Child processes through `execFileSync(cmd, args)` or `spawn` with an argument array; never `exec` or `execSync` with a command string built from input.
- Files read and written with an explicit encoding; written atomically (temporary file, then rename) when a partial file would break something.
- Unexpected input fails loudly with the offending value in the message; a script never continues on a guess.

## Config files

- Tool configuration (`next.config.mjs`, `postcss.config.mjs`) stays declarative; a value that differs per environment comes from the environment with a safe default; non-obvious options (security headers, rewrites, aliases) carry a comment.

## Checklist

- [ ] ESM with `node:` imports and no new dependency; paths resolved from the module.
- [ ] Pure functions exported and tested with `node:test`; the entry point is guarded and returns exit codes.
- [ ] No shell string built from input; errors name the value and exit non-zero.

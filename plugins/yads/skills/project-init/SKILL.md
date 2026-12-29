---
name: project-init
description: >-
  Sets up `.project/` so the skills in `.claude/` work in a repository: inventories it, interviews the user, installs the MCP servers and CLIs the skills use, writes facts, memory and backlog. Invoked as `/yads:project-init` in a new repository or after a skill update (`/yads:project-init check` only reports gaps).
argument-hint: "[check]"
disable-model-invocation: true
---

# Project init

**Task / input:** $ARGUMENTS

The skills in `.claude/` are generic; everything specific to a repository is read from `.project/` through `.claude/scripts/project-info.sh`. This command creates or completes that folder. It never invents a project fact: each value is detected from the repository and confirmed, or answered by the user. A capability the user turns off needs no fact at all: no `none` placeholder is written for what it disables. It never overwrites an existing file or value without showing it and asking. Run again at any time: it fills only what is missing.

What the files must contain: `reference/facts-catalog.md`. Which tools and how to install them: `reference/tools.md`. Files copied as they are: `templates/`.

**Two installs.** The setup is either copied into the repository's `.claude/` folder (`/project-init`) or installed as the `yads` plugin (`/yads:project-init`). The plugin root is `${CLAUDE_PLUGIN_ROOT}`: when that reads as an existing absolute folder (`test -d`), this skill runs from the plugin; when it still reads as the variable itself, or is empty, the setup was copied. The skills always call the facts script as `.claude/scripts/project-info.sh` and the worktree steps as `.claude/scripts/main-checkout.sh`, so the plugin install keeps a copy of both there. Below, `<setup-root>` means `--setup-root ${CLAUDE_PLUGIN_ROOT}` from the plugin and nothing in a copied install.

## 1. Inventory (read-only)

1. Confirm it is a git repository; note the current branch and whether the tree is clean. Copied install: `.claude/scripts/project-info.sh` must be present. Plugin install: compare (`cmp`) each file the project holds a copy of, `scripts/project-info.sh`, `scripts/main-checkout.sh`, `scripts/check-commit.sh` and `hooks/checks-table.sh`, between `${CLAUDE_PLUGIN_ROOT}/` and `.claude/`: missing, the same, or different (a different copy is reported, by `check` too, and replaced only on a yes in step 4). Look also for `.project/facts/layer-skill-contract.md`, a copy older versions made (step 4, *An old copy of the contract*).
2. Run these and keep the output in the scratchpad (it can be long). From the plugin, before `.claude/scripts/` has its copy, run the plugin's script by its path instead:
   - `.claude/scripts/project-info.sh detect`: manifests, schema files, compose files, workflows, test and lint scripts, remote branches.
   - `.claude/scripts/project-info.sh requirements --all <setup-root>`: every key, section and `.project` file the installed skills read, `ok`, `missing` or `off` (a disabled capability), with the skills that read it, and any `invalid` or `warning` line.
   - `.claude/scripts/project-info.sh capability`: the value of each capability, written or inferred from the existing facts. If the command is unknown, the copy is outdated: from the plugin, report it (step 4 replaces it on a yes) and run the plugin's script by its path meanwhile; in a copied install, say to copy the setup's current `.claude/scripts/` first and stop.
   - What already exists: the tree of `.project/` (if any) and `project-info.sh list`.
   - The git hooks: `git config core.hooksPath`, `git rev-parse --git-path hooks` and the files of that folder without `.sample`. The commit check is on when its `pre-commit` runs `.claude/scripts/check-commit.sh` and that script is in the repository.
   - Tools: `.mcp.json`, `claude mcp list`, `enabledPlugins` in `.claude/settings.json`, `command -v graphify playwright-cli gh jq node docker`, `gh auth status`, and the session's own MCP tools and skill list (the `yads:playwright-cli` skill comes with the plugin, so `playwright-cli` counts as found when its command is there).
   - What the hooks need: `jq` or `node` (with neither, the Bash guard lets every command through and no check runs after an edit) and, for the commit check, `bash -c 'echo $BASH_VERSION'` at 4.4 or newer (stock macOS has 3.2). Report what is missing, with the install command for the system (`brew install jq bash`, `apt install jq`), also with `check`; do not offer the commit check while bash is older.
   - The repository's `README`, root `CLAUDE.md` and per-layer `CLAUDE.md`/`README` files, for name, purpose and commands.
3. Report in a few lines: what exists, how many requirements are missing (grouped by fact file), the values already detected (layers, package managers, CI, compose, branches), and the tools found. Then:
   - `check` was passed → stop here.
   - an existing project (`.project/` present) with no `capabilities.md` → *Existing project* below.
   - the user asks to change a capability, or `capabilities.md` was edited since the last run → *Changing a capability* below.
   - `features/backlog.md` still holds `done` rows (an install from before `backlog-done.md`, even with nothing else missing) → offer *Upgrading a backlog that predates `backlog-done.md`* (step 4) first.
   - a copied script is outdated, or an old copy of the contract is there, even with nothing else missing → offer to update them (step 4) first.
   - nothing is missing → say so, offer only step 3 (tools) and stop if the user declines.
   - otherwise continue with the questions for the **missing** files and sections only.

**Existing project.** Propose the values of `capability` (inferred from the existing facts, for example `ci-gate-check: none` proposes `ci: none`) in one message and ask the user to confirm or correct them. On a yes, write `capabilities.md` from the template with every key. The only other files this path may change are the outdated scripts found in step 1 and an old copy of the contract, each on a yes, as step 4 says. Run `requirements` and report what it still finds; filling that is a separate `/yads:project-init` run.

**Changing a capability.** Turned on: set the value, run `requirements`, and ask for and fill only the facts it now reports missing; everything else stays as it was. Turned off: set the value, then search the facts for text that now misleads (policy prose in `git-flow.md`, a *Full* command in `layers.md` that includes a disabled test level, procedures that name the tool) and show it; change each only on a yes. Existing workflows, tests or other code are left in place.

## 2. Interview

Ask in batches with `AskUserQuestion` (at most four questions per call, the detected value first and marked recommended, "none" offered where the area is optional). Ask open questions (purpose, personal data) in one plain message instead. Skip any question the inventory already answers beyond doubt; state those values in one line so the user can correct them.

**Capabilities come first**, as many calls as they need, with the detected value marked recommended; their choices are in `templates/facts/capabilities.md`:

- `branching`, `docs`, `design`, `ci`. With `ci: none`, warn that nothing outside the developer's machine verifies a merge: `pr-manager` runs the full checks locally and records them in the PR description.
- `unit-tests`, `integration-tests`, `e2e`, `containers`. Say that `e2e: ci` is the recommended setup and `e2e: local` is for a project that cannot run it in CI, and do not offer `ci` with `ci: none`. Ask `e2e-local-runs` only after `e2e: local`, otherwise write its default. With `e2e` on and `seed` or `containers` off, say that journeys build their own data or that the stack runs without containers.
- `env`, `seed`, `release`.

Then do step 4's *Branch* and write `.project/facts/capabilities.md` now, with every key, and run `requirements` again: the questions below follow what it reports, so nothing is asked about a disabled capability. What the requirement rules keep required is still asked, such as `release#API contract check` with `release: off`.

The batches that follow, in order, each limited to what is missing:

1. **Project and layers:** name and purpose; confirm each detected layer (path, stack, package manager); where tests, typecheck and lint run (host or container) and their exact commands, scoped and full, for the test levels that are on; whether test suites share one database; the edit and commit checks for `checks.tsv`, and whether to turn on the commit check (step 4, *Commit check*; recommended).
2. **Branch flow:** the protected and integration branch (one trunk with `branching: trunk`, the same value in both keys), merge method, branch patterns, the required gate check (with `ci: github-actions`), what skills may push.
3. **Tooling:** what is on among the CI workflow and its docs, containers, environment variables (manifest + bring-up script, or an example file), versioning and tags, the e2e folder and commands (`tooling.e2e-local-command` with `e2e: local`); the dependency-update bot.
4. **Docs and design:** with `docs: hosted`, the docs tool and its registry; with `docs: markdown`, the folder (`integrations.docs-dir`); with `design: artifacts`, the artifacts; the code index.
5. **Release, security, privacy, seed:** how a release and a rollback happen (with `release: on`); the API contract check; the auth mechanism; the personal data handled, third parties and retention (unknown answers become open items); how the seed runs (with `seed: on`).

Then show the plan: the files to create, the keys and sections to add to existing files, and the gitignore and settings entries. Wait for the user's go.

## 3. Tools and MCP servers

From `reference/tools.md`: list each tool with its status (configured, incomplete with the missing part, missing, not applicable to this stack) and ask in one multi-select question which to set up. For each one chosen:

- **Writes files of the repository** (`.mcp.json`, `.gitignore`, a skill, a tool's config): do step 4's *Branch* first, also when this step is the only one that runs, and commit those files as in step 5.
- **Automatable** (`claude mcp add …`, `npm install -g …`, `graphify extract . --code-only`): show the exact command, run it, check it (`claude mcp get <name>`, `--version`). Servers every developer needs go to `.mcp.json` (`--scope project`, secrets as `${VAR}`); personal helpers to `--scope user`.
- **Manual** (an interactive login, a claude.ai connector, a CLI the user installs): give the exact step, as `! <command>` when it runs in the prompt, and record it as a manual step in the report.
- Never write a secret value anywhere; name the variable the user must export.

New servers appear after a restart or `/mcp`: do not try to use them in this session.

## 4. Write

- **Branch:** when `.claude/scripts/main-checkout.sh` is there and its `status` says `BORROWED`, change nothing, say for which feature, wait for its `return` with one background command, and ask after 30 minutes. If the current branch is the protected branch just chosen, create the chore branch (pattern from the answers, `chore/project-init`) first. Otherwise commit on the current branch.
- **Folders:** `.project/facts/`, `memory/`, `features/active/`, `features/done/`, `work/`; `.gitignore` gains `.project/worktrees/`, and `graphify-out/` and `.playwright-cli/` when those tools were set up (only the lines not already there).
- **Facts and main-checkout scripts** (plugin install only): copy `project-info.sh` and `main-checkout.sh` from `${CLAUDE_PLUGIN_ROOT}/scripts/` to `.claude/scripts/`, where the skills call them, with `mkdir -p .claude/scripts && cp -p` (a byte-for-byte copy, not an edit) when missing; when a different copy is there, show `diff` and replace it only on a yes.
- **An old copy of the contract** (`.project/facts/layer-skill-contract.md`): the skills read the contract from the setup, so this file is not used any more. After `project-info.sh` is updated, look for rules the project added: compare it with the versions it can come from (`git log --follow` of that file: a commit after the one that created it, other than an update of the setup, is an edit) and with the current contract, and show what looks like a rule of the project. Move each one the user wants to keep to `.project/facts/project-contract.md` (`reference/facts-catalog.md`), under the heading it had, then remove the file (`git rm`) on a yes, together with the `layer-skill-contract` line of `overview.md`. Without a yes, leave both and say that the file has no effect.
- **Commit check** (only when `checks.tsv` has rows and the check is not on): offer it, saying that every commit, the user's too, is then checked for lint and type errors in its own files, that `git commit --no-verify` skips it, and that without it the lint rows for the commit never run and the type check runs after each edit (on a no, offer the lint at the edit: `reference/facts-catalog.md`, *checks.tsv*). On a yes, all as byte-for-byte copies with `cp -p`; a different copy already there is shown with `diff` and replaced only on a yes:
  1. Plugin install only: `${CLAUDE_PLUGIN_ROOT}/scripts/check-commit.sh` to `.claude/scripts/check-commit.sh`, and the library it loads, `${CLAUDE_PLUGIN_ROOT}/hooks/checks-table.sh`, to a `hooks` folder beside that `scripts` folder. A copied install has both.
  2. The hook, `templates/pre-commit`, executable. Never replace a `pre-commit` or a `core.hooksPath` that is already there:
     - no `core.hooksPath` and no hook in git's own folder: copy it to `.githooks/pre-commit` and run `git config core.hooksPath .githooks`. That setting belongs to the clone: each developer runs it once, so say so in the report and in the repository's `README` if the user agrees.
     - `core.hooksPath` names a folder of the repository with no `pre-commit`: copy it there and leave the setting.
     - a `pre-commit` exists, `core.hooksPath` names a folder outside the repository, or git's own folder holds other hooks (a new `core.hooksPath` would turn them off): change nothing, show the last two lines of `templates/pre-commit` and say where to add them.
- **Templates** (`templates/`), filling the `{{…}}` placeholders: `README.md`, `memory/*.md`, `features/backlog.md`, `features/backlog-done.md`, `facts/capabilities.md` (already written in step 2; every key stays), `facts/model-routing.md`. Placeholders with nothing to say are removed with their line. `CLAUDE.md.template` is not copied with them: offer it as `.claude/CLAUDE.md` (the rules for running the skills) and write it only on a yes. An existing `.claude/CLAUDE.md` is never overwritten: show the template's `##` sections it lacks and add them only on a yes.
- **Facts:** one file per entry of `reference/facts-catalog.md`, with exactly its key names and heading words, the confirmed values and short sections in the user's words. A file, key or section its capability disables is not written (`requirements --all` shows it as `off`). `checks.tsv` gets its header and the chosen rows.
- **Existing files:** add only the missing keys and sections with `Edit`; a value that differs from the answers is shown and changed only on a yes.
- **Upgrading a backlog that predates `backlog-done.md`:** when `features/backlog.md` already holds `done` rows, move them unchanged into `features/backlog-done.md` (written from the template when missing), sorted by id, newest first, with `Edit` (on a yes, since it rewrites the index). Check before: note the set of unique ids across both files, and whether any id is already in both (if one is, show both rows and ask which to keep). Check after, against that set rather than raw row counts: `grep -c '| done |' backlog.md` is 0, and every id of the set has exactly one row across the two files.
- **Settings:** offer to add the *Permissions the local settings need* of `git-flow.md` to `.claude/settings.local.json` (machine-specific, not committed); never edit `.claude/settings.json`, which stays generic.

Use `Write` and `Edit` for every file that is not a byte-for-byte copy (the Bash write guard refuses commands that write to `.claude/`, `.githooks/` or `.project/facts/`).

## 5. Verify and finish

1. `.claude/scripts/project-info.sh requirements <setup-root>` must print `0 missing` and no `invalid` line; a `warning` line is repeated in the report. Anything left is either fixed now or explained in the report (a deliberate `none` for something no capability covers, which the check reads as missing, is written as `<key>: none (<reason>)` and counts as present).
2. Commit: `chore(project): set up .project for the Claude skills` (the history row in `memory/history.md` is this setup's log entry; fill its refs with the branch).
3. Report: files created and extended; the requirements result; tools installed, declined and the manual steps left (restart for new servers, logins, connectors); open items (privacy, release, docs areas to create); the next step, `/yads:feature-design` for the first feature. With a docs tool chosen, say that the documentation areas are created on the first `docs` run, or now if the user asks.

## Rules

- Detected values are proposals: the user confirms every fact before it is written.
- Nothing project-specific goes into `.claude/`: answers land in `.project/` and `.claude/settings.local.json` only.
- No secrets or personal data in any file; credentials stay in environment variables.
- One approval per install command, and an install that fails is reported with its error, never retried in a loop or worked around.
- Re-running is safe: present files and values are kept, only gaps are filled.

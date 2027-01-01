# CLAUDE.md

This file provides guidance to Claude Code (claude.ai/code) when working with code in this repository.

YADS (Yet Another Developers Skillset) is a Claude Code plugin marketplace with two plugins: `plugins/yads` (skills, agents, hooks and bash scripts for a feature-to-pull-request workflow) and `plugins/call-inspector` (a TypeScript mod with a side pane; its own README describes it). There is no build step. Most of the product is instructions in Markdown that run in **other** repositories, so a wording change is a behaviour change.

## Commands

```bash
# all shell suites, in parallel
for t in tests/*.test.sh; do bash "$t" & done; wait
# one suite (there is no filter for a single case)
bash tests/lessons.test.sh
# after changing skills, agents, hooks or a manifest
claude plugin validate plugins/yads
# the mod's tests
claude plugin test plugins/call-inspector
# try the working tree in a session, from another repository
claude --plugin-dir <this clone>/plugins/yads
```

There is no CI: run the suites before every commit. They use throw-away repositories, with no network and no Docker.

## How `plugins/yads` fits together

- **Nothing in it is specific to a project.** A target repository describes itself in `.project/facts/`, and skills read it only through `.claude/scripts/project-info.sh get <file>.<key>` or `get "<file>#<heading words>"`. Key names and heading words are therefore an API: `skills/project-init/reference/facts-catalog.md` documents them, and `project-info.sh requirements` finds what is needed by scanning the skills for those `get …` strings, so write them literally.
- **Capabilities** (`docs`, `ci`, `e2e`, …) turn parts off. Adding one takes a line in `capability_table` and rows in `disabled_table` of `project-info.sh`, the `capabilities.md` template and the facts catalog.
- **The shared contract**, `contract/layer-skill-contract.md`, holds every rule that more than one skill needs (worktrees, borrowing the main checkout, tests, logging, which skill owns a finding). Skills load only named sections of it. A new section does nothing until the skills that need it list its heading, and a project extends it with `.project/facts/project-contract.md`.
- **Orchestration:** `refine` (optional, read-only) weighs an idea and hands the approved solution to `feature` as a `from refine:` brief. `milestone` (optional) keeps the roadmap above the backlog, whose progress `roadmap.sh` derives from the specs' `roadmap` line. `feature` writes specs on a local spec branch → `implements` builds them, alone or as a batch → `pr-manager` reviews, pushes, merges and cleans up. `debug` and `ci-fix` also deliver through `pr-manager`. The layer skills (`db`, `backend`, `frontend`, tooling, tests) do the work and never push. Agents are thin wrappers that run a skill in a separate context.
- **Worktrees:** work happens in `.project/worktrees/` of the target repository. Its containers mount the main checkout, so tests run there after `main-checkout.sh borrow <commit> <name>`, and `return <name>` puts it back.
- **Two kinds of script.** `/yads:project-init` copies `scripts/project-info.sh`, `scripts/main-checkout.sh`, `scripts/check-commit.sh` and `hooks/checks-table.sh` into the project's `.claude/`, so projects can hold older versions: keep skill text working with them, or say what to do. A script added to that set must also be added to `hooks/session-start.sh` (which reports outdated copies) and to `project-init`. The others run from the plugin, as `"${YADS_PLUGIN_ROOT:-.claude}/scripts/<name>.sh"`; that variable is exported by the session-start hook.
- **The setup also works copied into a `.claude/` folder**, without the plugin: do not rely on `${CLAUDE_PLUGIN_ROOT}` alone.

## Rules for changes

- **Bash 3.2** (stock macOS) for `project-info.sh`, `main-checkout.sh`, `clean-branches.sh`, `lessons.sh`, `roadmap.sh` and `project-skills.sh`: no associative arrays, and guard empty arrays under `set -u`. macOS also has no `flock`. Only `check-commit.sh` may need 4.4.
- **`hooks/guard-bash-writes.sh` is a security boundary.** Every change to it needs cases in `tests/patch-path.test.sh`, both allowed and blocked.
- **Say a rule once**, where it applies: in the skill, or in the contract when several skills need it. Text needed only in some runs goes in the skill's `reference/` folder, read at that moment. Splitting text that every run reads saves nothing.
- **Section names are links.** Files cite each other's headings and bold lead-ins as *Heading*, and steps by number. Before renaming or renumbering one, search all of `plugins/yads` for it.
- **Some phrases are pinned by `tests/project-info.test.sh`**, such as the "To enable it, set it in…" line of each skill that a capability stops, and `gh pr checks` or "only in CI" standing next to its capability condition.
- **After shortening a skill or agent**, compare old and new text for lost rules, exceptions and values; the tests cannot see them.
- A skill's or agent's `description` is loaded in every session and decides when it is used: keep it short, with real trigger words and what belongs elsewhere.
- `skills/playwright-cli/` is an unmodified copy of a third-party skill: do not edit it.
- The skill and agent counts in `README.md` are written by hand.

## Commits and releases

- `type(yads): …` (or `type(call-inspector): …`), linear history on `main`, no merge commits.
- The version is bumped in its own commit, `chore: yads X.Y.Z`, in `plugins/yads/.claude-plugin/plugin.json`. Installed copies change only when it does. `call-inspector` has its own.

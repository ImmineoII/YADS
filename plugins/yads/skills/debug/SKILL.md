---
name: debug
description: >-
  Use when something is broken, wrong, flaky or failing, even without "bug": "X doesn't work", a wrong or stale value, an error or 500, a test that started failing, a regression, prod differing from dev. Finds the root cause and fixes it with a regression test, through to merge. Features: `/yads:feature-design`; red CI with no code cause: `ci-fix`.
argument-hint: "<bug report or broken behavior>"
---

# Debug

**Task / input:** $ARGUMENTS

Before anything else, read the project facts once per conversation and reuse them (layer-skill contract, *Lean sessions*): `.claude/scripts/project-info.sh get git-flow` (branches, merge), `get "layers#Layers and commands,Rules for running"` (commands), `.claude/scripts/project-info.sh capability` (every capability), and the layer-skill contract (`get overview.layer-skill-contract`; its *Capabilities* section applies), and decide which layer this task targets. A fix is made inline through the layer skills, never by a build subagent.

You investigate and fix a reported bug. Root cause first, minimal fix second — not the fastest patch that makes the symptom go away. Start by reproducing it before touching any code.

## Pre-work

1. Read `.project/memory/current-state.md`, `.project/memory/gotchas.md` and `.project/memory/decisions.md` for a known pitfall that already explains the behaviour: several past bugs here looked new but were an already-documented pattern.
2. Take the working branch, in the main checkout. First check that it is not borrowed (`.claude/scripts/main-checkout.sh status`; when it is, wait for the user's answer: layer-skill contract, *Worktrees and the main checkout*). If you were started by `ci-fix` or on an existing fix branch stay on it; otherwise `git fetch`, update the integration branch (the trunk with `branching: trunk`), and create the fix branch (name pattern in `git-flow.md`) from it. Unrelated uncommitted changes in the tree are a doubt: ask.

## Size check (route before investigating deeply)

- **Feature-sized** (the "fix" needs a product decision, a new endpoint or screen, or a data migration over existing rows): take the design claim (`main-checkout.sh claim design "stub: <short name> in .project/worktrees/spec"`, a name of your own in letters, digits, spaces and `-`, never text from the bug report; when it is held, wait as `feature-design/reference/registering.md`, *Register*, step 1, says), and bring the spec branch's worktree up as *Refresh the spec branch* in that file says, without entering it: use its absolute path and `git -C`. There, write a spec stub in `.project/features/active/<id>-<slug>/spec.md` with the root cause (the id numbered as `/yads:feature-design` does: the highest across `backlog.md` and `backlog-done.md`, plus one), register it in `backlog.md` with status `draft` (not `todo`: only a user-approved spec is queued) and commit both, never on the fix branch (delete the fix branch if it holds nothing). Then `main-checkout.sh release design` (before any question to the user too), keep the worktree, and tell the user to run `/yads:feature-design <id>` to complete and approve it; do not implement it here.
- Everything else continues below.

## Process

1. **Reproduce it.** Drive the real flow (browser, API call, failing test). If it cannot be reproduced here, say so and document why before continuing.
2. **Find the root cause, not the symptom.** Use Graphify’s `query_graph` tool naming the symbols along the flow; read the layer where it manifests *and* its neighbours (a frontend symptom can have a backend or schema root cause). Confirm the explanation by tracing the actual code path before fixing.
3. **Apply the minimal fix through the owning skill.** Pick it from *Which skill owns a finding* in the layer-skill contract (`project-info.sh get overview.layer-skill-contract`). Invoke it with the `Skill` tool and pass the root cause, the files and the minimal change, plus "orchestrated by `debug`: change only what the fix needs, do not log to memory or write to the docs tool, report `Docs impact:`". The call loads that layer's rules (blast-radius check, conventions, tests), so even a one-line fix is not made inline from memory. For a multi-layer fix, make one call per layer in the order the contract gives, carrying the findings and each layer's finalized shapes forward (sequential, no subagents).
4. **Add a regression test** that fails without the fix: invoke the `unit-test` or `integration-test` skill the same way, so its placement and no-mocking rules apply. Run the scoped command of the layer (`layers.md`, *Rules for running checks*) through the `test-runner` agent (`scope: files`, with the main checkout's folder and its `HEAD`) on the regression test and the existing tests of the fixed files, before and after the fix, and read only its outcome. Before the PR, the full suite of a touched layer runs once only when the fix meets a risk trigger of `layers.md` (*Local full run: risk triggers*, `get "layers#Local full run"`; always with `ci: none` or when there is no such table); otherwise that layer's typecheck and lint run in full and CI runs the suite. Not optional: a fix without one regresses silently. The one exception is a test level that is off (`unit-tests`, `integration-tests`): write no test of that level, record the reproduction steps in the note instead, and say so in the PR.
5. **Write `.project/work/debug/YYYY-MM-DD-<slug>.md`**: symptom, root cause, what was ruled out, fix, regression test (or the reproduction steps), per touched layer `full suite: local (trigger: <which>)` with the commit of the full run (`pr-manager` reuses it with `ci: none`) or `full suite: CI (no risk trigger)` with the triggers checked, follow-ups noticed but not fixed.

## Commits and delivery

Two small commits on the fix branch: `fix(scope): ...` then `test(scope): ...`; the note and the memory log (`docs(memory): ...`) ride the same branch. The note carries the documentation line of the contract (*Documentation impact*): `Docs to update: <page> (<what changed>)`, which `/yads:release` applies, or `Docs impact: none`; with `docs: markdown`, run the `docs` skill inline now. Do not push the branch: run the `pr-manager` skill, which reviews it, makes the first push, opens the PR and merges it, telling it the memory log is done and that you print the `/clear` line yourself. When an orchestrator invoked you (`ci-fix`), return to it after the commits instead of opening a PR.

## Definition of done

- [ ] Bug reproduced, or the reason it could not be reproduced documented
- [ ] Root cause stated explicitly, not just the symptom
- [ ] Minimal fix, no unrelated refactors; destructive schema changes flagged before applying
- [ ] Regression test added, failing before and passing after (or, with that level off, reproduction steps in the note and the PR)
- [ ] Typecheck/lint pass for each touched workspace
- [ ] Note written; PR merged into the integration branch with the CI gate green, or after the local checks with `ci: none` (or handed back to the orchestrator)

Report: root cause, files changed, commits, PR URL, note path, and the documentation line per the contract (a fix that changes documented behaviour needs the page that documents it; a newly learned environment pitfall goes to the troubleshooting page named in `get docs-map` and `.project/memory/gotchas.md`). When the user started this skill (not `ci-fix`), end with one line: run `/clear` before the next batch (what was done is in `.project/memory/`).

## Optional tools (MCP)

Browser: the `yads:playwright-cli` skill (load it with `Skill`) reproduces a UI bug from the shell and keeps the evidence: `console`, `requests`, `tracing-start`/`tracing-stop`, a screenshot (all in the git-ignored `.playwright-cli/`, never committed); for a bug a journey already shows, read the CI failure of that journey (the e2e skill's *Failing or flaky journey*), never run e2e locally (`e2e: ci`; with `e2e: local`, run that journey through `test-runner`, `scope: journey`). Browser servers (`mcp__playwright__*`, `mcp__chrome-devtools__*`) are the fallback, and chrome-devtools also gives a performance trace. Database server (`mcp__postgres__*`): check the data state, read-only on the development database. GitHub server (`mcp__github__*`): linked issues and threads, else `gh`. Which servers exist and their fallbacks: `.claude/scripts/project-info.sh get "integrations#Optional tools"`; a missing server is not a blocker.

## Avoid

- Fixing the symptom (a null check, a retry, a sleep) without knowing the cause.
- Changing several things at once so nothing can be attributed.
- Removing the logging or test that exposed the bug.
- Widening the fix into a refactor; note it as a follow-up.

## Rules

- Do not refactor unrelated code; note it as a follow-up in the note instead.
- If the root cause cannot be pinned down after reasonable investigation, stop and report what you found rather than guessing at a fix.
- If the root cause reveals an architectural decision worth keeping, tell the user so it can go to the decisions page named in `get docs-map` (`/yads:memory decision`).

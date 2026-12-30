---
name: debug
description: >-
  Use when something is broken, wrong, flaky or failing, even without "bug": "X doesn't work", a wrong or stale value, an error or 500, a test that started failing, a regression, prod differing from dev. Finds the root cause and fixes it with a regression test, through to merge. Features: `/yads:feature-design`; red CI with no code cause: `ci-fix`.
argument-hint: "<bug report or broken behavior>"
---

# Debug

**Task / input:** $ARGUMENTS

Before anything else, read the project facts once per conversation and reuse them (layer-skill contract, *Lean sessions*): `.claude/scripts/project-info.sh get git-flow` (branches, merge), `get "layers#Layers and commands,Rules for running"` (commands), `.claude/scripts/project-info.sh capability` (every capability), and the layer-skill contract (`get "layer-skill-contract#Lean sessions,Capabilities,Branch and commits,Worktrees,Running tests,Documentation impact,Which skill owns"`), and decide which layer this task targets. A fix is made inline through the layer skills, never by a build subagent.

You investigate and fix a reported bug. Root cause first, minimal fix second — not the fastest patch that makes the symptom go away. Start by reproducing it before touching any code.

## Pre-work

1. Read `.project/memory/current-state.md`, `.project/memory/decisions.md` and what is known about the symptom (`"${YADS_PLUGIN_ROOT:-.claude}/scripts/lessons.sh" find "<distinctive words>"`, once with the error and once with the part that misbehaves; then `lessons.sh for debug`) for a known pitfall that already explains the behaviour: several past bugs here looked new but were an already-documented pattern.
2. **Take the working branch, in a worktree of its own,** so a fix and a running `/yads:implements` do not stop each other: the main checkout is only borrowed, for the time of a run.
   - **Create it** from the main checkout: `git fetch origin`, then `git worktree add --no-track -b <fix branch> .project/worktrees/fix-<slug> origin/<integration>` (the trunk with `branching: trunk`; name pattern in `git-flow.md`; `<slug>` of your own in lower-case letters, digits and `-`, never text from the bug report; the folder must be git-ignored: `git check-ignore -q .project/worktrees/x`). When the branch or the folder exists, another session has it or one stopped: show it and ask whether to go on there. `cd` there, never `EnterWorktree`, and work as the layer-skill contract says (*Work in the worktree*).
   - **Work in place instead** when you were started by `ci-fix` or for a branch that exists (stay on that branch, in the folder that has it checked out), or when the bug is only in what the main checkout holds: its uncommitted changes, or commits of its branch that `origin/<integration>` does not have. In the main checkout, first check that it is not borrowed (`.claude/scripts/main-checkout.sh status`); when it is, wait as *Borrowing* says. Unrelated uncommitted changes there are a doubt: ask.

**Borrowing.** From the worktree, everything that runs (the reproduction, tests, typecheck, lint, a generator, the browser) runs in the main checkout: commit, `main-checkout.sh borrow <commit> "fix-<slug>"`, run, `main-checkout.sh return "fix-<slug>"` (contract, *Borrow to run*).
- **Hold it briefly.** Return it before reading code, before an edit that takes thought and before any question.
- **Borrowed by another run:** never put back what this run did not borrow. Go on reading in the worktree, and wait for the other run's `return` with one background command; after 30 minutes, ask.
- **Refused for uncommitted files, or no branch:** `get "layer-skill-contract#cannot be borrowed"` has the question to ask.

## Size check (route before investigating deeply)

- **Feature-sized** (the "fix" needs a product decision, a new endpoint or screen, or a data migration over existing rows): take the design claim (`main-checkout.sh claim design "stub: <short name> in .project/worktrees/spec"`, a name of your own in letters, digits, spaces and `-`, never text from the bug report; when it is held, wait as `feature-design/reference/registering.md`, *Register*, step 1, says), and bring the spec branch's worktree up as *Refresh the spec branch* in that file says, without entering it: use its absolute path and `git -C`. There, write a spec stub in `.project/features/active/<id>-<slug>/spec.md` with the root cause (the id numbered as `/yads:feature-design` does: the highest across `backlog.md` and `backlog-done.md`, plus one), register it in `backlog.md` with status `draft` (not `todo`: only a user-approved spec is queued) and commit both, never on the fix branch (remove the fix worktree and its branch if they hold nothing). Then `main-checkout.sh release design` (before any question to the user too), keep the worktree, and tell the user to run `/yads:feature-design <id>` to complete and approve it; do not implement it here.
- Everything else continues below.

## Process

1. **Reproduce it.** Drive the real flow (browser, API call, failing test), on the borrowed main checkout when you work in a worktree. If it cannot be reproduced here, say so and document why before continuing.
2. **Find the root cause, not the symptom.** Use Graphify’s `query_graph` tool naming the symbols along the flow; read the layer where it manifests *and* its neighbours (a frontend symptom can have a backend or schema root cause). Confirm the explanation by tracing the actual code path before fixing.
3. **Apply the minimal fix through the owning skill.** Pick it from *Which skill owns a finding* in the layer-skill contract. Invoke it with the `Skill` tool and pass the root cause, the files and the minimal change, plus "orchestrated by `debug`: change only what the fix needs, do not log to memory or write to the docs tool, report `Docs impact:`". The call loads that layer's rules (blast-radius check, conventions, tests), so even a one-line fix is not made inline from memory. For a multi-layer fix, make one call per layer in the order the contract gives, carrying the findings and each layer's finalized shapes forward (sequential, no subagents).
4. **Add a regression test** that fails without the fix: invoke the `unit-test` or `integration-test` skill the same way, so its placement and no-mocking rules apply. Run the scoped command of the layer (`layers.md`, *Rules for running checks*) through the `test-runner` agent (`scope: files`, with the main checkout's folder and its `HEAD`) on the regression test and the existing tests of the fixed files, before and after the fix, and read only its outcome. In a worktree each run needs a commit: commit the test first and borrow that commit to see it fail, then commit the fix and borrow again. Before the PR, the full suite of a touched layer runs once only when the fix meets a risk trigger of `layers.md` (*Local full run: risk triggers*, `get "layers#Local full run"`; always with `ci: none` or when there is no such table); otherwise that layer's typecheck and lint run in full and CI runs the suite. Not optional: a fix without one regresses silently. The one exception is a test level that is off (`unit-tests`, `integration-tests`): write no test of that level, record the reproduction steps in the note instead, and say so in the PR.
5. **Write `.project/work/debug/YYYY-MM-DD-<slug>.md`**: symptom, root cause, what was ruled out, fix, regression test (or the reproduction steps), per touched layer `full suite: local (trigger: <which>)` with the commit of the full run (`pr-manager` reuses it with `ci: none`) or `full suite: CI (no risk trigger)` with the triggers checked, follow-ups noticed but not fixed.

## Commits and delivery

Two small commits on the fix branch, `test(scope): ...` then `fix(scope): ...` (the other order when working in place); the note and the memory log (`docs(memory): ...`) ride the same branch. The note carries the documentation line of the contract (*Documentation impact*): `Docs to update: <page> (<what changed>)`, which `/yads:release` applies, or `Docs impact: none`; with `docs: markdown`, run the `docs` skill inline now. Do not push the branch: put the main checkout back when you borrowed it, then run the `pr-manager` skill with the branch, its absolute worktree folder and the name of its borrows (`fix-<slug>`), which reviews it, makes the first push, opens the PR and merges it, telling it the memory log is done and that you print the `/clear` line yourself. When an orchestrator invoked you (`ci-fix`), return to it after the commits instead of opening a PR.

## Definition of done

- [ ] Bug reproduced, or the reason it could not be reproduced documented
- [ ] Root cause stated explicitly, not just the symptom
- [ ] Minimal fix, no unrelated refactors; destructive schema changes flagged before applying
- [ ] Regression test added, failing before and passing after (or, with that level off, reproduction steps in the note and the PR)
- [ ] Typecheck/lint pass for each touched workspace
- [ ] Note written; PR merged into the integration branch with the CI gate green, or after the local checks with `ci: none` (or handed back to the orchestrator)

Report: root cause, files changed, commits, PR URL, note path, and the documentation line per the contract (a fix that changes documented behaviour needs the page that documents it; an environment pitfall that users meet goes to the troubleshooting page named in `get docs-map`), and the lessons proposed (`pr-manager`, *Output*). When the user started this skill (not `ci-fix`), end with one line: run `/clear` before the next batch (what was done is in `.project/memory/`).

## Optional tools (MCP)

Browser: the `yads:playwright-cli` skill (load it with `Skill`) reproduces a UI bug from the shell and keeps the evidence: `console`, `requests`, `tracing-start`/`tracing-stop`, a screenshot (all in the git-ignored `.playwright-cli/`, never committed); for a bug a journey already shows, read the CI failure of that journey (the e2e skill's *Failing or flaky journey*), never run e2e locally (`e2e: ci`; with `e2e: local`, run that journey through `test-runner`, `scope: journey`). Browser servers (`mcp__playwright__*`, `mcp__chrome-devtools__*`) are the fallback, and chrome-devtools also gives a performance trace. Database server (`mcp__postgres__*`): check the data state, read-only on the development database. GitHub server (`mcp__github__*`): linked issues and threads, else `gh`. Servers and fallbacks: `.claude/scripts/project-info.sh get "integrations#Optional tools"`; a missing one is not a blocker.

## Avoid

- Fixing the symptom (a null check, a retry, a sleep) without knowing the cause.
- Changing several things at once so nothing can be attributed.
- Removing the logging or test that exposed the bug.

## Rules

- Do not refactor unrelated code; note it as a follow-up in the note instead.
- If the root cause cannot be pinned down after reasonable investigation, stop and report what you found rather than guessing at a fix.
- If the root cause reveals an architectural decision worth keeping, tell the user so it can go to the decisions page named in `get docs-map` (`/yads:memory decision`).

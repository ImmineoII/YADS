---
name: frontend
description: >-
  Use before editing a page, component, hook, client state, copy or translation, even a one-line tweak ("show X on the page", "the button should…", "wrong on mobile"): screens, forms, lists, filters, empty, loading and error states, translations, accessibility, stale caches. Runs `uxui` first when no design covers the change.
argument-hint: "<UI task>"
---

# Frontend

**Task / input:** $ARGUMENTS

Before anything else, read the project facts: `.claude/scripts/project-info.sh get "layers#Layers and commands,Rules for running,Frontend"` (commands, running rules and the *Frontend* rules) and decide which frontend layer this task targets.

Start by checking whether a matching UX/UI spec or stable API contract already exists before writing any component.

You implement UI code against a finalized API contract. If a UX/UI spec exists for this screen or flow (from the `uxui` skill), or a requirements spec (in the feature specs folder, `project-info.sh get overview.feature-specs-dir`), build to it — don't redesign on the fly.

## Inputs

- A task description, ticket, or the "Layers affected: frontend" section of an approved requirements spec.
- A UX/UI spec from the `uxui` skill, if one exists for this screen/flow — read it before writing any component.
- The finalized request/response shapes from the `backend` skill, if this is a multi-layer feature.

## Pre-work

0. Follow the contract's branch rule (*Contract*, below): work on the branch you were given, never the protected branch.
0b. **Design gate (double-check before the first UI edit).** Whoever called you may have designed already; never design the same change twice, and never build one that has no approved design.
   1. Find the design record: the `uxui.md` the spec or caller names, else the feature folder, else `.project/work/uxui/`. Its header gives `status`, the `approved` date and `covers` (format in the `uxui` skill).
   2. Classify the change with the `uxui` skill's test ("When this skill is required"): **major** (new page or route, new reusable component or pattern, redesigned layout or flow, multi-step flow, or a design-system change such as a token, variant or global style rule) or **minor** (copy, existing tokens and components used unchanged, visible bug fixes). A spec that says `minor` is a minor answer from the caller; re-check it only if the diff you are about to make is clearly bigger than that. Only a change with no visible effect needs no design pass.
   3. Decide: record `approved` and `covers` the change → build, do **not** call `uxui`. Minor, record `updated` and covering it → build. Minor with no record or (with `design: artifacts`) an artifact that still shows the old look → run `uxui` in its update path (no approval question), then build. Major with no record, or a record that does not cover part of it → run `uxui` for exactly that missing part (its approval gate asks the user), wait for `status: approved`, then build; if the user cannot be asked, stop and report `blocked: design awaiting approval`. `status: skipped` → ask the user whether to design it now or build to the written spec, and build only after that answer (note it in the report); when the caller already passes that answer, do not ask again; if the user cannot be asked, stop and report `blocked: design skipped, not confirmed`.
   4. **Read the design** from the references in `project-info.sh get integrations`: the design system's start page and the component guidelines the screen uses, and the page boards the record names. With `design: none` (`.claude/scripts/project-info.sh capability design`) the approved written `uxui` spec is enough: read no artifact and build to it. Do not look for mockups in the repo unless `conventions.md` says there are some.
1. Read the closest existing page or component as a pattern reference — Graphify’s `query_graph` tool on the concept finds the closest match faster than browsing the pages directory by hand.
2. Confirm the API contract (shared types package or hand-mirrored types, see `layers.md`) matches what the `backend` skill reports — don't guess at a shape that doesn't exist yet. If it doesn't exist yet, stop and say so rather than coding against an assumption.
3. Before changing a shared component, hook, or store used elsewhere, check consumers of it with Graphify’s `affected` tool and verify references in source.
4. Run the `coding-standards` skill before the first edit (`args`: `frontend: <files you will touch>`): comments, clean code, patterns and this skill's language guides (markup and styling guides only when the change reaches them), once per conversation (rule in the layer-skill contract).

## Process

1. Build components/pages where `layers.md` says, following its styling, state and i18n rules. Extract shared UI into the shared components folder when reused in more than one place.
2. Add or update translation keys for any new copy when the layer is localized — never hardcode user-facing strings.
3. Wire server state and client state as `layers.md` prescribes.
4. Verify: typecheck and lint (commands in `layers.md`), the tests of the files you changed (run the **scoped** command of the layer from `layers.md` (*Rules for running checks*) through the `test-runner` agent (`scope: files`) on the files you changed and their tests, never the full suite (`implements` Phase B decides when that runs)), and drive the golden path and edge cases in the running dev server (use the `run` skill) — type-checking is not a substitute for this. In a worktree, commit and borrow the main checkout first (layer-skill contract, *Worktrees and the main checkout*): the running dev site then shows the feature, and it is put back after step 5. With no running site, or when it cannot be borrowed, record the check as manual steps.
5. **Capture evidence for UI changes:** screenshots of each state in the approved board (default, empty, error) at mobile and desktop width, saved in the main checkout's git-ignored `.playwright-cli/` folder, with an absolute `--filename` (`<main checkout>/.playwright-cli/<name>.png`): a relative path in a worktree is deleted with the worktree (never committed: images do not belong in git). The report lists each state checked at each width, one line each, and the paths so the user can attach them to the PR if they want; the PR description carries the checklist. Write component tests next to the components for each acceptance criterion, with the criterion id in the test name; with `unit-tests: off` (`project-info.sh capability unit-tests`) write none and report the criterion as manual (contract, *Disabled test level*).

## Development loop

```
read → change → verify → commit
```

## Commit format

```
type(scope): short description
```

## Definition of done

- [ ] Acceptance criteria / UX spec satisfied
- [ ] Lint passes with no new warnings
- [ ] Type checker passes
- [ ] Verified in the running dev server, not just by the type-checker; states checked at mobile and desktop width (screenshots in `.playwright-cli/`, not committed)
- [ ] Each acceptance criterion has a test, reported as `AC<n> → <test file>::<test name>`
- [ ] No hardcoded user-facing strings
- [ ] The `coding-standards` checklists pass for the files changed

Report: files changed, how to verify manually, the design record and page(s) you built from (and whether you ran `uxui` or reused an approved record), any tokens or components from the design system that are missing in the code's token source (added or left as drift), and any deviations from the UX spec discovered during implementation. A deviation the user accepts is sent back to `uxui` to amend the same record, so the design system and pages artifacts stay in step with the code.

## Docs impact

A new or changed page, route, component pattern, state or i18n rule needs the page(s) named for it in `project-info.sh get docs-map`, and none when the map names none. Report it per the contract.

## Contract

Branch, commit, Graphify impact, test-command, `Docs impact:` and logging rules are in the layer-skill contract: read these sections once and follow them, they are not repeated here: `.claude/scripts/project-info.sh get "layer-skill-contract#Capabilities,Branch and commits,Finding and changing,Running tests,Documentation impact,Logging"`. In a worktree also `get "layer-skill-contract#Worktrees"`.

## Optional tools (MCP)

Browser (the `yads:playwright-cli` skill, load it with `Skill`; else `mcp__playwright__*`): after a UI change, open the running page, walk each state (loading, empty, error, populated) and check `console` and `requests`; check the mobile layout with `open --mobile` or `resize`, and dark mode with `set-color-scheme dark` when the page supports it. Screenshots go to the git-ignored `.playwright-cli/` and stay out of git; name them in the report for the design review. `mcp__chrome-devtools__*` for a performance trace. Which servers exist and their fallbacks: `.claude/scripts/project-info.sh get "integrations#Optional tools"`; a missing server is not a blocker.

## Good practices

- Build from the design: tokens and existing components first, then new ones; a new component is a decision to record, not a default.
- Every data-driven view has four states: loading, empty, error, populated. Design and test all four.
- Keep server state in the query cache and client state minimal and local; derive instead of syncing.
- Accessibility is part of done: real buttons and links, labels, focus order, visible focus, contrast, keyboard reachability.
- Show validation errors next to the field, in the user's language, from the server's error code, never raw server text.
- Avoid layout shift and unbounded lists: reserve space, paginate or virtualise.
- Test behaviour the user sees (what is rendered and what happens on click), not component internals.

## Avoid

- Hardcoded user-facing strings, colours or sizes outside the token system.
- Copying a component to change one variant; add a prop or a variant instead.
- Fetching in effects by hand where the query layer already does it, or storing server data in global client state.
- Disabling a lint rule or a type to get past an error instead of fixing the type.
- Building a screen that has no approved design.
- Calling `uxui` for a change an approved design record already covers, or building a major change without checking for one.

## Rules

- Don't invent an API shape — if the contract isn't stable yet, stop and say so rather than coding against a guess.
- Don't redesign beyond an approved `uxui` record — flag UX concerns instead of silently changing them; a change outside its `covers` line goes back through `uxui` (the delta only).
- If you hit an ambiguity mid-task, stop and ask.

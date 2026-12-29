---
name: design-system
description: >-
  Use when a design token or shared component is added, changed or missing, or a colour, spacing or size is about to be hard-coded ("which token?", "is there a component for…?", contrast, drift). Also reviews built UI against its mockup ("does this match the design?"), reporting only. Screens: `uxui`; code: `frontend`.
argument-hint: "<token, component or drift to handle> | review <PR number or screen>"
---

# Design system

Every change is recorded, however small: a one-line tweak to a component's spacing, colour, copy or state is recorded the same day, so the system always describes what the code ships. When the change comes with a user-facing design decision, `uxui` drives it (approval, design record, page boards) and uses this skill's rules to record the token or component. Review mode needs a board: a spec whose `Design spec` says `no UI change` or `minor, spec only` has none to review against.

**Task / input:** $ARGUMENTS

First, `.claude/scripts/project-info.sh capability design`: with `none`, do nothing and reply in one line: `design-system is off (design: none). To enable it, set it in .project/facts/capabilities.md and run /yads:project-init.` If the command is unknown (an older facts script), behave as today, say once to run `/yads:project-init`, and do not stop.

Then read the project facts: `.claude/scripts/project-info.sh get integrations` (design tool) and `get "design#Artifacts,Design system,Publishing"` (where the system lives, how to read and publish it, the token source in code); for review mode also `get "design#Design system context,Publish pages"` (page path format, how to read a board).

**Two modes.** The default **maintain** mode writes to the design system artifact. **Review** mode (the task says "review", or `pr-manager` runs it on a PR) is read-only: it never edits the artifacts, the code or the spec, so it can sit beside the other reviewers.

## Always current (maintain mode)

The system is only useful if it matches the product. Any UI change that touches a token, a component's look, a variant, a size, a state or a usage rule updates the system in the same piece of work, major or minor: tokens file, component guideline and preview, and the drift list. A small change is not a reason to skip it; it is the usual way the system falls behind. When you are asked about the system and notice the code ships something it does not show, fix the system now (or list it as drift with a reason the user chose), do not just report it. In review mode, report it instead: the fix is a maintain run after the review.

## Process (maintain mode)

1. **Read the system first**: its start page, the token file and the component guidelines the request touches; and the code's token source, so you know the current state on both sides.
2. **Decide if it is new.** Search for an existing token or component that already does the job; extend or reuse before adding. A new one needs a name, a value or behaviour, a usage rule and an example.
3. **Record it** in the system (token entry, component guideline with states and a preview, usage and "do not") and publish it with the procedure in `get design`. Do this for small changes too, in place, with the same care as for a new component. Token names and preview markup follow the `coding-standards` guides (run the skill first, `args`: `design-system: <files you will write>`, once per conversation).
4. **Keep the code in step**: list what the `frontend` skill must add to the token source, or record the item under the drift list with its reason; never edit application UI from here.
5. **Check consumers** of a renamed or changed element in the pages and in the code with Graphify’s `query_graph` tool and note what must follow.
6. **Report** what changed in the system, the drift left, and the follow-ups for `uxui` (boards to update) and `frontend` (code to add).

## Review mode (read-only)

1. Read the spec's `Design spec` field and the board it names (pages artifact, page path in `get design`) and the design system's start page for the components used.
2. Compare the PR's built pages (a run of the dev stack, or the screenshots the `frontend` report lists) with the board: layout and regions, every state in the spec (default, empty, error, mobile), copy and translation keys, tokens (no raw hex or default-palette classes) and the component usage rules.
3. Report deviations only, each with the board element, the code location (`file:line`), severity (blocks merge / follow-up / cosmetic) and whether the board or the code looks wrong. Code deviations are fixed by the `frontend` skill, mockup changes go through `uxui`; a board that is clearly stale is an open question for the user, not a finding.
4. Say "no deviations" plainly when there are none, and name what you checked (states, widths).

## Output

Maintain mode: the system change set (tokens, components, rules), the drift list delta and the hand-offs. Review mode: the deviations (or "no deviations"), each with its owner, and the open questions.

## Optional tools (MCP)

Browser (the `yads:playwright-cli` skill, load it with `Skill`; else `mcp__playwright__*`), review mode: render the built page in each state the design names and at each width (`resize`, `open --mobile`), screenshot it (`screenshot --filename=.playwright-cli/<page>-<state>-<width>.png`: an explicit `--filename` is relative to the current directory, so keep the git-ignored `.playwright-cli/` prefix) and compare it with the mockup; note the viewport used. Which servers exist and their fallbacks: `.claude/scripts/project-info.sh get "integrations#Optional tools"`; a missing server is not a blocker.

## Good practices

- Name tokens by role (surface, text-muted, action-primary) rather than by value, so a re-theme is a value change.
- Describe every component with its states, sizes, content rules, accessibility notes and a "do not" list.
- Keep one source of truth for values and generate or derive the rest; drift lists are for what has not caught up yet.
- Prefer a variant or a prop over a near-duplicate component.
- Record the reason for a deviation next to it, so it can be retired deliberately.
- Check contrast and focus styling when a colour or state token changes.
- In review mode, review against the approved board and the spec, state by state, at the same widths (a screenshot per state is the evidence); check tokens and component usage in the code, not only how it looks; rank deviations by user impact.

## Avoid

- Adding a token for a single use or copying a value inline.
- Renaming or removing a token without listing its consumers.
- Documenting what the code happens to do when the intent differs; note it as drift.
- Editing the code's UI files or the page mockups from this skill, and editing anything at all in review mode.
- In review mode: reporting taste preferences or redesign ideas as findings, reviewing against memory of the design instead of the board, or listing what the built page shares with the board.

## Docs impact

`none` in the documentation tool: the design system artifact is the record, and review mode only reports. Report the code follow-ups for the `frontend` skill per the layer-skill contract (`project-info.sh get "layer-skill-contract#Documentation impact"`).

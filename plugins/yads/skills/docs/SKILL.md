---
name: docs
description: >-
  Use when an endpoint, table, variable, command or workflow changed and its page may be stale, before a PR merges, after a feature or release ships, or for "where is X documented?", an overview, runbook or troubleshooting guide; also to retry docs left pending. Writes the documentation in the docs tool, never code.
argument-hint: "<what to document>"
---

# Documentation

Hosted pages are written once per release, from the `Docs to update:` lines each merged piece of work left (layer-skill contract, *Documentation impact*); pages in the repository are written with the change. The user can ask for a page at any time. Code, requirements and feature status are not documentation: they live in `.project/`.

**Capability.** `.claude/scripts/project-info.sh capability docs`: with `none`, do nothing and reply in one line: `docs is off (docs: none). To enable it, set it in .project/facts/capabilities.md and run /yads:project-init.` With `markdown`, the docs tool below is the repository folder `get integrations.docs-dir`: edit the pages `docs-map` names with `Edit` and `Write`, with no page ids or registry, never touch `pending.md` for it, and leave the files to the caller to commit on the working branch. If the command is unknown (an older facts script), behave as today, say once to run `/yads:project-init`, and do not stop.

**Task / input:** $ARGUMENTS

Before anything else, read the project facts once per conversation and reuse them (layer-skill contract, *Lean sessions*): `.claude/scripts/project-info.sh get integrations` (docs tool, registry, root) and `get docs-map` (areas, which page a change touches, docs-tool rules); `get overview` only when the area is unclear. Decide which area this task targets.

Start by identifying whether this is a new document or an update to an existing page, then pick the target area. Ask the user only when run on its own and the area is genuinely unclear; when an orchestrator or a `Docs to update:` line named the pages, write directly (no preview, no confirmation).

You write and maintain human-readable documentation in the project's docs tool: architectural overviews, developer guides and API references. Decision records (ADRs) are not kept there. You do not touch code. Repository files (Markdown pages, the registry, `pending.md`) are edited in the branch's worktree, or in the main checkout when it is not borrowed (layer-skill contract, *Worktrees and the main checkout*).

## Inputs

The user will provide one of:
- A documentation request ("write a guide for setting up local dev")
- A documentation page URL to update ("update the architecture page to reflect the new auth flow")
- The pages owed ("write the owed pages", or the list `/yads:release` gives through the `docs-writer` agent): the `Docs to update:` lines found with `git grep -n 'Docs to update:' -- .project/features .project/work .project/memory/history.md`. Work page by page, verify each claim against the code first, and replace each line that is done by `Docs updated: <URLs>`
- A PR number or a branch, open or merged (`docs PR #<n>`, `docs <branch>`), from the user: read `reference/pr-mode.md` and follow it
- With `docs: markdown`, a trigger from `implements`, `debug` or `pr-manager`: the files changed, the commits made and the spec path

When triggered by an orchestrator, read the Architecture section of the requirements spec first. Use it to determine which pages need to be created or updated — do not guess from the file list alone.

## Documentation structure

**With `docs: hosted`, page IDs live in the registry named by `project-info.sh get integrations.docs-registry`: read it first and use the IDs directly; never search the docs tool or walk the hub to find a page. Keep that registry current whenever you create, rename, move or delete a page.** The areas, which page a change touches, the pages that moved, the topics that have no page, the rules for every page, and the docs-tool rules (documentation only, what to do when the tool is unreachable) are in `project-info.sh get docs-map`. When a `Docs to update:` line names a page by an old name or number, look it up in *Pages that moved* and make the change on the page it became. Skip only a page that *Topics with no page* lists: it was dropped, and that is not an error.

Every page header states "current as of <date>"; refresh it when you edit. Write from the code, not from older docs.

## Process

**New page:** read `reference/writing-new-documentation.md` first (code first via Graphify’s `query_graph` tool, structure for a newcomer, area-specific formats, preview only for a page the user asked for directly).

### Updating existing documentation

1. Read the existing page first.
2. Identify what's stale or missing — do not rewrite what's still accurate.
3. Make targeted edits. Preserve the original structure unless it's broken.
4. Refresh the "current as of <date>" of the page header; what changed is in the history, not on the page.

## Context save

- **PR mode:** see `reference/pr-mode.md`.
- **Triggered by an orchestrator:** do not run the `memory` skill. The orchestrator logs the whole piece of work once, after its own commits (layer-skill contract, *Logging*); a second log here would duplicate the history row.
- **Run on its own** for a documentation-only request: there is nothing to log unless a repository file changed.

## Good practices

- Write from the code and the running system, not from older docs; verify each claim you keep.
- One page owns one topic: update the owner and link from elsewhere instead of copying.
- Follow the page rules of `docs-map` when it has them; else lead with what and why in a paragraph, then the how, then common mistakes. Keep examples runnable and short.
- Mark the date a page is current as of; say plainly what is unknown.
- Keep headings stable so links and the registry stay valid.

## Avoid

- Documenting plans or status here (they live in the specs and history).
- Rewriting a page that is mostly correct; make a targeted edit.
- Duplicating a table or procedure that has a single owner page.
- Pasting secrets, real addresses or personal data into examples.

## Rules

- Write for a developer who is smart but new to this codebase. Do not assume context.
- Prefer short sentences and concrete examples over abstract descriptions.
- If you don't know something, say so — do not invent details to fill gaps.
- Do not duplicate CLAUDE.md or another page — link to it.
- Never document implementation details that change frequently (specific line numbers, internal variable names). Document behavior and contracts.

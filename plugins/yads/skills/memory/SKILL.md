---
name: memory
description: >-
  Use after finishing and committing any piece of work, and for "log it", "remember this", "note that decision", "add a gotcha", a chore blocked for a technical reason, a stale current-state, or "what did we do about X and why?". Also compacts memory or facts grown long. Maintains `.project/memory/`.
argument-hint: "log [summary] | decision <text> | gotcha <text> | pending [add <text> | done <n> | list] | refresh | compact [memory | facts | all]"
---

# Memory — project history

**Task / input:** $ARGUMENTS

A question like "what did we do about X, and why?" is answered from `history.md` and `decisions.md` first; correct them when they turn out wrong.

`.project/memory/` is this repo's only persistent project memory (tracked in git). Never create memory files elsewhere. The feature queue and finished features (`.project/features/`: `backlog.md`, `active/`, `done/`) and the facts (`.project/facts/`) live beside it; `.project/README.md` indexes everything. Write in the folder of the branch being worked on: its worktree, or the main checkout when it is not borrowed (layer-skill contract, *Worktrees and the main checkout*). Its job is to answer **"what has been done in this project, and why"** without re-reading git or code.

| File | Purpose | Written by |
|---|---|---|
| `current-state.md` | Short "where are we now": what is released, work under way outside the backlog, open risks. Read first each session. ≤ ~1,000 tokens — rewrite, don't append, and only when one of these changed. | `refresh` |
| `deploy-notes.md` | What is still owed for work already merged: the order of a deployment, new variables, what a dev stack needs, checks by hand, questions for the owner. One bullet per feature, newest first. Read by `/yads:release` and before a deployment, not at each session. Created the first time there is something to write. | `log` |
| `history.md` | **Newest-first table of everything completed**, one row per piece of work. | `log` |
| `decisions.md` | Standing architecture/process decisions with their reason. | `decision` |
| `gotchas.md` | Environment/tooling pitfalls specific to this repo/machine. | `gotcha` |
| `pending.md` | Actions that could not be done for a technical reason (docs tool unreachable, tool or credential missing, runner down) and must be retried. A list of *blocked chores*, not a backlog of features. | `pending` |
| `../features/done/` | Finished features: `.project/features/done/<id>-<slug>/` (spec, `result.md` with its follow-ups), moved there by `/yads:implements`. No per-session write-ups. | `/yads:implements` |
| `../README.md` | Index of `.project/` (memory, facts, features). One line per area. | when areas are added |

## `log` — record completed work (the main mode)

Run this when a unit of work is **finished and committed** (not mid-way, not for pure Q&A). Other skills call it as their last step. If this skill is already loaded in the conversation, follow it from the context instead of calling it again (layer-skill contract, *Lean sessions*).

1. Gather facts, don't recall from memory: `git log --format='%h %ad %s' --date=short` since the newest row in `history.md` (and `git status` for what is uncommitted). If the task input above contains a summary, use it as the starting point.
2. Group commits into **one row per logical piece of work** — not one per commit. Skip commits that only fix a typo inside work that is already logged.
3. Insert the row(s) **directly under the table header of `.project/memory/history.md`** (newest first):
   `| YYYY-MM-DD | Title (≤ 8 words) | What was done | \`hash\` or \`hash..hash\`, PR #, or \`features/done/<id>-<slug>\` |`
   - **Work with a write-up** (a backlog feature's `result.md`, a `debug` note): one sentence, the outcome, at most 25 words, with the folder or note in the Refs column. The detail is there and is not repeated here.
   - **Work without one:** 1–3 sentences: outcome first, then the non-obvious part (a trade-off, a bug found along the way, a deliberate omission), the key files, a "not yet run against X" when true, and the `Docs to update:` line when a hosted page must change (layer-skill contract, *Documentation impact*).
   - Use the date the work landed (commit date), absolute, never "today". Write for someone who wasn't there.
4. If the work changed any of the following, update that file too: a standing decision → `decisions.md`; a new pitfall → `gotchas.md`; what a deployment or a dev stack needs because of it, a check by hand still open, a question for the owner → one bullet at the top of its section in `deploy-notes.md`, short, with the feature's `result.md` for the detail; a release or an open risk opened or closed → `current-state.md`, rewritten in the shape of `refresh`. Most work changes none of these: then the history row is the only entry. Remove a note from `deploy-notes.md` when it is done: the deployment that carries it happened, the check was made, the owner answered.
5. Report the row(s) you added in one or two lines.

## `decision <text>` / `gotcha <text>`

Append one bullet to `decisions.md` / `gotchas.md`: **bold the rule**, then why (and what was rejected, for decisions). If an existing bullet covers it, edit that bullet instead. If a decision supersedes an older one, mark the old bullet "(superseded <date>)" and link by wording, don't delete it silently.

## `pending [add <text> | done <n> | list]`

`.project/memory/pending.md` is the list of actions that **could not be done for a technical reason** and need retrying: a documentation page not updated because the MCP was down, a command that needs a credential, a runner outage. It is not for features (`backlog.md`) or ideas.

- `add`: append one row `| n | date | action (what exactly must be done, where) | blocked by | origin (feature/PR/commit) |`. The action must be executable by someone who wasn't there. No secrets or PII.
- `done <n>`: after doing it, move the row to the *Done* table with the date; don't delete it silently.
- `list`: print the open rows.
- At the start of a session or `/yads:implements` run, open items whose blocker may have cleared are retried first.

## `refresh`

Rewrite `current-state.md` from reality, in this fixed shape and nothing more: what is released and what waits on the integration branch, work started outside the backlog and its branch, and at most five open risks that affect what to do next. Leave out what a command answers at once (the current branch, unpushed commits, open PRs, the next backlog item, the count of `pending.md`), because each piece of work would have to rewrite it. Per-feature notes do not go here: follow-ups live in that feature's `result.md` (or `pending.md` when they are blocked chores), and what a deployment, a dev stack or the owner still has to do goes in `deploy-notes.md`; this file only points there. Keep it under about 40 lines; move anything historical to `history.md`. Update "Last updated".

## `compact [memory | facts | all]`

Shrinks the memory files (default target `memory`) or the project facts so they keep only what still changes a decision. Read `reference/compact.md` and follow it, always: check every removal against the repository first, keep every history row, every `project-info.sh get <file>.<key>` must still resolve, ask before deleting a fact file or open pending row (checks before each removal, per-target rules, finish and report). It is its own piece of work, on a `chore/<slug>` branch unless a work branch is open and can carry it; it may shorten or merge history rows but never drops a piece of work.

## Good practices

- Record the outcome first, then the non-obvious part (the trade-off, the dead end, the reason); the diff already says what changed.
- One row per logical piece of work, with a reference (commit, PR, finished-feature folder) so a reader can go deeper.
- Write for a reader who was not there and has no context: absolute dates, full names of things, no "as discussed".
- Put each fact in the file that owns it (history, decisions, gotchas, pending) and link instead of repeating.
- A decision states what was chosen, why, and what was rejected; a gotcha states the symptom, the cause and the way out.
- Keep current-state short and rewrite it; it is a snapshot, not a log.

## Avoid

- Logging mid-way work or things that are only true in this conversation.
- Storing secrets, tokens or personal data.
- Rewriting old history rows to look tidier.
- Trusting a remembered file or flag without checking it still exists.

## Rules

- History is append-mostly: fix factual errors in old rows, but don't rewrite or delete them to tidy up; the only exception is `compact`, which may shorten or merge rows but never drops a piece of work.
- Never store secrets, tokens, credentials or PII (no real emails/passwords/TOTP secrets) — the folder is committed and shared with anyone who clones the repo.
- Memory changes are committed as their own commit (`docs(memory): ...`) on the branch of the work they describe, so they merge with it; they never get a branch or PR of their own, except a `compact` run, which is its own piece of work. The Refs column cites the branch and the `done/` folder, not a PR number (unknown when the row is written).
- Don't duplicate what `CLAUDE.md`, the READMEs or the code already say; record what *happened* and what was *learned*.
- Keep each file within its purpose: no history and no per-feature notes in `current-state.md`, no open items in `history.md`, nothing already deployed or answered in `deploy-notes.md`.

## Docs impact

None: memory files are project history, not the documentation tool. A decision or pitfall that is also user-facing documentation is added there through `docs`, per `project-info.sh get docs-map`.

# `compact [memory | facts | all]`

Read by `memory` when the mode is `compact`.

Shrinks the files every session pays to read, so they keep only what still changes a decision. The default target is `memory`. Git keeps every removed line, so nothing compacted away is lost; what matters is that the files left behind are true, short, and say each thing once.

**Before you start.** `git status` must be clean apart from memory or fact files; this is its own piece of work, so do it on a `chore/<slug>` branch (`project-info.sh get git-flow`) unless a work branch is already open and the compaction can ride on it. Record the sizes (`wc -l -c` of the target files) for the report.

**Every candidate removal is checked against the repository first** (Graphify’s `query_graph` tool, `git log`, `ls`, a grep): an entry is stale only when you have seen that the file, flag, tool, service or behaviour it describes is gone or changed. When you cannot tell, keep it. Reading the whole file before editing matters here: duplicates are usually far apart.

### Target `memory` (`.project/memory/`)

- **`decisions.md`**: delete bullets already marked superseded, and bullets that the code or a later bullet now contradicts (for example a feature called "not wired up" that a finished feature has since built); fold the surviving reason into the bullet that replaced it when it is still useful. Merge bullets that state the same rule. Keep the reason and what was rejected; drop narration of how the decision was reached.
- **`gotchas.md`**: delete pitfalls whose cause is gone (the tool, mount, version or script no longer exists, or a later fix removed the symptom), and merge bullets about the same pitfall into one with symptom, cause and way out. Keep dates only where they say when something was confirmed.
- **`history.md`**: every piece of work keeps its row, because the row is the record that it happened. Shorten rows to outcome plus the non-obvious part, and cut detail that the linked `done/<id>-<slug>/result.md` or commit already holds. Merge rows only when they describe one piece of work (a feature and its follow-up fix on the same branch, a change and its same-day revert); separate features or commits on one theme keep their own short rows, so a lookup by item still finds its row. Fix rows that are factually wrong. This is the one place where rewriting old rows is allowed, and only to make them shorter or correct, never to change what they say happened.
- **`pending.md`**: drop *Done* rows older than the last release or about a month; open rows stay.
- **`current-state.md`**: run `refresh` last, so it reflects the compacted files.

### Target `facts` (`.project/facts/`)

Facts are read by every skill through `project-info.sh`, so they are compacted for correctness first and size second.

- **Find what is read before cutting.** For each fact file, grep `.claude/`, `CLAUDE.md` and `.project/README.md` for its name: every `get <file>.<key>` key and every `get <file>#<words>` heading word must still resolve afterwards. Run `project-info.sh get <spec>` for each reference you found once you are done; a reference that no longer resolves is a break, fix the fact file, not the caller.
- Delete what is no longer true of the repository (a path, command, service or page that is gone), after checking it.
- Delete history: how a fact came to be, dates of changes, "previously …" notes. It belongs in `history.md`, which most likely already has it.
- Say each fact once. When two fact files, or a fact file and `CLAUDE.md`, a README or a skill state the same thing, keep it in the owner file (the one `.project/README.md` and the callers point to) and drop or link it elsewhere.
- Keep the `key: value` lines, headings and table shapes that `project-info.sh` and the skills parse; shorten prose around them.

### Finish

Commit per target (`docs(memory): compact decisions, gotchas and history`, `docs(facts): compact …`). Report the before and after sizes per file and the entries removed with their reason in one line each (superseded by X, tool gone, duplicate of Y), so the user can object to any of them. Ask before deleting a fact file or a whole section that a skill reads, and before removing an open `pending.md` row.

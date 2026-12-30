# `consolidate [memory | facts | all]`

Read by `learn` when the input is `consolidate`.

Shrinks the files every session pays to read, so they keep only what still changes a decision. The default target is `memory`. Git keeps every removed line, so nothing removed is lost; what matters is that the files left behind are true, short, and say each thing once.

**Before you start.** `git status` must be clean apart from memory or fact files; this is its own piece of work, so do it on a `chore/<slug>` branch (`project-info.sh get git-flow`) unless a work branch is already open and this can ride on it. Record the sizes (`wc -l -c` of the target files) for the report.

**Every candidate removal is checked against the repository first** (Graphify’s `query_graph` tool, `git log`, `ls`, a grep): an entry is stale only when you have seen that the file, flag, tool, service or behaviour it describes is gone or changed. When you cannot tell, keep it. Reading the whole file before editing matters here: duplicates are usually far apart.

### Target `memory` (`.project/memory/`)

- **`decisions.md`**: delete bullets already marked superseded, and bullets that the code or a later bullet now contradicts (for example a feature called "not wired up" that a finished feature has since built); fold the surviving reason into the bullet that replaced it when it is still useful. Merge bullets that state the same rule. Keep the reason and what was rejected; drop narration of how the decision was reached.
- **`lessons.md`**: check that each rule is where its row says (`check:` the rule or test exists and runs, `facts:`, `contract:`, `standards:` and `skill:` the text is still there), and fix the row or the rule. Set `retired` when the cause is gone (the tool, version, file or script no longer exists); delete `declined` and `retired` rows older than about six months. Merge rows about one mistake: the clearest rule, the sum of `Seen`, the latest `Last`. Move a rule that a check now enforces to `check:`, and remove its text from the facts. Look at the rows seen most: a rule that keeps being broken needs a check (*It came back*). An area with more than about ten rows `here` is a sign that some belong in the facts. Finish with `lessons.sh check`.
- **Sort the rows `here`** by *Place it* of `learn`; most rows of an older setup were never sorted:
  - a **fix** (needed only when an error or a wrong state shows) → a section of `troubleshooting/<topic>.md`, with every detail that is still true, and its row goes. Pick the topics first, over all the rows, so that there are few files; more than about 15 sections in one is a sign to split it;
  - a **fact** (a port, a path, a name, a command) → the fact file that owns it, or nowhere when it is there already; its row goes, because a fact is not a lesson;
  - a **rule** stays a row, of at most 40 words (`lessons.sh check` names the longer ones). Detail that only matters after the error goes in a fix;
  - about 8 or more rules on one subject → propose a project skill (`learn`, *Many rules on one subject*);
  - an area that reads no lessons (list in `learn`, *Place it*) → the skill that would make the mistake.

  Show the user the count per kind, the topics, and what was dropped, and ask before committing. No rule changes its meaning here.
- **`troubleshooting/`**: remove a section whose tool, version or cause is gone, merge two about one cause, and make each `description` name what the file holds.
- **`gotchas.md`** (from an older version of the setup): turn each pitfall that is still true into a row of `lessons.md` or a fix (`learn`, *Place it*), and tell the user which ones you dropped and why. When the file holds nothing else, `git rm` it.
- **`history.md`**: every piece of work keeps its row, because the row is the record that it happened. Shorten rows to outcome plus the non-obvious part, and cut detail that the linked `done/<id>-<slug>/result.md` or commit already holds. Merge rows only when they describe one piece of work (a feature and its follow-up fix on the same branch, a change and its same-day revert); separate features or commits on one theme keep their own short rows, so a lookup by item still finds its row. Fix rows that are factually wrong. This is the one place where rewriting old rows is allowed, and only to make them shorter or correct, never to change what they say happened.
- **`pending.md`**: drop *Done* rows older than the last release or about a month; open rows stay.
- **`current-state.md`**: run the `memory` skill's `refresh` last, so it reflects the other files.

### Target `facts` (`.project/facts/`)

Facts are read by every skill through `project-info.sh`, so they are consolidated for correctness first and size second.

- **Find what is read before cutting.** For each fact file, grep `.claude/`, `CLAUDE.md` and `.project/README.md` for its name: every `get <file>.<key>` key and every `get <file>#<words>` heading word must still resolve afterwards. Run `project-info.sh get <spec>` for each reference you found once you are done; a reference that no longer resolves is a break, fix the fact file, not the caller.
- Delete what is no longer true of the repository (a path, command, service or page that is gone), after checking it.
- Delete history: how a fact came to be, dates of changes, "previously …" notes. It belongs in `history.md`, which most likely already has it.
- `project-contract.md` and `coding-standards.md` hold rules that lessons put there: a rule goes only when its reason is gone, and its row in `lessons.md` changes with it.
- Say each fact once. When two fact files, or a fact file and `CLAUDE.md`, a README or a skill state the same thing, keep it in the owner file (the one `.project/README.md` and the callers point to) and drop or link it elsewhere.
- Keep the `key: value` lines, headings and table shapes that `project-info.sh` and the skills parse; shorten prose around them.

### Finish

Commit per target (`docs(memory): consolidate lessons, decisions and history`, `docs(facts): consolidate …`). Report the before and after sizes per file and the entries removed with their reason in one line each (superseded by X, tool gone, duplicate of Y), so the user can object to any of them. Ask before deleting a fact file or a whole section that a skill reads, and before removing an open `pending.md` row.

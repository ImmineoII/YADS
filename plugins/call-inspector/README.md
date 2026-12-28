# call-inspector

A side pane with what the session invoked, ranked by count: skills, tool calls, MCP calls and agent spawns, under a bar with the context window in use. It was `skill-inspector` and its command `/skill-calls` before it became `call-inspector` and `/calls`.

```
Context  142k / 1M · 14%
██████████░░░░░░░░░░░░░░░░░░░░░░░░░░░░░░░░░░
7 skills · 41 tool calls · 12 MCP calls · 3 agent spawns

Skills  ×7
▾ memory ×4  slash 2 · tool 2
  ████████████░░░░░░░░░░  57%
  ▸ #1 slash t0 ~1.3k
Tools  ×41
▸ Bash ×22  main 18 · agent 4 · err 2
  ███████████░░░░░░░░░░░  54%
▸ Read ×14  main 14
  ███████░░░░░░░░░░░░░░░  34%
MCP  ×12
▸ graphify ×9  main 9
  ████████████████░░░░░░  75%
Agents  ×3
▸ Explore ×2  agent 2
  ██████████████░░░░░░░░  67%
```

`/calls` opens it, `/calls context` opens it on the context view, `/calls clear` empties the lists (the context bar keeps describing the session), `/calls stop` closes it. The toolbar holds `collapse`, `context`, `agents model`, `clear` and `close`; `/calls stop` closes the pane from any view.

## What it shows

- **Context bar:** input plus output tokens of the last completed main-loop request over the model's window, with the percentage; green below 40%, lime from 40%, amber from 60%, red from 75% (the percentage takes the bar's colour). Before the first request the track is empty; without a known window only the tokens are shown.
- **Header:** `N skills · N tool calls · N MCP calls · N agent spawns` (shortened on a narrow pane).
- **Skills:** one row per skill (`plugin:name` and `name` are one), `×N` and the triggers `slash` (typed as `/name`), `tool` (the Skill tool) or `preload`, a bar with its share of all skill invocations. Expand for its invocations (`#n`, trigger, `tN`, `~tokens`) and each for description, arguments, file and the first 12 lines of the loaded text.
- **Tools:** one row per built-in tool (`Skill` and `Agent` calls are counted in their own sections): `×N`, `main` or `agent` caller counts, `err N` and `denied N`, a share bar. Expand for the calls, then for what a call did: the value of its main argument (the `Bash` command, the file path of `Read`/`Edit`/`Write`, the `Grep`/`Glob` pattern and path, the URL or query; for other tools, MCP included, only an identifying argument such as `query`, `url`, `path`, `name` or `id`, never a body or content field), up to 400 characters with credentials masked (`Bearer …`, `…TOKEN=`/`…PASSWORD=`/`…SECRET=`, `--password`/`--token`, `-p…`, `-u user:…`, passwords in URLs, `gh*_`/`sk-`/`AKIA` keys, JWTs), and the other arguments by **name** only (an `Edit`'s old and new text are never kept). The masking covers credentials, not personal data: an e-mail in a command or query is shown as typed.
- **MCP:** one row per server with the same figures; expand for its tools, then their calls.
- **Agents:** one row per agent type with how it was started (`agent`, `fork`, `teammate`, `workflow`) and a share bar; expand for each spawn (description, model, effort, a `routed` marker when the table filled one, `tN`) and then its model, effort, background flag, parent and the first lines of its prompt.
- Every section is ordered by count (ties by name); `tN` is the number of main-loop requests seen when it happened, `~` marks estimated tokens (about 4 characters a token), and `#n` is numbered per kind.

Every hook passes its event on unchanged (nothing is denied; the context view only reads `$.session.usage` and `$.session.messages`), except that a subagent spawn may get a `model` and an `effort` from the routing table. The only thing written to disk is `.project/facts/model-routing.md`, and only when a value is pressed in the agents-model view (below). Only a call's main argument value reaches the pane (masked, in memory, gone with the session or a reload); other argument values and results never do, and no prompt text is kept.

## Context view

The `context` button (or `/calls context`) replaces the lists with what fills the context window; the top context bar and header stay. The toolbar is `collapse`, `back` and `close`.

```
Context  142k / 1M · 14%
■ ■ ■ ■ ■ ■ ■ ■ ■ ■
■ ■ ■ ◆ □ □ □ □ □ ▨      10 by 10 squares (20 by 10 from a 1M window, 5 wide on a pane body under 40 columns)
...
■ System prompt                  ~3.0k   1.5%
▸ ■ Memory files                ~15.0k   7.5%
□ Free space                   ~110k   55.0%
▨ Autocompact buffer            ~20.0k  10.0%
◆ auto-compact at ~180k
live 61k (top bar) · breakdown ~70.0k / 200k
```

- **Matrix:** every square is the same share of the window, filled left to right, top to bottom in legend order; Free space is dim empty squares, the Autocompact buffer dim hatched squares, and `◆` marks where auto-compaction runs when the engine reports it. Squares are allotted by largest remainder so they add up exactly, and a category above 0 tokens always gets at least one square. The figures never come from the squares.
- **Legend**, in this order, rows at 0 tokens hidden (except Free space): System prompt; System tools (built-in); MCP tool schemas; Custom agents; Skills listing; Slash commands; Memory files; then the Messages parts Your prompts; Assistant replies (text and thinking); Tool results (built-in); MCP results; Skill expansions; Agent results; Other; then Free space and Autocompact buffer. Each row: a square in the category colour, the name, `~tokens` and the share of the window. The name and numbers carry the meaning, never the colour alone.
- **Expand a row** (press it; again collapses; `collapse` closes all; open rows persist across refreshes) to its items ranked by tokens: Memory files by path; MCP tool schemas by server then tool; Skills listing by skill; Custom agents by type; Tool results by tool; MCP results by server; Skill expansions by skill.
- **Estimate:** the fixed rows are the engine's `summary` breakdown (the same local estimate `/context` shows). The Messages total is split by walking the transcript once per refresh, with about 4 characters a token (flagged `~`): user text is Your prompts (less the skill expansions the ledger holds), assistant text and tool-call arguments are Assistant replies, tool results are placed by the tool that made them. If the parts overshoot the Messages figure they are scaled down to it; Other holds the rest and is never negative. Message text is measured by length and never stored or shown.
- **Refresh:** only while the view is open: when it opens, after every completed main-loop request and after `/compact`. Closed, no breakdown is requested. Before the first response, without a bound session or if the call fails, the view says `no context data yet`.
- **Footer:** the breakdown's total is an estimate that need not equal the live window, so the footer shows the top bar's live figure next to the breakdown's own total; nothing is scaled to hide the difference.
- **Colours** (fixed, one per category): System prompt `#e06c6c`, System tools `#d9875f`, MCP tool schemas `#d9a65f`, Custom agents `#e6d36a`, Skills listing `#8fd96a`, Slash commands `#4fbf8f`, Memory files `#5fc7c7`, Your prompts `#8fb4d9`, Assistant replies `#6f8ff0`, Tool results `#9a7ff0`, MCP results `#b48fd9`, Skill expansions `#d98fc8`, Agent results `#e06ca0`, Other `#c9c9c9`, Free space `#6b6b6b` (dim), Autocompact buffer `#8a6f4f` (dim). The context-bar bands are unchanged.
- `back` returns to the lists as they were; `/calls clear` and a new session open the usual view.

## Model routing

`.project/facts/model-routing.md` has a Claude routing table, `Agent type | Model | Effort`, one row per agent type (a row such as `ci-triage` also covers `yads:ci-triage`, the `yads` plugin's agent, unless that has a row of its own with a value); every row starts as `default` / `default`, which changes nothing. When a subagent starts as a plain `agent` and its row names a model (`haiku`, `sonnet`, `opus`, `fable`) and/or an effort (`low`, `medium`, `high`, `xhigh`, `max`), the mod fills that field if the spawn did not set it; a model or effort the spawn names always wins, forks, teammates, workflow agents and types with no row are untouched, and a spawn is never blocked. The file is read at every spawn, so an edit applies to the next one. A bad row (unknown value) or an unreadable table is ignored with one notice per session. The model is filled in the `agent.spawn` hook; effort is not a field of that event, so it is filled on the Agent tool call (`tool.call`) from the same table. Only the agent type, start kind, model and effort are used; no prompt text is kept for routing. `/calls` shows model, effort and `routed` on each spawn.

## Agents model view

The `agents model` button replaces the lists with one row per agent type: every row of the routing table in file order, then any agent type spawned this session that no row covers (`default` / `default`). The context bar and header stay. Each row has two buttons, `model <value>` and `effort <value>`:

```
Agents model  ×4
test-runner   model haiku    effort low
Explore       model haiku    effort low
Zed           model default  effort default
[back] [close]
press a value to cycle it · applies to the next spawn
```

- Pressing a model moves it along `default → haiku → sonnet → opus → fable → default`; pressing an effort along `default → low → medium → high → xhigh → max → default`. They cycle independently.
- A press reads `.project/facts/model-routing.md` again, changes that one cell and writes the file back with the table re-aligned to its widest cell; the rest of the file is untouched, and a type with no row gets a new row at the end of the table. The value written always comes from the two cycles. The next spawn uses it (the table is read at each spawn) and `/calls` marks it `routed`. The change shows in `git diff`.
- An unknown value in the file is shown as its raw text with `(invalid)`; pressing it sets `default`.
- If the file cannot be read, has no table, or the write fails, nothing is written, the view keeps its previous values and one toast names the problem.
- `back` returns to the usual lists as they were; `/calls clear` and a new session open the usual view.

## Options

`pluginConfigs["call-inspector@yads"].options`: `columns` (56), `maxEntries` (200 entries kept in each of the four lists, oldest dropped first), `openOnStart` (false).

## Tests

```sh
claude plugin test plugins/call-inspector
```

Needs Claude Code 2.1.287+ (`skill.prompt`, `agent.spawn` and `tool.call` events). To try it for one session from a clone: `claude --plugin-dir plugins/call-inspector`.

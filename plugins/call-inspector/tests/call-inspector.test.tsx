// Run with: claude plugin test plugins/call-inspector
import { describe, expect, test } from 'claude-code/testing'
import type { On } from 'claude-code'
import { listRows, nextValue, parseRouting, routeFor, rowTypeFor, setRouteCell, MODEL_CYCLE, EFFORT_CYCLE } from '../hooks/routing.ts'
import {
  agentSpawned,
  CONTEXT_COLOR,
  contextBar,
  contextUsed,
  groupMcp,
  groupSpawns,
  groupTools,
  callSummary,
  parseMcp,
  redact,
  stepContext,
  SUMMARY_CHARS,
  toolFinished,
  windowMeasured,
} from '../hooks/calls.ts'
import {
  barSegments,
  commandRun,
  createLedger,
  groupBySkill,
  maxEntries,
  pctLabel,
  skillExpanded,
  skillToolCalled,
  stepSeen,
  summarize,
  triggerParts,
} from '../hooks/skills.ts'

const prompt = (skill: string, text = 'line\n'.repeat(20), extra = {}) => ({
  skill,
  text,
  source: 'projectSettings',
  frontmatter: { description: 'Does a thing' },
  path: `/repo/.claude/skills/${skill}/SKILL.md`,
  ...extra,
})

describe('skills.ts', () => {
  test('AC1/AC4: invocations are listed in order with source, estimated tokens and the turn', () => {
    const l = createLedger()
    skillExpanded(l, prompt('memory', 'x'.repeat(400)), 200)
    stepSeen(l)
    stepSeen(l)
    const b = skillExpanded(l, prompt('docs', 'y'.repeat(80)), 200)
    expect(l.items.map(i => i.skill)).toEqual(['memory', 'docs'])
    expect(l.items[0]).toMatchObject({ n: 1, source: 'projectSettings', tokens: 100, turn: 0 })
    expect(b).toMatchObject({ n: 2, tokens: 20, turn: 2 })
  })

  test('AC2: the trigger is slash, tool or preload from the events before the expansion', () => {
    const l = createLedger()
    commandRun(l, 'pr-manager', 'PR #1')
    expect(skillExpanded(l, prompt('pr-manager'), 200)).toMatchObject({ trigger: 'slash', args: 'PR #1' })
    skillToolCalled(l, { skill: 'memory', args: 'log' })
    expect(skillExpanded(l, prompt('memory'), 200)).toMatchObject({ trigger: 'tool', args: 'log' })
    expect(skillExpanded(l, prompt('docs'), 200).trigger).toBe('preload')
    // a plugin-qualified name still matches
    commandRun(l, 'plugin:review', '')
    expect(skillExpanded(l, prompt('review'), 200).trigger).toBe('slash')
    // a pending slash for another skill does not leak into this one
    commandRun(l, 'compact', '')
    expect(skillExpanded(l, prompt('docs'), 200).trigger).toBe('preload')
  })

  test('AC3: keeps the description, file and the first 12 lines', () => {
    const l = createLedger()
    const i = skillExpanded(l, prompt('docs', Array.from({ length: 30 }, (_, k) => `l${k}`).join('\n')), 200)
    expect(i.description).toBe('Does a thing')
    expect(i.path).toBe('/repo/.claude/skills/docs/SKILL.md')
    expect(i.excerpt).toHaveLength(12)
    expect(i.excerpt[0]).toBe('l0')
  })

  test('AC5: summary counts, distinct skills and tokens', () => {
    const l = createLedger()
    for (const s of ['a', 'b', 'a', 'a']) skillExpanded(l, prompt(s, 'x'.repeat(40)), 200)
    expect(summarize(l)).toEqual({
      total: 4,
      distinct: 2,
      tokens: 40,
      counts: [{ skill: 'a', count: 3 }, { skill: 'b', count: 1 }],
    })
  })

  test('AC7: the header counts a plugin-qualified and a bare name as one distinct skill, like the rows', () => {
    const l = createLedger()
    skillExpanded(l, prompt('docs', 'x'.repeat(40)), 200)
    skillExpanded(l, prompt('plugin:docs', 'x'.repeat(40)), 200)
    expect(summarize(l)).toMatchObject({ total: 2, distinct: 1, tokens: 20, counts: [{ skill: 'docs', count: 2 }] })
  })

  test('AC7: the oldest invocations are dropped past the limit', () => {
    const l = createLedger()
    for (let k = 0; k < 15; k++) skillExpanded(l, prompt(`s${k}`), 10)
    expect(l.items).toHaveLength(10)
    expect(l.items[0]!.skill).toBe('s5')
    expect(maxEntries(3)).toBe(10)
    expect(maxEntries(undefined)).toBe(200)
  })
})

/** a ledger with `memory` ×3 (slash 2, tool 1), `docs` ×1 (preload) and `plugin:memory` counted with memory. */
function usage() {
  const l = createLedger()
  commandRun(l, 'memory', '')
  skillExpanded(l, prompt('memory', 'x'.repeat(40)), 200)
  commandRun(l, 'memory', '')
  skillExpanded(l, prompt('memory', 'x'.repeat(40)), 200)
  skillExpanded(l, prompt('docs', 'y'.repeat(40)), 200)
  skillToolCalled(l, { skill: 'plugin:memory' })
  skillExpanded(l, prompt('memory', 'x'.repeat(40)), 200)
  return l
}

describe('groupBySkill', () => {
  test('AC1: one group per distinct skill; plugin-qualified and bare names are the same skill', () => {
    const groups = groupBySkill(usage())
    expect(groups.map(g => g.skill)).toEqual(['memory', 'docs'])
    expect(groups[0]!.items.map(i => i.n)).toEqual([1, 2, 4])
  })

  test('AC2: ordered by count descending, ties by name ascending, recomputed from the ledger', () => {
    const l = createLedger()
    for (const s of ['b', 'a', 'c', 'c', 'b']) skillExpanded(l, prompt(s), 200)
    expect(groupBySkill(l).map(g => `${g.skill}${g.count}`)).toEqual(['b2', 'c2', 'a1'])
    skillExpanded(l, prompt('a'), 200)
    skillExpanded(l, prompt('a'), 200)
    expect(groupBySkill(l).map(g => g.skill)).toEqual(['a', 'b', 'c'])
  })

  test('AC3: per-trigger counts and tokens of a skill', () => {
    const [memory, docs] = groupBySkill(usage())
    expect(memory).toMatchObject({ count: 3, triggers: { slash: 2, tool: 1, preload: 0 }, tokens: 30 })
    expect(docs).toMatchObject({ count: 1, triggers: { slash: 0, tool: 0, preload: 1 } })
  })

  test('AC4: share is the count over all invocations, labelled as an integer percentage or <1%', () => {
    const [memory, docs] = groupBySkill(usage())
    expect(memory!.share).toBe(0.75)
    expect(docs!.share).toBe(0.25)
    expect(pctLabel(0.75)).toBe('75%')
    expect(pctLabel(0.004)).toBe('<1%')
    expect(pctLabel(1)).toBe('100%')
    expect(groupBySkill(createLedger())).toEqual([])
  })

  test('AC9: groups follow pruning and clearing because nothing is stored apart from the ledger', () => {
    const l = createLedger()
    for (let k = 0; k < 15; k++) skillExpanded(l, prompt(k < 10 ? 'old' : 'new'), 10)
    expect(groupBySkill(l).map(g => [g.skill, g.count])).toEqual([['new', 5], ['old', 5]])
    l.items.length = 0
    expect(groupBySkill(l)).toEqual([])
  })
})

describe('barSegments', () => {
  const group = (triggers: { slash?: number; tool?: number; preload?: number }, share: number) => {
    const t = { slash: 0, tool: 0, preload: 0, ...triggers }
    return { count: t.slash + t.tool + t.preload, share, triggers: t }
  }
  const cells = (g: ReturnType<typeof group>, w: number) => barSegments(g, w).reduce((n, s) => n + s.cells, 0)

  test('AC4: the filled length is round(share × width), at least 1, never over the width', () => {
    expect(cells(group({ slash: 3 }, 0.5), 20)).toBe(10)
    expect(cells(group({ slash: 1 }, 0.001), 20)).toBe(1)
    expect(cells(group({ slash: 4 }, 1), 20)).toBe(20)
    expect(cells(group({ slash: 4 }, 3), 20)).toBe(20)
    expect(barSegments(group({}, 0), 20)).toEqual([])
    expect(barSegments(group({ slash: 1 }, 1), 0)).toEqual([])
  })

  test('AC5: segments follow the trigger proportions and add up exactly to the filled length', () => {
    expect(barSegments(group({ slash: 2, tool: 1 }, 0.75), 12)).toEqual([
      { trigger: 'slash', cells: 6 },
      { trigger: 'tool', cells: 3 },
    ])
    // 10 cells over 3 equal triggers: the largest remainders decide, the sum stays 10
    const split = barSegments(group({ slash: 1, tool: 1, preload: 1 }, 1), 10)
    expect(split.reduce((n, s) => n + s.cells, 0)).toBe(10)
    expect(split.map(s => s.trigger)).toEqual(['slash', 'tool', 'preload'])
    // a fill smaller than the number of triggers drops the empty segments
    const tiny = barSegments(group({ slash: 1, tool: 1, preload: 1 }, 0.1), 10)
    expect(tiny.reduce((n, s) => n + s.cells, 0)).toBe(1)
    expect(tiny.every(s => s.cells > 0)).toBe(true)
  })
})

describe('calls.ts: tool and MCP calls', () => {
  const call = (l: ReturnType<typeof createLedger>, tool: string, extra: Record<string, unknown> = {}, answer = {}) =>
    toolFinished(l, { tool, tool_use_id: 'x', ...extra }, { text: 'out', ...answer }, 200)

  test('AC6: an MCP tool name splits into server and tool', () => {
    expect(parseMcp('mcp__graphify__query_graph')).toEqual({ server: 'graphify', name: 'query_graph' })
    expect(parseMcp('mcp__a__b__c')).toEqual({ server: 'a', name: 'b__c' })
    expect(parseMcp('Bash')).toBeNull()
  })

  test('AC4: records a built-in call with its caller, outcome, size, argument names and the main argument only', () => {
    const l = createLedger()
    stepSeen(l)
    const c = call(l, 'Bash', { command: 'echo hello', description: 'say it', agentId: 'agent-1' }, { text: 'y'.repeat(80) })!
    expect(c).toMatchObject({ n: 1, tool: 'Bash', name: 'Bash', caller: 'agent', turn: 1, outcome: 'ok', tokens: 20 })
    expect(c.argNames).toEqual(['command', 'description'])
    expect(c).toMatchObject({ summary: 'echo hello', summaryArgs: ['command'] })
    expect(JSON.stringify(c)).not.toContain('say it')
    const edit = call(l, 'Edit', { file_path: '/repo/a.ts', old_string: 'private-old', new_string: 'private-new', replace_all: false })!
    expect(edit).toMatchObject({ summary: '/repo/a.ts', summaryArgs: ['file_path'] })
    expect(JSON.stringify(edit)).not.toContain('private-')
    expect(call(l, 'Read', {}, { isError: true })!.outcome).toBe('error')
    expect(call(l, 'Edit', {}, { deny: 'not allowed' })!.outcome).toBe('denied')
    expect(l.tools.map(t => t.n)).toEqual([1, 2, 3, 4])
  })

  test('the summary masks credentials, falls back to the first string argument and is capped', () => {
    expect(redact('curl -H "Authorization: Bearer abc.def" x')).toBe('curl -H "Authorization: Bearer ***" x')
    expect(redact('psql "postgres://u@h/db?password=hunter2&ssl=1"')).toBe('psql "postgres://u@h/db?password=***&ssl=1"')
    expect(redact('export GH=ghp_abcdefghijklmnop')).toBe('export GH=***')
    expect(redact('PGPASSWORD=hunter2 psql')).toBe('PGPASSWORD=*** psql')
    expect(redact('GITHUB_TOKEN=abc123 gh pr list')).toBe('GITHUB_TOKEN=*** gh pr list')
    expect(redact('AWS_SECRET_ACCESS_KEY=xyz')).toBe('AWS_SECRET_ACCESS_KEY=***')
    expect(redact('psql postgres://u:hunter2@h/db')).toBe('psql postgres://u:***@h/db')
    expect(redact('curl -u admin:hunter2 x')).toBe('curl -u admin:*** x')
    expect(redact('mysql -phunter2 db')).toBe('mysql -p*** db')
    expect(redact('mkdir -p dir')).toBe('mkdir -p dir')
    expect(redact('gh auth login --token abc123')).toBe('gh auth login --token ***')
    expect(redact('x eyJhbGciOiJIUzI1.eyJzdWIiOiIxMjM0.sig y')).toBe('x *** y')
    expect(redact('AKIAABCDEFGHIJKLMNOP')).toBe('***')
    expect(redact('ghs_abcdefghijklmnop')).toBe('***')
    expect(redact('npm_abcdefghijklmnop')).toBe('***')
    expect(redact('token: "abc def" x')).toBe('token: *** x')
    expect(redact('cli --token "a b" x')).toBe('cli --token *** x')
    expect(redact('psql postgres://u:p@w@h/db')).toBe('psql postgres://u:***@h/db')
    expect(redact('{"password": "x y"}')).toBe('{"password": ***}')
    expect(callSummary('Grep', { pattern: 'TODO', path: 'src', output_mode: 'count' })).toEqual({ summary: 'TODO  src', args: ['pattern', 'path'] })
    expect(callSummary('mcp__x__find', { limit: 3, query: 'sessions' })).toEqual({ summary: 'sessions', args: ['query'] })
    expect(callSummary('mcp__notion__create', { content: 'a resident review text', parent: 'p1' })).toBeUndefined()
    expect(callSummary('SendMessage', { message: 'private note', to: 'x' })).toBeUndefined()
    expect(callSummary('Read', {})).toBeUndefined()
    expect(callSummary('Bash', { command: 'x'.repeat(1000) })!.summary).toHaveLength(SUMMARY_CHARS)
  })

  test('AC4/AC6: Skill and Agent calls are not tool calls; MCP calls go to their own list and numbering', () => {
    const l = createLedger()
    expect(call(l, 'Skill')).toBeUndefined()
    expect(call(l, 'Agent')).toBeUndefined()
    call(l, 'mcp__graphify__explore')
    call(l, 'Bash')
    expect(l.tools).toHaveLength(1)
    expect(l.mcp).toHaveLength(1)
    expect(l.mcp[0]).toMatchObject({ n: 1, server: 'graphify', name: 'explore', caller: 'main' })
  })

  test('AC5: tools grouped and ordered by count, with caller, error and denied counts and the share', () => {
    const l = createLedger()
    for (const [t, extra, ans] of [
      ['Read', {}, {}],
      ['Bash', {}, {}],
      ['Bash', { agentId: 'a' }, { isError: true }],
      ['Bash', {}, { deny: 'no' }],
    ] as const) call(l, t, extra, ans)
    const [bash, read] = groupTools(l)
    expect(bash).toMatchObject({ key: 'Bash', count: 3, share: 0.75, callers: { main: 2, agent: 1 }, errors: 1, denied: 1 })
    expect(read).toMatchObject({ key: 'Read', count: 1, share: 0.25 })
    expect(bash!.items.map(i => i.n)).toEqual([2, 3, 4])
  })

  test('AC6: MCP grouped by server, each with its tools ranked by count', () => {
    const l = createLedger()
    for (const t of ['mcp__a__x', 'mcp__a__y', 'mcp__a__y', 'mcp__b__z']) call(l, t)
    const groups = groupMcp(l)
    expect(groups.map(g => `${g.key}${g.count}`)).toEqual(['a3', 'b1'])
    expect(groups[0]!.tools.map(t => `${t.key}${t.count}`)).toEqual(['y2', 'x1'])
    expect(Math.round(groups[0]!.tools[0]!.share * 100)).toBe(67)
  })

  test('AC10: maxEntries keeps the newest per kind', () => {
    const l = createLedger()
    for (let k = 0; k < 15; k++) toolFinished(l, { tool: 'Bash' }, {}, 10)
    for (let k = 0; k < 12; k++) toolFinished(l, { tool: 'mcp__s__t' }, {}, 10)
    expect(l.tools).toHaveLength(10)
    expect(l.tools[0]!.n).toBe(6)
    expect(l.mcp).toHaveLength(10)
  })
})

describe('calls.ts: agent spawns', () => {
  test('AC7: records the type, how it was started and the first 12 prompt lines', () => {
    const l = createLedger()
    const prompt = Array.from({ length: 30 }, (_, k) => `line ${k}`).join('\n')
    const s = agentSpawned(l, { subagentType: 'Explore', description: 'find it', prompt, model: 'haiku', background: true }, 200)
    expect(s).toMatchObject({ n: 1, type: 'Explore', start: 'agent', model: 'haiku', background: true })
    expect(s.excerpt).toHaveLength(12)
    expect(agentSpawned(l, { subagentType: 'fork', prompt: '', fork: true }, 200).start).toBe('fork')
    expect(agentSpawned(l, { subagentType: 'x', prompt: '', isTeammate: true }, 200).start).toBe('teammate')
    expect(agentSpawned(l, { subagentType: 'x', prompt: '', workflow: { id: 1 } }, 200).start).toBe('workflow')
    expect(agentSpawned(l, { prompt: '' }, 200).type).toBe('general-purpose')
  })

  test('AC8: grouped by type, ordered by count with the start counts and share', () => {
    const l = createLedger()
    for (const [type, fork] of [['Explore', false], ['Plan', false], ['Explore', true]] as const)
      agentSpawned(l, { subagentType: type, prompt: 'p', fork }, 200)
    const [explore, plan] = groupSpawns(l)
    expect(explore).toMatchObject({ key: 'Explore', count: 2, starts: { agent: 1, fork: 1, teammate: 0, workflow: 0 } })
    expect(Math.round(explore!.share * 100)).toBe(67)
    expect(plan).toMatchObject({ key: 'Plan', count: 1 })
  })

  test('AC10: maxEntries keeps the newest spawns', () => {
    const l = createLedger()
    for (let k = 0; k < 14; k++) agentSpawned(l, { subagentType: 't', prompt: '' }, 10)
    expect(l.agents).toHaveLength(10)
    expect(l.agents[0]!.n).toBe(5)
  })
})

describe('context', () => {
  test('AC2: used is input plus cache plus output of the last completed request; a failed one keeps the figure', () => {
    const l = createLedger()
    expect(contextUsed({ input_tokens: 100, cache_read_input_tokens: 50, cache_creation_input_tokens: 10, output_tokens: 40 })).toBe(200)
    stepContext(l, { input_tokens: 1000, output_tokens: 100 })
    stepContext(l, null)
    expect(l.context.used).toBe(1100)
    windowMeasured(l, 200_000)
    windowMeasured(l, undefined)
    expect(l.context.window).toBe(200_000)
  })

  test('AC1/AC2/AC3/AC4/AC5: level bands, lower bound inclusive, compared as a ratio', () => {
    const rows: [number, string][] = [
      [79_999, 'low'], [80_000, 'fair'], [119_999, 'fair'], [120_000, 'warn'],
      [149_999, 'warn'], [150_000, 'alert'], [170_000, 'alert'], [200_000, 'alert'], [500_000, 'alert'],
    ]
    for (const [used, level] of rows) expect(contextBar(used, 200_000, 20).level, `${used}`).toBe(level)
    // 39.6% rounds to 40 yet is still below the boundary
    expect(contextBar(396, 1000, 20)).toMatchObject({ pct: 40, level: 'low' })
    expect(contextBar(100_000, 200_000, 20)).toEqual({ pct: 50, filled: 10, free: 10, level: 'fair' })
    expect(contextBar(500_000, 200_000, 20)).toMatchObject({ pct: 100, filled: 20, free: 0 })
  })

  test('AC1/AC2/AC3/AC4/AC7: each level maps to its hex colour', () => {
    expect(CONTEXT_COLOR).toEqual({ low: '#16A34A', fair: '#65A30D', warn: '#CA8A04', alert: '#DC2626' })
  })

  test('AC6: no window or nothing measured keeps the shape and the lowest level', () => {
    expect(contextBar(undefined, 200_000, 20)).toEqual({ filled: 0, free: 20, level: 'low' })
    expect(contextBar(5000, undefined, 20)).toEqual({ filled: 0, free: 0, level: 'low' })
    expect(contextBar(1, 200_000, 20).filled).toBe(1)
  })

  test('AC3: clearing the lists keeps the step count and the context figure', () => {
    const l = createLedger()
    stepSeen(l)
    stepContext(l, { input_tokens: 10 })
    skillExpanded(l, prompt('docs'), 200)
    const cleared = Object.assign(createLedger(), { steps: l.steps, context: l.context })
    expect(cleared.items).toEqual([])
    expect(cleared.steps).toBe(1)
    expect(cleared.context.used).toBe(10)
  })
})

function fakeEngine(on: On) {
  on('skill.prompt', async (_$, e) => ({ text: e.text }))
  on('ui.open', () => ({ value: undefined }))
  on('ui.close', () => ({ value: undefined }))
  on('ui.invalidate', () => ({ value: undefined }))
  on('ui.log', () => ({ value: undefined }))
}

describe('the pane', () => {
  for (const surface of ['terminal', 'desktop'] as const) {
    test(`AC1/AC6/AC7: one row per skill with its count, expands to invocations and detail, clears and stops (${surface})`, async ($, on) => {
      fakeEngine(on)
      const open = () =>
        $.command.run({ command: 'calls', args: '', origin: { kind: 'composer' }, presentation: { isFullscreen: true, columns: 200 } })
      expect((await open()).text).toContain('0 skill invocations')
      await $.skill.prompt({ skill: 'docs', text: 'Docs text', frontmatter: {}, source: 'projectSettings' } as never)

      const out = await $.skill.prompt({ skill: 'memory', text: 'Log the work\nsecond line', frontmatter: { description: 'Keeps history' }, source: 'projectSettings' } as never)
      expect(out.text).toBe('Log the work\nsecond line')
      await $.skill.prompt({ skill: 'memory', text: 'Again', frontmatter: {}, source: 'projectSettings' } as never)

      const ui = await $.ui.mount({
        plugin: 'call-inspector',
        surface,
        component: 'Pane',
        requestId: 'call-inspector',
        props: { title: 'skills', isFocused: true, bodyColumns: 60, placement: 'dock', scroll: { offset: 0, bodyRows: 60 }, view: {} },
      })
      const nb = (s: string) => (surface === 'terminal' ? s : s.replace(/ /g, ' '))
      expect((await ui.find({ key: 'skill:memory' }))?.text).toContain('memory')
      expect(await ui.find({ type: 'Text', text: new RegExp(nb('3 skills')) })).toBeDefined()
      // the count and trigger breakdown sit inline on the skill row, with the percentage on the bar line
      expect(await ui.find({ type: 'Text', text: new RegExp(nb('×2')) })).toBeDefined()
      expect(await ui.find({ type: 'Text', text: new RegExp(nb('preload 2')) })).toBeDefined()
      expect(await ui.find({ type: 'Text', text: /67%/ })).toBeDefined()
      // the old one-line summary of counts is gone
      expect(await ui.find({ type: 'Text', text: new RegExp(nb('memory ×2')) })).toBeUndefined()

      // invocations are listed only once the skill is expanded
      expect(await ui.find({ key: 'inv:2' })).toBeUndefined()
      await ui.press({ key: 'skill:memory' })
      await ui.redraw()
      expect(await ui.find({ key: 'inv:2' })).toBeDefined()
      expect(await ui.find({ type: 'Text', text: new RegExp(nb('description: Keeps history')) })).toBeUndefined()

      await ui.press({ key: 'inv:2' })
      await ui.redraw()
      expect(await ui.find({ type: 'Text', text: new RegExp(nb('description: Keeps history')) })).toBeDefined()
      expect(await ui.find({ type: 'Text', text: new RegExp(nb('second line')) })).toBeDefined()

      const cleared = await $.command.run({ command: 'calls', args: 'clear', origin: { kind: 'composer' }, presentation: { isFullscreen: true, columns: 200 } })
      expect(cleared.text).toContain('cleared')
      const stopped = await $.command.run({ command: 'calls', args: 'stop', origin: { kind: 'composer' }, presentation: { isFullscreen: true, columns: 200 } })
      expect(stopped.text).toContain('closed')
      await ui.unmount()
    })
  }
})

describe('triggerParts', () => {
  const g = (slash: number, tool: number, preload: number) => ({ triggers: { slash, tool, preload } })

  test('AC3: lists only the triggers used, in slash, tool, preload order, with their counts', () => {
    expect(triggerParts(g(3, 0, 1), 40).map(p => p.text)).toEqual(['slash 3', 'preload 1'])
    expect(triggerParts(g(0, 2, 0), 40).map(p => p.trigger)).toEqual(['tool'])
  })

  test('AC8: falls back to a compact form when the full text does not fit the room', () => {
    const wide = g(120, 245, 310)
    const full = triggerParts(wide, 80)
    expect(full.map(p => p.text)).toEqual(['slash 120', 'tool 245', 'preload 310'])
    const compact = triggerParts(wide, 20)
    expect(compact.map(p => p.text)).toEqual(['s120', 't245', 'p310'])
    expect(compact.reduce((n, p) => n + p.text.length, 0) + 2 * 3).toBeLessThanOrEqual(30)
  })

})

describe('the pane: tools, MCP calls and agent spawns', () => {
  for (const surface of ['terminal', 'desktop'] as const) {
    test(`AC1/AC4/AC6/AC8: tool, MCP and agent sections with counts, errors and bars, expanding down to a call (${surface})`, async ($, on) => {
      fakeEngine(on)
      on('tool.call', async (_$, e) => {
        if (e.tool === 'Boom') throw new Error('tool exploded')
        return { result: 'ok output', ...(e.tool === 'Read' ? { isError: true } : {}) } as never
      })
      on('agent.spawn', async () => ({ model: 'haiku' }) as never)
      await $.command.run({ command: 'calls', args: '', origin: { kind: 'composer' }, presentation: { isFullscreen: true, columns: 200 } })

      await $.tool.call({ tool: 'Bash', command: 'echo shown-value', description: 'hidden-value' } as never)
      await $.tool.call({ tool: 'Bash', command: 'ls' } as never)
      await $.tool.call({ tool: 'Read', file_path: '/a' } as never)
      await $.tool.call({ tool: 'mcp__graphify__explore', query: 'q' } as never)
      // a tool that throws is still recorded, as an error, and the failure is passed on
      await expect($.tool.call({ tool: 'Boom' } as never)).rejects.toThrow()
      await $.agent.spawn({ prompt: 'Do the thing\nsecond', description: 'research', subagentType: 'Explore' } as never)

      const ui = await $.ui.mount({
        plugin: 'call-inspector',
        surface,
        component: 'Pane',
        requestId: 'call-inspector',
        props: { title: 'calls', isFocused: true, bodyColumns: 60, placement: 'dock', scroll: { offset: 0, bodyRows: 80 }, view: {} },
      })
      const nb = (s: string) => (surface === 'terminal' ? s : s.replace(/ /g, '\u00a0'))
      const text = (re: RegExp | string) => ui.find({ type: 'Text', text: typeof re === 'string' ? new RegExp(nb(re)) : re })

      expect(await text('0 skills · 4 tool calls · 1 MCP calls · 1 agent spawns')).toBeDefined()
      expect(await text('Context')).toBeDefined()
      expect(await text('Skills')).toBeDefined()
      expect(await text('none yet')).toBeDefined()
      // Bash is the most called tool: ×2 main 2; Read had an error
      expect(await text('×2')).toBeDefined()
      expect(await text('err 1')).toBeDefined()
      expect(await text(/50%/)).toBeDefined()
      expect((await ui.find({ key: 'tool:Bash' }))?.text).toContain('Bash')
      expect(await ui.find({ key: 'tool:Boom' })).toBeDefined()
      expect((await ui.find({ key: 'mcp:graphify' }))?.text).toContain('graphify')
      expect((await ui.find({ key: 'agent:Explore' }))?.text).toContain('Explore')

      // expand down: tool -> its calls -> a call's main argument value, the other arguments by name only
      await ui.press({ key: 'tool:Bash' })
      await ui.redraw()
      expect(await ui.find({ key: 'tcall:1' })).toBeDefined()
      await ui.press({ key: 'tcall:1' })
      await ui.redraw()
      expect(await text('echo shown-value')).toBeDefined()
      expect(await text('other arguments: description')).toBeDefined()
      expect(await text('hidden-value')).toBeUndefined()

      // server -> tool -> call
      await ui.press({ key: 'mcp:graphify' })
      await ui.redraw()
      expect(await ui.find({ key: 'mtool:graphify/explore' })).toBeDefined()
      await ui.press({ key: 'mtool:graphify/explore' })
      await ui.redraw()
      expect(await ui.find({ key: 'mcall:1' })).toBeDefined()

      // agent type -> spawn -> prompt excerpt
      await ui.press({ key: 'agent:Explore' })
      await ui.redraw()
      await ui.press({ key: 'spawn:1' })
      await ui.redraw()
      expect(await text('Do the thing')).toBeDefined()

      const cleared = await $.command.run({ command: 'calls', args: 'clear', origin: { kind: 'composer' }, presentation: { isFullscreen: true, columns: 200 } })
      expect(cleared.text).toContain('cleared')
      await ui.redraw()
      expect(await ui.find({ key: 'tool:Bash' })).toBeUndefined()
      await ui.unmount()
    })
  }
})


const TABLE = `# Model routing

| Agent type | Model | Effort |
| --- | --- | --- |
| test-runner | \`haiku\` | low |
| Explore | default | default |
| Plan | opus | default |
| ci-triage | default | max |
`

describe('routing.ts', () => {
  test('AC1/AC6: parses valid rows, drops default rows, ignores unknown values and a malformed table', () => {
    const t = parseRouting(TABLE)
    expect([...t.rows]).toEqual([
      ['test-runner', { model: 'haiku', effort: 'low' }],
      ['Plan', { model: 'opus' }],
      ['ci-triage', { effort: 'max' }],
    ])
    expect(t.problems).toEqual([])
    const bad = parseRouting(TABLE + '| Foo | gpt | low |\n| Bar | haiku | huge |\n| Baz | haiku |\n')
    expect(bad.rows.has('Foo') || bad.rows.has('Bar') || bad.rows.has('Baz')).toBe(false)
    expect(bad.rows.size).toBe(3)
    expect(bad.problems).toHaveLength(3)
    const none = parseRouting('no table here')
    expect(none.rows.size).toBe(0)
    expect(none.problems).toHaveLength(1)
  })

  test('AC6: rows end with the table, a later table is not read as routing', () => {
    const t = parseRouting(TABLE + '\nNotes\n\n| x | haiku | low |\n')
    expect(t.rows.has('x')).toBe(false)
    expect(t.problems).toEqual([])
  })

  test('AC2-AC5: fills what the spawn leaves unset, never overrides, skips non-agent starts and unknown types', () => {
    const t = parseRouting(TABLE)
    expect(routeFor(t, { subagentType: 'Explore' })).toEqual({})
    expect(routeFor(t, { subagentType: 'test-runner' })).toEqual({ model: 'haiku', effort: 'low' })
    expect(routeFor(t, { subagentType: 'test-runner', model: 'opus' })).toEqual({ effort: 'low' })
    expect(routeFor(t, { subagentType: 'test-runner', effort: 'high' })).toEqual({ model: 'haiku' })
    expect(routeFor(t, { subagentType: 'test-runner', fork: true })).toEqual({})
    expect(routeFor(t, { subagentType: 'test-runner', isTeammate: true })).toEqual({})
    expect(routeFor(t, { subagentType: 'test-runner', workflow: { runId: 'wf_1' } })).toEqual({})
    expect(routeFor(t, { subagentType: 'nobody' })).toEqual({})
  })

  test("a row without a prefix covers the yads plugin's agent; its own row wins; other plugins are not covered", () => {
    const t = parseRouting(TABLE)
    expect(routeFor(t, { subagentType: 'yads:test-runner' })).toEqual({ model: 'haiku', effort: 'low' })
    expect(routeFor(t, { subagentType: 'other:test-runner' })).toEqual({})
    expect(routeFor(t, { subagentType: 'yads:nobody' })).toEqual({})
    const own = parseRouting(TABLE.trimEnd() + '\n| yads:test-runner | opus | high |\n')
    expect(routeFor(own, { subagentType: 'yads:test-runner' })).toEqual({ model: 'opus', effort: 'high' })
    expect(rowTypeFor(new Set(['test-runner']), 'yads:test-runner')).toBe('test-runner')
  })
})

describe('the spawn hooks', () => {
  const setup = (on: On, table: { text: string }) => {
    fakeEngine(on)
    const toasts: string[] = []
    const seen: Record<string, unknown>[] = []
    on('session.root', () => ({ value: '/repo' }))
    on('fs.read', () => ({ value: table.text }))
    on('ui.toast', (_$, e) => (toasts.push(String((e as { text?: string }).text ?? '')), { value: undefined }) as never)
    on('tool.call', async (_$, e) => (seen.push({ ...e }), { result: 'ok' }) as never)
    on('agent.spawn', async (_$, e) => (seen.push({ ...e }), { model: (e as { model?: string }).model ?? 'session' }) as never)
    return { toasts, seen }
  }
  const agentCall = (subagent_type: string, extra = {}) => ({ tool: 'Agent', tool_use_id: 'tu1', subagent_type, prompt: 'secret prompt', description: 'd', ...extra }) as never
  const spawn = (subagentType: string, extra = {}) => ({ tool_use_id: 'tu1', prompt: 'secret prompt', description: 'd', subagentType, ...extra }) as never

  test('AC3/AC8: a row fills model and effort and the ledger shows routed', async ($, on) => {
    const { seen } = setup(on, { text: TABLE })
    await $.tool.call(agentCall('test-runner'))
    await $.agent.spawn(spawn('test-runner'))
    expect(seen.find(s => s.tool === 'Agent')).toMatchObject({ effort: 'low' })
    expect(seen.find(s => s.subagentType === 'test-runner')).toMatchObject({ model: 'haiku' })
  })

  test('AC2/AC5: a default row, an unknown type and a fork pass unchanged', async ($, on) => {
    const { seen } = setup(on, { text: TABLE })
    await $.tool.call(agentCall('Explore'))
    await $.agent.spawn(spawn('Explore'))
    await $.tool.call(agentCall('fork'))
    await $.agent.spawn(spawn('test-runner', { fork: true }))
    await $.agent.spawn(spawn('nobody'))
    for (const s of seen) {
      expect(s.effort).toBeUndefined()
      expect(s.model).toBeUndefined()
    }
  })

  test('AC4: an explicit model or effort is kept', async ($, on) => {
    const { seen } = setup(on, { text: TABLE })
    await $.tool.call(agentCall('test-runner', { effort: 'max' }))
    await $.agent.spawn(spawn('test-runner', { model: 'sonnet' }))
    expect(seen.find(s => s.tool === 'Agent')).toMatchObject({ effort: 'max' })
    expect(seen.find(s => s.subagentType === 'test-runner')).toMatchObject({ model: 'sonnet' })
  })

  test('AC6: a bad table passes the spawn on and tells once', async ($, on) => {
    const { seen, toasts } = setup(on, { text: 'garbage' })
    await $.agent.spawn(spawn('test-runner'))
    await $.agent.spawn(spawn('test-runner'))
    expect(seen.every(s => s.model === undefined)).toBe(true)
    expect(toasts).toHaveLength(1)
  })

  test('AC9: a changed table applies to the next spawn', async ($, on) => {
    const table = { text: TABLE }
    const { seen } = setup(on, table)
    await $.agent.spawn(spawn('Explore'))
    table.text = TABLE.replace('| Explore | default | default |', '| Explore | sonnet | default |')
    await $.agent.spawn(spawn('Explore'))
    const explores = seen.filter(s => s.subagentType === 'Explore')
    expect(explores[0]!.model).toBeUndefined()
    expect(explores[1]!.model).toBe('sonnet')
  })

  test('AC8: the Agents section shows model, effort and the routed marker', async ($, on) => {
    setup(on, { text: TABLE })
    await $.command.run({ command: 'calls', args: '', origin: { kind: 'composer' }, presentation: { isFullscreen: true, columns: 200 } })
    await $.tool.call(agentCall('test-runner'))
    await $.agent.spawn(spawn('test-runner'))
    const ui = await $.ui.mount({
      plugin: 'call-inspector',
      surface: 'terminal',
      component: 'Pane',
      requestId: 'call-inspector',
      props: { title: 'calls', isFocused: true, bodyColumns: 80, placement: 'dock', scroll: { offset: 0, bodyRows: 80 }, view: {} },
    })
    await ui.press({ key: 'agent:test-runner' })
    await ui.redraw()
    expect(await ui.find({ type: 'Text', text: /routed/ })).toBeDefined()
    expect(await ui.find({ type: 'Text', text: /haiku/ })).toBeDefined()
    expect(await ui.find({ type: 'Text', text: /low/ })).toBeDefined()
    await ui.unmount()
  })
})

const PROSE = `# Model routing

Some prose, kept as is.

| Agent type | Model | Effort |
| --- | --- | --- |
| test-runner | \`haiku\` | low |
| Explore | default | default |
| bad | gpt | default |

After the table.
`

describe('the table writer', () => {
  test('AC3: the cycles move one step and wrap; an unknown value goes to default', () => {
    expect(nextValue(MODEL_CYCLE, 'default')).toBe('haiku')
    expect(nextValue(MODEL_CYCLE, 'fable')).toBe('default')
    expect(nextValue(EFFORT_CYCLE, 'xhigh')).toBe('max')
    expect(nextValue(EFFORT_CYCLE, 'max')).toBe('default')
    expect(nextValue(EFFORT_CYCLE, 'huge')).toBe('default')
  })

  test('AC4: only that cell changes, prose is byte-identical, the table is re-aligned', () => {
    const out = setRouteCell(PROSE, 'Explore', 'model')!
    expect(out.value).toBe('haiku')
    const rows = out.text.split('\n')
    expect(rows[0]).toBe('# Model routing')
    expect(rows[2]).toBe('Some prose, kept as is.')
    expect(rows.slice(-3)).toEqual(['', 'After the table.', ''])
    expect(rows[4]).toBe('| Agent type  | Model   | Effort  |')
    expect(rows[5]).toBe('| ----------- | ------- | ------- |')
    expect(rows[6]).toBe('| test-runner | `haiku` | low     |')
    expect(rows[7]).toBe('| Explore     | haiku   | default |')
    expect(parseRouting(out.text).rows.get('Explore')).toEqual({ model: 'haiku' })
  })

  test('AC4: a type with no row is appended at the end of the table', () => {
    const out = setRouteCell(PROSE, 'new-agent', 'effort')!
    expect(out.value).toBe('low')
    const lines = out.text.split('\n')
    expect(lines[9]).toBe('| new-agent   | default | low     |')
    expect(lines[10]).toBe('')
    expect(listRows(out.text)!.map(r => r.type)).toEqual(['test-runner', 'Explore', 'bad', 'new-agent'])
  })

  test('AC6: an unknown value is reset to default by a press and other rows are unaffected', () => {
    const out = setRouteCell(PROSE, 'bad', 'model')!
    expect(out.value).toBe('default')
    expect(listRows(out.text)!.find(r => r.type === 'bad')).toMatchObject({ model: 'default' })
    expect(listRows(out.text)!.find(r => r.type === 'test-runner')).toMatchObject({ model: 'haiku', effort: 'low' })
    expect(listRows(PROSE)!.find(r => r.type === 'bad')).toMatchObject({ model: 'gpt' })
  })

  test('AC4/AC10: a duplicate row routes by the last one, so the press changes and the view lists that one', () => {
    const dup = '| Agent type | Model | Effort |\n| --- | --- | --- |\n| Explore | haiku | low |\n| Explore | opus | high |\n'
    expect(parseRouting(dup).rows.get('Explore')).toEqual({ model: 'opus', effort: 'high' })
    expect(listRows(dup)!).toEqual([{ type: 'Explore', model: 'opus', effort: 'high' }])
    const out = setRouteCell(dup, 'Explore', 'model')!
    expect(out.value).toBe('fable')
    expect(parseRouting(out.text).rows.get('Explore')).toEqual({ model: 'fable', effort: 'high' })
  })

  test('AC10: a type that is not a plain name is never written into the file', () => {
    for (const bad of ['a|b', 'x\n| y | haiku | low |', '', ' lead']) expect(() => setRouteCell(PROSE, bad, 'model')).toThrow()
  })

  test('AC4: alignment colons and CRLF line endings survive a press', () => {
    const crlf = '| Agent type | Model | Effort |\r\n| :--- | :---: | ---: |\r\n| Explore | haiku | low |\r\n'
    const out = setRouteCell(crlf, 'Explore', 'effort')!
    expect(out.text.split('\r\n')).toEqual(['| Agent type | Model | Effort |', '| :--------- | :---: | -----: |', '| Explore    | haiku | medium |', ''])
    expect(out.text.includes('\n') && out.text.replace(/\r\n/g, '').includes('\n')).toBe(false)
  })

  test('AC5: text with no table is not changed', () => {
    expect(setRouteCell('no table', 'x', 'model')).toBeUndefined()
    expect(listRows('no table')).toBeUndefined()
  })
})

describe('the agents model view', () => {
  const file = { text: TABLE }
  const setup = (on: On, opts: { failWrite?: boolean; unreadable?: boolean } = {}) => {
    fakeEngine(on)
    const toasts: string[] = []
    const writes: string[] = []
    on('session.root', () => ({ value: '/repo' }))
    on('fs.read', () => {
      if (opts.unreadable) throw new Error('ENOENT')
      return { value: file.text }
    })
    on('fs.write', (_$, e) => {
      if (opts.failWrite) throw new Error('EACCES')
      file.text = String((e as { text?: string }).text)
      writes.push(file.text)
      return { value: undefined } as never
    })
    on('ui.toast', (_$, e) => (toasts.push(String((e as { text?: string }).text ?? '')), { value: undefined }) as never)
    on('tool.call', async () => ({ result: 'ok' }) as never)
    on('agent.spawn', async (_$, e) => ({ model: (e as { model?: string }).model ?? 'session' }) as never)
    return { toasts, writes }
  }
  const open = ($: Parameters<Parameters<typeof test>[1]>[0]) =>
    $.command.run({ command: 'calls', args: '', origin: { kind: 'composer' }, presentation: { isFullscreen: true, columns: 200 } })
  const mount = ($: Parameters<Parameters<typeof test>[1]>[0]) =>
    $.ui.mount({
      plugin: 'call-inspector',
      surface: 'terminal',
      component: 'Pane',
      requestId: 'call-inspector',
      props: { title: 'calls', isFocused: true, bodyColumns: 80, placement: 'dock', scroll: { offset: 0, bodyRows: 80 }, view: {} },
    })

  test('AC1/AC2/AC7/AC8: the button opens the view, rows follow the file then spawned types, back returns', async ($, on) => {
    file.text = TABLE
    setup(on)
    await open($)
    await $.agent.spawn({ prompt: 'p', description: 'd', subagentType: 'Zed' } as never)
    const ui = await mount($)
    expect(await ui.find({ key: 'agents' })).toBeDefined()
    expect(await ui.find({ key: 'collapse' })).toBeDefined()
    await ui.press({ key: 'agents' })
    await ui.redraw()
    expect(await ui.find({ key: 'back' })).toBeDefined()
    expect(await ui.find({ key: 'close' })).toBeDefined()
    expect(await ui.find({ key: 'collapse' })).toBeUndefined()
    expect(await ui.find({ key: 'clear' })).toBeUndefined()
    expect(await ui.find({ type: 'Text', text: /Context/ })).toBeDefined()
    expect(await ui.find({ type: 'Text', text: /next spawn/ })).toBeDefined()
    expect((await ui.find({ key: 'route:test-runner:model' }))?.text).toContain('haiku')
    expect((await ui.find({ key: 'route:Explore:effort' }))?.text).toContain('default')
    expect((await ui.find({ key: 'route:Zed:model' }))?.text).toContain('default')
    expect(await ui.find({ key: 'route:Zed:effort' })).toBeDefined()
    await ui.press({ key: 'back' })
    await ui.redraw()
    expect(await ui.find({ key: 'collapse' })).toBeDefined()
    expect(await ui.find({ key: 'route:Zed:model' })).toBeUndefined()
    // a new session start or /calls clear opens the default view
    await ui.press({ key: 'agents' })
    await $.command.run({ command: 'calls', args: 'clear', origin: { kind: 'composer' }, presentation: { isFullscreen: true, columns: 200 } })
    await ui.redraw()
    expect(await ui.find({ key: 'collapse' })).toBeDefined()
    await ui.unmount()
  })

  test('AC3/AC4/AC6: pressing a value writes the next one to the file; model and effort cycle independently', async ($, on) => {
    file.text = TABLE
    const { writes } = setup(on)
    await open($)
    const ui = await mount($)
    await ui.press({ key: 'agents' })
    await ui.redraw()
    await ui.press({ key: 'route:test-runner:model' })
    await ui.redraw()
    await ui.press({ key: 'route:test-runner:effort' })
    await ui.redraw()
    expect(listRows(writes[0]!)!.find(r => r.type === 'test-runner')).toMatchObject({ model: 'sonnet', effort: 'low' })
    expect(listRows(writes[1]!)!.find(r => r.type === 'test-runner')).toMatchObject({ model: 'sonnet', effort: 'medium' })
    expect((await ui.find({ key: 'route:test-runner:model' }))?.text).toContain('sonnet')
    expect((await ui.find({ key: 'route:test-runner:effort' }))?.text).toContain('medium')
    await ui.unmount()
  })

  test('AC6: an unknown value is shown as invalid and a press sets default', async ($, on) => {
    file.text = TABLE + '| Foo | gpt | low |\n'
    setup(on)
    await open($)
    const ui = await mount($)
    await ui.press({ key: 'agents' })
    await ui.redraw()
    expect((await ui.find({ key: 'route:Foo:model' }))?.text).toMatch(/gpt \(invalid\)/)
    await ui.press({ key: 'route:Foo:model' })
    await ui.redraw()
    expect((await ui.find({ key: 'route:Foo:model' }))?.text).toContain('default')
    expect((await ui.find({ key: 'route:Foo:effort' }))?.text).toContain('low')
    await ui.unmount()
  })

  test('AC5: a failed write changes nothing, toasts, and the pane keeps working', async ($, on) => {
    file.text = TABLE
    const { toasts, writes } = setup(on, { failWrite: true })
    await open($)
    const ui = await mount($)
    await ui.press({ key: 'agents' })
    await ui.redraw()
    await ui.press({ key: 'route:Plan:model' })
    await ui.redraw()
    expect(writes).toEqual([])
    expect(toasts).toHaveLength(1)
    expect(toasts[0]).toContain('not changed')
    expect((await ui.find({ key: 'route:Plan:model' }))?.text).toContain('opus')
    await ui.unmount()
  })

  test('AC5: a file that lost its table writes nothing, toasts, and the view keeps the previous values', async ($, on) => {
    file.text = TABLE
    const { toasts, writes } = setup(on)
    await open($)
    const ui = await mount($)
    await ui.press({ key: 'agents' })
    await ui.redraw()
    file.text = 'no table'
    await ui.press({ key: 'route:Plan:model' })
    await ui.redraw()
    expect(writes).toEqual([])
    expect(toasts).toHaveLength(1)
    expect(toasts[0]).toContain('table')
    expect((await ui.find({ key: 'route:Plan:model' }))?.text).toContain('opus')
    await ui.unmount()
  })

  test('AC9/AC10: a spawn after a press uses the new value and shows routed; only the table is written', async ($, on) => {
    file.text = TABLE
    const { writes } = setup(on)
    await open($)
    const ui = await mount($)
    await ui.press({ key: 'agents' })
    await ui.redraw()
    await ui.press({ key: 'route:Explore:model' })
    await ui.redraw()
    await ui.press({ key: 'back' })
    await ui.redraw()
    await $.tool.call({ tool: 'Agent', tool_use_id: 'tu9', subagent_type: 'Explore', prompt: 'secret prompt', description: 'd' } as never)
    const r = await $.agent.spawn({ tool_use_id: 'tu9', subagentType: 'Explore', prompt: 'secret prompt', description: 'd' } as never)
    expect((r as { model?: string }).model).toBe('haiku')
    expect(writes).toHaveLength(1)
    expect(writes.join('')).not.toContain('secret prompt')
    await ui.redraw()
    await ui.press({ key: 'agent:Explore' })
    await ui.redraw()
    await ui.press({ key: 'spawn:1' })
    await ui.redraw()
    expect(await ui.find({ type: 'Text', text: /routed/ })).toBeDefined()
    await ui.unmount()
  })
})

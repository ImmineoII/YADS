// Run with: claude plugin test .claude/skills/call-inspector
import { describe, expect, test } from 'claude-code/testing'
import type { On } from 'claude-code'
import { COLORS, compose, matrix, splitMessages } from '../hooks/composition.ts'
import type { BreakdownLike, MessageLike } from '../hooks/composition.ts'

const cat = (name: string, tokens: number, kind = 'used') => ({ name, tokens, kind })

/** A 200k-window breakdown: 40k overhead, 30k messages, 20k buffer, the rest free. */
const breakdown = (over: Partial<BreakdownLike> = {}): BreakdownLike => ({
  categories: [
    cat('System prompt', 3000),
    cat('System tools', 12000),
    cat('MCP tools', 4000),
    cat('Custom agents', 1000),
    cat('Skills', 5000),
    cat('Memory files', 15000),
    cat('Messages', 30000),
    cat('Free space', 110000, 'free'),
    cat('Autocompact buffer', 20000, 'buffer'),
  ],
  totalTokens: 70000,
  maxTokens: 200000,
  memoryFiles: [
    { path: '/repo/CLAUDE.md', tokens: 9000 },
    { path: '/home/u/.claude/rules/a.md', tokens: 6000 },
  ],
  mcpTools: [
    { name: 'mcp__graphify__explore', serverName: 'graphify', tokens: 1500 },
    { name: 'mcp__notion__search', serverName: 'notion', tokens: 2000 },
    { name: 'mcp__notion__fetch', serverName: 'notion', tokens: 500 },
  ],
  agents: [{ agentType: 'mod-author', tokens: 300 }, { agentType: 'tooling', tokens: 700 }],
  skills: { tokens: 5000, skillFrontmatter: [{ name: 'docs', tokens: 100 }, { name: 'memory', tokens: 400 }] },
  autoCompactThreshold: 180000,
  ...over,
})

const messages: MessageLike[] = [
  { role: 'user', text: 'x'.repeat(4000) },
  { role: 'assistant', text: 'y'.repeat(2000), toolUses: [{ tool_use_id: 'a', tool: 'Read', input: {} }, { tool_use_id: 'b', tool: 'mcp__notion__search', input: {} }, { tool_use_id: 'c', tool: 'Agent', input: {} }] },
  {
    role: 'user',
    text: '',
    toolResults: [
      { tool_use_id: 'a', text: 'r'.repeat(8000) },
      { tool_use_id: 'b', text: 'm'.repeat(4000) },
      { tool_use_id: 'c', text: 'g'.repeat(2000) },
    ],
  },
]

const ids = (c: ReturnType<typeof compose>) => c!.rows.map(r => r.id)

describe('composition.ts', () => {
  test('AC4: rows follow the category order, zero rows are dropped except Free space', () => {
    const c = compose(breakdown({ categories: breakdown().categories.filter(x => x.name !== 'Custom agents'), agents: [] }), messages, [])
    expect(ids(c)).toEqual(['system', 'tools', 'mcp', 'skills', 'memory', 'prompts', 'replies', 'results', 'mcpResults', 'agentResults', 'other', 'free', 'buffer'])
    const empty = compose(breakdown({ categories: [cat('Free space', 200000, 'free')], totalTokens: 0, memoryFiles: [], mcpTools: [], agents: [], skills: undefined }), [], [])
    expect(ids(empty)).toEqual(['free'])
  })

  test('AC4/AC5: the share is of the window and the figures come from the rows, never the squares', () => {
    const c = compose(breakdown(), messages, [])!
    expect(c.window).toBe(200000)
    expect(c.total).toBe(70000)
    expect(c.rows.find(r => r.id === 'memory')!.tokens).toBe(15000)
  })

  test('AC5: the message parts add up to the Messages figure and Other is never negative', () => {
    const c = compose(breakdown(), messages, [{ skill: 'plugin:docs', tokens: 500 }])!
    const parts = c.rows.filter(r => ['prompts', 'replies', 'results', 'mcpResults', 'expansions', 'agentResults', 'other'].includes(r.id))
    expect(parts.reduce((n, r) => n + r.tokens, 0)).toBe(30000)
    expect(c.rows.find(r => r.id === 'results')!.tokens).toBe(2000)
    expect(c.rows.find(r => r.id === 'expansions')!.tokens).toBe(500)
    const over = splitMessages(messages, [], 1000)
    expect(over.reduce((n, p) => n + p.tokens, 0)).toBe(1000)
    expect(over.find(p => p.id === 'other')!.tokens).toBe(0)
    expect(over.every(p => p.tokens >= 0)).toBe(true)
  })

  test('AC6: items are ranked by tokens: memory by path, MCP by server then tool, skills, agents, results by tool and server', () => {
    const c = compose(breakdown(), messages, [{ skill: 'docs', tokens: 100 }, { skill: 'memory', tokens: 300 }])!
    const items = (id: string) => c.rows.find(r => r.id === id)!.items.map(i => i.label)
    expect(items('memory')).toEqual(['/repo/CLAUDE.md', '/home/u/.claude/rules/a.md'])
    expect(items('mcp')).toEqual(['notion › search', 'notion › fetch', 'graphify › explore'])
    expect(items('skills')).toEqual(['memory', 'docs'])
    expect(items('agents')).toEqual(['tooling', 'mod-author'])
    expect(items('results')).toEqual(['Read'])
    expect(items('mcpResults')).toEqual(['notion'])
    expect(items('expansions')).toEqual(['memory', 'docs'])
  })

  test('AC8: a missing or empty breakdown composes nothing', () => {
    expect(compose(undefined, messages, [])).toBeNull()
    expect(compose(breakdown({ maxTokens: 0 }), messages, [])).toBeNull()
  })

  test('AC11: no two categories share a colour', () => {
    const colors = Object.values(COLORS)
    expect(new Set(colors).size).toBe(colors.length)
  })
})

describe('matrix', () => {
  const sizeOf = (m: ReturnType<typeof matrix>) => m.squares.length

  test('AC2: 10 by 10, 20 by 10 for a 1M window, 5 wide on a narrow pane', () => {
    const c = compose(breakdown(), messages, [])!
    expect(matrix(c, 60)).toMatchObject({ columns: 10 })
    expect(sizeOf(matrix(c, 60))).toBe(100)
    const big = compose(breakdown({ maxTokens: 1_000_000 }), messages, [])!
    expect(matrix(big, 60).columns).toBe(20)
    expect(sizeOf(matrix(big, 60))).toBe(200)
    expect(matrix(c, 30).columns).toBe(5)
    expect(sizeOf(matrix(c, 30))).toBe(100)
  })

  test('AC2: squares run in category order with Free space then the buffer last, and the threshold is marked', () => {
    const c = compose(breakdown(), messages, [])!
    const m = matrix(c, 60)
    const order = [...new Set(m.squares)]
    expect(order).toEqual(ids(c))
    expect(m.squares.at(-1)).toBe('buffer')
    expect(m.squares.filter(s => s === 'buffer')).toHaveLength(10)
    expect(m.mark).toBe(90)
    const none = compose(breakdown({ autoCompactThreshold: undefined }), messages, [])!
    expect(matrix(none, 60).mark).toBeUndefined()
  })

  test('AC3: squares add up exactly and a tiny category still gets one, taken from the largest', () => {
    const c = compose(breakdown({ categories: breakdown().categories.map(x => (x.name === 'System prompt' ? cat('System prompt', 3) : x)) }), messages, [])!
    const m = matrix(c, 60)
    expect(sizeOf(m)).toBe(100)
    expect(m.squares.filter(s => s === 'system')).toHaveLength(1)
    for (const r of c.rows) expect(m.squares).toContain(r.id)
    expect(c.rows.find(r => r.id === 'system')!.tokens).toBe(3)
  })

  test('AC9: a breakdown total past the window is neither scaled nor hidden', () => {
    const c = compose(breakdown({ totalTokens: 250000 }), messages, [])!
    expect(c.total).toBe(250000)
    expect(sizeOf(matrix(c, 60))).toBe(100)
  })
})

/** The refresh runs beside the hook that started it, so a test waits for it to settle. */
const settle = () => new Promise<void>(resolve => setTimeout(resolve, 10))

async function open($: Parameters<Parameters<typeof test>[1]>[0], args = '') {
  const r = await $.command.run({ command: 'calls', args, origin: { kind: 'composer' }, presentation: { isFullscreen: true, columns: 200 } })
  await settle()
  return r
}

const mount = async ($: Parameters<Parameters<typeof test>[1]>[0], bodyColumns = 60) => {
  await settle()
  return $.ui.mount({
    plugin: 'call-inspector',
    surface: 'terminal',
    component: 'Pane',
    requestId: 'call-inspector',
    props: { title: 'calls', isFocused: true, bodyColumns, placement: 'dock', scroll: { offset: 0, bodyRows: 80 }, view: {} },
  })
}

/** A fake engine; `state.usage` counts breakdown requests, `state.fail` makes them throw, `state.none` returns no breakdown. */
function engine(on: On, state: { usage: number; fail?: boolean; none?: boolean; writes: number; logs?: string[]; messages?: MessageLike[]; hold?: Promise<void> }) {
  on('ui.open', () => ({ value: undefined }))
  on('ui.close', () => ({ value: undefined }))
  on('ui.invalidate', () => ({ value: undefined }))
  on('ui.log', (_$, e) => ((state.logs ??= []).push(String((e as { text?: string }).text ?? '')), { value: undefined }) as never)
  on('session.usage', async (_$, e) => {
    const asked = (e as { breakdown?: string }).breakdown
    if (asked) state.usage++
    if (state.hold && asked) await state.hold
    if (state.fail && asked) throw new Error('no session')
    return { value: { context: { window: 200000, tokens: 61000, percent: 31, ...(asked && !state.none ? { breakdown: breakdown() } : {}) } } } as never
  })
  on('session.messages', () => ({ value: state.messages ?? messages }) as never)
  on('fs.write', () => ((state.writes++, { value: undefined }) as never))
  on('tool.call', async () => ({ result: 'ok' }) as never)
  on('turn.step', async function* () {
    return { turnId: 't1', index: 0, answer: '', toolUses: [], stopReason: 'end_turn', usage: null } as never
  })
}

/** Runs one model request through the hooks, draining its stream like the engine does. */
async function step($: Parameters<Parameters<typeof test>[1]>[0], agentId?: string): Promise<void> {
  const stream = $.turn.step({ turnId: 't1', index: 0, model: 'm', messageCount: 1, ...(agentId ? { agentId } : {}) } as never)
  for await (const _chunk of stream) void _chunk
  await stream.result
  await settle()
}

describe('the context view', () => {
  test('AC1/AC10: the button opens the view, the toolbar swaps, back returns with the lists as they were', async ($, on) => {
    const state = { usage: 0, writes: 0 }
    engine(on, state)
    await open($)
    await $.tool.call({ tool: 'Bash', command: 'ls' } as never)
    const ui = await mount($)
    expect(await ui.find({ key: 'context' })).toBeDefined()
    expect(await ui.find({ key: 'collapse' })).toBeDefined()
    await ui.press({ key: 'tool:Bash' })
    await ui.press({ key: 'context' })
    await settle()
    await ui.redraw()
    expect(await ui.find({ key: 'back' })).toBeDefined()
    expect(await ui.find({ key: 'collapse' })).toBeDefined()
    expect(await ui.find({ key: 'clear' })).toBeUndefined()
    expect(await ui.find({ key: 'agents' })).toBeUndefined()
    expect(await ui.find({ key: 'tool:Bash' })).toBeUndefined()
    expect(await ui.find({ type: 'Text', text: /Context/ })).toBeDefined()
    await ui.press({ key: 'back' })
    await ui.redraw()
    expect(await ui.find({ key: 'tcall:1' })).toBeDefined()
    await ui.press({ key: 'context' })
    await $.command.run({ command: 'calls', args: 'clear', origin: { kind: 'composer' }, presentation: { isFullscreen: true, columns: 200 } })
    await ui.redraw()
    expect(await ui.find({ key: 'context' })).toBeDefined()
    expect(await ui.find({ key: 'tool:Bash' })).toBeUndefined()
    await ui.unmount()
  })

  test('AC1: /calls context opens the pane directly in the view; stop closes from there', async ($, on) => {
    const state = { usage: 0, writes: 0 }
    engine(on, state)
    await open($, 'context')
    const ui = await mount($)
    expect(await ui.find({ key: 'back' })).toBeDefined()
    expect(await ui.find({ key: 'ctx:memory' })).toBeDefined()
    expect((await open($, 'stop')).text).toContain('closed')
    await ui.unmount()
  })

  test('AC2/AC4/AC11: the matrix and a legend with names, tokens and shares in order, each row led by a coloured square', async ($, on) => {
    const state = { usage: 0, writes: 0 }
    engine(on, state)
    await open($, 'context')
    const ui = await mount($)
    for (const name of ['System prompt', 'System tools \\(built-in\\)', 'Your prompts', 'Free space', 'Autocompact buffer']) {
      expect(await ui.find({ type: 'Text', text: new RegExp(name) })).toBeDefined()
    }
    // rows with items are buttons
    for (const [id, name] of [['mcp', 'MCP tool schemas'], ['agents', 'Custom agents'], ['skills', 'Skills listing'], ['memory', 'Memory files']]) {
      expect((await ui.find({ key: `ctx:${id}` }))?.text).toContain(name)
    }
    expect(await ui.find({ type: 'Text', text: /Slash commands/ })).toBeUndefined()
    expect(await ui.find({ type: 'Text', text: /~15\.0k\s+7\.5%/ })).toBeDefined()
    expect(await ui.find({ type: 'Text', text: /auto-compact at ~180k/ })).toBeDefined()
    await ui.unmount()
  })

  test('AC6: pressing a row expands its items, again collapses, collapse closes all, and rows persist across refreshes', async ($, on) => {
    const state = { usage: 0, writes: 0 }
    engine(on, state)
    await open($, 'context')
    const ui = await mount($)
    expect(await ui.find({ type: 'Text', text: /CLAUDE\.md/ })).toBeUndefined()
    await ui.press({ key: 'ctx:memory' })
    await ui.redraw()
    expect(await ui.find({ type: 'Text', text: /\/repo\/CLAUDE\.md/ })).toBeDefined()
    await step($)
    await ui.redraw()
    expect(await ui.find({ type: 'Text', text: /\/repo\/CLAUDE\.md/ })).toBeDefined()
    await ui.press({ key: 'ctx:memory' })
    await ui.redraw()
    expect(await ui.find({ type: 'Text', text: /\/repo\/CLAUDE\.md/ })).toBeUndefined()
    await ui.press({ key: 'ctx:memory' })
    await ui.press({ key: 'ctx:mcp' })
    await ui.press({ key: 'collapse' })
    await ui.redraw()
    expect(await ui.find({ type: 'Text', text: /notion › search/ })).toBeUndefined()
    expect(await ui.find({ type: 'Text', text: /\/repo\/CLAUDE\.md/ })).toBeUndefined()
    await ui.unmount()
  })

  test('AC7: refreshed after a main-loop request, not for a subagent step, and never requested while the view is closed', async ($, on) => {
    const state = { usage: 0, writes: 0 }
    engine(on, state)
    await open($)
    await step($)
    expect(state.usage).toBe(0)
    await open($, 'context')
    const after = state.usage
    expect(after).toBeGreaterThan(0)
    await step($, 'agent-1')
    expect(state.usage).toBe(after)
    await step($)
    expect(state.usage).toBe(after + 1)
    await $.session.compact({ trigger: 'manual' } as never).catch(() => undefined)
  })

  test('AC8: no breakdown, a failing call or no session says "no context data yet" and the pane keeps working', async ($, on) => {
    const state = { usage: 0, writes: 0, none: true } as { usage: number; writes: number; none?: boolean; fail?: boolean }
    engine(on, state)
    await open($, 'context')
    const ui = await mount($)
    expect(await ui.find({ type: 'Text', text: /no context data yet/ })).toBeDefined()
    expect(await ui.find({ key: 'back' })).toBeDefined()
    state.none = false
    state.fail = true
    await step($)
    await ui.redraw()
    expect(await ui.find({ type: 'Text', text: /no context data yet/ })).toBeDefined()
    await ui.unmount()
  })

  test('AC9: a footer shows the live figure of the top bar next to the breakdown total', async ($, on) => {
    const state = { usage: 0, writes: 0 }
    engine(on, state)
    await open($, 'context')
    const ui = await mount($)
    expect(await ui.find({ type: 'Text', text: /live .* \(top bar\) · breakdown ~70\.0k \/ 200k/ })).toBeDefined()
    await ui.unmount()
  })

  test('AC11: the top bar is unchanged in every view', async ($, on) => {
    const state = { usage: 0, writes: 0 }
    engine(on, state)
    await open($, 'context')
    const ui = await mount($)
    expect(await ui.find({ type: 'Text', text: /Context/ })).toBeDefined()
    await ui.press({ key: 'back' })
    await ui.redraw()
    expect(await ui.find({ type: 'Text', text: /Context/ })).toBeDefined()
    await ui.unmount()
  })

  test('AC12: nothing is written and no message text reaches the pane', async ($, on) => {
    const state = { usage: 0, writes: 0 }
    engine(on, state)
    await open($, 'context')
    const ui = await mount($)
    await ui.press({ key: 'ctx:results' })
    await ui.redraw()
    expect(state.writes).toBe(0)
    expect(await ui.find({ type: 'Text', text: /xxxx|yyyy|rrrr/ })).toBeUndefined()
    await ui.unmount()
  })

  test('AC12: opening the view does not wait for the breakdown', async ($, on) => {
    let release: () => void = () => {}
    const state = { usage: 0, writes: 0, hold: new Promise<void>(resolve => (release = resolve)) }
    engine(on, state)
    const r = await $.command.run({ command: 'calls', args: 'context', origin: { kind: 'composer' }, presentation: { isFullscreen: true, columns: 200 } })
    expect(r.text).toContain('skill invocations')
    release()
    await settle()
  })

  test('AC8: a failed refresh keeps the last composition and logs one line without text; none ever composed says no data', async ($, on) => {
    const state = { usage: 0, writes: 0, logs: [] as string[] } as Parameters<typeof engine>[1]
    engine(on, state)
    await open($, 'context')
    const ui = await mount($)
    expect(await ui.find({ key: 'ctx:memory' })).toBeDefined()
    state.fail = true
    await step($)
    await ui.redraw()
    expect(await ui.find({ key: 'ctx:memory' })).toBeDefined()
    expect(await ui.find({ type: 'Text', text: /no context data yet/ })).toBeUndefined()
    expect(state.logs).toHaveLength(1)
    expect(state.logs![0]).not.toMatch(/xxxx|yyyy|rrrr/)
    await ui.unmount()
  })

  test('AC10: clear drops the composition and ignores a refresh that started before it', async ($, on) => {
    let release: () => void = () => {}
    const state = { usage: 0, writes: 0 } as Parameters<typeof engine>[1]
    engine(on, state)
    await open($, 'context')
    const ui = await mount($)
    expect(await ui.find({ key: 'ctx:memory' })).toBeDefined()
    state.hold = new Promise<void>(resolve => (release = resolve))
    await step($)
    await $.command.run({ command: 'calls', args: 'clear', origin: { kind: 'composer' }, presentation: { isFullscreen: true, columns: 200 } })
    release()
    await settle()
    await ui.redraw()
    expect(await ui.find({ key: 'ctx:memory' })).toBeUndefined()
    expect(await ui.find({ key: 'collapse' })).toBeDefined()
    state.hold = undefined
    await ui.press({ key: 'context' })
    await settle()
    await ui.redraw()
    expect(await ui.find({ key: 'ctx:memory' })).toBeDefined()
    await ui.unmount()
  })

  test('AC5: skill expansions compacted away stop counting, and the Task tool counts as Agent results', async ($, on) => {
    const state = { usage: 0, writes: 0, messages: [
      { role: 'assistant', text: '', toolUses: [{ tool_use_id: 'z', tool: 'Task', input: {} }] },
      { role: 'user', text: '', toolResults: [{ tool_use_id: 'z', text: 'g'.repeat(2000) }] },
    ] as MessageLike[] }
    engine(on, state)
    on('session.compact', async (_$, e) => ({ ...(e as object) }) as never)
    on('skill.prompt', async (_$, e) => ({ text: e.text }))
    await $.skill.prompt({ skill: 'docs', text: 'x'.repeat(400), frontmatter: {}, source: 'projectSettings' } as never)
    await open($, 'context')
    const ui = await mount($)
    expect(await ui.find({ key: 'ctx:expansions' })).toBeDefined()
    await $.session.compact({ trigger: 'manual', messages: [{ role: 'user', text: 'summary', toolUses: [] }] } as never)
    await settle()
    await ui.redraw()
    expect(await ui.find({ key: 'ctx:expansions' })).toBeUndefined()
    expect(await ui.find({ type: 'Text', text: /Agent results/ })).toBeDefined()
    await ui.unmount()
  })
})

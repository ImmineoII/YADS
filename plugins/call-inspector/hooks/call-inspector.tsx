/**
 * call-inspector — Claude Mod
 *
 * A side pane with what the session invoked, each kind ranked by count with
 * how it was reached and a bar with its share of the kind: skills (slash
 * command, Skill tool, preload), tool calls (main loop or an agent, errors and
 * denials), MCP calls (by server, expanding to tool) and agent spawns (by
 * type). A bar at the top shows the context window in use. Click a row (or
 * Tab and Enter) to expand it down to the single call.
 *
 *   `/calls` opens it · `/calls context` opens it on the context view ·
 *   `/calls clear` forgets the list · `/calls stop` closes it
 *
 * The `context` button shows what fills the window (system prompt, tools, memory files, skills, messages by
 * origin, free space) as a matrix of squares and a legend; it reads the engine's summary breakdown and the
 * transcript only while that view is open.
 *
 * Every hook passes its event on unchanged except the model routing; the `agents model`
 * button shows the routing table and writes it (one cell) when a value is pressed.
 * Needs Claude Code >= 2.1.287.
 *
 * Options (pluginConfigs["call-inspector@skills-dir"].options):
 *   columns: number      width asked for the docked pane (default 56)
 *   maxEntries: number   invocations kept, oldest dropped first (default 200)
 *   openOnStart: boolean open the pane when the session starts (default false)
 */
import type { Register, RenderChildren, RenderSurface } from 'claude-code'
import {
  CALLERS,
  STARTS,
  agentSpawned,
  contextBar,
  groupMcp,
  groupSpawns,
  groupTools,
  stepContext,
  toolFinished,
  windowMeasured,
  CONTEXT_COLOR,
} from './calls.ts'
import type { CallGroup, Caller, Start, ToolCall } from './calls.ts'
import { compose, matrix } from './composition.ts'
import type { Composition } from './composition.ts'
import { routeCycle, ROUTING_FILE, listRows, parseRouting, routeFor, rowTypeFor, setRouteCell } from './routing.ts'
import type { Field, RawRow, RoutingTable } from './routing.ts'
import {
  EXCERPT_LINES,
  TRIGGERS,
  cell,
  commandRun,
  countParts,
  createLedger,
  fit,
  fmtTokens,
  groupBySkill,
  maxEntries,
  paneColumns,
  pctLabel,
  skillExpanded,
  skillToolCalled,
  splitShare,
  stepSeen,
} from './skills.ts'
import type { Invocation, Ledger } from './skills.ts'

const PANE = 'call-inspector'
const COMMAND = 'calls'
// button keys: the part before the first `:` says what is pressed
const KEY = 'skill:'
const INV = 'inv:'
const ACCENT = '#c8734f'
const TRIGGER_COLOR = { slash: '#d9875f', tool: '#8fb4d9', preload: '#9a9a9a' } as const
const CALLER_COLOR: Record<Caller, string> = { main: '#8fb4d9', agent: '#b48fd9' }
const START_COLOR: Record<Start, string> = { agent: '#d9875f', fork: '#8fb4d9', teammate: '#b48fd9', workflow: '#9a9a9a' }
const OUTCOME_COLOR = { ok: '#9a9a9a', error: '#e06c6c', denied: '#d9a65f' } as const
const MUTED = '#c9c9c9'

let ledger: Ledger = createLedger()
let isOpen = false
/** Effort per Agent tool call (by tool_use_id), set by the tool.call step and read by the spawn that follows. */
const efforts = new Map<string, { effort: string; routed: boolean }>()
let noticed = false
/** `calls` is the usual lists; `agents` the model and effort of every agent type; `context` what fills the window. */
let view: 'calls' | 'agents' | 'context' = 'calls'
/** The last composition read for the context view: undefined before the first read, null when none could be had. */
let composition: Composition | null | undefined
/** Counts refreshes so that a slow, older one never overwrites a newer one. */
let refreshes = 0
/** Skill expansions numbered up to this were compacted away and no longer count in the Messages split. */
let compactedThrough = 0
/** The rows last read for the agents view, shown again when the file cannot be read. */
let lastRows: RawRow[] = []
/** Expanded rows, by their button key (`skill:memory`, `inv:3`, `mcp:server`, `mtool:server/tool`, ...). */
const openKeys = new Set<string>()

/** The lists start over; the step count and the context figure describe the session and stay. */
function clearLists(): void {
  ledger = Object.assign(createLedger(), { steps: ledger.steps, context: ledger.context })
  openKeys.clear()
  view = 'calls'
  composition = undefined
  // a refresh that started before the clear must not bring its figures back
  refreshes++
}

/** What a context refresh needs of the engine. */
type Reader = {
  session: {
    usage(args: { breakdown: 'summary' }): Promise<{ context: { breakdown?: Parameters<typeof compose>[0] } }>
    messages(): Promise<Parameters<typeof compose>[1]>
  }
  ui: { invalidate(what: 'ui.render'): unknown; log(text: string): unknown }
}

/**
 * Reads the breakdown and the transcript while the context view is open. Never rejects, so callers may leave it
 * running without awaiting it; a failed read keeps the last composition and logs one line.
 */
async function refreshContext($: Reader): Promise<void> {
  if (!isOpen || view !== 'context') return
  const mine = ++refreshes
  let next: Composition | null
  try {
    const usage = await $.session.usage({ breakdown: 'summary' })
    const messages = await $.session.messages()
    const expansions = ledger.items.filter(i => i.n > compactedThrough).map(i => ({ skill: i.skill, tokens: i.tokens }))
    next = compose(usage.context.breakdown, messages, expansions)
  } catch (err) {
    if (mine === refreshes) {
      try {
        $.ui.log(`call-inspector: context breakdown not read: ${err instanceof Error ? err.name : 'error'}`)
      } catch {
        // logging must never turn a failed refresh into a failure of the hook that started it
      }
      if (composition === undefined) composition = null
      if (isOpen) $.ui.invalidate('ui.render')
    }
    return
  }
  if (mine !== refreshes) return
  composition = next
  if (isOpen) $.ui.invalidate('ui.render')
}

type Seg = { key: string; cells: number; color: string }
type Part = { text: string; color: string }

/** The table in a file's text; a file that could not be read is a table with one problem. */
function tableOf(raw: unknown): RoutingTable {
  return typeof raw === 'string' ? parseRouting(raw) : { rows: new Map(), problems: [`${ROUTING_FILE} could not be read`] }
}

/** The one notice per session about a bad row or table, once. */
function takeNotice(table: RoutingTable): string | undefined {
  if (!table.problems.length || noticed) return undefined
  noticed = true
  return `call-inspector: model routing ignored in part: ${table.problems[0]}`
}

/** What a routing press needs of the engine. */
type Api = {
  session: { root(): Promise<string> }
  fs: { read(path: string): Promise<unknown>; write(path: string, text: string): Promise<void> }
  ui: { toast(text: string): unknown }
}

/** One press: read the file again, move that one cell, write it back. Any failure leaves the file as it was. */
/** Presses are written one after another: each reads the file the previous one left. */
let writes: Promise<void> = Promise.resolve()
function cycleRoute($: Api, type: string, field: Field): Promise<void> {
  writes = writes.then(() => cycleRouteNow($, type, field))
  return writes
}
async function cycleRouteNow($: Api, type: string, field: Field): Promise<void> {
  const path = `${await $.session.root().catch(() => '.')}/${ROUTING_FILE}`
  try {
    const raw = await $.fs.read(path).catch(() => undefined)
    if (typeof raw !== 'string') throw new Error(`${ROUTING_FILE} could not be read`)
    const next = setRouteCell(raw, type, field)
    if (!next) throw new Error(`no routing table in ${ROUTING_FILE}`)
    await $.fs.write(path, next.text)
  } catch (err) {
    $.ui.toast(`call-inspector: model routing not changed: ${err instanceof Error ? err.message : String(err)}`)
  }
}

export const register: Register = (on, options) => {
  const columns = paneColumns(options.columns)
  const keep = maxEntries(options.maxEntries)
  const openOnStart = options.openOnStart === true

  on('session.start', async ($, e, next) => {
    const r = await next(e)
    ledger = createLedger()
    openKeys.clear()
    efforts.clear()
    noticed = false
    view = 'calls'
    composition = undefined
    compactedThrough = 0
    lastRows = []
    await $.command
      .register({
        name: COMMAND,
        description: 'What the session invoked, ranked by count: skills, tools, MCP calls, agents, plus context use (context|clear|stop)',
        argumentHint: '[context|clear|stop]',
        immediate: true,
      })
      .catch(err => $.ui.log(`call-inspector: /${COMMAND} not registered: ${err}`))
    const usage = await $.session.usage().catch(() => undefined)
    if (usage) windowMeasured(ledger, usage.context.window)
    if (openOnStart) {
      isOpen = true
      await $.ui.open({ id: PANE, title: 'calls', columns }).catch(err => {
        isOpen = false
        $.ui.log(`call-inspector: pane not opened: ${err}`)
      })
    }
    return r
  })

  on('command.run', { command: COMMAND }, async ($, e) => {
    const arg = e.args.trim().toLowerCase()
    if (arg === 'stop' || arg === 'close') {
      await $.ui.close({ id: PANE }).catch(() => undefined)
      isOpen = false
      return { text: 'call-inspector closed' }
    }
    if (arg === 'clear') {
      clearLists()
      if (isOpen) $.ui.invalidate('ui.render')
      return { text: 'call-inspector: list cleared' }
    }
    if (arg === 'context') view = 'context'
    try {
      await $.ui.open({ id: PANE, title: 'calls', focus: true, columns })
    } catch (err) {
      isOpen = false
      return { text: `call-inspector: pane not opened: ${err}` }
    }
    isOpen = true
    $.ui.invalidate('ui.render')
    void refreshContext($ as never)
    return {
      text: `${ledger.items.length} skill invocations · ${ledger.tools.length + ledger.mcp.length} tool calls · ${ledger.agents.length} agent spawns so far · /${COMMAND} stop closes`,
    }
  })

  // a typed command may be a skill: its expansion (skill.prompt) follows
  on('command.run', async ($, e, next) => {
    if (e.command !== COMMAND) commandRun(ledger, e.command, e.args)
    return next(e)
  })

  // the Skill tool expands inside the call; every other tool (not Agent) is recorded once it is answered
  on('tool.call', async ($, e, next) => {
    if (e.tool === 'Skill') skillToolCalled(ledger, e as unknown as Record<string, unknown>)
    const input = e as unknown as Record<string, unknown>
    let r
    try {
      r = await next(e)
    } catch (err) {
      // a call that throws is an error outcome; the failure goes on unchanged
      if (toolFinished(ledger, input, { isError: true }, keep) && isOpen) $.ui.invalidate('ui.render')
      throw err
    }
    if (toolFinished(ledger, input, (r ?? {}) as never, keep) && isOpen) $.ui.invalidate('ui.render')
    return r
  })

  // effort is not a field of the spawn event, only of the Agent call: fill it there, from the same table
  on('tool.call', { tool: 'Agent' }, async ($, e, next) => {
    const input = e as unknown as { tool_use_id?: string; subagent_type?: string; effort?: string; model?: string }
    const raw = await $.fs.read(`${await $.session.root().catch(() => ".")}/${ROUTING_FILE}`).catch(() => undefined)
    const table = tableOf(raw)
    const note = takeNotice(table)
    if (note) $.ui.toast(note)
    const fill = routeFor(table, { subagentType: input.subagent_type, effort: input.effort, fork: input.subagent_type === 'fork' })
    const effort = input.effort ?? fill.effort
    if (effort && input.tool_use_id) efforts.set(input.tool_use_id, { effort, routed: fill.effort !== undefined })
    return next(fill.effort ? ({ ...e, effort: fill.effort } as never) : e)
  })

  on('agent.spawn', async ($, e, next) => {
    const spawn = e as unknown as Parameters<typeof agentSpawned>[1] & { tool_use_id?: string; effort?: string }
    const known = spawn.tool_use_id ? efforts.get(spawn.tool_use_id) : undefined
    const raw = await $.fs.read(`${await $.session.root().catch(() => ".")}/${ROUTING_FILE}`).catch(() => undefined)
    const table = tableOf(raw)
    const note = takeNotice(table)
    if (note) $.ui.toast(note)
    const fill = routeFor(table, { ...spawn, effort: spawn.effort ?? known?.effort })
    const ran = { ...spawn, ...(fill.model ? { model: fill.model } : {}) }
    const r = await next(fill.model ? ({ ...e, model: fill.model } as never) : e)
    if ((r as { deny?: string }).deny === undefined) {
      const effort = spawn.effort ?? known?.effort
      agentSpawned(ledger, { ...ran, ...(effort ? { effort } : {}), routed: fill.model !== undefined || known?.routed === true }, keep)
      if (spawn.tool_use_id) efforts.delete(spawn.tool_use_id)
      if (isOpen) $.ui.invalidate('ui.render')
    }
    return r
  })

  on('turn.step', async function* ($, e, next) {
    const isMain = e.agentId === undefined
    if (isMain) stepSeen(ledger)
    const stream = next(e)
    for await (const c of stream) yield c
    const r = await stream.result
    if (isMain) {
      stepContext(ledger, r.usage as never)
      if (isOpen) $.ui.invalidate('ui.render')
      void refreshContext($ as never)
    }
    return r
  })

  on('session.measure', async ($, e, next) => {
    const r = await next(e)
    windowMeasured(ledger, e.context.window)
    if (isOpen) $.ui.invalidate('ui.render')
    return r
  })

  on('skill.prompt', async ($, e, next) => {
    const r = await next(e)
    skillExpanded(ledger, e, keep)
    if (isOpen) $.ui.invalidate('ui.render')
    return r
  })

  on('session.compact', async ($, e, next) => {
    const r = await next(e)
    compactedThrough = ledger.nextN - 1
    void refreshContext($ as never)
    return r
  })

  on('ui.close', async ($, e, next) => {
    if (e.id !== PANE) return next(e)
    const r = await next(e)
    isOpen = false
    return r
  })

  on('ui.press', async ($, e, next) => {
    if (e.plugin !== $.plugin.name || e.requestId !== PANE) return next(e)
    const r = await next(e)
    const key = e.element
    if (key === 'close') {
      await $.ui.close({ id: PANE }).catch(() => undefined)
      return r
    }
    const route = /^route:(.+):(model|effort)$/.exec(key)
    if (route) {
      await cycleRoute($ as never, route[1]!, route[2] as Field)
    } else if (key === 'agents') view = 'agents'
    else if (key === 'context') view = 'context'
    else if (key === 'back') view = 'calls'
    else if (key === 'clear') clearLists()
    else if (key === 'collapse') openKeys.clear()
    else if (openKeys.has(key)) openKeys.delete(key)
    else openKeys.add(key)
    if (isOpen) $.ui.invalidate('ui.render')
    if (key === 'context') void refreshContext($ as never)
    return r
  })

  on('ui.render', { component: 'Pane' }, async ($, e, next) => {
    if (e.requestId !== PANE) return next(e)
    const { Box, Text, Button } = $.ui.resolve(e)
    const width = Math.max(30, e.props.bodyColumns - 1)
    const sp = spacer(e.surface)
    const noop = () => {}

    // ---- pieces ----------------------------------------------------------------------------------------------

    const dim = (key: string, text: string) => (
      <Text key={key} dimColor>{sp(fit(text, width))}</Text>
    )

    /** Description lines, then the first lines of loaded text or of a prompt behind a rail. */
    const detail = (id: string, indent: number, lines: string[], excerpt: string[] = []) => {
      const w = width - indent - 1
      return (
        <Box key={`d${id}`} flexDirection="column" marginLeft={indent} marginBottom={1}>
          {lines.map((l, k) => (
            <Text key={`m${k}`} dimColor>{sp(fit(l, w))}</Text>
          ))}
          {excerpt.map((l, k) => (
            <Text key={`x${k}`}>
              <Text color={ACCENT}>{sp('┃ ')}</Text>
              {sp(fit(l, w - 2))}
            </Text>
          ))}
        </Box>
      )
    }

    /** A leaf line: `#n  <meta>  ~tokens`, expandable. */
    const leaf = (key: string, id: string, indent: number, label: string, meta: Part[], tokens: number) => {
      const right = `~${fmtTokens(tokens)}`
      const metaW = meta.reduce((n, m) => n + m.text.length + 1, 0)
      const labelW = Math.max(4, width - indent - 2 - metaW - right.length - 2)
      return (
        <Box key={`l${id}`} flexDirection="row" marginLeft={indent}>
          <Text color={ACCENT}>{sp(`${openKeys.has(key) ? '▾' : '▸'} `)}</Text>
          <Button key={key} plain label={sp(cell(label, labelW))} onPress={noop} />
          {meta.map((m, k) => (
            <Text key={`p${k}`} color={m.color}>{sp(` ${m.text}`)}</Text>
          ))}
          <Text color={MUTED}>{sp(` ${right}`)}</Text>
        </Box>
      )
    }

    /** A group: name, `×N`, the breakdown and extras, then its share bar and percentage. */
    const group = (o: { key: string; id: string; indent: number; label: string; count: number; share: number; parts: Part[]; segs: Seg[] }) => {
      const count = `×${o.count}`
      const lead = o.indent + 2
      const partsW = o.parts.reduce((n, p) => n + p.text.length, 0) + Math.max(0, o.parts.length - 1) * 3
      const labelW = Math.max(4, width - lead - count.length - partsW - 5)
      const pct = pctLabel(o.share).padStart(4)
      const barW = Math.max(6, width - lead - 1 - pct.length)
      const filled = o.segs.reduce((n, s) => n + s.cells, 0)
      return (
        <Box key={`g${o.id}`} flexDirection="column" marginLeft={o.indent}>
          <Box flexDirection="row">
            <Text color={ACCENT}>{sp(`${openKeys.has(o.key) ? '▾' : '▸'} `)}</Text>
            <Button key={o.key} plain label={sp(cell(o.label, labelW))} onPress={noop} />
            <Text bold>{sp(` ${count}`)}</Text>
            <Text>
              {o.parts.map((p, k) => (
                <Text key={`q${k}`} color={p.color}>{sp(`${k ? ' · ' : '  '}${p.text}`)}</Text>
              ))}
            </Text>
          </Box>
          <Text key={`b${o.id}`}>
            {sp('  ')}
            {o.segs.map((s, k) => (
              <Text key={`s${k}`} color={s.color}>{sp('█'.repeat(s.cells))}</Text>
            ))}
            <Text dimColor>{sp('░'.repeat(Math.max(0, barW - filled)))}</Text>
            <Text color={MUTED}>{sp(` ${pct}`)}</Text>
          </Text>
        </Box>
      )
    }

    /** Breakdown parts and bar segments of a count record, in the colours of its keys. */
    const pieces = <K extends string>(
      counts: Record<K, number>,
      order: readonly K[],
      share: number,
      color: Record<K, string>,
      extra: Part[] = [],
      indent = 0
    ) => {
      const total = Object.values<number>(counts).reduce((n, c) => n + c, 0)
      const base = width - indent - 2 - 6 - 13
      const parts: Part[] = [
        ...countParts(counts, order, Math.max(0, base - extra.reduce((n, x) => n + x.text.length + 3, 0))).map(p => ({ text: p.text, color: color[p.key] })),
        ...extra,
      ]
      // the same track `group` draws: lead (indent + arrow), one space, the 4-cell percentage
      const barW = Math.max(6, width - (indent + 2) - 1 - 4)
      const segs: Seg[] = total
        ? splitShare(counts, order, share, barW).map(s => ({ key: s.key, cells: s.cells, color: color[s.key] }))
        : []
      return { parts, segs }
    }

    const outcomeExtras = (g: { errors: number; denied: number }): Part[] => [
      ...(g.errors > 0 ? [{ text: `err ${g.errors}`, color: OUTCOME_COLOR.error }] : []),
      ...(g.denied > 0 ? [{ text: `denied ${g.denied}`, color: OUTCOME_COLOR.denied }] : []),
    ]

    const callLeaf = (prefix: string, c: ToolCall, indent: number) => {
      const key = `${prefix}${c.n}`
      const out: Part[] = [
        { text: c.caller, color: CALLER_COLOR[c.caller] },
        { text: `t${c.turn}`, color: MUTED },
        { text: c.outcome, color: OUTCOME_COLOR[c.outcome] },
      ]
      const rows: RenderChildren[] = [leaf(key, key, indent, `#${c.n}`, out, c.tokens)]
      if (openKeys.has(key)) {
        const others = c.argNames.filter(n => !c.summaryArgs?.includes(n))
        const names = c.summary
          ? others.length ? [`other arguments: ${others.join(', ')}`] : []
          : [c.argNames.length ? `arguments: ${c.argNames.join(', ')}` : 'arguments: none']
        rows.push(detail(key, indent + 2, names, c.summary ? c.summary.split('\n').slice(0, EXCERPT_LINES) : []))
      }
      return rows
    }

    const callGroup = (prefix: string, g: CallGroup, indent: number, nested?: () => RenderChildren[]) => {
      const key = `${prefix}${g.key}`
      const { parts, segs } = pieces(g.callers, CALLERS, g.share, CALLER_COLOR, outcomeExtras(g), indent)
      const rows: RenderChildren[] = [group({ key, id: key, indent, label: g.label, count: g.count, share: g.share, parts, segs })]
      if (openKeys.has(key)) rows.push(...(nested ? nested() : g.items.flatMap(c => callLeaf(prefix === 'tool:' ? 'tcall:' : 'mcall:', c, indent + 2))))
      return rows
    }

    const section = (title: string, total: number, rows: RenderChildren[]) => (
      <Box key={`sec-${title}`} flexDirection="column" marginTop={1}>
        <Text bold>
          <Text color={ACCENT}>{sp(`${title}  `)}</Text>
          <Text dimColor>{sp(`×${total}`)}</Text>
        </Text>
        {total === 0 ? dim(`n-${title}`, 'none yet') : rows}
      </Box>
    )

    // ---- context bar -----------------------------------------------------------------------------------------

    const ctx = ledger.context
    const ctxBarW = Math.max(6, width)
    const cb = contextBar(ctx.used, ctx.window, ctxBarW)
    const usedText = ctx.used === undefined ? '—' : fmtTokens(ctx.used)
    const ctxText = ctx.window
      ? `${usedText} / ${fmtTokens(ctx.window)}${cb.pct === undefined ? '' : ` · ${cb.pct}%`}`
      : usedText
    const contextRows = (
      <Box key="ctx" flexDirection="column">
        <Text key="ctx-h">
          <Text bold color={ACCENT}>{sp('Context  ')}</Text>
          <Text color={CONTEXT_COLOR[cb.level]}>{sp(fit(ctxText, width - 9))}</Text>
        </Text>
        {ctx.window ? (
          <Text key="ctx-b">
            <Text color={CONTEXT_COLOR[cb.level]}>{sp('█'.repeat(cb.filled))}</Text>
            <Text dimColor>{sp('░'.repeat(cb.free))}</Text>
          </Text>
        ) : null}
      </Box>
    )

    // ---- sections --------------------------------------------------------------------------------------------

    const skillRows: RenderChildren[] = []
    for (const g of groupBySkill(ledger)) {
      const key = `${KEY}${g.key}`
      const { parts, segs } = pieces(g.triggers, TRIGGERS, g.share, TRIGGER_COLOR)
      skillRows.push(group({ key, id: key, indent: 0, label: g.skill, count: g.count, share: g.share, parts, segs }))
      if (!openKeys.has(key)) continue
      for (const i of g.items as Invocation[]) {
        const ikey = `${INV}${i.n}`
        skillRows.push(
          leaf(ikey, ikey, 2, `#${i.n}`, [{ text: i.trigger, color: TRIGGER_COLOR[i.trigger] }, { text: `t${i.turn}`, color: MUTED }], i.tokens)
        )
        if (openKeys.has(ikey)) {
          const lines = [
            i.description && `description: ${i.description}`,
            i.args && `arguments: ${i.args}`,
            `source: ${i.source}${i.pluginName ? ` (${i.pluginName})` : ''}`,
            i.path && `file: ${i.path}`,
          ].filter(Boolean) as string[]
          skillRows.push(detail(ikey, 4, lines, i.excerpt))
        }
      }
    }

    const toolRows = groupTools(ledger).flatMap(g => callGroup('tool:', g, 0))

    const mcpRows = groupMcp(ledger).flatMap(g =>
      callGroup('mcp:', g, 0, () =>
        g.tools.flatMap(t => {
          const tkey = `mtool:${g.key}/${t.key}`
          const { parts, segs } = pieces(t.callers, CALLERS, t.share, CALLER_COLOR, outcomeExtras(t), 2)
          const rows: RenderChildren[] = [group({ key: tkey, id: tkey, indent: 2, label: t.label || '(unnamed)', count: t.count, share: t.share, parts, segs })]
          if (openKeys.has(tkey)) rows.push(...t.items.flatMap(c => callLeaf('mcall:', c, 4)))
          return rows
        })
      )
    )

    const agentRows = groupSpawns(ledger).flatMap(g => {
      const key = `agent:${g.key}`
      const { parts, segs } = pieces(g.starts, STARTS, g.share, START_COLOR)
      const rows: RenderChildren[] = [group({ key, id: key, indent: 0, label: g.label, count: g.count, share: g.share, parts, segs })]
      if (!openKeys.has(key)) return rows
      for (const s of g.items) {
        const skey = `spawn:${s.n}`
        rows.push(
          leaf(
            skey,
            skey,
            2,
            `#${s.n} ${s.description || s.type}`,
            [{ text: s.start, color: START_COLOR[s.start] }, ...(s.model ? [{ text: s.model, color: MUTED }] : []), ...(s.effort ? [{ text: s.effort, color: MUTED }] : []), ...(s.routed ? [{ text: 'routed', color: ACCENT }] : []), { text: `t${s.turn}`, color: MUTED }],
            s.tokens
          )
        )
        if (openKeys.has(skey)) {
          const lines = [
            `model: ${s.model ?? 'default'}`,
            `effort: ${s.effort ?? 'default'}`,
            ...(s.routed ? ['routed: filled from the model routing table'] : []),
            `background: ${s.background ? 'yes' : 'no'}`,
            ...(s.parent ? [`parent: ${s.parent}`] : []),
            ...(s.description ? [`task: ${s.description}`] : []),
          ]
          rows.push(detail(skey, 4, lines, s.excerpt))
        }
      }
      return rows
    })

    // ---- context view ----------------------------------------------------------------------------------------

    const SQUARE = { used: '■', free: '□', buffer: '▨' } as const
    const pct = (tokens: number, window: number) => `${((tokens / window) * 100).toFixed(1)}%`

    /** The matrix, the legend with expandable rows and the footer; one dim line when there is nothing to show. */
    const contextView = (comp: Composition | null | undefined) => {
      if (!comp) return <Text key="ctx-none" dimColor>{sp(fit('no context data yet', width))}</Text>
      const m = matrix(comp, e.props.bodyColumns)
      const byId = new Map(comp.rows.map(r => [r.id, r]))
      const lines: RenderChildren[] = []
      for (let at = 0; at < m.squares.length; at += m.columns) {
        lines.push(
          <Text key={`mx${at}`}>
            {m.squares.slice(at, at + m.columns).map((id, k) => {
              const row = byId.get(id)
              const marked = at + k === m.mark
              return (
                <Text key={`q${k}`} color={row?.color} dimColor={row?.kind !== 'used'}>
                  {sp(`${marked ? '◆' : SQUARE[row?.kind ?? 'used']} `)}
                </Text>
              )
            })}
          </Text>
        )
      }
      const nameW = Math.max(8, width - 2 - 2 - 8 - 7)
      const legend = comp.rows.flatMap(r => {
        const key = `ctx:${r.id}`
        const expandable = r.items.length > 0
        const figures = `${`~${fmtTokens(r.tokens)}`.padStart(8)}${pct(r.tokens, comp.window).padStart(7)}`
        const rows: RenderChildren[] = [
          <Box key={`lg-${r.id}`} flexDirection="row">
            <Text color={r.color} dimColor={r.kind !== 'used'}>{sp(`${SQUARE[r.kind]} `)}</Text>
            <Text color={ACCENT}>{sp(expandable ? (openKeys.has(key) ? '▾ ' : '▸ ') : '  ')}</Text>
            {expandable ? <Button key={key} plain label={sp(cell(r.name, nameW))} onPress={noop} /> : <Text>{sp(cell(r.name, nameW))}</Text>}
            <Text color={MUTED}>{sp(figures)}</Text>
          </Box>,
        ]
        if (expandable && openKeys.has(key)) {
          for (const [k, item] of r.items.entries()) {
            const right = `~${fmtTokens(item.tokens)}`
            rows.push(
              <Text key={`it-${r.id}-${k}`} dimColor>{sp(`    ${cell(item.label, Math.max(4, width - 4 - right.length - 1))} ${right}`)}</Text>
            )
          }
        }
        return rows
      })
      return (
        <Box key="ctx-view" flexDirection="column" marginTop={1}>
          {lines}
          <Box key="legend" flexDirection="column" marginTop={1}>{legend}</Box>
          {comp.threshold ? <Text key="ctx-mark" dimColor>{sp(fit(`◆ auto-compact at ~${fmtTokens(comp.threshold)}`, width))}</Text> : null}
          <Text key="ctx-foot" dimColor>
            {sp(fit(`live ${ctx.used === undefined ? '—' : fmtTokens(ctx.used)} (top bar) · breakdown ~${fmtTokens(comp.total)} / ${fmtTokens(comp.window)}`, width))}
          </Text>
        </Box>
      )
    }

    const counts = [ledger.items.length, ledger.tools.length, ledger.mcp.length, ledger.agents.length]
    const full = `${counts[0]} skills · ${counts[1]} tool calls · ${counts[2]} MCP calls · ${counts[3]} agent spawns`
    // on a narrow pane the labels shorten before the text would be cut
    const header = full.length <= width ? full : `${counts[0]} skills · ${counts[1]} tools · ${counts[2]} MCP · ${counts[3]} agents`

    if (view === 'agents') {
      const raw = await $.fs.read(`${await $.session.root().catch(() => '.')}/${ROUTING_FILE}`).catch(() => undefined)
      const listed = typeof raw === 'string' ? listRows(raw) : undefined
      if (listed) lastRows = listed
      const problem = listed ? undefined : `${ROUTING_FILE} could not be read or has no table`
      const known = new Set(lastRows.map(r => r.type))
      const spawned = [...new Set(ledger.agents.filter(s => s.start === 'agent').map(s => s.type))].filter(t => rowTypeFor(known, t) === undefined)
      const rows: RawRow[] = [...lastRows, ...spawned.map(type => ({ type, model: 'default', effort: 'default' }))]
      const typeW = Math.min(Math.max(10, ...rows.map(r => r.type.length)), Math.max(10, width - 30))
      const value = (type: string, field: Field, v: string) => {
        const ok = routeCycle(field).includes(v)
        return <Button key={`route:${type}:${field}`} label={sp(`${field} ${ok ? v : `${v} (invalid)`}`)} onPress={noop} />
      }
      return (
        <Box flexDirection="column">
          {contextRows}
          <Text key="h" bold>{sp(fit(header, width))}</Text>
          <Box key="agents-model" flexDirection="column" marginTop={1}>
            <Text bold>
              <Text color={ACCENT}>{sp('Agents model  ')}</Text>
              <Text dimColor>{sp(`×${rows.length}`)}</Text>
            </Text>
            {problem ? <Text key="problem" color={OUTCOME_COLOR.error}>{sp(fit(problem, width))}</Text> : null}
            {rows.map(r => (
              <Box key={`row:${r.type}`} flexDirection="row" columnGap={1}>
                <Text>{sp(cell(r.type, typeW))}</Text>
                {value(r.type, 'model', r.model)}
                {value(r.type, 'effort', r.effort)}
              </Box>
            ))}
          </Box>
          <Box key="foot" marginTop={1} flexDirection="column">
            <Box key="toolbar" flexDirection="row" columnGap={1}>
              <Button key="back" label="back" onPress={noop} />
              <Button key="close" label="close" onPress={noop} />
            </Box>
            <Text dimColor>{fit('press a value to cycle it · applies to the next spawn', width)}</Text>
          </Box>
        </Box>
      )
    }

    if (view === 'context') {
      return (
        <Box flexDirection="column">
          {contextRows}
          <Text key="h" bold>{sp(fit(header, width))}</Text>
          {contextView(composition)}
          <Box key="foot" marginTop={1} flexDirection="column">
            <Box key="toolbar" flexDirection="row" columnGap={1}>
              <Button key="collapse" label="collapse" onPress={noop} />
              <Button key="back" label="back" onPress={noop} />
              <Button key="close" label="close" onPress={noop} />
            </Box>
            <Text dimColor>{fit('▸ expand a row · ~ estimated tokens · % of the window', width)}</Text>
          </Box>
        </Box>
      )
    }

    return (
      <Box flexDirection="column">
        {contextRows}
        <Text key="h" bold>{sp(fit(header, width))}</Text>
        {section('Skills', ledger.items.length, skillRows)}
        {section('Tools', ledger.tools.length, toolRows)}
        {section('MCP', ledger.mcp.length, mcpRows)}
        {section('Agents', ledger.agents.length, agentRows)}
        <Box key="foot" marginTop={1} flexDirection="column">
          <Box key="toolbar" flexDirection="row" columnGap={1}>
            <Button key="collapse" label="collapse" onPress={noop} />
            <Button key="context" label="context" onPress={noop} />
            <Button key="agents" label="agents model" onPress={noop} />
            <Button key="clear" label="clear" onPress={noop} />
            <Button key="close" label="close" onPress={noop} />
          </Box>
          <Text dimColor>{fit('▸ expand a row · ~ estimated tokens · tN = request number', width)}</Text>
        </Box>
      </Box>
    )
  })
}

/** Desktop and the remote surfaces collapse runs of spaces; keep them. */
function spacer(surface: RenderSurface): (s: string) => string {
  return surface === 'terminal' ? s => s : s => s.replace(/ /g, '\u00a0')
}

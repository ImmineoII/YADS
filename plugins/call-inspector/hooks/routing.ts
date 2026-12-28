/**
 * call-inspector: the model and effort a subagent type runs with, from the table in
 * `.project/facts/model-routing.md`. Plain data in, plain data out; the hooks do the reading.
 */

export const ROUTING_FILE = '.project/facts/model-routing.md'
export const MODELS = ['haiku', 'sonnet', 'opus', 'fable']
export const EFFORTS = ['low', 'medium', 'high', 'xhigh', 'max']

export type Route = { model?: string; effort?: string }
export type RoutingTable = {
  /** Valid rows by agent type; a row with both fields `default` is not kept. */
  rows: Map<string, Route>
  /** What was wrong, one line each (an ignored row or the whole table). */
  problems: string[]
}

const cells = (line: string): string[] =>
  line
    .trim()
    .replace(/^\|/, '')
    .replace(/\|$/, '')
    .split('|')
    .map(c => c.trim().replace(/^`+|`+$/g, '').trim())

/** Parses the markdown rows of the table; an unparsable table is ignored whole, a bad row alone. */
export function parseRouting(text: string): RoutingTable {
  const rows = new Map<string, Route>()
  const problems: string[] = []
  const lines = text.split('\n').map(l => l.trim())
  const head = lines.findIndex(isHead)
  if (head < 0) return { rows, problems: [`no "Agent type | Model | Effort" table in ${ROUTING_FILE}`] }
  for (const line of lines.slice(head + 1)) {
    if (!line.startsWith('|')) break
    const c = cells(line)
    if (c.every(s => /^:?-{2,}:?$/.test(s) || s === '')) continue
    if (c.length !== 3 || c[0] === '') {
      problems.push(`row "${line.trim().slice(0, 40)}" is not three cells`)
      continue
    }
    const [type, model, effort] = c as [string, string, string]
    if (model !== 'default' && !MODELS.includes(model)) {
      problems.push(`${type}: unknown model "${model}"`)
      continue
    }
    if (effort !== 'default' && !EFFORTS.includes(effort)) {
      problems.push(`${type}: unknown effort "${effort}"`)
      continue
    }
    if (model === 'default' && effort === 'default') continue
    rows.set(type, { ...(model !== 'default' ? { model } : {}), ...(effort !== 'default' ? { effort } : {}) })
  }
  return { rows, problems }
}

/** Prefix of the `yads` plugin's agents; the table template names them without it. */
const YADS_PREFIX = 'yads:'

/** The row type that covers a spawned type: its own, else for a `yads` agent the same name without the prefix. */
export function rowTypeFor(rows: { has(type: string): boolean }, type: string): string | undefined {
  if (rows.has(type)) return type
  const bare = type.startsWith(YADS_PREFIX) ? type.slice(YADS_PREFIX.length) : undefined
  return bare !== undefined && rows.has(bare) ? bare : undefined
}

/** What the table fills for a spawn: only a field the spawn leaves unset, only for a plain `agent` start. */
export function routeFor(
  table: RoutingTable,
  spawn: { subagentType?: string; model?: string; effort?: string | number; fork?: boolean; isTeammate?: boolean; workflow?: unknown }
): Route {
  if (spawn.fork || spawn.isTeammate || spawn.workflow) return {}
  const type = rowTypeFor(table.rows, spawn.subagentType || 'general-purpose')
  const row = type === undefined ? undefined : table.rows.get(type)
  if (!row) return {}
  return {
    ...(row.model && !spawn.model ? { model: row.model } : {}),
    ...(row.effort && spawn.effort === undefined ? { effort: row.effort } : {}),
  }
}

export const MODEL_CYCLE = ['default', ...MODELS]
export const EFFORT_CYCLE = ['default', ...EFFORTS]
export type Field = 'model' | 'effort'
/** A row as written in the file, values untouched (an unknown value stays as text). */
export type RawRow = { type: string; model: string; effort: string }

export function routeCycle(field: Field): string[] {
  return field === 'effort' ? EFFORT_CYCLE : MODEL_CYCLE
}

/** The value after `current` in the cycle; a value outside the cycle goes to its first (`default`). */
export function nextValue(cycle: string[], current: string): string {
  const i = cycle.indexOf(current)
  return i < 0 ? cycle[0]! : cycle[(i + 1) % cycle.length]!
}

const strip = (c: string): string => c.replace(/^`+|`+$/g, '').trim()
const isHead = (line: string): boolean => {
  const c = cells(line).map(s => s.toLowerCase())
  return c.length === 3 && c[0] === 'agent type' && c[1] === 'model' && c[2] === 'effort'
}
const rawCells = (line: string): string[] => line.trim().replace(/^\|/, '').replace(/\|$/, '').split('|').map(c => c.trim())
const isSeparator = (c: string[]): boolean => c.every(s => /^:?-{2,}:?$/.test(s) || s === '')

/** Every three-cell row of the table in file order, or undefined when there is no table. */
export function listRows(text: string): RawRow[] | undefined {
  const lines = text.split(/\r?\n/)
  const head = lines.findIndex(isHead)
  if (head < 0) return undefined
  const out: RawRow[] = []
  for (const line of lines.slice(head + 1)) {
    if (!line.trim().startsWith('|')) break
    const c = rawCells(line)
    if (isSeparator(c) || c.length !== 3 || c[0] === '') continue
    out.push({ type: strip(c[0]!), model: strip(c[1]!), effort: strip(c[2]!) })
  }
  // a type with two rows routes by the last one (parseRouting), so the view lists that one only
  return out.filter((r, i) => !out.some((o, j) => j > i && o.type === r.type))
}

/** A separator cell of the given width that keeps the original's alignment colons. */
const separatorCell = (orig: string, w: number): string => {
  const l = orig.startsWith(':') ? ':' : ''
  const r = orig.endsWith(':') && orig.length > 1 ? ':' : ''
  return l + '-'.repeat(Math.max(1, w - l.length - r.length)) + r
}

/** What a new row's type may contain: it comes from event data and is written into a markdown table. */
const SAFE_TYPE = /^[A-Za-z0-9][A-Za-z0-9_.:-]{0,59}$/

/**
 * Moves one field of one row to the next value of its cycle and returns the new text, with the table
 * re-aligned to its widest cell and every other line untouched; a type with no row gets one appended.
 * Undefined when the text has no table.
 */
export function setRouteCell(text: string, type: string, field: Field): { text: string; value: string } | undefined {
  const eol = text.includes('\r\n') ? '\r\n' : '\n'
  const lines = text.split(eol)
  const head = lines.findIndex(isHead)
  if (head < 0) return undefined
  let end = head + 1
  while (end < lines.length && lines[end]!.trim().startsWith('|')) end++
  const cycle = routeCycle(field)
  const col = field === 'model' ? 1 : 2
  type Line = { kind: 'row' | 'sep' | 'keep'; cells: string[]; raw: string }
  const table: Line[] = lines.slice(head, end).map(raw => {
    const c = rawCells(raw)
    if (isSeparator(c)) return { kind: 'sep', cells: c, raw }
    return { kind: c.length === 3 && c[0] !== '' ? 'row' : 'keep', cells: c, raw }
  })
  let value = ''
  // the last row of a type wins when the spawn is routed, so it is the one a press changes
  const hit = table.reduce((found, l, i) => (i > 0 && l.kind === 'row' && strip(l.cells[0]!) === type ? i : found), -1)
  if (hit >= 0) {
    const cell = table[hit]!.cells[col]!
    value = nextValue(cycle, strip(cell))
    table[hit]!.cells[col] = cell.startsWith('`') ? `\`${value}\`` : value
  } else {
    if (!SAFE_TYPE.test(type)) throw new Error(`the agent type "${type.slice(0, 30)}" cannot be written as a table row`)
    value = nextValue(cycle, 'default')
    table.push({ kind: 'row', cells: [type, field === 'model' ? value : 'default', field === 'effort' ? value : 'default'], raw: '' })
  }
  const width = [0, 1, 2].map(c => Math.max(3, ...table.filter(l => l.kind === 'row').map(l => l.cells[c]!.length)))
  const pad = (c: string[]) => `| ${c.map((s, i) => s.padEnd(width[i]!)).join(' | ')} |`
  const rebuilt = table.map(l => (l.kind === 'keep' ? l.raw : l.kind === 'sep' ? pad(width.map((w, i) => separatorCell(l.cells[i] ?? '', w))) : pad(l.cells)))
  return { text: [...lines.slice(0, head), ...rebuilt, ...lines.slice(end)].join(eol), value }
}

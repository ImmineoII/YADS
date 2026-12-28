/**
 * call-inspector: what fills the context window, as plain data.
 *
 * `compose` turns the engine's `summary` breakdown and the transcript into the rows of the context view (fixed
 * overhead from the breakdown, the Messages figure split by origin); `matrix` allots the window's squares to the
 * rows. Message text is measured by length and never kept.
 */
import { estimate } from './skills.ts'

export type RowKind = 'used' | 'free' | 'buffer'
export type Item = { label: string; tokens: number }
export type Row = { id: string; name: string; tokens: number; kind: RowKind; color: string; items: Item[] }
export type Composition = {
  rows: Row[]
  /** The breakdown's own total and window (an estimate: it need not equal the live figure of the top bar). */
  total: number
  window: number
  threshold?: number
}

/** The slice of the engine's breakdown the view reads. */
export type BreakdownLike = {
  categories: { name: string; tokens: number; kind: string }[]
  totalTokens: number
  maxTokens: number
  memoryFiles?: { path: string; tokens: number }[]
  mcpTools?: { name: string; serverName: string; tokens: number }[]
  agents?: { agentType: string; tokens?: number }[]
  skills?: { tokens: number; skillFrontmatter: { name: string; tokens: number }[] }
  slashCommands?: { tokens: number }
  autoCompactThreshold?: number
}

/** The slice of a transcript message the split reads. */
export type MessageLike = {
  role: 'user' | 'assistant'
  text: string
  toolUses?: { tool_use_id: string; tool: string; input?: Record<string, unknown> }[]
  toolResults?: { tool_use_id: string; text: string }[]
}

export type Expansion = { skill: string; tokens: number }

/** Fixed, distinct terminal colours, one per category; Free space and the buffer are dim greys and a brown. */
export const COLORS = {
  system: '#e06c6c',
  tools: '#d9875f',
  mcp: '#d9a65f',
  agents: '#e6d36a',
  skills: '#8fd96a',
  commands: '#4fbf8f',
  memory: '#5fc7c7',
  prompts: '#8fb4d9',
  replies: '#6f8ff0',
  results: '#9a7ff0',
  mcpResults: '#b48fd9',
  expansions: '#d98fc8',
  agentResults: '#e06ca0',
  other: '#c9c9c9',
  free: '#6b6b6b',
  buffer: '#8a6f4f',
} as const

type Spec = { id: string; name: string; color: string }

/** The legend order of the view. */
const OVERHEAD: (Spec & { match: RegExp })[] = [
  { id: 'system', name: 'System prompt', color: COLORS.system, match: /^system prompt/i },
  { id: 'tools', name: 'System tools (built-in)', color: COLORS.tools, match: /^system tools/i },
  { id: 'mcp', name: 'MCP tool schemas', color: COLORS.mcp, match: /^mcp tools/i },
  { id: 'agents', name: 'Custom agents', color: COLORS.agents, match: /^custom agents/i },
  { id: 'skills', name: 'Skills listing', color: COLORS.skills, match: /^skills/i },
  { id: 'commands', name: 'Slash commands', color: COLORS.commands, match: /^slash commands/i },
  { id: 'memory', name: 'Memory files', color: COLORS.memory, match: /^memory files/i },
]

const byTokens = (a: Item, b: Item): number => b.tokens - a.tokens || a.label.localeCompare(b.label)

function sum(items: { tokens: number }[]): number {
  return items.reduce((n, i) => n + i.tokens, 0)
}

function grouped(entries: Item[]): Item[] {
  const by = new Map<string, number>()
  for (const e of entries) by.set(e.label, (by.get(e.label) ?? 0) + e.tokens)
  return [...by].map(([label, tokens]) => ({ label, tokens })).sort(byTokens)
}

/** The skill's name without a `plugin:` prefix, as the rest of the mod matches it. */
function bareName(skill: string): string {
  return skill.slice(skill.lastIndexOf(':') + 1)
}

function sizeOf(value: unknown): number {
  try {
    return JSON.stringify(value)?.length ?? 0
  } catch {
    return 0
  }
}

type Split = { id: string; name: string; color: string; tokens: number; items: Item[] }

/** The Messages total in its parts: raw estimates by origin, then Other for the rest (never negative). */
export function splitMessages(messages: MessageLike[], expansions: Expansion[], total: number): Split[] {
  const toolOf = new Map<string, string>()
  let promptChars = 0
  let replyChars = 0
  const builtin: Item[] = []
  const mcp: Item[] = []
  let agentTokens = 0
  for (const m of messages) {
    if (m.role === 'user') promptChars += m.text.length
    else replyChars += m.text.length
    for (const u of m.toolUses ?? []) {
      toolOf.set(u.tool_use_id, u.tool)
      replyChars += sizeOf(u.input)
    }
  }
  for (const m of messages) {
    for (const r of m.toolResults ?? []) {
      const tool = toolOf.get(r.tool_use_id) ?? 'unknown'
      const tokens = estimate(r.text.length)
      if (tool === 'Agent' || tool === 'Task') agentTokens += tokens
      else if (tool.startsWith('mcp__')) mcp.push({ label: tool.split('__')[1] ?? tool, tokens })
      else builtin.push({ label: tool, tokens })
    }
  }
  const expansionItems = grouped(expansions.map(e => ({ label: bareName(e.skill), tokens: e.tokens })))
  const expanded = sum(expansionItems)
  const parts: Split[] = [
    { id: 'prompts', name: 'Your prompts', color: COLORS.prompts, tokens: Math.max(0, estimate(promptChars) - expanded), items: [] },
    { id: 'replies', name: 'Assistant replies (text and thinking)', color: COLORS.replies, tokens: estimate(replyChars), items: [] },
    { id: 'results', name: 'Tool results (built-in)', color: COLORS.results, tokens: sum(builtin), items: grouped(builtin) },
    { id: 'mcpResults', name: 'MCP results', color: COLORS.mcpResults, tokens: sum(mcp), items: grouped(mcp) },
    { id: 'expansions', name: 'Skill expansions', color: COLORS.expansions, tokens: expanded, items: expansionItems },
    { id: 'agentResults', name: 'Agent results', color: COLORS.agentResults, tokens: agentTokens, items: [] },
  ]
  const raw = sum(parts)
  const factor = raw > total && raw > 0 ? total / raw : 1
  if (factor < 1) {
    // the estimate overshoots the engine's figure: shrink every part (and its items) in proportion
    const scaled = parts.map(p => ({ ...p, exact: p.tokens * factor }))
    let left = total - scaled.reduce((n, p) => n + Math.floor(p.exact), 0)
    const order = [...scaled].sort((a, b) => b.exact - Math.floor(b.exact) - (a.exact - Math.floor(a.exact)))
    const tokens = new Map(scaled.map(p => [p.id, Math.floor(p.exact)]))
    for (const p of order) {
      if (left <= 0) break
      tokens.set(p.id, tokens.get(p.id)! + 1)
      left--
    }
    for (const p of parts) {
      p.tokens = tokens.get(p.id) ?? 0
      p.items = p.items.map(i => ({ ...i, tokens: Math.round(i.tokens * factor) })).filter(i => i.tokens > 0)
    }
  }
  return [...parts, { id: 'other', name: 'Other', color: COLORS.other, tokens: Math.max(0, total - sum(parts)), items: [] }]
}

/** The rows of the view in legend order; null when the engine gave no usable breakdown. */
export function compose(breakdown: BreakdownLike | undefined, messages: MessageLike[], expansions: Expansion[]): Composition | null {
  if (!breakdown || !(breakdown.maxTokens > 0) || !Array.isArray(breakdown.categories)) return null
  const used = breakdown.categories.filter(c => c.kind === 'used')
  const take = (re: RegExp): number => sum(used.filter(c => re.test(c.name)))
  const details: Record<string, { fallback: number; items: Item[] }> = {
    mcp: {
      fallback: sum(breakdown.mcpTools ?? []),
      items: serverTools(breakdown.mcpTools ?? []),
    },
    agents: {
      fallback: sum((breakdown.agents ?? []).map(a => ({ tokens: a.tokens ?? 0 }))),
      items: (breakdown.agents ?? []).map(a => ({ label: a.agentType, tokens: a.tokens ?? 0 })).sort(byTokens),
    },
    skills: {
      fallback: breakdown.skills?.tokens ?? 0,
      items: (breakdown.skills?.skillFrontmatter ?? []).map(s => ({ label: s.name, tokens: s.tokens })).sort(byTokens),
    },
    commands: { fallback: breakdown.slashCommands?.tokens ?? 0, items: [] },
    memory: {
      fallback: sum(breakdown.memoryFiles ?? []),
      items: (breakdown.memoryFiles ?? []).map(f => ({ label: f.path, tokens: f.tokens })).sort(byTokens),
    },
  }
  const rows: Row[] = OVERHEAD.map(o => {
    const d = details[o.id]
    const tokens = take(o.match) || d?.fallback || 0
    return { id: o.id, name: o.name, tokens, kind: 'used' as const, color: o.color, items: d?.items ?? [] }
  })
  const claimed = new Set(OVERHEAD.flatMap(o => used.filter(c => o.match.test(c.name))))
  const messagesTotal = Math.max(0, take(/^messages/i))
  const unplaced = sum(used.filter(c => !claimed.has(c) && !/^messages/i.test(c.name)))
  const parts = splitMessages(messages, expansions, messagesTotal)
  const other = parts.find(p => p.id === 'other')!
  other.tokens += unplaced
  rows.push(...parts.map(p => ({ id: p.id, name: p.name, color: p.color, tokens: p.tokens, kind: 'used' as const, items: p.items })))
  const free = sum(breakdown.categories.filter(c => c.kind === 'free'))
  const buffer = sum(breakdown.categories.filter(c => c.kind === 'buffer'))
  rows.push({ id: 'free', name: 'Free space', tokens: free, kind: 'free', color: COLORS.free, items: [] })
  rows.push({ id: 'buffer', name: 'Autocompact buffer', tokens: buffer, kind: 'buffer', color: COLORS.buffer, items: [] })
  return {
    rows: rows.filter(r => r.tokens > 0 || r.kind === 'free'),
    total: breakdown.totalTokens,
    window: breakdown.maxTokens,
    ...(breakdown.autoCompactThreshold ? { threshold: breakdown.autoCompactThreshold } : {}),
  }
}

/** `server › tool` items, the heaviest server first and its tools by tokens. */
function serverTools(tools: { name: string; serverName: string; tokens: number }[]): Item[] {
  const servers = new Map<string, Item[]>()
  for (const t of tools) {
    const name = t.name.startsWith(`mcp__${t.serverName}__`) ? t.name.slice(`mcp__${t.serverName}__`.length) : t.name
    servers.set(t.serverName, [...(servers.get(t.serverName) ?? []), { label: `${t.serverName} › ${name}`, tokens: t.tokens }])
  }
  return [...servers.values()]
    .sort((a, b) => sum(b) - sum(a) || a[0]!.label.localeCompare(b[0]!.label))
    .flatMap(items => items.sort(byTokens))
}

export type Matrix = {
  columns: number
  /** The row id of every square, left to right, top to bottom. */
  squares: string[]
  /** The square where auto-compaction starts, when the engine reports a threshold. */
  mark?: number
}

/** Matrix width: 10, 20 for a window of a million or more, 5 on a narrow pane body. */
export function matrixColumns(window: number, bodyColumns: number): number {
  if (bodyColumns < 40) return 5
  return window >= 1_000_000 ? 20 : 10
}

/** Squares allotted by largest remainder, every row above 0 tokens getting at least one (taken from the largest). */
export function matrix(comp: Composition, bodyColumns: number): Matrix {
  const columns = matrixColumns(comp.window, bodyColumns)
  const size = (comp.window >= 1_000_000 ? 20 : 10) * 10
  const others = sum(comp.rows.filter(r => r.kind !== 'free'))
  const rows = comp.rows.map(r => (r.kind === 'free' ? { ...r, tokens: Math.max(r.tokens, comp.window - others) } : r))
  const whole = Math.max(comp.window, sum(rows)) || 1
  const quota = rows.map(r => (r.tokens / whole) * size)
  const count = quota.map(Math.floor)
  let left = size - count.reduce((n, c) => n + c, 0)
  const order = quota.map((q, i) => i).sort((a, b) => quota[b]! - count[b]! - (quota[a]! - count[a]!) || a - b)
  for (let k = 0; left > 0 && order.length; k++, left--) count[order[k % order.length]!]!++
  rows.forEach((r, i) => {
    if (r.tokens > 0 && count[i] === 0) {
      let big = 0
      count.forEach((c, j) => {
        if (c > count[big]!) big = j
      })
      count[big]!--
      count[i] = 1
    }
  })
  const squares = rows.flatMap((r, i) => Array<string>(count[i]!).fill(r.id))
  const mark = comp.threshold ? Math.min(size - 1, Math.floor((comp.threshold / whole) * size)) : undefined
  return { columns, squares, ...(mark === undefined ? {} : { mark }) }
}

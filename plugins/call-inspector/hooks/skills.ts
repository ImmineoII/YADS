/**
 * call-inspector: what the session invoked (skills, tools, MCP calls, agent spawns) as plain data.
 *
 * A skill invocation is one `skill.prompt`: the engine expanded a skill's text for
 * the model. How it was reached (typed as `/name`, the Skill tool, or a
 * preload) is matched from the `command.run` and `tool.call` that came just
 * before it. Sizes are estimates (about 4 characters a token); the engine
 * reports none per skill.
 */

import type { Spawn, ToolCall } from './calls.ts'

export type Trigger = 'slash' | 'tool' | 'preload'

export type Invocation = {
  /** 1-based, across the session. */
  n: number
  skill: string
  source: string
  pluginName?: string
  trigger: Trigger
  /** Main-loop requests seen so far when it landed (counted per main-loop request); 0 = before the first. */
  turn: number
  /** Estimated tokens of the expanded text. */
  tokens: number
  description: string
  args: string
  path?: string
  /** First lines of the loaded text. */
  excerpt: string[]
}

export type Pending = { skill: string; args: string }

export type Ledger = {
  items: Invocation[]
  nextN: number
  /** Main-loop requests seen. */
  steps: number
  slash?: Pending
  tool?: Pending
  /** Built-in tool calls (not `Skill`, not `Agent`, not MCP), oldest first. */
  tools: ToolCall[]
  /** MCP tool calls, oldest first. */
  mcp: ToolCall[]
  /** Agent spawns, oldest first. */
  agents: Spawn[]
  /** Numbering is per kind. */
  nextTool: number
  nextMcp: number
  nextAgent: number
  /** What the context window holds after the last completed main-loop request, and its size. */
  context: { used?: number; window?: number }
}

export type SkillPrompt = {
  skill: string
  text: string
  frontmatter?: Record<string, unknown>
  source: string
  pluginName?: string
  path?: string
}

export const CHARS_PER_TOKEN = 4
export const EXCERPT_LINES = 12

export function createLedger(): Ledger {
  return { items: [], nextN: 1, steps: 0, tools: [], mcp: [], agents: [], nextTool: 1, nextMcp: 1, nextAgent: 1, context: {} }
}

export function estimate(chars: number): number {
  return chars <= 0 ? 0 : Math.max(1, Math.round(chars / CHARS_PER_TOKEN))
}

/** `plugin:name` and `name` are the same skill for matching. */
function sameSkill(a: string, b: string): boolean {
  return skillKey(a) === skillKey(b)
}

/** A command was typed: if it is a skill, its expansion follows. */
export function commandRun(l: Ledger, command: string, args: string): void {
  l.slash = { skill: command, args }
}

/** The Skill tool was called with these arguments. */
export function skillToolCalled(l: Ledger, input: Record<string, unknown>): void {
  const name = typeof input.skill === 'string' ? input.skill : typeof input.name === 'string' ? input.name : ''
  if (!name) return
  l.tool = { skill: name, args: typeof input.args === 'string' ? input.args : '' }
}

export function stepSeen(l: Ledger): void {
  l.steps += 1
}

/** A skill's text was expanded: record it with the trigger the earlier events point at. */
export function skillExpanded(l: Ledger, p: SkillPrompt, keep: number): Invocation {
  let trigger: Trigger = 'preload'
  let args = ''
  if (l.slash && sameSkill(l.slash.skill, p.skill)) {
    trigger = 'slash'
    args = l.slash.args
    l.slash = undefined
  } else if (l.tool && sameSkill(l.tool.skill, p.skill)) {
    trigger = 'tool'
    args = l.tool.args
    l.tool = undefined
  }
  const d = p.frontmatter?.description
  const inv: Invocation = {
    n: l.nextN++,
    skill: p.skill,
    source: p.source,
    ...(p.pluginName ? { pluginName: p.pluginName } : {}),
    trigger,
    turn: l.steps,
    tokens: estimate(p.text.length),
    description: typeof d === 'string' ? d.replace(/\s+/g, ' ').trim() : '',
    args,
    ...(p.path ? { path: p.path } : {}),
    excerpt: p.text.split('\n').slice(0, EXCERPT_LINES),
  }
  l.items.push(inv)
  if (l.items.length > keep) l.items.splice(0, l.items.length - keep)
  return inv
}

export type Summary = { total: number; distinct: number; tokens: number; counts: { skill: string; count: number }[] }

export function summarize(l: Ledger): Summary {
  // the same grouping as the rows, so the header and the rows always agree
  const groups = groupBySkill(l)
  return {
    total: l.items.length,
    distinct: groups.length,
    tokens: groups.reduce((n, g) => n + g.tokens, 0),
    counts: groups.map(g => ({ skill: g.skill, count: g.count })),
  }
}

export const TRIGGERS: Trigger[] = ['slash', 'tool', 'preload']

export type SkillGroup = {
  /** Matching key: `plugin:name` and `name` are the same skill. */
  key: string
  /** The name as first seen. */
  skill: string
  count: number
  /** count / total invocations, 0..1. */
  share: number
  triggers: Record<Trigger, number>
  tokens: number
  /** This skill's invocations, oldest first. */
  items: Invocation[]
}

function skillKey(skill: string): string {
  return skill.replace(/^\//, '').split(':').pop()!.toLowerCase()
}

/** One group per distinct skill, most invoked first (ties by name). Derived from the ledger on every call. */
export function groupBySkill(l: Ledger): SkillGroup[] {
  const by = new Map<string, SkillGroup>()
  for (const i of l.items) {
    const key = skillKey(i.skill)
    let g = by.get(key)
    if (!g) {
      g = { key, skill: i.skill, count: 0, share: 0, triggers: { slash: 0, tool: 0, preload: 0 }, tokens: 0, items: [] }
      by.set(key, g)
    }
    g.count += 1
    g.triggers[i.trigger] += 1
    g.tokens += i.tokens
    g.items.push(i)
  }
  const total = l.items.length
  const groups = [...by.values()]
  for (const g of groups) g.share = total ? g.count / total : 0
  return groups.sort((a, b) => b.count - a.count || a.skill.localeCompare(b.skill))
}

/** `42%`, or `<1%` when the share rounds to zero. */
export function pctLabel(share: number): string {
  const pct = Math.round(share * 100)
  return pct === 0 && share > 0 ? '<1%' : `${pct}%`
}

/**
 * The filled part of a share bar, split by key in proportion to `counts`. The cells add up to
 * `round(share × barWidth)` (at least 1, at most `barWidth`); the split uses the largest remainder and
 * drops segments that get no cell.
 */
export function splitShare<K extends string>(
  counts: Record<K, number>,
  order: readonly K[],
  share: number,
  barWidth: number,
): { key: K; cells: number }[] {
  const width = Math.max(0, Math.floor(barWidth))
  const present = order.filter(k => counts[k] > 0)
  const total = present.reduce((n, k) => n + counts[k], 0)
  if (total <= 0 || width === 0) return []
  const fill = Math.min(width, Math.max(1, Math.round(share * width)))
  const parts = present.map(key => {
    const exact = (counts[key] / total) * fill
    return { key, cells: Math.floor(exact), rest: exact - Math.floor(exact) }
  })
  let left = fill - parts.reduce((n, p) => n + p.cells, 0)
  for (const p of [...parts].sort((a, b) => b.rest - a.rest)) {
    if (left <= 0) break
    p.cells += 1
    left -= 1
  }
  return parts.filter(p => p.cells > 0).map(({ key, cells }) => ({ key, cells }))
}

/**
 * The counts of a row as `slash 3 · tool 2`; when that is wider than `room` cells it falls back to `s3 · t2` so a
 * row never outgrows the pane.
 */
export function countParts<K extends string>(counts: Record<K, number>, order: readonly K[], room: number): { key: K; text: string }[] {
  const present = order.filter(k => counts[k] > 0)
  const full = present.map(key => ({ key, text: `${key} ${counts[key]}` }))
  const width = full.reduce((n, p) => n + p.text.length, 0) + Math.max(0, full.length - 1) * 3
  if (width <= room) return full
  return present.map(key => ({ key, text: `${key[0]}${counts[key]}` }))
}

/** The skill's bar: `splitShare` over its trigger counts. */
export function barSegments(g: Pick<SkillGroup, 'count' | 'share' | 'triggers'>, barWidth: number): { trigger: Trigger; cells: number }[] {
  if (g.count <= 0) return []
  return splitShare(g.triggers, TRIGGERS, g.share, barWidth).map(({ key, cells }) => ({ trigger: key, cells }))
}

export function triggerParts(g: Pick<SkillGroup, 'triggers'>, room: number): { trigger: Trigger; text: string }[] {
  return countParts(g.triggers, TRIGGERS, room).map(({ key, text }) => ({ trigger: key, text }))
}

export function fmtTokens(n: number): string {
  if (n < 1000) return String(n)
  if (n < 100_000) return `${(n / 1000).toFixed(1)}k`
  return `${Math.round(n / 1000)}k`
}

/** Cuts `text` to `width` cells with an ellipsis. */
export function fit(text: string, width: number): string {
  const w = Math.max(1, Math.floor(width))
  const chars = Array.from(text)
  return chars.length <= w ? text : chars.slice(0, Math.max(0, w - 1)).join('') + '…'
}

/** `text` cut or padded to exactly `width` cells. */
export function cell(text: string, width: number): string {
  const t = fit(text, width)
  return t + ' '.repeat(Math.max(0, width - Array.from(t).length))
}

export function maxEntries(v: unknown): number {
  const n = typeof v === 'number' && Number.isFinite(v) ? Math.round(v) : 200
  return Math.min(2000, Math.max(10, n))
}

export function paneColumns(v: unknown): number {
  const n = typeof v === 'number' && Number.isFinite(v) ? Math.round(v) : 56
  return Math.min(120, Math.max(36, n))
}

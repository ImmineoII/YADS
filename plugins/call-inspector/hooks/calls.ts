/**
 * call-inspector: tool calls, MCP calls, agent spawns and the context figure as plain data.
 *
 * A call records the names of its arguments, the masked value of its main argument (`callSummary`, in memory only)
 * and the size of its result; a spawn the first lines of its prompt. Sizes are estimates (about 4 characters a token).
 */
import { EXCERPT_LINES, estimate } from './skills.ts'
import type { Ledger } from './skills.ts'

export type Caller = 'main' | 'agent'
export type Outcome = 'ok' | 'error' | 'denied'
export type Start = 'agent' | 'fork' | 'teammate' | 'workflow'

export const CALLERS: Caller[] = ['main', 'agent']
export const STARTS: Start[] = ['agent', 'fork', 'teammate', 'workflow']

export type ToolCall = {
  /** Per kind (tool calls and MCP calls are numbered apart), 1-based. */
  n: number
  /** The tool as the model names it: `Bash`, `mcp__server__tool`. */
  tool: string
  /** MCP only: the server, and the tool without the `mcp__server__` prefix. */
  server?: string
  name: string
  caller: Caller
  /** Main-loop requests seen so far when it was answered. */
  turn: number
  outcome: Outcome
  /** Estimated tokens of the result. */
  tokens: number
  /** Names of the arguments. */
  argNames: string[]
  /** The main argument's value (the command, the path, the pattern), secrets masked, at most SUMMARY_CHARS; kept in memory only. */
  summary?: string
  /** The arguments `summary` shows, so the others can be listed by name. */
  summaryArgs?: string[]
}

export type Spawn = {
  n: number
  type: string
  description: string
  model?: string
  /** The effort the spawn ran with, when one was set (by the call or the table). */
  effort?: string
  /** The routing table filled the model or the effort. */
  routed?: boolean
  start: Start
  turn: number
  background: boolean
  parent?: string
  /** Estimated tokens of the prompt. */
  tokens: number
  /** First lines of the prompt. */
  excerpt: string[]
}

/** `mcp__server__tool` → `{ server, name }`; null for any other tool. */
export function parseMcp(tool: string): { server: string; name: string } | null {
  if (!tool.startsWith('mcp__')) return null
  const rest = tool.slice('mcp__'.length)
  const cut = rest.indexOf('__')
  if (cut < 0) return { server: rest, name: '' }
  return { server: rest.slice(0, cut), name: rest.slice(cut + 2) }
}

/** `Skill` and `Agent` calls are counted as skills and spawns, not as tool calls. */
export function isCounted(tool: string): boolean {
  return tool !== 'Skill' && tool !== 'Agent'
}

const RESERVED = new Set(['tool', 'tool_use_id', 'consent', 'agentId', 'requestMeta'])

/** Longest summary kept: enough for a long command, small enough that 200 kept calls stay light. */
export const SUMMARY_CHARS = 400

/** The arguments that say what a call did, per tool; any other tool shows the first of IDENTIFYING_ARGS it has. */
const MAIN_ARGS: Record<string, string[]> = {
  Bash: ['command'],
  Read: ['file_path'],
  Edit: ['file_path'],
  Write: ['file_path'],
  NotebookEdit: ['notebook_path'],
  Grep: ['pattern', 'path'],
  Glob: ['pattern', 'path'],
  WebFetch: ['url'],
  WebSearch: ['query'],
  ToolSearch: ['query'],
}

/**
 * Arguments that name what a call works on rather than carry content: an MCP or other unlisted tool shows only one
 * of these, so a message body, a page's text or a document never reaches the pane.
 */
const IDENTIFYING_ARGS = ['command', 'query', 'q', 'url', 'file_path', 'path', 'pattern', 'name', 'id', 'title']

/**
 * Values that look like credentials. Names match anywhere in a word, so `PGPASSWORD=` and `GITHUB_TOKEN=` are caught
 * as well as `token=`; credentials are masked, personal data (an e-mail in a query) is not.
 */
const SECRET_PATTERNS: [RegExp, string][] = [
  [/\b(Bearer|Basic)\s+[^\s"']+/gi, '$1 ***'],
  [/(\w+:\/\/[^/\s:@]+:)[^\s/]*@/g, '$1***@'],
  [/([A-Za-z0-9_-]*(?:api[_-]?key|token|secret|password|passwd|pwd|auth)[A-Za-z0-9_]*["']?\s*[:=]\s*)(?!Bearer\b|Basic\b|\*\*\*)("[^"]*"|'[^']*'|[^\s"'&,}]+)/gi, '$1***'],
  [/(--(?:password|passwd|token|secret|api-key)(?:=|\s+))("[^"]*"|'[^']*'|\S+)/gi, '$1***'],
  [/(\s-p)(?=[^\s-])\S+/g, '$1***'],
  [/(\s-u\s+[^\s:]+:)\S+/g, '$1***'],
  [/\b(gh[pousr]|github_pat|npm|sk|xox[bp])[-_][A-Za-z0-9_-]{8,}/g, '***'],
  [/\beyJ[A-Za-z0-9_-]{8,}\.[A-Za-z0-9_-]{8,}\.[A-Za-z0-9_-]*/g, '***'],
  [/\bAKIA[0-9A-Z]{16}\b/g, '***'],
]

/** Masks what looks like a credential; a pane is not a place for secrets even when the call carried one. */
export function redact(text: string): string {
  return SECRET_PATTERNS.reduce((t, [re, to]) => t.replace(re, to), text)
}

/** The main argument values of a call, masked and capped, or undefined when it has none. */
export function callSummary(tool: string, e: Record<string, unknown>): { summary: string; args: string[] } | undefined {
  const names = MAIN_ARGS[tool] ?? IDENTIFYING_ARGS.filter(k => typeof e[k] === 'string').slice(0, 1)
  const args = names.filter(k => typeof e[k] === 'string' && (e[k] as string).length > 0)
  if (args.length === 0) return undefined
  const text = redact(args.map(k => e[k] as string).join('  '))
  return { summary: text.length > SUMMARY_CHARS ? `${text.slice(0, SUMMARY_CHARS - 1)}…` : text, args }
}

export type ToolAnswer = { deny?: string; isError?: boolean; text?: string; result?: unknown }

function sizeOf(a: ToolAnswer): number {
  if (typeof a.deny === 'string') return a.deny.length
  if (typeof a.text === 'string') return a.text.length
  if (a.result === undefined) return 0
  try {
    return JSON.stringify(a.result)?.length ?? 0
  } catch {
    return 0
  }
}

function prune<T>(list: T[], keep: number): void {
  if (list.length > keep) list.splice(0, list.length - keep)
}

/** A tool call was answered: record it (a no-op for `Skill` and `Agent`). Returns the record. */
export function toolFinished(l: Ledger, e: Record<string, unknown>, a: ToolAnswer, keep: number): ToolCall | undefined {
  const tool = typeof e.tool === 'string' ? e.tool : ''
  if (!tool || !isCounted(tool)) return undefined
  const mcp = parseMcp(tool)
  const outcome: Outcome = typeof a.deny === 'string' ? 'denied' : a.isError === true ? 'error' : 'ok'
  const sum = callSummary(tool, e)
  const call: Omit<ToolCall, 'n'> = {
    tool,
    ...(mcp ? { server: mcp.server } : {}),
    name: mcp ? mcp.name : tool,
    caller: typeof e.agentId === 'string' ? 'agent' : 'main',
    turn: l.steps,
    outcome,
    tokens: estimate(sizeOf(a)),
    argNames: Object.keys(e).filter(k => !RESERVED.has(k)),
    ...(sum ? { summary: sum.summary, summaryArgs: sum.args } : {}),
  }
  if (mcp) {
    const rec = { n: l.nextMcp++, ...call }
    l.mcp.push(rec)
    prune(l.mcp, keep)
    return rec
  }
  const rec = { n: l.nextTool++, ...call }
  l.tools.push(rec)
  prune(l.tools, keep)
  return rec
}

export type SpawnInput = {
  prompt?: string
  description?: string
  subagentType?: string
  model?: string
  effort?: string
  routed?: boolean
  background?: boolean
  fork?: boolean
  isTeammate?: boolean
  workflow?: unknown
  parentAgentId?: string
}

/** An agent was started: record it with how it was started. */
export function agentSpawned(l: Ledger, e: SpawnInput, keep: number): Spawn {
  const prompt = typeof e.prompt === 'string' ? e.prompt : ''
  const rec: Spawn = {
    n: l.nextAgent++,
    type: e.subagentType || 'general-purpose',
    description: typeof e.description === 'string' ? e.description : '',
    ...(e.model ? { model: e.model } : {}),
    ...(e.effort ? { effort: e.effort } : {}),
    ...(e.routed ? { routed: true } : {}),
    start: e.workflow ? 'workflow' : e.isTeammate ? 'teammate' : e.fork ? 'fork' : 'agent',
    turn: l.steps,
    background: e.background === true,
    ...(e.parentAgentId ? { parent: e.parentAgentId } : {}),
    tokens: estimate(prompt.length),
    excerpt: prompt.split('\n').slice(0, EXCERPT_LINES),
  }
  l.agents.push(rec)
  prune(l.agents, keep)
  return rec
}

// ---- context -----------------------------------------------------------------------------------------------

export type Usage = {
  input_tokens?: number
  cache_read_input_tokens?: number
  cache_creation_input_tokens?: number
  output_tokens?: number
}

/** What the context holds after a request: everything it sent plus what it answered. */
export function contextUsed(u: Usage): number {
  return (u.input_tokens ?? 0) + (u.cache_read_input_tokens ?? 0) + (u.cache_creation_input_tokens ?? 0) + (u.output_tokens ?? 0)
}

/** A main-loop request completed with this `usage` (null = it failed: the last good figure stays). */
export function stepContext(l: Ledger, usage: Usage | null | undefined): void {
  if (usage) l.context.used = contextUsed(usage)
}

export function windowMeasured(l: Ledger, window: number | undefined): void {
  if (typeof window === 'number' && window > 0) l.context.window = window
}

export type ContextLevel = 'low' | 'fair' | 'warn' | 'alert'
export const FAIR_AT = 0.4
export const WARN_AT = 0.6
export const ALERT_AT = 0.75
export const CONTEXT_COLOR: Record<ContextLevel, string> = { low: '#16A34A', fair: '#65A30D', warn: '#CA8A04', alert: '#DC2626' }

export type ContextBar = { pct?: number; filled: number; free: number; level: ContextLevel }

/** Cells of the context bar: nothing known yet = empty track; no window = no bar at all (`free` 0, `filled` 0). */
export function contextBar(used: number | undefined, window: number | undefined, barWidth: number): ContextBar {
  const width = Math.max(0, Math.floor(barWidth))
  if (!window || window <= 0) return { filled: 0, free: 0, level: 'low' }
  if (used === undefined) return { filled: 0, free: width, level: 'low' }
  const ratio = Math.min(1, Math.max(0, used / window))
  const filled = used > 0 ? Math.min(width, Math.max(1, Math.round(ratio * width))) : 0
  return {
    pct: Math.round(ratio * 100),
    filled,
    free: width - filled,
    level: ratio >= ALERT_AT ? 'alert' : ratio >= WARN_AT ? 'warn' : ratio >= FAIR_AT ? 'fair' : 'low',
  }
}

// ---- grouping ----------------------------------------------------------------------------------------------

export type CallGroup = {
  key: string
  label: string
  count: number
  share: number
  callers: Record<Caller, number>
  errors: number
  denied: number
  tokens: number
  /** Oldest first. */
  items: ToolCall[]
}

export type McpGroup = CallGroup & { tools: CallGroup[] }

function rank<T extends { label: string; count: number }>(groups: T[]): T[] {
  return groups.sort((a, b) => b.count - a.count || a.label.localeCompare(b.label))
}

function groupCalls(list: ToolCall[], keyOf: (c: ToolCall) => string, total: number): CallGroup[] {
  const by = new Map<string, CallGroup>()
  for (const c of list) {
    const key = keyOf(c)
    let g = by.get(key)
    if (!g) {
      g = { key, label: key, count: 0, share: 0, callers: { main: 0, agent: 0 }, errors: 0, denied: 0, tokens: 0, items: [] }
      by.set(key, g)
    }
    g.count += 1
    g.callers[c.caller] += 1
    if (c.outcome === 'error') g.errors += 1
    if (c.outcome === 'denied') g.denied += 1
    g.tokens += c.tokens
    g.items.push(c)
  }
  const groups = [...by.values()]
  for (const g of groups) g.share = total ? g.count / total : 0
  return rank(groups)
}

/** One group per built-in tool, most called first (ties by name). */
export function groupTools(l: Ledger): CallGroup[] {
  return groupCalls(l.tools, c => c.tool, l.tools.length)
}

/** One group per MCP server, most called first; each carries its tools ranked the same way. */
export function groupMcp(l: Ledger): McpGroup[] {
  return groupCalls(l.mcp, c => c.server ?? '', l.mcp.length).map(g => ({
    ...g,
    tools: groupCalls(g.items, c => c.name, g.count),
  }))
}

export type SpawnGroup = {
  key: string
  label: string
  count: number
  share: number
  starts: Record<Start, number>
  tokens: number
  /** Oldest first. */
  items: Spawn[]
}

/** One group per agent type, most spawned first (ties by name). */
export function groupSpawns(l: Ledger): SpawnGroup[] {
  const by = new Map<string, SpawnGroup>()
  for (const s of l.agents) {
    let g = by.get(s.type)
    if (!g) {
      g = { key: s.type, label: s.type, count: 0, share: 0, starts: { agent: 0, fork: 0, teammate: 0, workflow: 0 }, tokens: 0, items: [] }
      by.set(s.type, g)
    }
    g.count += 1
    g.starts[s.start] += 1
    g.tokens += s.tokens
    g.items.push(s)
  }
  const groups = [...by.values()]
  for (const g of groups) g.share = l.agents.length ? g.count / l.agents.length : 0
  return rank(groups)
}

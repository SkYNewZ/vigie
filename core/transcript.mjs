import { closeSync, fstatSync, openSync, readSync } from 'node:fs'

const ASKS = new Set(['AskUserQuestion', 'ExitPlanMode'])
const MAX_BACKLOG = 32 * 1024 * 1024
const MINUTE = 60_000

export const emptyTranscript = () => ({
  pending: new Map(), action: null, text: null, plan: null, contextTokens: null, model: null, lastAt: 0, minutes: new Map(), background: new Map(),
})

export const oneLine = (s, max = 160) => {
  const flat = String(s ?? '').replace(/\s+/g, ' ').trim()
  return flat.length > max ? `${flat.slice(0, max - 1)}…` : flat
}
export const plainText = s => String(s ?? '').replace(/\[([^\]]+)\]\([^)]*\)/g, '$1').replace(/\*\*|`|^#+ /gm, '')
const base = p => String(p ?? '').split('/').pop()

const KINDS = {
  Read: 'read', Grep: 'read', Glob: 'read', LSP: 'read', Edit: 'write', Write: 'write', NotebookEdit: 'write',
  Bash: 'run', Monitor: 'run', Agent: 'delegate', Task: 'delegate', Workflow: 'delegate', SendMessage: 'delegate',
  WebSearch: 'web', WebFetch: 'web', AskUserQuestion: 'ask', ExitPlanMode: 'ask',
}

export function describeTool(name, input = {}) {
  const kind = KINDS[name] ?? (/browser|chrome|playwright/i.test(name) ? 'web' : 'tool')
  const detail = input.description ?? (input.file_path && base(input.file_path)) ?? input.pattern ?? input.query ?? input.skill ?? input.url ?? input.command?.replace(/^(\s*\w+=("[^"]*"|\$\([^)]*\)|[^\s;]*)\s*(;|&&|\n)\s*)+/, '')
  return { kind, tool: name.replace(/^mcp__.*__/, ''), label: oneLine(detail ?? name.replace(/^mcp__.*__/, '').replaceAll('_', ' ')) }
}

function applyPlan(plan, input) {
  if (Array.isArray(input.items)) return input.items.map(i => ({ label: oneLine(i.content, 80), status: i.status }))
  if (!plan) return plan
  const next = plan.map(i => ({ ...i }))
  if (input.advance) {
    for (const i of next) if (i.status === 'in_progress') i.status = 'completed'
    const following = next.find(i => i.status === 'pending')
    if (following) following.status = 'in_progress'
  }
  for (const n of input.done ?? []) if (next[n - 1]) next[n - 1].status = 'completed'
  if (input.start && next[input.start - 1]) next[input.start - 1].status = 'in_progress'
  return next
}

export function countLine(t, at) {
  if (!at) return
  t.lastAt = Math.max(t.lastAt, at)
  const m = Math.floor(at / MINUTE)
  t.minutes.set(m, (t.minutes.get(m) ?? 0) + 1)
}

function trackBackground(t, result, call, at) {
  if (result?.task_id) t.background.delete(result.task_id)
  if (result?.backgroundTaskId) t.background.set(result.backgroundTaskId, { kind: 'command', label: call?.label ?? 'Commande', at, until: Infinity })
  else if (result?.taskId && 'timeoutMs' in result) {
    t.background.set(result.taskId, { kind: 'monitor', label: call?.label ?? 'Surveillance', at, until: result.persistent ? Infinity : at + result.timeoutMs })
  }
}

// A restarted session has lost the commands of its previous process, though the transcript never says so.
export const runningBackground = (t, now, startedAt = 0) =>
  [...t.background].filter(([, b]) => b.at >= startedAt && b.until > now).map(([id, { kind, label, at }]) => ({ id, kind, label, since: at }))

export function applyLine(t, line) {
  let e
  try { e = JSON.parse(line) } catch { return }
  const notice = typeof e.content === 'string' ? e.content : typeof e.message?.content === 'string' ? e.message.content : ''
  if (notice.startsWith('<task-notification>') && /<status>/.test(notice)) t.background.delete(notice.match(/<task-id>([^<]+)/)?.[1])
  if (e.type !== 'assistant' && e.type !== 'user') return
  const at = Date.parse(e.timestamp) || 0
  countLine(t, at)
  const content = Array.isArray(e.message?.content) ? e.message.content : []
  if (e.type === 'user') {
    for (const c of content) if (c.type === 'tool_result') {
      trackBackground(t, e.toolUseResult, t.pending.get(c.tool_use_id), at)
      t.pending.delete(c.tool_use_id)
    }
    if (!content.some(c => c.type === 'tool_result')) t.pending.clear()
    return
  }
  const u = e.message?.usage
  if (u) t.contextTokens = (u.input_tokens ?? 0) + (u.cache_read_input_tokens ?? 0) + (u.cache_creation_input_tokens ?? 0)
  if (e.message?.model?.startsWith('claude')) t.model = e.message.model
  for (const c of content) {
    if (c.type === 'text' && c.text?.trim()) t.text = { value: oneLine(plainText(c.text), 280), at }
    if (c.type !== 'tool_use') continue
    if (c.name.endsWith('update_plan')) { t.plan = applyPlan(t.plan, c.input ?? {}); continue }
    if (c.name.endsWith('wrap_up')) { t.plan = t.plan?.map(i => ({ ...i, status: 'completed' })) ?? null; continue }
    t.action = { ...describeTool(c.name, c.input), at }
    const question = ASKS.has(c.name)
      ? oneLine(c.input?.questions?.[0]?.question ?? 'Plan à valider', 280)
      : null
    t.pending.set(c.id, { question, label: t.action.label, at })
  }
}

export const pendingQuestion = t => [...t.pending.values()].find(p => p.question) ?? null

export function waitingText(t, waitingFor) {
  const asked = pendingQuestion(t)?.question
  if (asked) return asked
  const blocked = [...t.pending.values()].at(-1)
  if (/permission/.test(waitingFor ?? '')) return blocked ? `Autoriser : ${blocked.label}` : 'Une autorisation à donner'
  return 'Une réponse à donner'
}

export function activity(t, now, width = 30) {
  const end = Math.floor(now / MINUTE)
  for (const m of t.minutes.keys()) if (m <= end - 240) t.minutes.delete(m)
  return Array.from({ length: width }, (_, i) => t.minutes.get(end - width + 1 + i) ?? 0)
}

export class TranscriptReader {
  #files = new Map()
  #apply
  #empty

  constructor(apply = applyLine, empty = emptyTranscript) {
    this.#apply = apply
    this.#empty = empty
  }

  read(path) {
    let fd
    try { fd = openSync(path, 'r') } catch { return this.#empty() }
    try {
      const { size } = fstatSync(fd)
      let f = this.#files.get(path)
      if (!f || size < f.offset) {
        f = { offset: Math.max(0, size - MAX_BACKLOG), rest: Buffer.alloc(0), t: this.#empty() }
        this.#files.set(path, f)
      }
      if (size > f.offset) {
        const chunk = Buffer.alloc(size - f.offset)
        const n = readSync(fd, chunk, 0, chunk.length, f.offset)
        f.offset += n
        const buf = Buffer.concat([f.rest, chunk.subarray(0, n)])
        const cut = buf.lastIndexOf(10) + 1
        f.rest = Buffer.from(buf.subarray(cut))
        for (const line of buf.subarray(0, cut).toString('utf8').split('\n')) if (line) this.#apply(f.t, line)
      }
      return f.t
    } finally { closeSync(fd) }
  }

  keepOnly(paths) {
    for (const p of this.#files.keys()) if (!paths.has(p)) this.#files.delete(p)
  }
}

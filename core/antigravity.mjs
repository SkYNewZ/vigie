import { execFile } from 'node:child_process'
import { existsSync } from 'node:fs'
import { homedir } from 'node:os'
import { basename, join } from 'node:path'
import { DatabaseSync } from 'node:sqlite'
import { fileURLToPath, pathToFileURL } from 'node:url'
import { READS } from './codex.mjs'
import { TranscriptReader, activity, countLine, emptyTranscript, oneLine, plainText } from './transcript.mjs'

const REFRESH = 5000
const CONFIRM = 1000
const DAY = 24 * 3600_000
const SILENCE = 15 * 60_000
const RUNNING = 'CASCADE_RUN_STATUS_RUNNING'
const IDLE = 'CASCADE_RUN_STATUS_IDLE'
const NO_ANSWER = 'Une réponse à donner'

const FAMILIES = `
  with recursive family(id) as (
    select value from json_each(?)
    union select c.conversation_id from conversation_summaries c join family on c.parent_conversation_id = family.id
  )
  select conversation_id id, parent_conversation_id parent, title, preview, agent_name agentName, step_count steps,
    last_modified_time modified, workspace_uris folders, status, not_fully_idle notFullyIdle, killed
  from conversation_summaries where conversation_id in family`
const WAITING = 'select idx from steps where status = 9 and idx > ? order by idx limit 1'

export const emptyAntigravity = () => ({ ...emptyTranscript(), startedAt: 0, turnAt: 0, turnStep: -1, command: null, backgrounded: null })

const NOTHING = { held: new Map(), live: new Map() }

// An agy that starts opens the files of other conversations for an instant, so one listing proves nothing.
// T3 Code keeps no lock and may close an idle database: such a conversation lives as long as its process.
export function follow(before, listing, hasLocks = root => existsSync(join(root, 'presence'))) {
  const held = new Map()
  const pids = new Set()
  let pid
  for (const line of listing.split('\n')) {
    if (/^p\d+$/.test(line)) pids.add(pid = line)
    const [, root, folder, id] = line.match(/^n(\/.+)\/(conversations|presence)\/([^/]+)\.(?:db(?:-wal|-shm)?|lock)$/) ?? []
    if (!root || (folder === 'presence') !== hasLocks(root)) continue
    held.set(`${pid} ${root} ${id}`, { pid, root, id, locks: folder === 'presence' })
  }
  const kept = [...before.live].filter(([, c]) => !c.locks && pids.has(c.pid))
  const confirmed = [...held].filter(([key]) => before.held.has(key))
  return { held, live: new Map([...kept, ...confirmed]) }
}

export function byRoot({ live }) {
  const roots = new Map()
  for (const { root, id } of live.values()) roots.set(root, (roots.get(root) ?? new Set()).add(id))
  return roots
}

const KINDS = [
  [/^mcp_/, 'tool'], [/^ask_/, 'ask'], [/command/, 'run'], [/subagent|^send_message$/, 'delegate'],
  [/web|browser|url/, 'web'], [/write|edit|replace|patch/, 'write'], [/read|view|list|grep|find|search/, 'read'],
]

const decode = value => { try { return JSON.parse(value) } catch { return value } }

export function describeCall(name, args) {
  const tool = String(name)
  const input = Object.fromEntries(Object.entries(args ?? {}).map(([k, v]) => [k, decode(v)]))
  const kind = READS.test(input.CommandLine ?? '') ? 'read' : KINDS.find(([pattern]) => pattern.test(tool))?.[1] ?? 'tool'
  const label = input.toolSummary || input.CommandLine || (input.Path && basename(String(input.Path))) || input.Role
    || (kind === 'ask' ? 'Pose une question' : tool.replace(/^mcp_/, '').replaceAll('_', ' '))
  const question = kind === 'ask' ? oneLine(input.questions?.[0]?.question ?? NO_ANSWER, 280) : null
  return { action: { kind, tool, label: oneLine(label) }, question }
}

export function applyAntigravityLine(t, line) {
  let e
  try { e = JSON.parse(line) } catch { return }
  const at = Date.parse(e.created_at) || 0
  countLine(t, at)
  t.startedAt ||= at
  if (e.type === 'USER_INPUT') {
    t.turnAt = at
    t.turnStep = e.step_index
    t.pending.clear()
  } else if (e.type === 'GENERIC') {
    if (e.status === 'RUNNING') t.backgrounded = t.pending.get(e.step_index) ?? t.backgrounded
    t.pending.delete(e.step_index)
  } else if (e.type === 'PLANNER_RESPONSE') {
    if ('input_tokens' in e) t.contextTokens = e.input_tokens + (e.cache_read_tokens ?? 0)
    t.model = e.model ?? t.model
    if (e.content?.trim()) t.text = { value: oneLine(plainText(e.content), 280), at }
    for (const [i, c] of (e.tool_calls ?? []).entries()) {
      const step = e.step_index + 1 + i
      const { action, question } = describeCall(c.name, c.args)
      const call = { id: `step-${step}`, question, label: action.label, at }
      t.action = { ...action, at }
      t.pending.set(step, call)
      if (c.name === 'run_command') t.command = call
    }
  }
}

export function antigravityState({ status, notFullyIdle, question, runningAgents }) {
  if (question) return 'needs_you'
  if (status === RUNNING || runningAgents > 0) return 'working'
  if (status !== IDLE) return 'unknown'
  return notFullyIdle ? 'background' : 'idle'
}

// agy and T3 Code can close their databases, and even a read-only open would then recreate their -shm and -wal files.
export function query(file, sql, ...args) {
  const url = pathToFileURL(file)
  if (!existsSync(`${file}-shm`)) url.search = 'immutable=1'
  let db
  try {
    db = new DatabaseSync(url, { readOnly: true })
    return db.prepare(sql).all(...args)
  } catch { return [] } finally { db?.close() }
}

// A session killed at a prompt keeps its waiting step for ever, so only steps after the last user input count.
function waitingFor(file, t) {
  const [step] = query(file, WAITING, t.turnStep)
  if (!step) return null
  const call = t.pending.get(step.idx)
  return { question: call?.question ?? (call ? `Autoriser : ${call.label}` : NO_ANSWER), at: call?.at || t.lastAt }
}

const folderOf = uris => { try { return fileURLToPath(JSON.parse(uris)[0]) } catch { return homedir() } }

export class AntigravityCollector {
  #reader = new TranscriptReader(applyAntigravityLine, emptyAntigravity)
  #files = NOTHING
  #askedAt = 0
  #asking = false

  #openNow(now) {
    const { held, live } = this.#files
    const wait = [...held.keys()].every(key => live.has(key)) ? REFRESH : CONFIRM
    if (this.#asking || now - this.#askedAt < wait) return byRoot(this.#files)
    this.#askedAt = now
    try {
      // -nP: without it lsof looks up the name of every host agy talks to.
      execFile('/usr/sbin/lsof', ['-w', '-nP', '-a', '-c', 'agy', '-Fn'], { timeout: 10_000, maxBuffer: 16 * 1024 * 1024 }, (error, listing) => {
        this.#asking = false
        if (!error || error.code === 1) this.#files = follow(this.#files, listing)
      })
      this.#asking = true
    } catch {}
    return byRoot(this.#files)
  }

  #sessions(root, ids, now, seen) {
    const rows = query(join(root, 'conversation_summaries.db'), FAMILIES, JSON.stringify([...ids]))
    const all = rows.filter(row => ids.has(row.id) || now - Date.parse(row.modified) < DAY).map(row => {
      const path = join(root, 'brain', row.id, '.system_generated/logs/transcript.jsonl')
      seen.add(path)
      const t = this.#reader.read(path)
      const running = row.status === RUNNING && !row.killed && (ids.has(row.id) || now - t.lastAt < SILENCE)
      return { row, t, running, ask: running ? waitingFor(join(root, 'conversations', `${row.id}.db`), t) : null }
    })
    const below = id => all.filter(c => c.row.parent === id).flatMap(c => [c, ...below(c.row.id)])
    return all.filter(({ row }) => ids.has(row.id) && !row.parent && row.steps > 0).map(({ row, t, ask: own }) => {
      const children = below(row.id)
      const ask = own ?? children.find(c => c.ask)?.ask ?? null
      const state = antigravityState({ status: row.status, notFullyIdle: row.notFullyIdle, question: ask, runningAgents: children.filter(c => c.running).length })
      const modified = Date.parse(row.modified)
      const job = t.backgrounded ?? t.command ?? { id: 'background', label: 'Commande', at: t.lastAt || modified }
      const traces = children.map(c => activity(c.t, now))
      const cwd = folderOf(row.folders)
      return {
        id: row.id, agent: 'antigravity', title: oneLine(row.title || row.preview || basename(cwd), 80), cwd, branch: null, state,
        since: ask?.at || (state === 'background' && job.at) || (state === 'working' && t.turnAt) || t.lastAt || modified,
        question: ask?.question ?? null, action: t.action, text: t.text, lastAt: t.lastAt || null, plan: null,
        background: state === 'background' ? [{ id: job.id, kind: 'command', label: job.label, since: job.at }] : [],
        agents: children.map(c => ({
          id: c.row.id, name: oneLine(c.row.title || c.row.preview || (c.row.agentName !== 'self' && c.row.agentName) || 'Sous-agent', 80), model: c.t.model, running: c.running,
          startedAt: c.t.startedAt || Date.parse(c.row.modified), endedAt: c.running ? null : c.t.lastAt || Date.parse(c.row.modified), action: c.running ? c.t.action : null,
        })),
        contextTokens: t.contextTokens, model: t.model,
        activity: activity(t, now).map((n, i) => n + traces.reduce((sum, trace) => sum + trace[i], 0)),
        link: null,
      }
    })
  }

  collect(now, open = this.#openNow(now)) {
    const seen = new Set()
    const sessions = [...open].flatMap(([root, ids]) => { try { return this.#sessions(root, ids, now, seen) } catch { return [] } })
    this.#reader.keepOnly(seen)
    return sessions
  }
}

import { readdirSync, readFileSync, statSync } from 'node:fs'
import { homedir } from 'node:os'
import { join } from 'node:path'
import { DatabaseSync } from 'node:sqlite'
import { TranscriptReader, activity, countLine, emptyTranscript, oneLine, pendingQuestion, plainText } from './transcript.mjs'

const CODEX = process.env.CODEX_HOME || join(homedir(), '.codex')
const DAY = 24 * 3600_000
const SILENCE = 15 * 60_000

export const emptyCodex = () => ({ ...emptyTranscript(), turnOpen: false, turnAt: 0 })

export const READS = /^\s*(cat|sed -n|rg|grep|ls|head|tail|nl|fd|find|tree|git (show|diff|log|status))\b/
const jsString = (source, key) => {
  const found = source.match(new RegExp(`["']?${key}["']?\\s*:\\s*("(?:[^"\\\\]|\\\\.)*")`))
  try { return found ? JSON.parse(found[1]) : null } catch { return null }
}

export function describeCall(name, input = '') {
  const source = String(input)
  const command = jsString(source, 'cmd')
  if (command) return { kind: READS.test(command) ? 'read' : 'run', tool: 'exec_command', label: oneLine(command) }
  if (/apply_patch/.test(source) || name === 'apply_patch') {
    const file = source.match(/\*\*\* (?:Update|Add|Delete) File: ([^\n\\"]+)/)?.[1]
    return { kind: 'write', tool: 'apply_patch', label: file ? file.split('/').pop() : 'Modifie des fichiers' }
  }
  const tool = name === 'exec' ? (source.match(/tools\.(\w+)/)?.[1] ?? name) : name
  if (/spawn_agent|send_message$|followup_task|^wait$|list_agents/.test(tool)) return { kind: 'delegate', tool, label: oneLine(jsString(source, 'task_name') ?? 'Travaille avec ses agents') }
  if (/request_user_input/.test(tool)) return { kind: 'ask', tool, label: 'Pose une question' }
  if (/web|browser|search/.test(tool)) return { kind: 'web', tool, label: oneLine(jsString(source, 'q') ?? jsString(source, 'query') ?? 'Cherche sur le web') }
  if (/view_image/.test(tool)) return { kind: 'read', tool, label: 'Regarde une image' }
  return { kind: 'tool', tool, label: oneLine(tool.replace(/^mcp__/, '').replaceAll('_', ' ')) }
}

// shortcut: Codex does not record the approval itself, so an approved command looks blocked until it ends;
// read the app-server socket if long approved commands make this misleading.
function questionOf(name, input) {
  const source = String(input ?? '')
  if (/request_user_input/.test(`${name} ${source}`)) return oneLine(jsString(source, 'question') ?? 'Une réponse à donner', 280)
  if (/sandbox_permissions["']?\s*:\s*["']require_escalated/.test(source)) return oneLine(plainText(jsString(source, 'justification') ?? `Autoriser : ${jsString(source, 'cmd') ?? 'une commande'}`), 280)
  return null
}

export function applyCodexLine(t, line) {
  let e
  try { e = JSON.parse(line) } catch { return }
  const p = e.payload ?? {}
  const at = Date.parse(e.timestamp) || 0
  if (e.type === 'event_msg' || e.type === 'response_item') countLine(t, at)
  switch (p.type) {
    case 'task_started': t.turnOpen = true; t.turnAt = at; return
    case 'task_complete': case 'turn_aborted': t.turnOpen = false; t.turnAt = at; t.pending.clear(); return
    case 'token_count': t.contextTokens = p.info?.last_token_usage?.input_tokens ?? t.contextTokens; return
    case 'message': {
      const text = p.role === 'assistant' ? p.content?.find(c => c.type === 'output_text')?.text : null
      if (text?.trim()) t.text = { value: oneLine(plainText(text), 280), at }
      return
    }
    case 'function_call': case 'custom_tool_call': {
      const input = p.arguments ?? p.input
      t.action = { ...describeCall(p.name, input), at }
      t.pending.set(p.call_id, { question: questionOf(p.name, input), label: t.action.label, at })
      return
    }
    case 'function_call_output': case 'custom_tool_call_output': t.pending.delete(p.call_id)
  }
}

export function codexState({ turnOpen, question, unread, runningAgents }) {
  if (question) return 'needs_you'
  if (turnOpen || runningAgents > 0) return 'working'
  return unread ? 'unread' : 'idle'
}

const parentOf = source => { try { return JSON.parse(source).subagent?.thread_spawn?.parent_thread_id ?? null } catch { return null } }

export class CodexCollector {
  #reader = new TranscriptReader(applyCodexLine, emptyCodex)
  #dbs = new Map()

  #query(file, sql, ...args) {
    try {
      if (!this.#dbs.has(file)) this.#dbs.set(file, new DatabaseSync(join(CODEX, file), { readOnly: true }))
      return this.#dbs.get(file).prepare(sql).all(...args)
    } catch {
      this.#dbs.delete(file)
      return []
    }
  }

  #stateFile() {
    const versions = readdirSync(CODEX).map(f => f.match(/^state_(\d+)\.sqlite$/)).filter(Boolean)
    return versions.sort((a, b) => b[1] - a[1])[0]?.[0]
  }

  #unread() {
    const [row] = this.#query('.codex-global-state.sqlite', "select value from settings where key = 'electron-thread-read-state-v1'")
    const ids = new Set()
    try { for (const hosts of Object.values(JSON.parse(row.value).unreadByIdentity)) for (const list of Object.values(hosts)) for (const id of list) ids.add(id) } catch {}
    return ids
  }

  collect(now) {
    let file, loaded
    try {
      file = this.#stateFile()
      loaded = new Set(readdirSync(join(CODEX, 'thread-writer-locks')).map(f => f.replace('.lock', '')))
    } catch { return [] }
    if (!file) return []
    const rows = this.#query(file, 'select id, rollout_path, name, title, source, cwd, model, git_branch, agent_nickname, created_at_ms from threads where archived = 0 and updated_at > ?', Math.floor((now - DAY) / 1000))
    const seen = new Set()
    const threads = rows.flatMap(row => {
      let mtime
      try { mtime = statSync(row.rollout_path).mtimeMs } catch { return [] }
      if (!loaded.has(row.id) && now - mtime > SILENCE) return []
      seen.add(row.rollout_path)
      const t = this.#reader.read(row.rollout_path)
      return [{ row, t, mtime, open: t.turnOpen && (loaded.has(row.id) || now - mtime < SILENCE) }]
    })
    this.#reader.keepOnly(seen)
    const unread = this.#unread()
    return threads.filter(({ row, open }) => !row.source.startsWith('{') && (open || loaded.has(row.id))).map(({ row, t, open }) => {
      const agents = threads.filter(c => parentOf(c.row.source) === row.id).map(c => ({
        id: c.row.id, name: c.row.agent_nickname ?? c.row.name ?? 'Sous-agent', model: c.row.model, running: c.open,
        startedAt: c.row.created_at_ms, endedAt: c.open ? null : c.mtime, action: c.open ? c.t.action : null, trace: activity(c.t, now),
      }))
      const ask = open ? pendingQuestion(t) : null
      const state = codexState({ turnOpen: open, question: ask, unread: unread.has(row.id), runningAgents: agents.filter(a => a.running).length })
      return {
        id: row.id, agent: 'codex', title: oneLine(row.name || row.title || 'Nouvelle tâche', 80), cwd: row.cwd, branch: row.git_branch, state,
        since: ask?.at || t.turnAt || row.created_at_ms, question: ask?.question ?? null, action: t.action, text: t.text, lastAt: t.lastAt || null,
        plan: null, agents: agents.map(({ trace: _, ...a }) => a), contextTokens: t.contextTokens, model: row.model,
        activity: activity(t, now).map((n, i) => n + agents.reduce((sum, a) => sum + a.trace[i], 0)),
        link: `codex://threads/${row.id}`,
      }
    })
  }
}

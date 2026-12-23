import { existsSync, readdirSync, readFileSync, statSync } from 'node:fs'
import { homedir } from 'node:os'
import { basename, join } from 'node:path'
import { AntigravityCollector } from './antigravity.mjs'
import { CodexCollector } from './codex.mjs'
import { logoOf } from './logo.mjs'
import { adopt, delegatesOf } from './t3.mjs'
import { TranscriptReader, activity, pendingQuestion, runningBackground, waitingText } from './transcript.mjs'

const CLAUDE = process.env.CLAUDE_CONFIG_DIR || join(homedir(), '.claude')
const DESKTOP = join(homedir(), 'Library/Application Support/Claude/claude-code-sessions')
// shortcut: a subagent silent for 15 min counts as gone, raise it if long commands make agents vanish.
const AGENT_SILENCE = 15 * 60_000
const TRACE = 30 * 60_000

const json = p => { try { return JSON.parse(readFileSync(p, 'utf8')) } catch { return null } }
const ls = p => { try { return readdirSync(p) } catch { return [] } }
const alive = pid => { try { process.kill(pid, 0); return true } catch (e) { return e.code === 'EPERM' } }

export function stateOf({ status, question, desktop, runningAgents, background = 0 }) {
  if (status === 'waiting' || question) return 'needs_you'
  if (status === 'busy' || runningAgents > 0) return 'working'
  if (background > 0) return 'background'
  if (status !== 'idle') return 'unknown'
  if (desktop?.lastTurnEdgeAt > (desktop?.lastFocusedAt ?? 0)) return 'unread'
  return 'idle'
}

export const rootOf = (cwd, originCwd) => (originCwd ?? cwd).split('/.claude/worktrees/')[0]
export const projectOf = (cwd, originCwd) => basename(rootOf(cwd, originCwd))

export const cleanTitle = title => title.replace(/^\/[\w:-]+\s+(?=\S)/, '')

export class Collector {
  #reader = new TranscriptReader()
  #codex = new CodexCollector()
  #antigravity = new AntigravityCollector()
  #desktopPaths = new Map()
  #transcripts = new Map()

  #desktop(id) {
    if (!id) return null
    if (!this.#desktopPaths.has(id)) {
      for (const a of ls(DESKTOP)) for (const b of ls(join(DESKTOP, a))) {
        const p = join(DESKTOP, a, b, `${id}.json`)
        if (existsSync(p)) this.#desktopPaths.set(id, p)
      }
    }
    const p = this.#desktopPaths.get(id)
    return p ? json(p) : null
  }

  #transcript(sessionId, cwd) {
    const known = this.#transcripts.get(sessionId)
    if (known) return known
    const root = join(CLAUDE, 'projects')
    const guess = join(root, cwd.replace(/[^a-zA-Z0-9]/g, '-'), `${sessionId}.jsonl`)
    const found = existsSync(guess) ? guess : ls(root).map(d => join(root, d, `${sessionId}.jsonl`)).find(existsSync)
    if (found) this.#transcripts.set(sessionId, found)
    return found ?? guess
  }

  #agents(transcript, now, seen) {
    const dir = join(transcript.replace(/\.jsonl$/, ''), 'subagents')
    return ls(dir).filter(f => f.endsWith('.meta.json')).flatMap(f => {
      const meta = json(join(dir, f))
      const path = join(dir, f.replace('.meta.json', '.jsonl'))
      let stat
      try { stat = statSync(path) } catch { return [] }
      if (!meta) return []
      const running = !meta.finished && now - stat.mtimeMs < AGENT_SILENCE
      const recent = now - stat.mtimeMs < TRACE
      if (recent) seen.add(path)
      const t = recent ? this.#reader.read(path) : null
      return [{
        id: f.replace('.meta.json', ''), name: meta.description ?? meta.agentType, model: meta.model ?? null, running,
        startedAt: stat.birthtimeMs, endedAt: running ? null : stat.mtimeMs,
        action: running ? t.action : null, activity: t && activity(t, now),
      }]
    }).sort((a, b) => a.startedAt - b.startedAt)
  }

  collect(now = Date.now()) {
    const seen = new Set()
    const dir = join(CLAUDE, 'sessions')
    const sessions = ls(dir).filter(f => /^\d+\.json$/.test(f)).map(f => json(join(dir, f)))
      .filter(s => s?.sessionId && s.cwd && !s.entrypoint?.startsWith('sdk') && alive(s.pid))
      .map(s => {
        const path = this.#transcript(s.sessionId, s.cwd)
        seen.add(path)
        const t = this.#reader.read(path)
        const desktop = this.#desktop(s.hostSessionId)
        const agents = this.#agents(path, now, seen)
        const ask = pendingQuestion(t)
        const background = runningBackground(t, now, s.startedAt)
        const state = stateOf({ status: s.status, question: ask, desktop, runningAgents: agents.filter(a => a.running).length, background: background.length })
        return {
          id: s.sessionId, agent: 'claude', title: cleanTitle(desktop?.title ?? s.name ?? basename(s.cwd)), project: projectOf(s.cwd, desktop?.originCwd),
          branch: desktop?.branch ?? null, state, since: ask?.at || (state === 'background' && background[0].since) || s.statusUpdatedAt || s.startedAt,
          question: state === 'needs_you' ? waitingText(t, s.waitingFor) : null,
          action: t.action, text: t.text, lastAt: t.lastAt || null,
          plan: t.plan && { done: t.plan.filter(i => i.status === 'completed').length, total: t.plan.length, current: t.plan.find(i => i.status === 'in_progress')?.label ?? null },
          background, logo: logoOf(rootOf(s.cwd, desktop?.originCwd), projectOf(s.cwd, desktop?.originCwd), now),
          agents: agents.map(({ activity: _, ...a }) => a), contextTokens: t.contextTokens, model: desktop?.model ?? t.model, activity: activity(t, now).map((n, i) => n + agents.reduce((sum, a) => sum + (a.activity?.[i] ?? 0), 0)),
          link: s.hostSessionId ? `claude://claude.ai/epitaxy/${s.hostSessionId}` : null,
        }
      })
    this.#reader.keepOnly(seen)
    const others = [...this.#codex.collect(now), ...this.#antigravity.collect(now)].map(({ cwd, ...s }) => ({ background: [], ...s, project: projectOf(cwd), logo: logoOf(rootOf(cwd), projectOf(cwd), now) }))
    const all = [...sessions, ...others]
    return { at: now, sessions: adopt(all, delegatesOf(all)).sort((a, b) => a.project.localeCompare(b.project) || a.id.localeCompare(b.id)) }
  }
}

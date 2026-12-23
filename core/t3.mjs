import { homedir } from 'node:os'
import { join } from 'node:path'
import { query } from './antigravity.mjs'

const STATE = join(process.env.T3CODE_HOME || join(homedir(), '.t3'), 'userdata/statev2.sqlite')
const ENDED = new Set(['completed', 'failed', 'cancelled', 'interrupted'])
const ACTIVE = new Set(['needs_you', 'working'])

// Native subagents (`provider_native`) are already read from each provider's own files.
const DELEGATES = `
  select s.child_thread_id child, s.status, s.started_at startedAt, s.completed_at completedAt,
    s.payload_json ->> '$.title' title, s.payload_json ->> '$.model' model,
    p.payload_json ->> '$.nativeThreadRef.nativeId' parent, c.payload_json ->> '$.nativeThreadRef.nativeId' session
  from orchestration_v2_projection_provider_threads p
  join orchestration_v2_projection_subagents s on s.thread_id = p.thread_id and s.origin = 'app_owned'
  join orchestration_v2_projection_threads t on t.thread_id = s.child_thread_id and t.payload_json ->> '$.lineage.parentThreadId' = s.thread_id
  left join orchestration_v2_projection_provider_threads c on c.thread_id = s.child_thread_id
  where p.payload_json ->> '$.nativeThreadRef.nativeId' in (select value from json_each(?))
  order by coalesce(s.started_at, s.updated_at), p.updated_at, c.updated_at`

export const delegatesOf = (sessions, file = STATE) => query(file, DELEGATES, JSON.stringify(sessions.map(s => s.id)))

export function adopt(sessions, rows) {
  const byId = new Map(sessions.map(s => [s.id, s]))
  const latest = new Map()
  const hidden = new Set()
  for (const row of rows) {
    const session = byId.get(row.session) ?? latest.get(row.child)?.session ?? null
    latest.set(row.child, { ...row, session })
    if (session) hidden.add(session.id)
  }
  const children = [...latest.values()]
  const below = id => children.filter(c => c.parent === id).flatMap(c => [c, ...(c.session ? below(c.session.id) : [])])
  return sessions.filter(s => !hidden.has(s.id)).map(s => {
    const family = below(s.id)
    if (!family.length) return s
    const agents = family.flatMap(({ child, session, ...row }) => {
      const running = !ENDED.has(row.status) || ACTIVE.has(session?.state)
      return [{
        id: child, name: row.title || 'Sous-agent', model: row.model, running,
        startedAt: Date.parse(row.startedAt) || null, endedAt: running ? null : Date.parse(row.completedAt) || null,
        action: running ? session?.action ?? null : null,
      }, ...(session?.agents ?? [])]
    })
    const merged = {
      ...s, agents: [...s.agents, ...agents],
      activity: s.activity.map((n, i) => n + family.reduce((sum, c) => sum + (c.session?.activity[i] ?? 0), 0)),
    }
    if (s.state === 'needs_you') return merged
    const ask = family.find(c => c.session?.state === 'needs_you')?.session
    if (ask) return { ...merged, state: 'needs_you', since: ask.since, question: ask.question }
    const starts = agents.filter(a => a.running).map(a => a.startedAt ?? s.since)
    if (s.state === 'working' || !starts.length) return merged
    return { ...merged, state: 'working', since: Math.min(...starts) }
  })
}

import assert from 'node:assert/strict'
import { mkdtempSync } from 'node:fs'
import { tmpdir } from 'node:os'
import { join } from 'node:path'
import { DatabaseSync } from 'node:sqlite'
import { test } from 'node:test'
import { adopt, delegatesOf } from './t3.mjs'

const session = (id, state, more) => ({ id, state, since: 9000, question: null, action: null, agents: [], activity: [1, 0], ...more })
const row = (parent, child, status, more) => ({ parent, child, session: child, status, title: `Lot ${child}`, model: 'm', startedAt: '1970-01-01T00:00:05.000Z', completedAt: null, ...more })

test('a delegate becomes an agent of its parent, which works as long as it does', () => {
  const sessions = [session('p', 'idle'), session('c', 'working', { agents: [{ id: 'n', running: true, startedAt: 6000 }] }), session('other', 'idle')]
  const [parent, other] = adopt(sessions, [row('p', 'c', 'running')])
  assert.equal(other, sessions[2])
  assert.deepEqual([parent.id, parent.state, parent.since, parent.activity], ['p', 'working', 5000, [2, 0]])
  assert.deepEqual(parent.agents.map(a => [a.id, a.running]), [['c', true], ['n', true]])
})

test('a finished delegate leaves its parent at rest, one the user wakes counts again', () => {
  const at = state => adopt([session('p', 'unread'), session('c', state)], [row('p', 'c', 'completed')])
  assert.deepEqual(at('idle').map(s => [s.id, s.state, s.agents[0].running]), [['p', 'unread', false]])
  assert.deepEqual(at('working').map(s => [s.id, s.state, s.agents[0].running]), [['p', 'working', true]])
  assert.equal(adopt([session('p', 'idle')], [row('p', 'c', 'cancelled')])[0].state, 'idle')
})

test('the question of a delegate, even a nested one, reaches the diver on screen', () => {
  const sessions = [session('p', 'working'), session('c', 'working'), session('d', 'needs_you', { since: 7000, question: 'On y va ?' })]
  const [parent, ...rest] = adopt(sessions, [row('p', 'c', 'running'), row('c', 'd', 'running')])
  assert.deepEqual([rest.length, parent.state, parent.since, parent.question, parent.agents.length], [0, 'needs_you', 7000, 'On y va ?', 2])
})

test('the T3 database gives one agent per delegate, in its latest status, without a live session of its own', () => {
  const file = join(mkdtempSync(join(tmpdir(), 'vigie-')), 'statev2.sqlite')
  const db = new DatabaseSync(file)
  db.exec(`
    create table orchestration_v2_projection_provider_threads (thread_id, updated_at, payload_json);
    create table orchestration_v2_projection_threads (thread_id, payload_json);
    create table orchestration_v2_projection_subagents (thread_id, child_thread_id, origin, status, started_at, completed_at, updated_at, payload_json)`)
  const native = (thread, id, at) => db.prepare('insert into orchestration_v2_projection_provider_threads values (?, ?, ?)').run(thread, at, JSON.stringify({ nativeThreadRef: { nativeId: id } }))
  const agent = (child, origin, status, at) => db.prepare('insert into orchestration_v2_projection_subagents values (?, ?, ?, ?, ?, null, ?, ?)').run('T', child, origin, status, at, at, JSON.stringify({ title: 'Relecture', model: 'm' }))
  native('T', 'old', '1')
  native('T', 'p', '2')
  native('C', 'c', '1')
  native('C', 'c', '2')
  for (const child of ['C', 'N']) db.prepare('insert into orchestration_v2_projection_threads values (?, ?)').run(child, JSON.stringify({ lineage: { parentThreadId: 'T' } }))
  agent('C', 'app_owned', 'failed', '2026-12-23T10:00:00.000Z')
  agent('C', 'app_owned', 'running', '2026-12-23T11:00:00.000Z')
  agent('N', 'provider_native', 'running', '2026-12-23T11:00:00.000Z')
  db.close()
  const sessions = [session('p', 'idle')]
  const [parent] = adopt(sessions, delegatesOf(sessions, file))
  assert.deepEqual(parent.agents.map(a => [a.id, a.name, a.running, a.startedAt]), [['C', 'Relecture', true, Date.parse('2026-12-23T11:00:00.000Z')]])
  assert.deepEqual(adopt(sessions, delegatesOf(sessions, `${file}-absent`)), sessions)
})

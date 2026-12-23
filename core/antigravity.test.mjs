import assert from 'node:assert/strict'
import { mkdirSync, mkdtempSync, readdirSync, writeFileSync } from 'node:fs'
import { tmpdir } from 'node:os'
import { join } from 'node:path'
import { DatabaseSync } from 'node:sqlite'
import { test } from 'node:test'
import { AntigravityCollector, antigravityState, applyAntigravityLine, describeCall, byRoot, emptyAntigravity, follow } from './antigravity.mjs'

const T = '2026-12-21T20:00:00Z'
const NOW = Date.parse(T) + 60_000
const RUNNING = 'CASCADE_RUN_STATUS_RUNNING'
const IDLE = 'CASCADE_RUN_STATUS_IDLE'
const line = (step_index, type, rest) => JSON.stringify({ step_index, type, status: 'DONE', created_at: T, ...rest })
const call = (name, args = {}) => ({ name, args: Object.fromEntries(Object.entries(args).map(([k, v]) => [k, JSON.stringify(v)])) })
const plan = (step, ...tool_calls) => line(step, 'PLANNER_RESPONSE', { model: 'gemini-test', input_tokens: 100, cache_read_tokens: 20, tool_calls })
const read = (...lines) => lines.reduce((t, l) => { applyAntigravityLine(t, l); return t }, emptyAntigravity())

const nothing = { held: new Map(), live: new Map() }
const listings = (...all) => all.reduce((before, lines) => follow(before, lines.join('\n'), root => root === '/cli'), nothing)
const live = files => [...byRoot(files)].map(([root, ids]) => [root, ...ids])

test('a conversation is live once two listings in a row show it, not when a starting agy peeks at it', () => {
  const cli = ['p1', 'n/cli/presence/one.lock', 'n/cli/conversations/one.db', 'n/dev/null']
  assert.deepEqual(live(listings(cli)), [])
  assert.deepEqual(live(listings(cli, cli)), [['/cli', 'one']])
  assert.deepEqual(live(listings(cli, [...cli, 'p2', 'n/cli/conversations/old.db'], [...cli, 'p2'])), [['/cli', 'one']])
  assert.deepEqual(live(listings(cli, cli, [''])), [])
})

test('without locks, a conversation lives as long as its process', () => {
  const open = ['p1', 'n/t3/conversations/one.db', 'n/t3/conversations/one.db-wal', 'n/t3/conversation_summaries.db']
  assert.deepEqual(live(listings(open, open, ['p1'])), [['/t3', 'one']])
  assert.deepEqual(live(listings(open, open, ['p2'])), [])
})

test('calls map to the kinds the characters act out', () => {
  const kind = (name, args) => describeCall(name, call(name, args).args).action.kind
  assert.equal(kind('run_command', { CommandLine: 'npm test' }), 'run')
  assert.equal(kind('run_command', { CommandLine: 'rg foo src' }), 'read')
  assert.equal(kind('invoke_subagent'), 'delegate')
  assert.equal(kind('search_web'), 'web')
  assert.equal(kind('replace_file_content'), 'write')
  assert.equal(kind('mcp_t3-code_tool_search'), 'tool')
  assert.equal(kind('brand_new'), 'tool')
  assert.equal(describeCall('read_file', call('', { Path: '/x/panier.ts' }).args).action.label, 'panier.ts')
  assert.equal(describeCall('run_command', { CommandLine: '"npm test"', toolSummary: '"Lancer les tests"' }).action.label, 'Lancer les tests')
  assert.equal(describeCall('run_command', { CommandLine: 'pas du "JSON' }).action.label, 'pas du "JSON')
})

test('each result closes its own call, and the context counts cached tokens', () => {
  const t = read(line(0, 'USER_INPUT'), plan(1, call('read_file', { Path: '/x/a.ts' }), call('run_command', { CommandLine: 'make' })), line(2, 'GENERIC'))
  assert.deepEqual([...t.pending.values()].map(p => p.label), ['make'])
  assert.equal(t.contextTokens, 120)
  assert.equal(t.model, 'gemini-test')
  applyAntigravityLine(t, line(4, 'PLANNER_RESPONSE', { content: 'C’est **prêt**.' }))
  assert.equal(t.text.value, 'C’est prêt.')
})

test('state order: question, work, background, rest, and an unseen status is unknown', () => {
  const s = o => antigravityState({ status: IDLE, notFullyIdle: 0, question: null, runningAgents: 0, ...o })
  assert.equal(s({ status: RUNNING, question: {} }), 'needs_you')
  assert.equal(s({ status: RUNNING, notFullyIdle: 1 }), 'working')
  assert.equal(s({ notFullyIdle: 1, runningAgents: 1 }), 'working')
  assert.equal(s({ notFullyIdle: 1 }), 'background')
  assert.equal(s({}), 'idle')
  assert.equal(s({ status: 'CASCADE_RUN_STATUS_NEW' }), 'unknown')
})

const held = []
function openDb(file, schema) {
  const db = new DatabaseSync(file)
  db.exec(`pragma journal_mode = wal; ${schema}`)
  held.push(db)
  return db
}

function fakeRoot(conversations) {
  const root = mkdtempSync(join(tmpdir(), 'vigie-agy-'))
  mkdirSync(join(root, 'conversations'))
  const db = openDb(join(root, 'conversation_summaries.db'), 'create table conversation_summaries (conversation_id text, title text, preview text, step_count integer, last_modified_time datetime, workspace_uris text, status text, not_fully_idle numeric, killed numeric, parent_conversation_id text, agent_name text)')
  for (const { id, title = '', preview = '', steps = 1, status = IDLE, busy = 0, parent = '', waiting = [], lines = [] } of conversations) {
    db.prepare('insert into conversation_summaries values (?,?,?,?,?,?,?,?,0,?,?)').run(id, title, preview, steps, '2026-12-21 20:00:00.123456+00:00', '["file:///x/ma%20boutique"]', status, busy, parent, parent && 'self')
    const logs = join(root, 'brain', id, '.system_generated/logs')
    mkdirSync(logs, { recursive: true })
    writeFileSync(join(logs, 'transcript.jsonl'), lines.map(l => `${l}\n`).join(''))
    const own = openDb(join(root, 'conversations', `${id}.db`), 'create table steps (idx integer, status integer)')
    for (const idx of waiting) own.prepare('insert into steps values (?, 9)').run(idx)
  }
  return root
}
const collect = (root, ...ids) => Object.fromEntries(new AntigravityCollector().collect(NOW, new Map([[root, new Set(ids)]])).map(s => [s.id, s]))

test('live conversations become sessions, subagents go under their parent', () => {
  const start = line(0, 'USER_INPUT')
  const command = plan(1, call('run_command', { CommandLine: 'sleep 90', toolSummary: 'Attendre la CI' }), call('run_command', { CommandLine: 'make' }))
  const root = fakeRoot([
    { id: 'asks', title: 'Panier', status: RUNNING, waiting: [3], lines: [start, plan(1, call('read_file', { Path: '/x/a' }), call('ask_question', { questions: [{ question: 'Thé ou café ?' }] }))] },
    { id: 'permission', preview: 'Aperçu', status: RUNNING, waiting: [2], lines: [start, command] },
    { id: 'resumed', status: RUNNING, waiting: [2], lines: [start, command, line(3, 'USER_INPUT')] },
    { id: 'background', busy: 1, lines: [start, command, line(2, 'GENERIC', { status: 'RUNNING' }), line(3, 'GENERIC')] },
    { id: 'parent', busy: 1, lines: [start] },
    { id: 'child', parent: 'parent', status: RUNNING, lines: [command] },
    { id: 'blocked', status: RUNNING, lines: [start] },
    { id: 'blocked-child', parent: 'blocked', status: RUNNING, waiting: [3], lines: [command] },
    { id: 'probe', steps: 0 },
    { id: 'closed', status: RUNNING },
  ])
  const s = collect(root, 'asks', 'permission', 'resumed', 'background', 'parent', 'child', 'blocked', 'probe')
  assert.deepEqual(Object.fromEntries(Object.values(s).map(x => [x.id, [x.state, x.question]])), {
    asks: ['needs_you', 'Thé ou café ?'], permission: ['needs_you', 'Autoriser : Attendre la CI'], resumed: ['working', null],
    background: ['background', null], parent: ['working', null], blocked: ['needs_you', 'Autoriser : make'],
  })
  assert.deepEqual([s.asks.title, s.permission.title, s.resumed.title, s.asks.cwd], ['Panier', 'Aperçu', 'ma boutique', '/x/ma boutique'])
  assert.deepEqual(s.background.background, [{ id: 'step-2', kind: 'command', label: 'Attendre la CI', since: Date.parse(T) }])
  assert.deepEqual(s.parent.agents.map(a => [a.id, a.name, a.running, a.action.label]), [['child', 'Sous-agent', true, 'make']])
  assert.equal(s.parent.activity.reduce((a, b) => a + b), 2)
})

test('a missing root or a changed schema gives no session', () => {
  assert.deepEqual(collect('/nowhere', 'a'), {})
  const root = mkdtempSync(join(tmpdir(), 'vigie-agy-'))
  openDb(join(root, 'conversation_summaries.db'), 'create table conversation_summaries (id text)')
  assert.deepEqual(collect(root, 'a'), {})
})

test('a database that agy has closed is still read, and left untouched', () => {
  const root = fakeRoot([{ id: 'a', lines: [line(0, 'USER_INPUT')] }])
  assert.deepEqual(Object.keys(collect(root, 'a')), ['a'])
  for (const db of held.splice(0)) db.close()
  assert.deepEqual(Object.keys(collect(root, 'a')), ['a'])
  assert.deepEqual(readdirSync(root).filter(f => f.startsWith('conversation_summaries')), ['conversation_summaries.db'])
})

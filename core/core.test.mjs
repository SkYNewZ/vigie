import assert from 'node:assert/strict'
import { appendFileSync, mkdtempSync, writeFileSync } from 'node:fs'
import { tmpdir } from 'node:os'
import { join } from 'node:path'
import { test } from 'node:test'
import { cleanTitle, projectOf, stateOf } from './snapshot.mjs'
import { TranscriptReader, applyLine, describeTool, emptyTranscript, pendingQuestion, plainText, runningBackground, waitingText } from './transcript.mjs'

const T = '2026-12-21T20:00:00.000Z'
const use = (id, name, input) => JSON.stringify({ type: 'assistant', timestamp: T, message: { content: [{ type: 'tool_use', id, name, input }] } })
const result = id => JSON.stringify({ type: 'user', timestamp: T, message: { content: [{ type: 'tool_result', tool_use_id: id }] } })

test('a question waits until its answer arrives', () => {
  const t = emptyTranscript()
  applyLine(t, use('a', 'AskUserQuestion', { questions: [{ question: 'On y va ?' }] }))
  assert.equal(pendingQuestion(t).question, 'On y va ?')
  applyLine(t, result('a'))
  assert.equal(pendingQuestion(t), null)
})

test('the plan follows items, advance and done', () => {
  const t = emptyTranscript()
  const item = (content, status) => ({ content, status })
  applyLine(t, use('a', 'mcp__ccd_turn__update_plan', { items: [item('un', 'in_progress'), item('deux', 'pending'), item('trois', 'pending')] }))
  applyLine(t, use('b', 'mcp__ccd_turn__update_plan', { advance: true }))
  assert.deepEqual(t.plan.map(i => i.status), ['completed', 'in_progress', 'pending'])
  applyLine(t, use('c', 'mcp__ccd_turn__update_plan', { done: [2], start: 3 }))
  assert.deepEqual(t.plan.map(i => i.status), ['completed', 'completed', 'in_progress'])
})

test('a line written in two halves is read once, whole, accents included', () => {
  const p = join(mkdtempSync(join(tmpdir(), 'vigie-')), 't.jsonl')
  const line = Buffer.from(`${use('a', 'Bash', { description: 'Vérifier' })}\n`)
  const cut = line.indexOf(Buffer.from('é')) + 1
  writeFileSync(p, line.subarray(0, cut))
  const r = new TranscriptReader()
  assert.equal(r.read(p).action, null)
  appendFileSync(p, line.subarray(cut))
  assert.equal(r.read(p).action.label, 'Vérifier')
})

test('state: waiting beats busy, background agents keep a session working, unread needs a later turn than focus', () => {
  const s = o => stateOf({ status: 'idle', question: null, desktop: null, runningAgents: 0, ...o })
  assert.equal(s({ status: 'waiting' }), 'needs_you')
  assert.equal(s({ status: 'busy', question: {} }), 'needs_you')
  assert.equal(s({ runningAgents: 1 }), 'working')
  assert.equal(s({ desktop: { lastTurnEdgeAt: 2, lastFocusedAt: 1 } }), 'unread')
  assert.equal(s({ desktop: { lastTurnEdgeAt: 1, lastFocusedAt: 2 } }), 'idle')
  assert.equal(s({ status: 'brand-new' }), 'unknown')
})

test('a worktree belongs to its repository', () => {
  assert.equal(projectOf('/x/repo/.claude/worktrees/a-b'), 'repo')
})

test('a permission prompt names the blocked action', () => {
  const t = emptyTranscript()
  applyLine(t, use('a', 'Bash', { description: 'Supprimer le cache' }))
  assert.equal(waitingText(t, 'permission prompt'), 'Autoriser : Supprimer le cache')
  assert.equal(waitingText(emptyTranscript(), 'input needed'), 'Une réponse à donner')
})

test('titles and messages lose their markup, not their words', () => {
  assert.equal(cleanTitle('/poteto-mode Construis un outil'), 'Construis un outil')
  assert.equal(cleanTitle('/compact'), '/compact')
  assert.equal(plainText('La [PR 60](https://x.y/60) est **en ligne** avec `a_b`'), 'La PR 60 est en ligne avec a_b')
})

test('a background command runs until its notice, a monitor until its notice or its expiry', () => {
  const t = emptyTranscript()
  const at = Date.parse(T)
  const started = (id, toolUseResult) => JSON.stringify({ ...JSON.parse(result(id)), toolUseResult })
  applyLine(t, use('a', 'Bash', { description: 'Surveiller la CI', run_in_background: true }))
  applyLine(t, started('a', { backgroundTaskId: 'b1' }))
  applyLine(t, use('m', 'Monitor', { description: 'Erreurs du journal' }))
  applyLine(t, started('m', { taskId: 'm1', timeoutMs: 60_000, persistent: false }))
  const labels = now => runningBackground(t, now).map(b => b.label)
  assert.deepEqual(labels(at + 1), ['Surveiller la CI', 'Erreurs du journal'])
  assert.deepEqual(labels(at + 61_000), ['Surveiller la CI'])
  const notice = body => applyLine(t, JSON.stringify({ type: 'queue-operation', operation: 'enqueue', content: `<task-notification>\n<task-id>${body}</task-notification>` }))
  notice('m1</task-id><event>ligne</event>')
  assert.equal(labels(at + 1).length, 2)
  notice('b1</task-id><status>completed</status>')
  assert.deepEqual(labels(at + 1), ['Erreurs du journal'])
  assert.deepEqual(runningBackground(t, at + 1, at + 500), [])
  applyLine(t, use('s', 'TaskStop', { task_id: 'm1' }))
  applyLine(t, started('s', { task_id: 'm1' }))
  assert.deepEqual(labels(at + 1), [])
})

test('background sits between work and rest', () => {
  const s = o => stateOf({ status: 'idle', question: null, desktop: null, runningAgents: 0, background: 1, ...o })
  assert.equal(s({}), 'background')
  assert.equal(s({ status: 'busy' }), 'working')
  assert.equal(s({ status: 'waiting' }), 'needs_you')
})

test('a bare command is named by what it runs, not by its variables', () => {
  assert.equal(describeTool('Bash', { command: 'S=/tmp/x; id=$(gh run list); gh run watch $id' }).label, 'gh run watch $id')
  assert.equal(describeTool('Bash', { command: 'npm test' }).label, 'npm test')
})

import assert from 'node:assert/strict'
import { test } from 'node:test'
import { applyCodexLine, codexState, describeCall, emptyCodex } from './codex.mjs'
import { pendingQuestion } from './transcript.mjs'

const line = payload => JSON.stringify({ type: 'event_msg', timestamp: '2026-12-21T21:14:40.572Z', payload })
const call = (input, call_id = 'c') => line({ type: 'custom_tool_call', name: 'exec', call_id, input })

test('a turn is open from its start to its end, an abort included', () => {
  const t = emptyCodex()
  applyCodexLine(t, line({ type: 'task_started' }))
  assert.equal(t.turnOpen, true)
  applyCodexLine(t, call('text(await tools.exec_command({cmd:"x",sandbox_permissions:"require_escalated"}))'))
  applyCodexLine(t, line({ type: 'turn_aborted' }))
  assert.equal(t.turnOpen, false)
  assert.equal(pendingQuestion(t), null)
})

test('an escalated command waits with its reason until it has an output', () => {
  const t = emptyCodex()
  applyCodexLine(t, call('text(await tools.exec_command({cmd:"touch a",sandbox_permissions:"require_escalated",justification:"Autorisez-vous l’écriture \\"a\\" ?"}))'))
  assert.equal(pendingQuestion(t).question, 'Autorisez-vous l’écriture "a" ?')
  applyCodexLine(t, line({ type: 'custom_tool_call_output', call_id: 'c' }))
  assert.equal(pendingQuestion(t), null)
})

test('calls map to the kinds the characters act out', () => {
  assert.deepEqual(describeCall('exec', 'tools.exec_command({cmd:"rg foo src"})').kind, 'read')
  assert.deepEqual(describeCall('exec', 'tools.exec_command({"cmd":"npm test"})').label, 'npm test')
  assert.deepEqual(describeCall('exec', 'tools.apply_patch("*** Update File: src/a/panier.ts\\n")').label, 'panier.ts')
  assert.equal(describeCall('spawn_agent', '{}').kind, 'delegate')
})

test('state order: question, work, unread, rest', () => {
  assert.equal(codexState({ turnOpen: true, question: {}, unread: true, runningAgents: 0 }), 'needs_you')
  assert.equal(codexState({ turnOpen: false, question: null, unread: true, runningAgents: 1 }), 'working')
  assert.equal(codexState({ turnOpen: false, question: null, unread: true, runningAgents: 0 }), 'unread')
  assert.equal(codexState({ turnOpen: false, question: null, unread: false, runningAgents: 0 }), 'idle')
})

test('only what the agent says becomes its text', () => {
  const t = emptyCodex()
  const say = (role, type, text) => applyCodexLine(t, line({ type: 'message', role, content: [{ type, text }] }))
  say('assistant', 'output_text', 'Je lance les **tests**.')
  say('user', 'input_text', 'Bonjour')
  assert.equal(t.text.value, 'Je lance les tests.')
})

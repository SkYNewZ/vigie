import assert from 'node:assert/strict'
import { test } from 'node:test'
import { byUrgency, duration, gridFor, safeLink, splitRows } from './model.js'

test('urgency order keeps the server order inside a state', () => {
  const s = ['idle', 'working', 'needs_you', 'bogus', 'unread', 'working'].map((state, id) => ({ id, state }))
  assert.deepEqual(byUrgency(s).map(x => x.id), [2, 4, 1, 5, 0, 3])
})

test('every session gets a span and every row is full', () => {
  for (const width of [1000, 1512]) for (let n = 0; n <= 14; n++) for (const state of ['needs_you', 'working', 'unread', 'idle']) {
    const { spans } = gridFor(Array(n).fill({ state }), width)
    assert.equal(spans.length, n)
    assert.equal(spans.reduce((a, b) => a + b, 0) % 60, 0)
    assert.ok(spans.every(Number.isInteger))
  }
  assert.deepEqual(splitRows(5, 4), [2, 3])
})

test('durations and links tolerate bad input', () => {
  assert.equal(duration(NaN), '')
  assert.equal(duration(-5), '0 s')
  assert.equal(duration(65 * 60_000), '1 h 05')
  assert.equal(safeLink('javascript:alert(1)'), null)
  assert.equal(safeLink(null), null)
})

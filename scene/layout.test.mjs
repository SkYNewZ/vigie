import assert from 'node:assert/strict'
import { test } from 'node:test'
import { activityLevel, layout } from './layout.js'

const STATES = ['needs_you', 'working', 'unread', 'idle', 'unknown']
const hit = (a, b) => a.x < b.x + b.w - 0.5 && b.x < a.x + a.w - 0.5 && a.y < b.y + b.h - 0.5 && b.y < a.y + a.h - 0.5

test('no label boxes meet or leave the stage, for any mix of 1 to 10 sessions', () => {
  let seed = 7
  const random = n => (seed = (seed * 48271) % 2147483647) % n
  const mixes = STATES.flatMap(st => Array.from({ length: 10 }, (_, n) => Array(n + 1).fill(st)))
  for (let i = 0; i < 1500; i++) mixes.push(Array.from({ length: 1 + random(10) }, () => STATES[random(5)]))
  for (const [w, h] of [[1512, 982], [2560, 1440], [1000, 800], [1920, 1080]]) for (const mix of mixes) {
    const sessions = mix.map((state, n) => ({ key: `${n}`, state, contextTokens: random(9) ? random(300000) : null, plan: random(2) ? { done: 0, total: 0 } : null, question: null }))
    const l = layout(sessions, w, h)
    const boxes = [...l.places.values()].map(p => p.box)
    assert.equal(boxes.length, mix.length)
    boxes.forEach((a, i) => {
      assert.ok(a.w > 85 && a.h > 45 && a.x >= 0 && a.x + a.w <= l.W && a.y >= 0 && a.y + a.h <= l.bed + 1, `${w} ${mix} ${JSON.stringify(a)}`)
      for (const b of boxes.slice(i + 1)) assert.ok(!hit(a, b), `${w}x${h} ${mix} ${JSON.stringify([a, b])}`)
    })
    for (const p of l.places.values()) assert.ok(Number.isFinite(p.actor.x + p.actor.y))
  }
})

test('activity level survives empty, partial and huge traces', () => {
  assert.equal(activityLevel(null), 0)
  assert.equal(activityLevel([0, 0, 0]), 0)
  assert.equal(activityLevel([9000]), 1)
})

export const STATES = {
  needs_you: "T'attend", unread: 'Fini, à lire', working: 'Travaille', idle: 'Au repos', unknown: 'État inconnu',
}
const RANK = Object.keys(STATES)
const KINDS = {
  read: 'Lit', write: 'Écrit', run: 'Exécute', delegate: 'Délègue', web: 'Cherche', ask: 'Demande', tool: 'Utilise',
}

export const stateOf = s => (Object.hasOwn(STATES, s.state) ? s.state : 'unknown')
export const kindOf = a => (Object.hasOwn(KINDS, a.kind) ? KINDS[a.kind] : KINDS.tool)
export const byUrgency = sessions => [...sessions].sort((a, b) => RANK.indexOf(stateOf(a)) - RANK.indexOf(stateOf(b)))

export function duration(ms) {
  if (!Number.isFinite(ms)) return ''
  const s = Math.max(0, Math.floor(ms / 1000))
  if (s < 60) return `${s} s`
  const m = Math.floor(s / 60)
  if (m < 60) return `${m} min`
  const h = Math.floor(m / 60)
  if (h < 24) return m % 60 ? `${h} h ${String(m % 60).padStart(2, '0')}` : `${h} h`
  return `${Math.floor(h / 24)} j`
}

export const plural = (n, one, many) => `${n} ${n > 1 ? many : one}`

export const questionOf = s => s.question || "Ouvre la session pour voir ce qu'elle demande."

export const safeLink = link => (typeof link === 'string' && link.startsWith('claude://') ? link : null)

export function splitRows(n, max) {
  const rows = Math.ceil(n / max)
  return Array.from({ length: rows }, (_, i) => Math.floor((n + i) / rows))
}

export function gridFor(sessions, width) {
  const count = f => sessions.filter(s => f(stateOf(s))).length
  const wide = width >= 1300
  const needs = count(s => s === 'needs_you')
  const working = count(s => s === 'working')
  const unread = count(s => s === 'unread')
  const loud = needs + working > 0
  const max = wide ? 4 : 3
  const zones = [
    [needs, wide ? max : 2, 'minmax(150px, 1.1fr)'],
    [unread, max, loud ? (unread === 1 ? '66px' : '92px') : 'minmax(92px, 170px)'],
    [working, working === 4 ? 2 : max, `minmax(${wide ? 172 : 262}px, 1.25fr)`],
    [count(s => s === 'idle' || s === 'unknown'), wide ? 5 : 3, loud ? '58px' : 'minmax(58px, 120px)'],
  ]
  const spans = []
  const rows = []
  for (const [n, perRow, height] of zones) {
    for (const k of splitRows(n, perRow)) {
      rows.push(height)
      for (let i = 0; i < k; i++) spans.push(60 / k)
    }
  }
  return { spans, rows: rows.join(' ') }
}

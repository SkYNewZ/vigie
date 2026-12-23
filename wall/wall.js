import { STATES, byUrgency, duration, gridFor, kindOf, plural, questionOf, safeLink, stateOf } from './model.js'

const $ = id => document.getElementById(id)
const wall = $('wall')
const cards = new Map()
const calm = matchMedia('(prefers-reduced-motion: reduce)')
const stacked = matchMedia('(max-width: 699px)')
const STALE_AFTER = 4000
const CREW_ROW = 23
const WAKE_ROOM = 42

let source
let last = null
let lastAt = Date.now()
let stale = false
let signature = ''

const setText = (el, value) => { const v = String(value ?? ''); if (el.textContent !== v) el.textContent = v }
const show = (el, on) => { if (el.hidden === on) el.hidden = !on }
const setAttr = (el, name, value) => {
  if (value === null) el.removeAttribute(name)
  else if (el.getAttribute(name) !== String(value)) el.setAttribute(name, value)
}
const resize = (el, n, tag) => {
  while (el.childElementCount > n) el.lastElementChild.remove()
  while (el.childElementCount < n) el.append(document.createElement(tag))
}

function createCard() {
  const el = $('card').content.firstElementChild.cloneNode(true)
  const parts = Object.fromEntries([...el.querySelectorAll('[class]')].map(n => [n.classList[0], n]))
  return { el, ...parts, use: el.querySelector('use'), state: null, stateText: parts.state, actionKey: null, fitKey: null }
}

function flash(el) {
  if (calm.matches || document.hidden) return
  el.animate([{ backgroundSize: '100% 100%' }, { backgroundSize: '100% 100%', offset: 0.35 }, { backgroundSize: '0% 100%' }], { duration: 1400, easing: 'ease-out' })
  el.animate([{ transform: 'translateY(10px)' }, { transform: 'none' }], { duration: 260, easing: 'ease-out' })
}

function paintAction(card, action) {
  show(card.action, !!action && !(card.state === 'needs_you' && action.kind === 'ask'))
  if (!action) return
  setText(card.kind, kindOf(action))
  setText(card.label, action.label ?? action.tool)
  const key = `${action.at}|${action.kind}|${action.label}`
  if (card.actionKey && card.actionKey !== key && card.state === 'working') flash(card.action)
  card.actionKey = key
}

function paintPlan(card, plan) {
  const total = plan?.total ?? 0
  show(card.plan, total > 0)
  if (!total) return
  const ticks = Math.min(total, 24)
  const done = Math.floor((plan.done ?? 0) / total * ticks)
  resize(card.steps, ticks, 'i')
  ;[...card.steps.children].forEach((step, i) => setAttr(step, 'class', i < done ? 'done' : i === done && plan.current ? 'now' : null))
  setText(card.ratio, `${plan.done ?? 0} sur ${total}`)
  setText(card.current, plan.current)
}

function paintCrew(card, agents) {
  const running = agents.filter(a => a.running)
  const done = agents.length - running.length
  const room = stacked.matches ? 8 : Math.max(1, Math.floor((card.side.clientHeight - WAKE_ROOM) / CREW_ROW))
  const shown = running.length + (done ? 1 : 0) > room ? Math.min(running.length, room - 1) : running.length
  resize(card.crew, shown, 'li')
  running.slice(0, shown).forEach((agent, i) => {
    const li = card.crew.children[i]
    if (!li.childElementCount) li.append(document.createElement('b'), document.createElement('span'))
    const [name, what] = li.children
    const doing = agent.action ? `${kindOf(agent.action)} ${agent.action.label ?? ''}` : 'Démarre'
    if (li.dataset.id === agent.id && what.textContent !== doing) flash(what)
    li.dataset.id = agent.id
    setText(name, agent.name ?? 'Agent')
    setText(what, doing)
  })
  const rest = running.length - shown
  show(card.crew, shown > 0)
  show(card['crew-more'], rest + done > 0)
  setText(card['crew-more'], [
    rest && (shown ? plural(rest, 'autre agent au travail', 'autres agents au travail') : plural(rest, 'agent au travail', 'agents au travail')),
    done && plural(done, 'agent terminé', 'agents terminés'),
  ].filter(Boolean).join(', '))
}

function paintWake(card, activity, peak) {
  const known = Array.isArray(activity) && activity.length > 0
  show(card.wake, known)
  show(card.span, known)
  if (!known) return
  resize(card.wake, activity.length, 'i')
  activity.forEach((n, i) => { card.wake.children[i].style.height = n ? `${Math.max(8, Math.sqrt(n / peak) * 100)}%` : '2px' })
}

function fitQuestion(card) {
  const box = card.question
  const key = `${box.textContent}|${card.el.clientWidth}x${card.el.clientHeight}|${card.action.hidden}`
  if (key === card.fitKey) return
  card.fitKey = key
  let size = stacked.matches ? 26 : Math.max(60, Math.floor(box.clientHeight / 4))
  box.style.fontSize = `${size}px`
  while (size > 12 && (box.scrollHeight > box.clientHeight + 1 || box.scrollWidth > box.clientWidth)) box.style.fontSize = `${--size}px`
}

function paint(card, s, now, peak) {
  setText(card.title, s.title ?? 'Session sans titre')
  setAttr(card.title, 'title', s.title ?? null)
  setAttr(card.title, 'href', safeLink(s.link))
  setText(card.project, s.project)
  setText(card.stateText, STATES[card.state])
  setText(card.since, s.since ? duration(now - s.since) : '')
  setText(card.question, card.state === 'needs_you' ? questionOf(s) : '')
  setText(card.text, s.text?.value)
  setText(card.tokens, Number.isFinite(s.contextTokens) ? `${Math.round(s.contextTokens / 1000)} k jetons` : '')
  paintAction(card, s.action)
  paintPlan(card, s.plan)
  if (card.state === 'working') {
    paintCrew(card, s.agents ?? [])
    paintWake(card, s.activity, peak)
  }
  if (card.state === 'needs_you') fitQuestion(card)
}

function arrange(sessions) {
  const { spans, rows } = gridFor(sessions, innerWidth)
  wall.style.setProperty('--rows', rows)
  sessions.forEach((s, i) => cards.get(s.id).el.style.setProperty('--span', spans[i]))
}

function reorder(sessions, changed) {
  const before = new Map([...cards.values()].filter(c => c.el.isConnected).map(c => [c, c.el.getBoundingClientRect()]))
  const focused = document.activeElement
  const ids = new Set(sessions.map(s => s.id))
  for (const [id, card] of cards) if (!ids.has(id)) { card.el.remove(); cards.delete(id); before.delete(card) }
  sessions.forEach((s, i) => {
    const { el } = cards.get(s.id)
    if (wall.children[i] !== el) wall.insertBefore(el, wall.children[i] ?? null)
  })
  if (focused !== document.activeElement && focused?.isConnected) focused.focus({ preventScroll: true })
  arrange(sessions)
  if (calm.matches || document.hidden) return
  for (const [card, from] of before) {
    const to = card.el.getBoundingClientRect()
    const dx = from.x - to.x
    const dy = from.y - to.y
    if (!dx && !dy) continue
    card.el.animate([{ transform: `translate(${dx}px, ${dy}px)`, zIndex: changed.has(card) ? 2 : 1 }, { transform: 'none', zIndex: changed.has(card) ? 2 : 1 }], { duration: 520, easing: 'cubic-bezier(.2,.8,.2,1)' })
  }
}

export function render(snapshot) {
  const sessions = byUrgency(new Map((snapshot.sessions ?? []).map(s => [s.id, s])).values())
  const first = last === null
  last = snapshot

  const changed = new Set()
  for (const s of sessions) {
    if (!cards.has(s.id)) cards.set(s.id, createCard())
    const card = cards.get(s.id)
    const state = stateOf(s)
    if (card.state === state) continue
    card.state = state
    card.el.dataset.state = state
    card.use.setAttribute('href', `#flag-${state}`)
    changed.add(card)
    if (state === 'needs_you' && !first) alertFor(s, card)
  }

  const next = sessions.map(s => `${s.id}:${stateOf(s)}`).join()
  if (next !== signature) { signature = next; reorder(sessions, changed) }

  const peak = Math.max(1, ...sessions.flatMap(s => s.activity ?? []))
  for (const s of sessions) paint(cards.get(s.id), s, snapshot.at, peak)
  summarise(sessions)
}

function summarise(sessions) {
  const n = state => sessions.filter(s => stateOf(s) === state).length
  const waiting = n('needs_you')
  setText($('waiting'), waiting ? plural(waiting, "session t'attend", "sessions t'attendent") : sessions.length ? "Rien ne t'attend" : 'Vigie')
  setText($('others'), [
    n('unread') && plural(n('unread'), 'finie à lire', 'finies à lire'), n('working') && plural(n('working'), 'travaille', 'travaillent'),
    n('idle') && `${n('idle')} au repos`, n('unknown') && `${n('unknown')} dans un état inconnu`,
  ].filter(Boolean).join(', '))
  document.body.classList.toggle('waiting', waiting > 0)
  show($('empty'), sessions.length === 0)
  setText($('empty-title'), 'Aucune session ouverte')
  setText($('empty-hint'), 'Lance Claude Code : la session apparaîtra ici toute seule.')
  titleBar(waiting)
}

function titleBar(waiting) {
  const title = `${waiting ? `(${waiting}) ${waiting > 1 ? "t'attendent" : "t'attend"} – ` : ''}Vigie${stale ? ' (hors ligne)' : ''}`
  if (document.title !== title) document.title = title
}

const alertsOn = () => 'Notification' in window && Notification.permission === 'granted' && localStorage.getItem('alerts') === 'on'

function alertFor(s, card) {
  if (!calm.matches) card.el.animate([{ outline: '0 solid var(--signal)' }, { outline: '14px solid transparent' }], { duration: 900, iterations: 3, easing: 'ease-out' })
  if (!alertsOn()) return
  const note = new Notification(`${s.title ?? 'Une session'} t'attend`, { body: questionOf(s), tag: s.id })
  note.onclick = () => {
    window.focus()
    const link = safeLink(s.link)
    if (link) location.href = link
  }
}

function paintAlerts() {
  const button = $('alerts')
  show(button, 'Notification' in window)
  if (button.hidden) return
  const blocked = Notification.permission === 'denied'
  button.disabled = blocked
  button.textContent = blocked ? 'Notifications bloquées' : alertsOn() ? 'Ne plus me notifier' : "Me notifier quand on m'attend"
}

$('alerts').addEventListener('click', async () => {
  const wasOn = alertsOn()
  if (!wasOn) await Notification.requestPermission()
  localStorage.setItem('alerts', wasOn ? 'off' : 'on')
  paintAlerts()
})

function setStale(on) {
  stale = on
  document.body.classList.toggle('stale', on)
  show($('stale'), on && last !== null)
  if (on && last === null) {
    setText($('empty-title'), 'Le serveur Vigie ne répond pas')
    setText($('empty-hint'), 'Relance-le avec « node core/server.mjs » : la page se reconnectera toute seule.')
  }
  titleBar(last?.sessions?.filter(s => stateOf(s) === 'needs_you').length ?? 0)
}

function watch() {
  const silence = Date.now() - lastAt
  if (silence > STALE_AFTER || (stale && source.readyState !== EventSource.OPEN)) {
    if (!stale) setStale(true)
    setText($('stale'), `Connexion perdue. Ce que tu vois date d'il y a ${duration(silence)}, nouvelle tentative en cours.`)
  }
  if (source.readyState === EventSource.CLOSED) connect()
}

function connect() {
  source?.close()
  source = new EventSource('/events')
  source.onmessage = e => {
    lastAt = Date.now()
    if (stale) setStale(false)
    render(JSON.parse(e.data))
  }
  source.onerror = () => { if (!stale) { setStale(true); watch() } }
}

export const pause = () => { source.onmessage = () => { lastAt = Date.now() } }

const relayout = () => { if (last) { arrange(byUrgency(last.sessions ?? [])); render(last) } }
addEventListener('resize', relayout)
document.fonts.ready.then(relayout)
paintAlerts()
connect()
setInterval(watch, 1000)

import { activityLevel, layout } from './layout.js'
import { TANKS, drawBoat, drawBubble, drawBuoy, drawCrew, drawDiver, drawGuide, drawSurface, drawTether, paintSea, swell } from './draw.js'

const $ = id => document.getElementById(id)
const stage = $('stage'), sea = $('sea'), life = $('life'), labels = $('labels'), slate = $('slate')
const still = matchMedia('(prefers-reduced-motion: reduce)')
const STATE = { needs_you: "T'attend", working: 'Travaille', unread: 'Fini, à lire', idle: 'Au repos', unknown: 'État inconnu' }
const VERB = { read: 'Lit', write: 'Écrit', run: 'Exécute', delegate: 'Délègue', web: 'Consulte', ask: 'Demande', tool: 'Utilise' }
const STALE_AFTER = 4000
const FRAME = 1000 / 24
const MAX_PIXELS = 9e6

let sessions = [], snapshotAt = null, lastMessage = performance.now(), stale = false, plan = null
let active = null, clock = 0, level = 0, amp = 0, flag = 0, seaKey = '', lifeScale = 1
const actors = new Map()
const nodes = new Map()
const bubbles = []

const el = (tag, className, text) => {
  const n = document.createElement(tag)
  if (className) n.className = className
  if (text != null) n.textContent = text
  return n
}
const setText = (n, text) => { if (n.textContent !== text) n.textContent = text }
const plural = (n, one, many) => `${n} ${n > 1 ? many : one}`

function ago(since, prefix = 'depuis ') {
  if (!Number.isFinite(since) || !snapshotAt) return ''
  const m = Math.max(0, Math.floor((snapshotAt - since) / 60000))
  if (m < 1) return `${prefix}moins d’une minute`
  if (m < 60) return `${prefix}${m} min`
  const h = Math.floor(m / 60)
  return h < 24 ? `${prefix}${h} h ${String(m % 60).padStart(2, '0')}` : `${prefix}${plural(Math.floor(h / 24), 'jour', 'jours')}`
}
const actionText = a => (a?.label ? `${VERB[a.kind] ?? VERB.tool} : ${a.label}` : 'Aucune action connue')
const questionText = x => x.question || 'Question non précisée, ouvre la session pour la lire'
const runningOf = x => (x.agents ?? []).filter(a => a?.running)

function crewText(x) {
  const running = runningOf(x).length
  const done = (x.agents ?? []).length - running
  return [running && plural(running, 'sous-agent actif', 'sous-agents actifs'), done && plural(done, 'terminé', 'terminés')].filter(Boolean).join(', ')
}

function normalize(list) {
  const seen = new Map()
  return (Array.isArray(list) ? list : []).filter(Boolean).map(x => {
    const n = seen.get(x.id) ?? 0
    seen.set(x.id, n + 1)
    return { ...x, key: `${x.id}#${n}`, state: STATE[x.state] ? x.state : 'unknown', title: x.title || 'Session sans titre', project: x.project || 'Projet inconnu', question: x.state === 'needs_you' ? questionText(x).replace(/ ([?!:;»])/g, '\u00a0$1') : null }
  })
}

const colours = new Map()
function assignColours() {
  const projects = [...new Set(sessions.map(x => x.project))]
  for (const p of colours.keys()) if (!projects.includes(p)) colours.delete(p)
  for (const p of projects.filter(p => !colours.has(p)).sort()) {
    const used = new Set(colours.values())
    colours.set(p, TANKS.find(t => !used.has(t)) ?? TANKS[colours.size % TANKS.length])
  }
}

function makeNode(key) {
  const a = el('a', 'session')
  const parts = { a, text: el('span', 'text'), status: el('span', 'status'), title: el('span', 'title'), question: el('span', 'question'), action: el('span', 'action'), project: el('span', 'project'), tank: el('i', 'tank'), name: el('span', 'name'), extra: el('span', 'extra'), leader: el('i', 'leader') }
  parts.project.append(parts.tank, parts.name, parts.status)
  parts.text.append(parts.question, parts.title, parts.action, parts.project, parts.extra)
  a.append(parts.leader, parts.text)
  a.tabIndex = 0
  const open = () => { active = key; renderSlate() }
  const close = () => { if (active === key) { active = null; renderSlate() } }
  a.addEventListener('pointerenter', open)
  a.addEventListener('focus', open)
  a.addEventListener('pointerleave', close)
  a.addEventListener('blur', close)
  return parts
}

function renderLabels() {
  for (const [key, p] of nodes) if (!plan.places.has(key)) {
    p.a.remove()
    nodes.delete(key)
    if (active === key) active = null
  }
  for (const x of sessions) {
    if (!nodes.has(x.key)) nodes.set(x.key, makeNode(x.key))
    const p = nodes.get(x.key)
    const place = plan.places.get(x.key)
    const { box } = place
    const top = place.zone === 'water' ? Math.max(place.ceiling, place.line.y - 100 * place.actor.scale) : box.y
    const left = place.buoy && !place.leaderY ? place.actor.x - place.buoy.w / 2 : box.x
    const position = [left, top, box.x + box.w - left, box.y + box.h - top].map(Math.round).join()
    p.a.dataset.zone = place.zone
    p.a.dataset.state = x.state
    if (p.position !== position) {
      const [l, t, w, h] = position.split(',')
      Object.assign(p.a.style, { left: `${l}px`, top: `${t}px`, width: `${w}px`, height: `${h}px` })
      Object.assign(p.text.style, { left: `${box.x - left}px`, top: place.zone === 'water' ? `${box.y - top}px` : 'auto' })
      if (p.position && p.zone !== place.zone && !still.matches) p.a.animate([{ opacity: 0 }, { opacity: 0, offset: 0.35 }, { opacity: 1 }], 1100)
      p.position = position
      p.zone = place.zone
    }
    p.a.classList.toggle('compact', place.compact === true)
    p.leader.hidden = !place.leaderY
    if (place.leaderY) {
      const end = place.buoy ? plan.waterline - place.buoy.h + 14 * plan.s : place.actor.y - (x.state === 'unread' ? 74 : 60) * plan.s
      Object.assign(p.leader.style, { left: `${place.actorX - left}px`, top: `${place.leaderY - top}px`, height: `${Math.max(0, end - place.leaderY)}px` })
    }
    if (place.font) {
      p.question.style.fontSize = `${place.font}px`
      p.question.style.webkitLineClamp = place.lines
    }
    p.tank.style.background = colours.get(x.project)
    setText(p.title, x.title)
    setText(p.name, x.project)
    setText(p.question, x.question ?? '')
    setText(p.action, place.zone === 'water' ? actionText(x.action) : '')
    setText(p.extra, place.zone === 'water' ? crewText(x) : '')
    setText(p.status, `${STATE[x.state]}${x.state === 'unread' ? '' : ago(x.since, x.state === 'needs_you' ? ' depuis ' : ', ')}`)
    p.a.setAttribute('aria-label', [x.title, x.project === 'Projet inconnu' ? x.project : `projet ${x.project}`, STATE[x.state], x.question ?? (place.zone === 'water' ? actionText(x.action) : ''), crewText(x)].filter(Boolean).join('. '))
    // Only the app's own scheme: the snapshot is untrusted and href accepts javascript: URLs.
    if (typeof x.link === 'string' && x.link.startsWith('claude://')) {
      p.a.href = x.link
      p.a.removeAttribute('role')
      p.a.removeAttribute('aria-disabled')
    } else {
      p.a.removeAttribute('href')
      p.a.setAttribute('role', 'link')
      p.a.setAttribute('aria-disabled', 'true')
    }
  }
  if (!labels.contains(document.activeElement)) plan.order.forEach((key, i) => {
    const a = nodes.get(key).a
    if (labels.children[i] !== a) labels.insertBefore(a, labels.children[i] ?? null)
  })
}

function renderHeader() {
  const count = st => sessions.filter(x => x.state === st).length
  const waiting = count('needs_you')
  const connected = snapshotAt !== null
  stage.dataset.waiting = waiting > 0
  setText($('headline'), !connected ? (stale ? 'Vigie ne répond pas' : 'Connexion…') : !sessions.length ? 'Aucune session' : waiting ? `${waiting} ${waiting > 1 ? "sessions t'attendent" : "session t'attend"}` : "Personne ne t'attend")
  setText($('counts'), [
    [count('working'), 'travaille', 'travaillent'], [count('unread'), 'finie, à lire', 'finies, à lire'],
    [count('idle'), 'au repos', 'au repos'], [count('unknown'), 'en état inconnu', 'en état inconnu'],
  ].filter(([n]) => n).map(([n, one, many]) => plural(n, one, many)).join(', '))
  $('counts').hidden = stale
  const at = connected && new Date(snapshotAt).toLocaleTimeString('fr-FR')
  $('stale').hidden = !stale
  setText($('stale'), !stale ? '' : at ? `Connexion perdue. Données périmées, figées à ${at}.` : 'Connexion impossible. Vérifie que le serveur de Vigie tourne.')
  $('empty').hidden = !connected || sessions.length > 0
  document.title = `${stale ? 'Hors ligne ' : ''}(${waiting}) Vigie`
  stage.classList.toggle('stale', stale)
}

function row(term, value) {
  if (!value) return []
  return [el('dt', '', term), el('dd', '', value)]
}

function renderSlate() {
  const x = sessions.find(v => v.key === active)
  for (const [key, p] of nodes) key === active ? p.a.setAttribute('aria-describedby', 'slate') : p.a.removeAttribute('aria-describedby')
  slate.hidden = !x
  if (!x) return
  const list = el('dl')
  const p = x.plan
  list.append(
    ...row('Question', x.question),
    ...row('Action', actionText(x.action)),
    ...row('Plan', p?.total > 0 && `${p.done} sur ${p.total}${p.current ? `, en cours : ${p.current}` : ''}`),
    ...row('Dernier texte', x.text?.value),
    ...row('Branche', x.branch),
    ...row('Contexte', Number.isFinite(x.contextTokens) && `${x.contextTokens.toLocaleString("fr-FR")} tokens`),
    ...row('Modèle', x.model),
    ...row('Dernier signe', x.lastAt && ago(x.lastAt, 'il y a ')),
    ...row('Sous-agents', crewText(x)),
  )
  const agents = el('ul')
  for (const a of runningOf(x).slice(0, 6)) agents.append(el('li', '', `${a.name || 'Sous-agent'}${a.action?.label ? `, ${actionText(a.action).toLowerCase().replace(/ : .*/, '')} : ${a.action.label}` : ''}`))
  const trace = el('div', 'trace')
  const values = (x.activity ?? []).map(v => (Number.isFinite(v) ? v : 0))
  const max = Math.max(1, ...values)
  for (const v of values) {
    const dot = el('i')
    dot.style.setProperty('--v', v ? 0.25 + 0.75 * Math.sqrt(v / max) : 0)
    trace.append(dot)
  }
  slate.replaceChildren(el('strong', '', x.title), el('p', 'line', `${STATE[x.state]}${ago(x.since, ' depuis ')}, projet ${x.project}`), list, agents, trace,
    el('p', 'hint', `Activité des 30 dernières minutes. ${x.link ? 'Clic ou Entrée pour ouvrir la session.' : 'Pas de lien vers cette session.'}`))

  const place = plan.places.get(x.key)
  const { offsetWidth: w, offsetHeight: h } = slate
  const gap = 14 * plan.s
  let left = place.box.x, top = plan.waterline + 24 * plan.s
  if (place.zone === 'water') {
    left = place.bounds[1] + gap
    if (left + w > plan.W - gap) left = place.bounds[0] - gap - w
    if (left < gap) left = plan.W - w - gap
    top = place.line.y - 100 * plan.s
  }
  slate.style.left = `${Math.max(gap, Math.min(plan.W - w - gap, left))}px`
  slate.style.top = `${Math.max(gap, Math.min(plan.H - h - gap, top))}px`
}

function fitCanvas(canvas, maxPixels) {
  const ratio = Math.min(devicePixelRatio || 1, 2, Math.sqrt(maxPixels / (plan.W * plan.H)))
  canvas.width = Math.round(plan.W * ratio)
  canvas.height = Math.round(plan.H * ratio)
  return ratio
}

function relayout() {
  plan = layout(sessions, innerWidth, innerHeight)
  const key = [plan.W, plan.H, plan.waterline, devicePixelRatio].join()
  if (key !== seaKey) {
    seaKey = key
    bubbles.length = 0
    Object.assign(stage.style, { width: `${plan.W}px`, height: `${plan.H}px` })
    stage.style.setProperty('--s', plan.s)
    const c = sea.getContext('2d')
    const ratio = fitCanvas(sea, 16e6)
    c.setTransform(ratio, 0, 0, ratio, 0, 0)
    paintSea(c, plan)
    lifeScale = fitCanvas(life, MAX_PIXELS)
  }
  retarget()
  renderLabels()
  renderSlate()
  if (!animated()) paintStill()
}

function retarget() {
  for (const x of sessions) {
    const place = plan.places.get(x.key)
    let a = actors.get(x.key)
    if (!a) {
      a = { ...place.actor, vx: 0, vy: 0, buoy: 0, alpha: 0, kick: Math.random() * 6, breath: Math.random() * 3, mates: new Map(), deck: place.zone === 'boat' }
      actors.set(x.key, a)
    }
    Object.assign(a, { to: place.actor, place, state: x.state, tank: colours.get(x.project), level: x.state === 'working' ? activityLevel(x.activity) : 0, gone: false })
    if (place.buoy) a.buoySize = place.buoy
    const running = x.state === 'needs_you' ? [] : runningOf(x)
    for (const m of a.mates.values()) m.gone = true
    if (place.zone === 'water') {
      const u = place.actor.scale
      const ahead = place.bounds[1] - place.actor.x >= place.actor.x - place.bounds[0]
      const start = ahead ? 84 * u : -124 * u
      const room = ahead ? place.bounds[1] - place.actor.x - 84 * u : place.actor.x - 150 * u - place.bounds[0]
      const cap = Math.max(1, Math.floor(room / (42 * u)) + 1)
      running.slice(0, cap).forEach((g, i) => {
        const m = a.mates.get(g.id) ?? { alpha: 0, kick: i * 1.7 }
        Object.assign(m, { gone: false, dx: start + (ahead ? 1 : -1) * i * 42 * u, dy: (i % 2 ? 8 : -28) * u, ahead })
        a.mates.set(g.id, m)
      })
    }
  }
  for (const [key, a] of actors) if (!plan.places.has(key)) a.gone = true
}

let seed = 1
const random = () => (seed = (seed * 48271) % 2147483647) / 2147483647
const ease = (v, to, dt, k) => v + (to - v) * (1 - Math.exp(-dt * k))

function step(dt) {
  clock += dt
  const total = sessions.reduce((n, x) => n + (x.state === 'working' ? activityLevel(x.activity) : 0), 0)
  level = ease(level, Math.min(1, total / 5), dt, 0.6)
  amp = (0.8 + 4.2 * level) * plan.s
  flag = ease(flag, sessions.some(x => x.state === 'working') ? 1 : 0, dt, 1.5)
  let settling = false
  for (const [key, a] of actors) {
    const w = 1.9
    for (const [axis, v] of [['x', 'vx'], ['y', 'vy']]) {
      a[v] += (w * w * (a.to[axis] - a[axis]) - 2 * w * a[v]) * dt
      a[axis] += a[v] * dt
    }
    const speed = Math.hypot(a.vx, a.vy)
    const far = Math.hypot(a.to.x - a.x, a.to.y - a.y)
    settling ||= far > 2 || a.alpha < 0.98
    const travelling = speed > 26 * plan.s && far > 20 * plan.s
    a.flip = travelling && a.vx < -20
    a.deck = a.place.zone === 'boat' && far < 26 * plan.s
    a.angle = ease(a.angle, travelling ? Math.atan2(a.vy, Math.abs(a.vx)) : a.to.angle, dt, 4)
    a.scale = ease(a.scale, a.to.scale, dt, 3)
    a.alpha = ease(a.alpha, a.gone ? 0 : 1, dt, 3)
    a.buoy = ease(a.buoy, a.place.buoy && !a.gone && far < 30 * plan.s ? 1 : 0, dt, 2.6)
    a.kick += dt * (travelling ? 9 : 0.9 + 6.5 * a.level)
    for (const [id, m] of a.mates) {
      m.alpha = ease(m.alpha, m.gone ? 0 : 1, dt, 2.5)
      m.kick += dt * 6
      if (m.gone && m.alpha < 0.03) a.mates.delete(id)
    }
    if (a.gone && a.alpha < 0.03) actors.delete(key)
    const breathing = travelling && !a.deck ? 0.8 : a.level
    if (breathing > 0.02 && a.y > plan.waterline + 20 * plan.s) {
      a.breath -= dt
      if (a.breath <= 0) {
        a.breath = 3.6 - 2.9 * breathing
        const n = 2 + Math.round(6 * breathing)
        for (let i = 0; i < n; i++) bubbles.push({
          x: a.x + (a.flip ? -44 : 44) * a.scale * Math.cos(a.angle) + (random() - 0.5) * 9 * a.scale, y: a.y + 44 * a.scale * Math.sin(a.angle) - i * 3 * a.scale,
          r: (1.8 + random() * 4.4) * a.scale, seed: random() * 6, y0: a.y, top: Math.max(plan.waterline + 6 * plan.s, a.place.ceiling ?? 0),
        })
      }
    }
  }
  for (let i = bubbles.length - 1; i >= 0; i--) {
    const b = bubbles[i]
    b.y -= (26 + b.r * 5) * plan.s * dt
    if (b.y <= b.top) bubbles.splice(i, 1)
  }
  return settling
}

function draw() {
  const c = life.getContext('2d')
  const { s, waterline } = plan
  c.setTransform(lifeScale, 0, 0, lifeScale, 0, 0)
  c.clearRect(0, 0, plan.W, plan.H)
  const wave = x => swell(x, clock, amp, s)
  const boatBob = plan.boat ? wave((plan.boat.x0 + plan.boat.x1) / 2) * 0.5 : 0
  for (const a of actors.values()) if (a.deck) drawCrew(c, { ...a, y: a.y + boatBob }, a.state === 'unread')
  if (plan.boat) drawBoat(c, plan.boat, plan, boatBob, flag, clock)
  for (const a of actors.values()) if (a.buoySize) drawBuoy(c, a.x, waterline + wave(a.x) * 0.8, a.buoySize, a.buoy, Math.sin(clock * 1.1 + a.x) * 0.022, s)
  drawSurface(c, plan, clock, amp)
  for (const a of actors.values()) {
    if (a.deck) continue
    const y = a.y + (a.place.zone === 'water' && a.state !== 'unknown' ? Math.sin(clock * 0.9 + a.breath * 0.2) * 2 * s : a.place.zone === 'surface' ? wave(a.x) * 0.6 : 0)
    if (a.place.line) { c.globalAlpha = a.alpha; drawGuide(c, a.place.line, s); c.globalAlpha = 1 }
    if (a.buoy > 0.1) drawTether(c, { x: a.x, y: waterline + 12 * s }, { x: a.x + 14 * a.scale, y: y - 44 * a.scale }, s * 1.6)
    for (const m of a.mates.values()) {
      const mate = { x: a.x + m.dx, y: y + m.dy + Math.sin(clock * 1.2 + m.kick * 0.1) * 1.5 * s, scale: a.scale * 0.44, angle: 0, alpha: m.alpha, tank: a.tank }
      c.globalAlpha = m.alpha
      drawTether(c, { x: a.x + (m.ahead ? 46 : -20) * a.scale, y: y + (m.ahead ? 12 : -4) * a.scale }, { x: mate.x + (m.ahead ? -10 : 14) * a.scale, y: mate.y + 2 * a.scale }, s)
      c.globalAlpha = 1
      drawDiver(c, mate, m.kick)
    }
    drawDiver(c, { ...a, y, ghost: a.state === 'unknown' }, a.kick)
  }
  for (const b of bubbles) drawBubble(c, b.x + Math.sin(clock * 2.4 + b.seed) * 2.6 * s, b.y, b.r, 0.9 * Math.min(1, (b.y - b.top) / (30 * s)))
}

const animated = () => !still.matches && !stale && !document.hidden

function paintStill() {
  if (!plan) return
  for (const [key, a] of actors) a.gone ? actors.delete(key) : Object.assign(a, a.to, { vx: 0, vy: 0, kick: 0.8, breath: 0.4 })
  // A still scene must not move: the same data must paint the same picture, or each snapshot would make the bubbles jump.
  seed = 1
  clock = 0
  level = amp = flag = 0
  bubbles.length = 0
  for (let i = 0; i < 60; i++) step(0.05)
  for (const a of actors.values()) Object.assign(a, { alpha: 1, buoy: a.place.buoy ? 1 : 0, kick: 0.8 })
  for (const a of actors.values()) for (const m of a.mates.values()) m.kick = 0.8
  flag = Math.round(flag)
  draw()
}

export const perf = { frames: 0, work: 0 }
let raf = 0, previous = 0, settling = true
function frame(now) {
  raf = requestAnimationFrame(frame)
  const idle = !settling && !bubbles.length && !sessions.some(x => x.state === 'working' || x.state === 'needs_you')
  if (now - previous < (idle ? 2 : 1) * FRAME - 3) return
  const began = performance.now()
  settling = step(Math.min(0.08, (now - previous) / 1000))
  previous = now
  draw()
  perf.frames++
  perf.work += performance.now() - began
}
function run() {
  cancelAnimationFrame(raf)
  raf = 0
  if (!plan) return
  if (!animated()) return paintStill()
  previous = performance.now()
  raf = requestAnimationFrame(frame)
}

function setStale(value) {
  if (stale === value) return
  stale = value
  renderHeader()
  run()
}

let source
function connect() {
  source?.close()
  source = new EventSource('/events')
  source.onmessage = e => {
    let data
    try { data = JSON.parse(e.data) } catch { return }
    lastMessage = performance.now()
    snapshotAt = Number.isFinite(data?.at) ? data.at : Date.now()
    sessions = normalize(data?.sessions)
    assignColours()
    const first = !raf
    setStale(false)
    relayout()
    renderHeader()
    if (first) run()
  }
  source.onerror = () => setStale(true)
}

setInterval(() => {
  if (performance.now() - lastMessage > STALE_AFTER) setStale(true)
  // A non-200 answer closes an EventSource for good; the browser only retries dropped connections.
  if (source.readyState === EventSource.CLOSED) connect()
}, 2000)
addEventListener('resize', relayout)
document.addEventListener('visibilitychange', run)
still.addEventListener('change', () => { relayout(); run() })
addEventListener('keydown', e => { if (e.key === 'Escape') { active = null; renderSlate() } })
relayout()
connect()

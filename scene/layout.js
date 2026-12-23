const clamp = (v, lo, hi) => Math.min(hi, Math.max(lo, v))

const spread = (count, rows) => Array.from({ length: rows }, (_, r) => Math.floor(count / rows) + (r < count % rows ? 1 : 0))

export function layout(sessions, viewW, viewH) {
  const W = Math.max(viewW, 760)
  const s = clamp(Math.min(W / 1512, viewH / 982), 0.82, 1.7)
  const M = 28 * s
  const inner = W - 2 * M
  const places = new Map()

  const needs = sessions.filter(x => x.state === 'needs_you').sort((a, b) => (a.since ?? Infinity) - (b.since ?? Infinity) || 0)
  const crew = [...sessions.filter(x => x.state === 'unread'), ...sessions.filter(x => x.state === 'idle')]
  const water = sessions.filter(x => !needs.includes(x) && !crew.includes(x))
    .sort((a, b) => (a.contextTokens ?? 0) - (b.contextTokens ?? 0))

  const cols = clamp(Math.floor(inner / (235 * s)), 1, 5)
  const rows = Math.max(Math.ceil(water.length / cols), water.length >= 3 ? 2 : 1)
  const skyTop = 74 * s
  const bedH = 62 * s
  const minRow = 128 * s
  const shallow = needs.length ? 124 * s : 34 * s
  const share = rows >= 3 ? 0.35 : 0.43
  const H = Math.max(viewH, 640, (rows * minRow + shallow + bedH) / (1 - share))
  const waterline = H * share

  const needMin = 300 * s
  const bow = 74 * s
  const boatRoom = crew.length ? bow + 48 * s : 0
  const free = inner - boatRoom
  const crewTiers = crew.length * 165 * s + needs.length * needMin > free ? 2 : 1
  const crewCols = Math.ceil(crew.length / crewTiers)
  const crewCol = crewCols ? clamp((free - needs.length * needMin) / crewCols, 150 * s, (crewTiers === 1 ? 210 : 250) * s + (needs.length ? 0 : 50 * s)) : 0
  const crewW = crewCols * crewCol
  const crewX = W - M - bow - crewW
  const deck = waterline - 26 * s
  const headTop = deck - 74 * s

  const needsW = free - crewW
  const needTiers = needs.length && needsW / needs.length < 260 * s ? 2 : 1
  const needCols = Math.ceil(needs.length / needTiers)
  const needCol = needCols ? Math.min(needsW / needCols, 860 * s) : 0
  const buoyH = needTiers === 1 ? Math.min(310 * s, waterline - skyTop - 4 * s) : 92 * s
  const buoyW = needTiers === 1 ? Math.min(84 * s, buoyH * 0.29, needCol * 0.22) : 30 * s

  const tiered = (i, tiers, x, colW, top, bottom, maxH) => {
    const col = Math.floor(i / tiers)
    const low = tiers === 1 || i % 2 === 1
    const h = Math.min(maxH, (bottom - top) / tiers)
    const left = x + col * colW + (tiers === 2 && low ? 26 * s : 0)
    const y = low ? bottom - h : bottom - 2 * h
    return {
      box: { x: left, y, w: x + (col + 1) * colW - left - 8 * s, h: h - 8 * s },
      actorX: x + col * colW + (tiers === 2 && low ? colW * 0.6 : 14 * s),
      leaderY: y + h - 6 * s,
    }
  }

  needs.forEach((x, i) => {
    let p
    if (needTiers === 1) {
      const left = M + i * needCol
      const box = { x: left + buoyW + 26 * s, y: waterline - buoyH, w: needCol - buoyW - 50 * s, h: buoyH - 16 * s }
      p = { box, actorX: left + buoyW / 2 + 4 * s }
    } else {
      p = tiered(i, 2, M, needCol, skyTop, waterline - buoyH - 4 * s, 150 * s)
    }
    const room = p.box.h - 64 * s
    const words = (x.question ?? '').split(' ')
    const length = Math.max(12, (x.question ?? '').length)
    const longest = Math.min(18, Math.max(...words.map(w => w.length)))
    const font = clamp(Math.min(0.84 * Math.sqrt((p.box.w * room) / (length * 0.46 * 1.12)), p.box.w / (longest * 0.5)), 14.5 * s, 44 * s)
    places.set(x.key, {
      zone: 'surface', ...p, font, lines: Math.max(1, Math.floor(room / (font * 1.12))),
      actor: { x: p.actorX, y: waterline + 54 * s, scale: 0.72 * s, angle: -1.42 }, buoy: { w: buoyW, h: buoyH },
    })
  })

  crew.forEach((x, i) => {
    const p = tiered(i, crewTiers, crewX, crewCol, skyTop, headTop, 112 * s)
    places.set(x.key, { zone: 'boat', ...p, actor: { x: p.actorX, y: deck, scale: s, angle: 0 } })
  })

  const top = waterline + shallow
  const rowH = (H - bedH - top) / rows
  const perRow = spread(water.length, rows)
  const even = rows > 1 && perRow.every(c => c === perRow[0])
  const labelH = (rowH < 180 * s ? 78 : 98) * s
  const area = rowH - labelH - 10 * s
  const artH = Math.min(area, 128 * s)
  const spare = area - artH
  let taken = 0
  perRow.forEach((count, r) => {
    const byDepth = water.slice(taken, taken += count)
    const stable = sessions.filter(x => byDepth.includes(x))
    const slot = even ? inner / (count + 0.35) : inner / count
    stable.forEach((x, c) => {
      const w = Math.min(slot - 26 * s, 440 * s)
      const left = M + (even && r % 2 ? 0.35 * slot : 0) + c * slot + (slot - 26 * s - w) / 2
      const drop = count > 1 ? (spare * byDepth.indexOf(x)) / (count - 1) : spare / 2
      const ceiling = r ? top + r * rowH : waterline + 8 * s
      const lineY = top + r * rowH + drop + artH
      const scale = clamp(Math.min(artH / 100, w / 260), 0.55 * s, 1.24 * s)
      const { done, total } = x.plan ?? {}
      const progress = total > 0 ? clamp(done / total, 0, 1) : null
      const from = left + 78 * scale
      const to = left + w - 46 * scale
      places.set(x.key, {
        zone: 'water', compact: labelH < 90 * s, box: { x: left, y: lineY + 12 * s, w, h: labelH - 12 * s }, ceiling,
        line: { x0: from, x1: to, y: lineY, done, total: total ?? 0 }, bounds: [left, left + w],
        actor: { x: from + (to - from) * (progress ?? 0), y: lineY - 34 * scale, scale, angle: 0 },
      })
    })
  })

  const boat = crew.length ? { x0: crewX - 26 * s, x1: W - M } : (W - M - needCols * needCol > 330 * s ? { x0: W - M - 230 * s, x1: W - M } : null)
  return { W, H, s, waterline, deck, bed: H - bedH, boat, places, order: [...needs, ...crew, ...water].map(x => x.key) }
}

export function activityLevel(activity) {
  const recent = (activity ?? []).slice(-3).filter(Number.isFinite)
  const mean = recent.length ? recent.reduce((a, b) => a + b, 0) / recent.length : 0
  return Math.min(1, Math.log2(1 + mean) / 5.5)
}

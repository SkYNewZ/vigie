export const TANKS = ['#f0c02e', '#eef4ee', '#8fd6b4', '#c0a7ec', '#f2a7b5', '#9cc8f5', '#c9d65a', '#d9b48a']
const INK = '#071e28'
const PANEL = '#1c4a5a'
const SKIN = '#d8a07a'
const RIM = 'rgba(190,232,232,.75)'
const ORANGE = '#e8431a'
const BANDS = ['#4c9fa9', '#358796', '#287588', '#1f657a', '#19566b', '#14485c', '#103b4d']
const TAU = Math.PI * 2

const stroke = (c, color, width, points) => {
  c.strokeStyle = color
  c.lineWidth = width
  c.beginPath()
  c.moveTo(...points[0])
  for (const p of points.slice(1)) p.length === 4 ? c.quadraticCurveTo(...p) : c.lineTo(...p)
  c.stroke()
}
const pill = (c, fill, x, y, w, h, r) => { c.fillStyle = fill; c.beginPath(); c.roundRect(x, y, w, h, r); c.fill() }

export function paintSea(c, { W, H, s, waterline, bed }) {
  c.fillStyle = '#d3e3e0'
  c.fillRect(0, 0, W, H)
  const relief = (color, base, a, b) => {
    c.fillStyle = color
    c.beginPath()
    c.moveTo(0, H)
    for (let x = 0; x <= W; x += 6) c.lineTo(x, base - Math.max(0, a * Math.sin(x / (230 * s) + b) + a * 0.45 * Math.sin(x / (71 * s) + b * 3) + a * 0.12 * Math.sin(x / (19 * s))))
    c.lineTo(W, H)
    c.fill()
  }
  relief('#bfd5d3', waterline, 46 * s, 0.4)
  relief('#a9c6c6', waterline, 26 * s, 2.6)

  const step = (bed - waterline) / BANDS.length
  BANDS.forEach((color, i) => {
    const y = waterline + i * step
    c.beginPath()
    c.moveTo(0, H)
    for (let x = 0; x <= W; x += 8) c.lineTo(x, y + (i ? step * 0.2 * Math.sin(x / (260 * s) + i * 1.9) + step * 0.09 * Math.sin(x / (83 * s) - i) : 5 * s))
    c.lineTo(W, H)
    c.closePath()
    c.fillStyle = color
    c.fill()
    if (i) { c.strokeStyle = 'rgba(190,232,232,.13)'; c.lineWidth = s; c.stroke() }
  })

  c.fillStyle = '#0a2935'
  c.beginPath()
  c.moveTo(0, H)
  for (let x = 0; x <= W; x += 6) {
    const edge = Math.pow(Math.abs(x / W - 0.5) * 2, 5)
    c.lineTo(x, bed + 3 * s - edge * 58 * s - 4 * s * Math.sin(x / (47 * s)) - 3 * s * Math.sin(x / (17 * s)) * edge)
  }
  c.lineTo(W, H)
  c.fill()
  c.lineCap = 'round'
  for (let i = 0; i < 90; i++) {
    const right = i % 2
    const t = ((i * 37) % 90) / 90
    const x = right ? W - t * t * 150 * s : t * t * 150 * s
    const h = (20 + ((i * 53) % 34)) * s * (1.1 - t)
    const y = bed + 4 * s - Math.pow(Math.abs(x / W - 0.5) * 2, 5) * 50 * s
    stroke(c, i % 3 ? '#0f3f45' : '#17524f', 3 * s, [[x, y + 6 * s], [x + 2 * s, y - h * 0.6, x + (((i * 29) % 20) - 10) * s, y - h]])
  }
}

function fin(c, x, y, angle, flex, color, edge) {
  c.save()
  c.translate(x, y)
  c.rotate(angle)
  c.fillStyle = color
  c.beginPath()
  c.moveTo(5, -3)
  c.quadraticCurveTo(-14, -5 + flex * 4, -33, -7 + flex * 13)
  c.lineTo(-35, 5 + flex * 13)
  c.quadraticCurveTo(-14, 5 + flex * 4, 5, 4)
  c.closePath()
  c.fill()
  stroke(c, edge, 1.1, [[-3, 0], [-16, flex * 4, -30, flex * 12]])
  c.restore()
}

function leg(c, swing, far, tank, detail) {
  const knee = [-45, 1 + swing * 9]
  const ankle = [-63, 2 + swing * 19]
  fin(c, ankle[0] - 1, ankle[1], -swing * 0.55, -swing * 0.7, tank, 'rgba(7,30,40,.45)')
  if (far) { c.save(); c.globalAlpha *= 0.35; fin(c, ankle[0] - 1, ankle[1], -swing * 0.55, -swing * 0.7, INK, INK); c.restore() }
  const color = far ? '#04151c' : INK
  stroke(c, color, 10.5, [[-22, 1], [-34, -1 + swing * 3, ...knee]])
  stroke(c, color, 7.5, [knee, [-55, 1 + swing * 14, ...ankle]])
  if (!far && detail) stroke(c, RIM, 1, [[-26, -4], [-36, -6 + swing * 4, knee[0], knee[1] - 4.6]])
}

export function drawDiver(c, a, kick) {
  c.save()
  c.translate(a.x, a.y)
  c.scale(a.scale * (a.flip ? -1 : 1), a.scale)
  c.rotate(a.angle)
  c.globalAlpha *= a.alpha ?? 1
  c.lineCap = 'round'
  c.lineJoin = 'round'
  const swing = Math.sin(kick)

  if (a.ghost) {
    c.setLineDash([4, 4])
    c.strokeStyle = '#d7efee'
    c.lineWidth = 1.7
    c.beginPath()
    c.moveTo(22, -10)
    c.bezierCurveTo(8, -14, -10, -12, -25, -6)
    c.lineTo(-62, -8); c.lineTo(-96, -15); c.lineTo(-95, -3); c.lineTo(-60, -1)
    c.lineTo(-34, 1)
    c.lineTo(-60, 8); c.lineTo(-93, 9); c.lineTo(-92, 20); c.lineTo(-58, 15)
    c.lineTo(-24, 7)
    c.bezierCurveTo(-8, 11, 10, 11, 23, 4)
    c.stroke()
    c.beginPath(); c.arc(31, -5, 9, 0, TAU); c.stroke()
    c.beginPath(); c.moveTo(14, 9); c.lineTo(28, 17); c.lineTo(46, 13); c.stroke()
    c.beginPath(); c.roundRect(-19, -25, 34, 12, 6); c.stroke()
    c.restore()
    return
  }

  const detail = a.scale > 0.45
  leg(c, -swing, true, a.tank, detail)
  stroke(c, '#04151c', 6.5, [[15, 2], [21, 14, 30, 12], [36, 11, 43, 9]])
  leg(c, swing, false, a.tank, detail)

  pill(c, a.tank, -20, -25, 35, 12.5, [5, 6.2, 6.2, 5])
  pill(c, 'rgba(255,255,255,.42)', -15, -23.6, 26, 2.6, 1.3)
  pill(c, 'rgba(7,30,40,.28)', -20, -16.4, 35, 3.9, [0, 0, 5, 5])
  pill(c, '#b9c9cc', 15, -21.5, 5, 5.5, 1.5)
  pill(c, INK, 19.5, -23.5, 3, 9.5, 1.5)

  c.fillStyle = INK
  c.beginPath()
  c.moveTo(24, -9)
  c.bezierCurveTo(10, -14, -8, -12, -25, -6)
  c.lineTo(-26, 6)
  c.bezierCurveTo(-8, 11, 12, 11, 24, 5)
  c.closePath()
  c.fill()
  c.fillStyle = PANEL
  c.beginPath()
  c.moveTo(16, -11)
  c.bezierCurveTo(4, -13, -8, -12, -16, -9)
  c.bezierCurveTo(-13, 1, -9, 4, -4, 5)
  c.bezierCurveTo(3, 1, 10, -1, 17, 2)
  c.closePath()
  c.fill()
  stroke(c, INK, 2.6, [[-3, -25], [-5, -10, -5, 9]])

  c.fillStyle = INK
  c.beginPath(); c.arc(31, -6, 9.2, 0, TAU); c.fill()
  c.fillStyle = SKIN
  c.beginPath(); c.ellipse(36.4, -3.6, 3.6, 5.6, -0.1, 0, TAU); c.fill()
  pill(c, INK, 33.6, -11, 8, 8.6, 2.6)
  pill(c, '#d6f3f3', 36.4, -9.8, 4.4, 6, 1.8)
  if (detail) stroke(c, RIM, 1.2, [[24.5, -12.6], [30, -17.2, 36, -13.6]])
  pill(c, '#b9c9cc', 38, -1.4, 5.6, 5.4, 2.2)
  stroke(c, '#04151c', 2, [[21, -20], [30, -27, 43, -15], [47, -6, 42.5, 1.6]])

  stroke(c, INK, 7.4, [[14, 0], [19, 12, 27, 14.5]])
  stroke(c, INK, 5.8, [[27, 14.5], [36, 15.5, 44, 12]])
  pill(c, SKIN, 43, 9.4, 6.4, 4.6, 2.2)
  if (detail) stroke(c, RIM, 1, [[28, 11.8], [36, 12.6, 42, 9.8]])
  c.restore()
}

export function drawCrew(c, a, standing) {
  c.save()
  c.translate(a.x, a.y)
  c.scale(a.scale, a.scale)
  c.globalAlpha *= a.alpha ?? 1
  c.lineCap = 'round'
  c.lineJoin = 'round'
  pill(c, '#b9c9cc', -23, -36, 5, 5, 1.5)
  pill(c, a.tank, -27, -32, 13, 36, [6, 6, 2, 2])
  pill(c, 'rgba(255,255,255,.45)', -25, -28, 2.6, 28, 1.3)
  if (standing) {
    stroke(c, '#04151c', 8.5, [[-3, -30], [-4, -14, -5, 2]])
    stroke(c, INK, 9, [[4, -30], [6, -14, 5, 2]])
    c.fillStyle = INK
    c.beginPath()
    c.moveTo(-9, -52); c.quadraticCurveTo(0, -57, 10, -52)
    c.quadraticCurveTo(9, -38, 8.5, -27); c.lineTo(-7.5, -27); c.quadraticCurveTo(-7, -40, -9, -52)
    c.fill()
    stroke(c, INK, 6, [[8, -49], [18, -47, 21, -56]])
    stroke(c, '#04151c', 5.5, [[-6, -49], [-2, -43, 8, -42]])
    pill(c, '#fbfdf9', 13, -76, 21, 25, 2.5)
    stroke(c, INK, 2.8, [[18, -64], [22, -59], [29, -70]])
    pill(c, SKIN, 18.6, -57, 6, 5, 2.4)
  } else {
    pill(c, '#5d4a37', -9, -15, 34, 5, 1.5)
    stroke(c, INK, 9, [[1, -19], [10, -20, 17, -17]])
    stroke(c, INK, 7.5, [[17, -17], [19, -8, 18, 2]])
    c.fillStyle = INK
    c.beginPath()
    c.moveTo(-8, -39); c.quadraticCurveTo(1, -45, 9, -38)
    c.quadraticCurveTo(8, -26, 7, -15); c.lineTo(-7, -15); c.quadraticCurveTo(-10, -28, -8, -39)
    c.fill()
    stroke(c, '#04151c', 5.6, [[4, -35], [9, -25, 17, -22]])
    c.translate(1, 14)
  }
  c.fillStyle = SKIN
  c.beginPath(); c.ellipse(1.5, -61, 6.2, 7.2, 0, 0, TAU); c.fill()
  pill(c, SKIN, -1.5, -57, 6, 7, 2)
  c.fillStyle = '#2c2420'
  c.beginPath(); c.arc(0.6, -63.6, 7, Math.PI * 0.8, Math.PI * 1.96); c.fill()
  pill(c, INK, -1, -70, 10, 5.6, 2.2)
  pill(c, '#d6f3f3', 1, -69, 7, 3.4, 1.4)
  c.restore()
}

export function drawBoat(c, { x0, x1 }, { deck, waterline, s }, bob, flag, t) {
  const keel = waterline + 22 * s
  c.save()
  c.translate(0, bob)
  c.lineCap = 'round'
  const mast = x1 - 34 * s
  stroke(c, '#274b57', 3.2 * s, [[mast, deck], [mast, deck - 104 * s]])
  if (flag > 0.02) {
    const fy = deck - 102 * s + (1 - flag) * 74 * s
    const w = 34 * s, h = 24 * s
    const wave = u => Math.sin(t * 2.2 - u * 4) * 2.2 * s * u
    c.globalAlpha = flag
    for (const [from, to, color] of [[0, 0.46, '#fbfdf9'], [0.46, 1, '#1f58a8']]) {
      c.fillStyle = color
      c.beginPath()
      c.moveTo(mast + w * from, fy + wave(from))
      c.lineTo(mast + w * to, fy + wave(to))
      if (to === 1) c.lineTo(mast + w * 0.78, fy + h / 2 + wave(0.78))
      c.lineTo(mast + w * to, fy + h + wave(to))
      c.lineTo(mast + w * from, fy + h + wave(from))
      c.fill()
    }
    c.globalAlpha = 1
  }
  c.fillStyle = '#f6f9f5'
  c.beginPath()
  c.moveTo(x0, deck - 5 * s)
  c.lineTo(x1 - 76 * s, deck - 5 * s)
  c.quadraticCurveTo(x1 - 30 * s, deck - 8 * s, x1 + 6 * s, deck - 21 * s)
  c.quadraticCurveTo(x1 - 14 * s, waterline + 4 * s, x1 - 52 * s, keel)
  c.lineTo(x0 + 9 * s, keel)
  c.closePath()
  c.fill()
  c.save()
  c.clip()
  c.fillStyle = '#123f52'
  c.fillRect(x0, waterline - 5 * s, x1 - x0 + 20 * s, 40 * s)
  c.restore()
  stroke(c, '#123f52', 3.4 * s, [[x0, deck - 5 * s], [x1 - 76 * s, deck - 5 * s], [x1 - 30 * s, deck - 8 * s, x1 + 6 * s, deck - 21 * s]])
  c.restore()
}

export function drawBuoy(c, x, waterline, { w, h }, fill, tilt, s) {
  if (fill < 0.03) return
  const height = h * fill
  const half = (w / 2) * (0.35 + 0.65 * fill)
  c.save()
  c.translate(x, waterline + 7 * s)
  c.rotate(tilt)
  c.fillStyle = ORANGE
  c.beginPath()
  c.moveTo(-half * 0.5, 0)
  c.quadraticCurveTo(-half, -height * 0.16, -half, -height * 0.32)
  c.lineTo(-half, -height + half * 0.7)
  c.quadraticCurveTo(-half, -height, 0, -height)
  c.quadraticCurveTo(half, -height, half, -height + half * 0.7)
  c.lineTo(half, -height * 0.32)
  c.quadraticCurveTo(half, -height * 0.16, half * 0.5, 0)
  c.closePath()
  c.fill()
  c.save()
  c.clip()
  c.fillStyle = 'rgba(120,20,0,.24)'
  c.fillRect(half * 0.62, -height, half, height)
  c.fillStyle = 'rgba(255,220,200,.4)'
  c.fillRect(-half * 0.8, -height, half * 0.16, height)
  c.fillStyle = '#f7faf6'
  c.fillRect(-half, -height + half * 0.62, half * 2, half * 0.3)
  c.restore()
  if (fill > 0.8) {
    c.globalAlpha = (fill - 0.8) * 5
    c.fillStyle = '#fff'
    const size = Math.min(w * 0.72, h * 0.25)
    c.font = `800 ${size}px "Avenir Next Condensed", "Avenir Next", sans-serif`
    c.textAlign = 'center'
    c.textBaseline = 'middle'
    c.translate(0, -height * 0.47)
    c.rotate(-Math.PI / 2)
    c.fillText("T'attend", 0, size * 0.04)
  }
  c.restore()
}

export const swell = (x, t, amp, s) => amp * (Math.sin(x / (120 * s) + t * 0.8) + 0.5 * Math.sin(x / (47 * s) - t * 1.25))

export function drawSurface(c, { W, s, waterline }, t, amp) {
  c.beginPath()
  c.moveTo(0, waterline + 30 * s)
  for (let x = 0; x <= W + 10; x += 10) c.lineTo(x, waterline + swell(x, t, amp, s))
  c.lineTo(W, waterline + 30 * s)
  c.closePath()
  c.fillStyle = 'rgba(76,159,169,.72)'
  c.fill()
  c.beginPath()
  for (let x = 0; x <= W + 10; x += 10) c.lineTo(x, waterline + swell(x, t, amp, s))
  c.strokeStyle = '#eaf6f4'
  c.lineWidth = 2.4 * s
  c.stroke()
}

export function drawGuide(c, { x0, x1, y, done, total }, s) {
  if (!(total > 0)) return
  const at = x0 + (x1 - x0) * Math.min(1, done / total)
  c.lineCap = 'round'
  stroke(c, 'rgba(234,246,244,.4)', 1.6 * s, [[x0, y], [x1, y]])
  stroke(c, '#f6faf5', 2.6 * s, [[x0, y], [at, y]])
  if ((x1 - x0) / total < 9 * s) return
  for (let i = 0; i <= total; i++) {
    const x = x0 + ((x1 - x0) * i) / total
    c.beginPath()
    c.arc(x, y, (i <= done ? 4 : 3.4) * s, 0, TAU)
    c.fillStyle = i <= done ? '#f6faf5' : '#1b5b70'
    c.fill()
    if (i > done) { c.strokeStyle = 'rgba(234,246,244,.65)'; c.lineWidth = 1.4 * s; c.stroke() }
  }
}

export function drawBubble(c, x, y, r, alpha) {
  c.globalAlpha = alpha
  c.fillStyle = 'rgba(214,243,243,.28)'
  c.strokeStyle = '#e2f6f5'
  c.lineWidth = Math.max(0.9, r * 0.2)
  c.beginPath()
  c.ellipse(x, y, r * 1.12, r * 0.88, 0, 0, TAU)
  c.fill()
  c.stroke()
  c.globalAlpha = 1
}

export function drawTether(c, a, b, s) {
  c.lineCap = 'round'
  stroke(c, 'rgba(234,246,244,.55)', 1.3 * s, [[a.x, a.y], [(a.x + b.x) / 2, Math.max(a.y, b.y) + 10 * s, b.x, b.y]])
}

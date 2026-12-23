import { execFileSync } from 'node:child_process'
import { existsSync } from 'node:fs'
import { homedir } from 'node:os'
import { basename, join } from 'node:path'
import { fileURLToPath } from 'node:url'

const OWN = fileURLToPath(new URL('../logos/', import.meta.url))
const IMAGE = /\.(svg|png|icns|ico|webp|jpe?g)$/i
const HOUR = 3600_000

export function scoreLogo(path) {
  const stem = basename(path).replace(IMAGE, '').toLowerCase()
  if (!IMAGE.test(path) || /horizontal|wide|banner|wordmark|maskable|mono|dark|foreground|background/.test(stem)) return 0
  let score = /^apple-(touch-)?icon/.test(stem) ? 34
    : /^(app-?icon|icon|ic_launcher)([^a-z]|$)|[-_]icon$/.test(stem) ? 40
    : /^favicon/.test(stem) ? 28
    : /^avatar$/.test(stem) ? 26
    : /^logo([^a-z]|$)|[-_]logo$/.test(stem) ? 24 : 0
  if (!score) return 0
  if (/\.svg$/i.test(path)) score += 12
  const size = Number(stem.match(/(\d{2,4})(?!.*\d)/)?.[1] ?? 0)
  if (size) score += size >= 64 ? 4 : -8
  if (/\.ico$/i.test(path)) score -= 6
  if (/(^|\/)(node_modules|clients|spikes?|examples?|fixtures|tests?|e2e|vendor|third.?party|archive)\//i.test(path)) score -= 30
  if (/output|dist\//.test(path)) score -= 10
  return Math.max(0, score - path.split('/').length)
}

export const pickLogo = paths => paths.map(p => [scoreLogo(p), p]).filter(([s]) => s > 0).sort((a, b) => b[0] - a[0] || a[1].localeCompare(b[1]))[0]?.[1] ?? null

// macOS asks the user before an app reads these folders, and a logo is not worth a prompt.
const GUARDED = ['Desktop', 'Documents', 'Downloads', 'Library'].map(d => join(homedir(), d, '/')).concat('/Volumes/')
const known = new Map()

export function logoOf(root, project, now = Date.now()) {
  const cached = known.get(root)
  if (cached && now - cached.at < HOUR) return cached.logo
  let logo = ['svg', 'png'].map(ext => join(OWN, `${project}.${ext}`)).find(existsSync) ?? null
  if (!logo && root !== homedir() && !GUARDED.some(g => root.startsWith(g))) {
    try {
      const files = execFileSync('git', ['-C', root, 'ls-files', '-z'], { encoding: 'utf8', timeout: 3000, maxBuffer: 64 * 1024 * 1024, stdio: ['ignore', 'pipe', 'ignore'] }).split('\0')
      const best = pickLogo(files)
      if (best && existsSync(join(root, best))) logo = join(root, best)
    } catch {}
  }
  known.set(root, { at: now, logo })
  return logo
}

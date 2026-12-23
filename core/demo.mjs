import { existsSync, writeFileSync } from 'node:fs'
import { tmpdir } from 'node:os'
import { join } from 'node:path'

const ROWS = [
  ['boutique', 'Panier qui perd ses articles', 'needs_you', 140, 'Je migre la table des paniers maintenant ?', 'ask', 'Je migre la table des paniers maintenant ?', [2, 5], []],
  ['boutique', 'Tests manquants sur la facturation', 'working', 610, null, 'run', 'Lancer la suite de tests', [3, 6], ['Tests des avoirs', 'Tests de TVA', 'Tests des relances', 'Relecture du calendrier']],
  ['boutique', 'Traduire les e-mails en allemand', 'working', 45, null, 'write', 'emails.de.json', [1, 4], []],
  ['tableau-de-bord', 'Clé USB non reconnue au redémarrage', 'working', 1900, null, 'delegate', 'Prouver la permission USB', [4, 7], ['Prouver la permission USB', 'Émuler le périphérique']],
  ['tableau-de-bord', 'Fusion dès que la CI est verte', 'background', 1140, null, 'run', 'Lister les appareils', null, []],
  ['maison', 'Impression des deux pièces', 'unread', 380, null, 'run', 'Vérifier la file d’impression', [5, 5], []],
  ['maison', 'Sauvegarde qui échoue la nuit', 'needs_you', 1260, 'Autoriser la commande de restauration ?', 'run', 'Restaurer un extrait de sauvegarde', [2, 3], []],
  ['media', 'Montage automatique des clips courts', 'idle', 9200, null, 'read', 'montage.py', null, []],
  ['meteo', 'Passer le client Go à la dernière version du SDK officiel et retirer l’ancien', 'working', 220, null, 'web', 'Notes de version du SDK', null, ['Inventaire des appels']],
  ['meteo', 'Météo : alerte de vent fort', 'unknown', 60, null, 'read', 'alertes.go', null, []],
]
const TOOLS = [['read', 'Read', 'panier.ts'], ['write', 'Edit', 'panier.test.ts'], ['run', 'Bash', 'Lancer les tests ciblés'], ['web', 'WebSearch', 'Notes de version'], ['read', 'Grep', 'calculerTotal']]
const CODEX = new Set([2, 6])
const ANTIGRAVITY = new Set([7, 8])
const LINKS = { claude: 'claude://claude.ai/epitaxy/demo', codex: 'codex://threads/demo', antigravity: null }
const BACKGROUND = { id: 'b1', kind: 'command', label: 'Surveiller la CI de la PR 42' }
const mark = (color, shape) => `<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 64 64"><rect width="64" height="64" rx="14" fill="${color}"/>${shape}</svg>`
const MARKS = {
  boutique: mark('#c2410c', '<path d="M16 26h32l-4 24H20z M24 26a8 8 0 0 1 16 0" fill="none" stroke="#fff" stroke-width="5"/>'),
  'tableau-de-bord': mark('#1d4ed8', '<path d="M18 46V32M32 46V18M46 46V26" stroke="#fff" stroke-width="7"/>'),
  meteo: mark('#0f766e', '<path d="M32 12l14 40-14-9-14 9z" fill="#fff"/>'),
}
const start = Date.now()

function demoLogo(project) {
  if (!MARKS[project]) return null
  const file = join(tmpdir(), `vigie-demo-${project}.svg`)
  if (!existsSync(file)) writeFileSync(file, MARKS[project])
  return file
}

export function demo(now = Date.now()) {
  const tick = Math.floor((now - start) / 4000)
  return {
    at: now,
    sessions: ROWS.map(([project, title, state, age, question, kind, label, plan, agents], n) => {
      const [k, tool, l] = TOOLS[(tick + n) % TOOLS.length]
      const agent = CODEX.has(n) ? 'codex' : ANTIGRAVITY.has(n) ? 'antigravity' : 'claude'
      const live = state === 'working' && tick > 0
      const action = live ? { kind: k, tool, label: l, at: start + tick * 4000 } : { kind, tool: 'Bash', label, at: start - 9000 }
      return {
        id: `demo-${n}`, agent, title, project, branch: agent === 'antigravity' ? null : `claude/demo-${n}`, state, since: start - age * 1000, question, action,
        background: state === 'background' ? [{ ...BACKGROUND, since: start - age * 1000 }] : [], logo: demoLogo(project),
        text: { value: 'La cause est trouvée, je corrige puis je relance les tests.', at: start - 20_000 },
        lastAt: state === 'working' ? now - 2000 : start - age * 1000,
        plan: plan && { done: plan[0], total: plan[1], current: plan[0] < plan[1] ? 'Corriger la cause' : null },
        agents: agents.map((name, i) => ({ id: `demo-${n}-${i}`, name, model: 'opus', running: i !== 3, startedAt: start - 200_000, endedAt: i === 3 ? start - 50_000 : null, action: { kind: 'run', tool: 'Bash', label: 'Vérifier un cas limite', at: now - 3000 } })),
        contextTokens: 40_000 + n * 31_000, model: 'claude-opus-5-6',
        activity: Array.from({ length: 30 }, (_, i) => (state === 'working' ? (i * 7 + n * 3) % 9 : i < 12 ? (i + n) % 5 : 0)),
        link: LINKS[agent],
      }
    }),
  }
}

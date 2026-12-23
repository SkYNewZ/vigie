import { createServer } from 'node:http'
import { readFile } from 'node:fs/promises'
import { extname, join, normalize } from 'node:path'
import { fileURLToPath } from 'node:url'
import { Collector } from './snapshot.mjs'
import { demo } from './demo.mjs'

const ROOT = fileURLToPath(new URL('..', import.meta.url))
const PORT = Number(process.env.PORT ?? 4777)
const TYPES = { '.html': 'text/html', '.js': 'text/javascript', '.mjs': 'text/javascript', '.css': 'text/css', '.svg': 'image/svg+xml', '.woff2': 'font/woff2', '.png': 'image/png' }
const collector = new Collector()
const snapshot = process.argv.includes('--demo') ? demo : () => collector.collect()
const HOSTS = new Set([`127.0.0.1:${PORT}`, `localhost:${PORT}`])

createServer(async (req, res) => {
  // Session titles are private: refusing foreign hosts blocks DNS rebinding from a web page.
  if (!HOSTS.has(req.headers.host)) return res.writeHead(403).end()
  const path = new URL(req.url, 'http://x').pathname
  if (path === '/api/snapshot') return res.writeHead(200, { 'content-type': 'application/json' }).end(JSON.stringify(snapshot()))
  if (path === '/events') {
    res.writeHead(200, { 'content-type': 'text/event-stream', 'cache-control': 'no-store' })
    const send = () => res.write(`data: ${JSON.stringify(snapshot())}\n\n`)
    send()
    const timer = setInterval(send, 1000)
    return req.on('close', () => clearInterval(timer))
  }
  if (path === '/') return res.writeHead(302, { location: '/wall/' }).end()
  if (path === '/wall' || path === '/scene') return res.writeHead(302, { location: `${path}/` }).end()
  const file = normalize(path.endsWith('/') ? `${path}index.html` : path)
  if (!/^\/(wall|scene)\//.test(file)) return res.writeHead(404).end()
  try {
    const body = await readFile(join(ROOT, file))
    res.writeHead(200, { 'content-type': `${TYPES[extname(file)] ?? 'application/octet-stream'}; charset=utf-8`, 'cache-control': 'no-store' }).end(body)
  } catch { res.writeHead(404).end() }
}).listen(PORT, '127.0.0.1', () => console.log(`http://127.0.0.1:${PORT}`))

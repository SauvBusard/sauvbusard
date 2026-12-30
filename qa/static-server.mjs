import { createServer } from 'node:http'
import { createReadStream, existsSync, readFileSync, statSync } from 'node:fs'
import { extname, join, normalize, resolve } from 'node:path'

const [dirArg, portArg, ...options] = process.argv.slice(2)
if (!dirArg || !portArg) {
  console.error('usage: node static-server.mjs <dir> <port> [--headers-from Caddyfile]')
  process.exit(2)
}
const option = (name) => {
  const i = options.indexOf(name)
  return i === -1 ? null : options[i + 1]
}
const caddyfile = option('--headers-from')

function caddyHeaders(file) {
  const text = readFileSync(file, 'utf8')
  const block = /^\s*header \{\n([\s\S]*?)\n\s*\}/m.exec(text)
  if (!block) throw new Error(`no header block in ${file}`)
  const out = {}
  for (const line of block[1].split('\n')) {
    const m = /^\s*([A-Za-z-]+) "(.*)"\s*$/.exec(line)
    if (!m) continue
    out[m[1].toLowerCase()] = m[2].replace(/\{\$([A-Z_]+):([^}]*)\}/g, (_, name, fallback) => process.env[name] ?? fallback)
  }
  return out
}
const extraHeaders = caddyfile ? caddyHeaders(caddyfile) : {}
const AI_FILES = new Set(['/llms.txt', '/llms-full.txt', '/ai/schema.json'])
const root = resolve(dirArg)
const port = Number(portArg)
const types = {
  '.html': 'text/html; charset=utf-8',
  '.js': 'text/javascript; charset=utf-8',
  '.mjs': 'text/javascript; charset=utf-8',
  '.css': 'text/css; charset=utf-8',
  '.json': 'application/json',
  '.txt': 'text/plain; charset=utf-8',
  '.geojson': 'application/geo+json',
  '.csv': 'text/csv; charset=utf-8',
  '.wasm': 'application/wasm',
  '.png': 'image/png',
  '.jpg': 'image/jpeg',
  '.svg': 'image/svg+xml',
  '.ico': 'image/x-icon',
  '.woff2': 'font/woff2',
  '.ttf': 'font/ttf',
  '.map': 'application/json'
}

function resolveFile(urlPath) {
  const clean = normalize(decodeURIComponent(urlPath.split('?')[0])).replace(/^(\.\.[/\\])+/, '')
  let file = join(root, clean)
  if (!file.startsWith(root)) return null
  if (existsSync(file) && statSync(file).isDirectory()) file = join(file, 'index.html')
  if (existsSync(file) && statSync(file).isFile()) return file
  if (extname(clean) === '') return join(root, 'index.html')
  return null
}

createServer((req, res) => {
  const url = req.url ?? '/'
  const file = resolveFile(url)
  if (!file || !existsSync(file)) {
    res.writeHead(404, { 'content-type': 'text/plain' })
    res.end('not found')
    return
  }
  const headers = { ...extraHeaders, 'content-type': types[extname(file)] ?? 'application/octet-stream', 'cache-control': 'no-store' }
  if (AI_FILES.has((req.url ?? '').split('?')[0])) headers['access-control-allow-origin'] = '*'
  res.writeHead(200, headers)
  createReadStream(file).pipe(res)
}).listen(port, '127.0.0.1', () => console.log(`serving ${root} on http://127.0.0.1:${port}`))

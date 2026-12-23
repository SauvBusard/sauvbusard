import { createServer } from 'node:http'
import { createHash } from 'node:crypto'

export function summarize(method, url, headers, raw) {
  let body = null
  try {
    body = raw.length ? JSON.parse(raw) : null
  } catch {
    body = { unparsed: raw.slice(0, 200) }
  }
  if (body && typeof body.content === 'string') {
    const bytes = Buffer.from(body.content, 'base64')
    body = {
      ...body,
      content: undefined,
      content_bytes: bytes.length,
      content_sha256: createHash('sha256').update(bytes).digest('hex'),
      content_magic: bytes.subarray(0, 12).toString('hex'),
      content_has_exif: bytes.includes(Buffer.from('Exif\0\0', 'latin1')),
    }
  }
  return { method, path: url, authorization: headers.authorization ?? null, user_agent: headers['user-agent'] ?? null, body }
}

export function startFakeGithub(port = 0) {
  const requests = []
  let issues = 0
  let failures = 0
  const branches = new Set()
  const server = createServer((req, res) => {
    const chunks = []
    req.on('data', (c) => chunks.push(c))
    req.on('end', () => {
      const raw = Buffer.concat(chunks).toString('utf8')
      const url = req.url ?? '/'
      const send = (status, value) => {
        res.writeHead(status, { 'content-type': 'application/json' })
        res.end(JSON.stringify(value))
      }
      if (url === '/__requests') {
        if (req.method === 'DELETE') {
          requests.length = 0
          return send(204, {})
        }
        return send(200, requests)
      }
      if (url.startsWith('/__fail/') && req.method === 'POST') {
        failures = Number(url.slice('/__fail/'.length)) || 0
        return send(204, {})
      }
      requests.push(summarize(req.method, url, req.headers, raw))
      if (failures > 0) {
        failures -= 1
        return send(502, { message: 'fake failure' })
      }
      const repo = url.match(/^\/repos\/([^/]+)\/([^/]+)(\/.*)$/)
      if (!repo) return send(404, { message: 'Not Found' })
      const [, owner, name, rest] = repo
      const key = `${owner}/${name}`
      if (rest === '/git/ref/heads/feedback-media' && req.method === 'GET') {
        return branches.has(key) ? send(200, { object: { sha: 'fake-commit' } }) : send(404, { message: 'Not Found' })
      }
      if (rest === '/git/trees' && req.method === 'POST') return send(201, { sha: 'fake-tree' })
      if (rest === '/git/commits' && req.method === 'POST') return send(201, { sha: 'fake-commit' })
      if (rest === '/git/refs' && req.method === 'POST') {
        branches.add(key)
        return send(201, { ref: 'refs/heads/feedback-media' })
      }
      if (rest.startsWith('/contents/') && req.method === 'PUT') {
        const path = rest.slice('/contents/'.length)
        return send(201, { content: { path, html_url: `https://github.com/${key}/blob/feedback-media/${path}` } })
      }
      if (rest === '/issues' && req.method === 'POST') {
        issues += 1
        return send(201, { number: issues, html_url: `https://github.com/${key}/issues/${issues}` })
      }
      if (/^\/issues\/\d+$/.test(rest) && req.method === 'PATCH') return send(200, {})
      return send(404, { message: 'Not Found' })
    })
  })
  return new Promise((resolve) => {
    server.listen(port, '127.0.0.1', () => resolve({ server, port: server.address().port, requests }))
  })
}

if (import.meta.url === `file://${process.argv[1]}`) {
  const { port } = await startFakeGithub(Number(process.argv[2] ?? 0))
  console.log(port)
}

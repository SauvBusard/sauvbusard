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
      const contents = url.match(/^\/repos\/([^/]+)\/([^/]+)\/contents\/(.+)$/)
      if (contents && req.method === 'PUT') {
        const [, owner, repo, path] = contents
        const html = `https://github.com/${owner}/${repo}/blob/main/${path}`
        return send(201, { content: { path, html_url: html, download_url: `https://raw.githubusercontent.com/${owner}/${repo}/main/${path}` } })
      }
      const issue = url.match(/^\/repos\/([^/]+)\/([^/]+)\/issues$/)
      if (issue && req.method === 'POST') {
        issues += 1
        return send(201, { number: issues, html_url: `https://github.com/${issue[1]}/${issue[2]}/issues/${issues}` })
      }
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

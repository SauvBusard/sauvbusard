import { createServer } from 'node:http'

const port = Number(process.argv[2])
const COMMUNES = [
  { nom: 'Nancy', code: '54395', cp: ['54000', '54100'], dep: ['54', 'Meurthe-et-Moselle'], box: [6.1, 48.65, 6.25, 48.75] },
  { nom: 'Laxou', code: '54329', cp: ['54520'], dep: ['54', 'Meurthe-et-Moselle'], box: [6.25, 48.65, 6.4, 48.75] },
  { nom: 'Pont-à-Mousson', code: '54431', cp: ['54700'], dep: ['54', 'Meurthe-et-Moselle'], box: [5.95, 48.85, 6.15, 49.05] },
  { nom: 'Bar-le-Duc', code: '55029', cp: ['55000'], dep: ['55', 'Meuse'], box: [5.1, 48.74, 5.35, 48.8] },
  { nom: 'Épinal', code: '88160', cp: ['88000'], dep: ['88', 'Vosges'], box: [6.35, 48.1, 6.55, 48.25] },
]
const plain = (t) => t.normalize('NFD').replace(/\p{Diacritic}/gu, '').toLowerCase()
const square = ([w, s, e, n]) => ({ type: 'Polygon', coordinates: [[[w, s], [e, s], [e, n], [w, n], [w, s]]] })
const send = (res, status, body) => {
  res.writeHead(status, { 'content-type': 'application/json' })
  res.end(JSON.stringify(body))
}

createServer((req, res) => {
  const url = new URL(req.url, 'http://x')
  const one = /^\/communes\/([0-9AB]{5})$/.exec(url.pathname)
  if (one) {
    const c = COMMUNES.find((x) => x.code === one[1])
    if (!c) return send(res, 404, {})
    return send(res, 200, { type: 'Feature', properties: { nom: c.nom, code: c.code }, geometry: square(c.box) })
  }
  if (url.pathname === '/communes') {
    const nom = url.searchParams.get('nom')
    const cp = url.searchParams.get('codePostal')
    const hits = COMMUNES.filter((c) => (cp ? c.cp.includes(cp) : nom ? plain(c.nom).includes(plain(nom)) : false))
    return send(res, 200, hits.map((c) => ({ nom: c.nom, code: c.code, codesPostaux: c.cp, departement: { code: c.dep[0], nom: c.dep[1] } })))
  }
  send(res, 404, {})
}).listen(port, '127.0.0.1')

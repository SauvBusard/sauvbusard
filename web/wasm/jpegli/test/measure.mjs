import { execFileSync } from 'node:child_process'
import { readFileSync, readdirSync, existsSync } from 'node:fs'
import { join } from 'node:path'

const out = process.argv[2] ?? join(import.meta.dirname, 'measure-out')
const ssim = process.env.SSIMULACRA2
if (!ssim) throw new Error('SSIMULACRA2 must point to the ssimulacra2 binary (jpegli tools)')

function interpolate(points, score) {
  const sorted = [...points].sort((a, b) => a.score - b.score)
  for (let i = 1; i < sorted.length; i++) {
    const a = sorted[i - 1]
    const b = sorted[i]
    if (score >= a.score && score <= b.score) return a.size + ((b.size - a.size) * (score - a.score)) / (b.score - a.score || 1)
  }
  return null
}

const summary = []
for (const name of readdirSync(out).filter((d) => existsSync(join(out, d, 'result.json'))).sort()) {
  const dir = join(out, name)
  const result = JSON.parse(readFileSync(join(dir, 'result.json'), 'utf8'))
  for (const row of result.rows) {
    row.score = Number(execFileSync(ssim, [join(dir, 'ref.png'), join(dir, row.file)]).toString().trim())
  }
  const canvas = result.rows.filter((r) => r.encoder === 'canvas')
  const jpegli = result.rows.filter((r) => r.encoder === 'jpegli')
  const line = { name, size: `${result.width}x${result.height}`, rows: {} }
  for (const j of jpegli) {
    const c = interpolate(canvas, j.score)
    line.rows[j.quality] = { bytes: j.size, score: Number(j.score.toFixed(2)), canvasBytesAtSameScore: c && Math.round(c), gain: c ? Number((1 - j.size / c).toFixed(3)) : null, ms: j.ms }
  }
  line.canvas = Object.fromEntries(canvas.map((c) => [c.quality, { bytes: c.size, score: Number(c.score.toFixed(2)), ms: c.ms }]))
  summary.push(line)
}
console.log(JSON.stringify(summary, null, 1))

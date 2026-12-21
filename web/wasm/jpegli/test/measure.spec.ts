import { test } from '@playwright/test'
import { mkdirSync, readFileSync, readdirSync, writeFileSync } from 'node:fs'
import { join } from 'node:path'

const photos = process.env.MEASURE_PHOTOS
const out = process.env.MEASURE_OUT ?? join(__dirname, 'measure-out')
const qualities = [55, 60, 65, 70, 75, 80, 85, 90, 95]
const synthetic: [string, number, number][] = [
  ['synthetic-photo', 4000, 3000],
  ['synthetic-text', 2048, 1536],
  ['synthetic-flat', 2048, 1536],
  ['synthetic-gradient', 2048, 1536],
  ['synthetic-noise', 1024, 768]
]

test.skip(!photos, 'MEASURE_PHOTOS not set')
test.setTimeout(900_000)

async function open(page: any) {
  await page.goto('/wasm/jpegli/test/harness.html')
  await page.waitForFunction(() => (window as any).harness?.ready === true)
}

function save(name: string, r: any) {
  const dir = join(out, name)
  mkdirSync(dir, { recursive: true })
  writeFileSync(join(dir, 'ref.png'), Buffer.from(r.png, 'base64'))
  const rows = r.out.map((o: any) => {
    const file = `${o.encoder}-q${o.quality}.jpg`
    writeFileSync(join(dir, file), Buffer.from(o.b64, 'base64'))
    return { encoder: o.encoder, quality: o.quality, size: o.size, ms: Math.round(o.ms), file }
  })
  writeFileSync(join(dir, 'result.json'), JSON.stringify({ name, source: r.source, width: r.width, height: r.height, rows }, null, 2))
}

test('size versus canvas.toBlob at matched SSIMULACRA2 @measure', async ({ page }) => {
  await open(page)
  await page.route('**/measure-photo/*', (route: any) =>
    route.fulfill({ body: readFileSync(join(photos!, decodeURIComponent(route.request().url().split('/').pop()!))), contentType: 'image/jpeg' })
  )
  for (const file of readdirSync(photos!).filter((f) => f.endsWith('.jpg')).sort()) {
    const r = await page.evaluate(([u, q]: any) => (window as any).harness.measure(u, q, q), [`/measure-photo/${file}`, qualities])
    save(file.replace(/\.jpg$/, ''), r)
  }
  for (const [name, w, h] of synthetic) {
    const url = await page.evaluate(([k, ww, hh]: any) => (window as any).harness.syntheticUrl(k, ww, hh), [name.replace('synthetic-', ''), w, h])
    const r = await page.evaluate(([u, q]: any) => (window as any).harness.measure(u, q, q), [url, qualities])
    save(name, r)
  }
})

test('encode time for 12 MP @measure', async ({ page }) => {
  await open(page)
  await page.route('**/measure-photo/*', (route: any) =>
    route.fulfill({ body: readFileSync(join(photos!, decodeURIComponent(route.request().url().split('/').pop()!))), contentType: 'image/jpeg' })
  )
  const raw = await page.evaluate(() => (window as any).harness.timeRaw12mp(5))
  const synth = await page.evaluate(() => (window as any).harness.timePipelineSynthetic(5))
  const real = await page.evaluate(() => (window as any).harness.timePipelineUrl('/measure-photo/p1.jpg', 5))
  const report = {
    raw12mp: raw,
    pipelineSynthetic12mp: { times: synth.times.map(Math.round), full: synth.last.full.size, thumb: synth.last.thumb.size },
    pipelineReal16mp: { times: real.times.map(Math.round), full: real.last.full.size, thumb: real.last.thumb.size, encoder: real.last.encoder }
  }
  mkdirSync(out, { recursive: true })
  writeFileSync(join(out, `timing-${test.info().project.name || 'chromium'}.json`), JSON.stringify(report, null, 2))
  console.log(JSON.stringify(report))
})

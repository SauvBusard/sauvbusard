import { test, expect, type Page } from '@playwright/test'

const SOF0 = 0xc0
const SOF1 = 0xc1
const SOF2 = 0xc2
const APP1 = 0xe1
const FULL_CAP = 1_572_864
const THUMB_CAP = 102_400

async function open(page: Page, fallback: boolean) {
  await page.goto(`/wasm/jpegli/test/harness.html${fallback ? '?fallback=1' : ''}`)
  await page.waitForFunction(() => (window as any).harness?.ready === true)
}

function run(page: Page, method: string, ...args: unknown[]): Promise<any> {
  return page.evaluate(([m, a]) => (window as any).harness[m as string](...(a as unknown[])), [method, args] as const)
}

function expectConformant(img: any, width: number, height: number, cap: number) {
  expect(img.soi).toBe(true)
  expect(img.eoi).toBe(true)
  expect(img.hasJfif).toBe(true)
  expect(img.hasExif).toBe(false)
  expect(img.markers).not.toContain(APP1)
  expect([SOF0, SOF1, SOF2]).toContain(img.sof)
  expect(img.width).toBe(width)
  expect(img.height).toBe(height)
  expect(img.decoded.width).toBe(width)
  expect(img.decoded.height).toBe(height)
  expect(img.size).toBeLessThanOrEqual(cap)
}

for (const fallback of [false, true]) {
  const encoder = fallback ? 'canvas' : 'jpegli'

  test.describe(`${encoder} @web`, () => {
    test.beforeEach(async ({ page }) => open(page, fallback))

    test('12 MP photo: 2048 px progressive image and 400 px thumbnail within caps', async ({ page }) => {
      const r = await run(page, 'synthetic', 'photo', 4000, 3000)
      expect(r.encoder).toBe(encoder)
      expectConformant(r.full, 2048, 1536, FULL_CAP)
      expectConformant(r.thumb, 400, 300, THUMB_CAP)
      if (!fallback) {
        expect(r.full.sof).toBe(SOF2)
        expect(r.full.scans).toBeGreaterThan(1)
        expect(r.full.quality).toBe(85)
        expect(r.thumb.quality).toBe(80)
      }
    })

    test('EXIF orientation 6 is baked into the pixels and not copied', async ({ page }) => {
      const r = await run(page, 'oriented')
      expectConformant(r.full, 200, 300, FULL_CAP)
      expectConformant(r.thumb, 200, 300, THUMB_CAP)
      const [rr, gg, bb] = r.full.decoded.topRight
      expect(rr).toBeGreaterThan(200)
      expect(gg).toBeLessThan(60)
      expect(bb).toBeLessThan(60)
      const [lr, lg] = r.full.decoded.topLeft
      expect(Math.abs(lr - lg)).toBeLessThan(30)
    })

    test('baseline when progressive is off', async ({ page }) => {
      const r = await run(page, 'synthetic', 'photo', 1200, 900, { progressive: false })
      expectConformant(r.full, 1200, 900, FULL_CAP)
      expect([SOF0, SOF1]).toContain(r.full.sof)
      expect(r.full.scans).toBe(1)
    })

    test('portrait PNG with no resize keeps its exact size', async ({ page }) => {
      const r = await run(page, 'synthetic', 'flat', 640, 2048, {}, true)
      expectConformant(r.full, 640, 2048, FULL_CAP)
      expectConformant(r.thumb, 125, 400, THUMB_CAP)
    })

    test('noise steps quality down until the byte cap holds, or fails with media_too_large', async ({ page }) => {
      if (fallback) {
        await expect(run(page, 'synthetic', 'noise', 2048, 2048)).rejects.toThrow(/media_too_large/)
        return
      }
      const r = await run(page, 'synthetic', 'noise', 2048, 2048)
      expectConformant(r.full, 2048, 2048, FULL_CAP)
      expect(r.full.quality).toBeLessThan(85)
      expect(r.full.quality).toBeGreaterThanOrEqual(60)
      console.log(`noise 2048x2048: jpegli q${r.full.quality}, ${r.full.size} bytes`)
    })

    test('raw RGB pixels are transferred, not copied', async ({ page }) => {
      for (const progressive of [true, false]) {
        const r = await run(page, 'rgb', progressive)
        expect(r.encoder).toBe(encoder)
        expect(r.detached).toBe(true)
        expect(r.decoded.width).toBe(33)
        expect(r.decoded.height).toBe(17)
        if (!fallback) expect(r.sof).toBe(progressive ? SOF2 : SOF0)
      }
    })

    test('cancelling a running encode leaves the encoder usable', async ({ page }) => {
      const r = await run(page, 'cancelThenEncode')
      expect(r.cancelled).toBe('AbortError')
      expect(r.after).toEqual({ encoder, width: 640 })
    })
  })
}

test('falls back to canvas when the wasm cannot be fetched @web', async ({ page }) => {
  await page.route('**/jpegli/jpegli.mjs', (route) => route.fulfill({ status: 404, body: '' }))
  await open(page, false)
  const r = await run(page, 'synthetic', 'photo', 800, 600)
  expect(r.encoder).toBe('canvas')
  expectConformant(r.full, 800, 600, FULL_CAP)
})

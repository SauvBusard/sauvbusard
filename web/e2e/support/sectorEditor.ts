import type { Page } from '@playwright/test'
import { expect } from '@playwright/test'

type QaMap = { settled(): boolean; project(lng: number, lat: number): { x: number; y: number }; jump(lng: number, lat: number, zoom: number): void }
declare global {
  interface Window {
    __sbQa?: { editorMap?: QaMap }
  }
}

const T = (page: Page, id: string) => page.getByTestId(`admin.sectors.editor.${id}`)

export async function openEditor(page: Page, create = true, id?: string) {
  await page.getByTestId(create ? 'admin.sectors.create' : `admin.sectors.edit.${id}`).click()
  await expect(T(page, 'screen')).toBeVisible()
  await expect(T(page, 'map')).toHaveAttribute('data-ready', 'true', { timeout: 30_000 })
}

export async function view(page: Page, lng: number, lat: number, zoom: number) {
  await page.evaluate(([x, y, z]) => window.__sbQa!.editorMap!.jump(x!, y!, z!), [lng, lat, zoom])
  await expect.poll(() => page.evaluate(() => window.__sbQa!.editorMap!.settled())).toBe(true)
}

export async function at(page: Page, lng: number, lat: number) {
  return page.evaluate(([x, y]) => window.__sbQa!.editorMap!.project(x!, y!), [lng, lat])
}

export async function clickMap(page: Page, lng: number, lat: number) {
  const p = await at(page, lng, lat)
  await page.mouse.click(p.x, p.y)
}

export async function drawShape(page: Page, points: [number, number][]) {
  const box = (await T(page, 'map').boundingBox())!
  for (const [lng, lat] of points) {
    const p = await at(page, lng, lat)
    expect(p.x, `point ${lng},${lat} dans la carte`).toBeGreaterThan(box.x + 20)
    expect(p.x).toBeLessThan(box.x + box.width - 20)
    expect(p.y).toBeGreaterThan(box.y + 20)
    expect(p.y).toBeLessThan(box.y + box.height - 20)
  }
  await T(page, 'draw').click()
  for (const [lng, lat] of points) await clickMap(page, lng, lat)
  await T(page, 'close').click()
}

export async function mode(page: Page, which: 'draw' | 'dep' | 'com') {
  await T(page, `mode.${which}`).click()
}

export const editor = T

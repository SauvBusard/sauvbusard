import { readFileSync, statSync } from 'node:fs'
import type { Download, Page } from '@playwright/test'
import { expect } from '@playwright/test'

export const tid = (page: Page, id: string) => page.getByTestId(id)

export async function download(page: Page, click: () => Promise<void>): Promise<{ name: string; path: string; size: number }> {
  const waiting = page.waitForEvent('download')
  await click()
  const d: Download = await waiting
  const path = await d.path()
  return { name: d.suggestedFilename(), path, size: statSync(path).size }
}

export const readText = (path: string): string => readFileSync(path, 'utf8')

export const isPng = (path: string): boolean => {
  const head = readFileSync(path).subarray(0, 8)
  return head.equals(Buffer.from([0x89, 0x50, 0x4e, 0x47, 0x0d, 0x0a, 0x1a, 0x0a]))
}

export async function expectTile(page: Page, key: string, value: number): Promise<void> {
  await expect(tid(page, `dash.tile.${key}`).locator('.value')).toHaveText(String(value))
}

import { expect } from '@playwright/test'
import type { Locator, Page } from '@playwright/test'

export const byKey = (page: Page, key: string): Locator => page.locator(`[flt-semantics-identifier="${key}"], [aria-label="${key}"]`).first()

const frames = (page: Page): Promise<void> =>
  page.evaluate(() => new Promise<void>((resolve) => requestAnimationFrame(() => requestAnimationFrame(() => resolve()))))

export async function typeInto(page: Page, key: string, text: string): Promise<void> {
  const field = byKey(page, key)
  const focused = page.locator('input:focus, textarea:focus')
  for (let attempt = 0; attempt < 4; attempt++) {
    await field.click()
    await expect(focused.first()).toBeVisible()
    await frames(page)
    await page.keyboard.press('Control+A')
    await page.keyboard.type(text, { delay: 20 })
    await frames(page)
    const typed = await expect
      .poll(() => focused.first().inputValue().catch(() => null), { timeout: 1500 })
      .toBe(text)
      .then(() => true)
      .catch(() => false)
    if (typed) return
  }
  throw new Error(`saisie impossible dans ${key}`)
}

import type { Locator, Page } from '@playwright/test'

export const byKey = (page: Page, key: string): Locator => page.locator(`[flt-semantics-identifier="${key}"], [aria-label="${key}"]`).first()

export async function typeInto(page: Page, key: string, text: string): Promise<void> {
  const field = byKey(page, key)
  await field.click()
  await page.keyboard.press('Control+A')
  await page.keyboard.type(text)
}

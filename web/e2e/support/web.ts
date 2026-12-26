import { readFileSync, statSync } from 'node:fs'
import type { Download, Locator, Page } from '@playwright/test'
import { expect } from '@playwright/test'

export const tid = (page: Page, id: string) => page.getByTestId(id)

export async function download(page: Page, click: () => Promise<void>): Promise<{ name: string; path: string; size: number }> {
  const [d]: [Download, void] = await Promise.all([page.waitForEvent('download'), click()])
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

export async function paste(target: Locator, text: string): Promise<void> {
  await target.focus()
  await target.evaluate((el, value) => {
    const data = new DataTransfer()
    data.setData('text/plain', value)
    el.dispatchEvent(new ClipboardEvent('paste', { clipboardData: data, bubbles: true, cancelable: true }))
  }, text)
}

export async function expectOneTimeCodeInput(page: Page, id: string): Promise<void> {
  const code = tid(page, id)
  await expect(code).toHaveAttribute('autocomplete', 'one-time-code')
  await expect(code).toHaveAttribute('inputmode', 'numeric')
  await expect(code).toHaveAttribute('pattern', '[0-9]*')
  await expect(code).toHaveAttribute('maxlength', '6')
  await expect(code).toHaveAttribute('name', 'totp')
  await expect(code.locator('xpath=ancestor::form[1]').locator('input[autocomplete="one-time-code"], input[inputmode="numeric"]')).toHaveCount(1)
}

export async function expectAccountHint(page: Page, id: string, pseudonym: string): Promise<void> {
  const hint = tid(page, id)
  await expect(hint).toHaveAttribute('autocomplete', 'username')
  await expect(hint).toHaveAttribute('name', 'username')
  await expect(hint).toHaveValue(pseudonym)
  expect(await hint.evaluate((el) => getComputedStyle(el).display)).not.toBe('none')
}

export const OTPAUTH = /^otpauth:\/\/totp\/SauvBusard:([A-Za-z0-9_.-]+)\?secret=([A-Z2-7]+)&issuer=SauvBusard&algorithm=SHA1&digits=6&period=30$/

export async function fillIdentity(page: Page, pseudonym: string): Promise<void> {
  await tid(page, 'auth.register.first_name').fill('Prénom')
  await tid(page, 'auth.register.last_name').fill('Fictif')
  await tid(page, 'auth.register.email').fill(`${pseudonym.toLowerCase()}@example.test`)
}

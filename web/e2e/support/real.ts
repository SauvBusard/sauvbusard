import { createHmac } from 'node:crypto'
import { readFileSync } from 'node:fs'
import { join } from 'node:path'
import type { Page } from '@playwright/test'
import { expect } from '@playwright/test'
import { password } from './seed'

export const TOTP_SECRET = 'QABUSARDQAFAKE2FAQABUSARDQAFAKE2'
export const runDir = process.env.QA_RUN_DIR ?? join(process.cwd(), 'artifacts', 'local')

const ALPHABET = 'ABCDEFGHIJKLMNOPQRSTUVWXYZ234567'

export function totp(secret = TOTP_SECRET, at = Date.now()): string {
  let bits = ''
  for (const ch of secret) bits += ALPHABET.indexOf(ch).toString(2).padStart(5, '0')
  const key = Buffer.from(bits.match(/.{8}/g)!.map((b) => parseInt(b, 2)))
  const counter = Buffer.alloc(8)
  counter.writeBigUInt64BE(BigInt(Math.floor(at / 30000)))
  const h = createHmac('sha1', key).update(counter).digest()
  const o = h[h.length - 1] & 0xf
  const n = ((h[o] & 0x7f) << 24) | (h[o + 1] << 16) | (h[o + 2] << 8) | h[o + 3]
  return String(n % 1_000_000).padStart(6, '0')
}

export const serverLog = (): string => readFileSync(join(runDir, 'server.log'), 'utf8')

export async function login(page: Page, pseudonym: string, opts: { pass?: string; remember?: boolean; code?: string } = {}): Promise<void> {
  await page.goto('/connexion')
  await page.getByTestId('auth.login.login').fill(pseudonym)
  await page.getByTestId('auth.login.password').fill(opts.pass ?? password)
  if (opts.remember) await page.getByTestId('auth.login.remember').check()
  await page.getByTestId('auth.login.password').press('Enter')
  if (opts.code) {
    await page.getByTestId('auth.mfa.code').fill(opts.code)
    await page.getByTestId('auth.mfa.submit').click()
  }
}

export async function logout(page: Page): Promise<void> {
  await page.getByTestId('topbar.account').click()
  await page.getByTestId('account.logout').click()
  await expect(page.getByTestId('auth.login.screen')).toBeVisible()
}

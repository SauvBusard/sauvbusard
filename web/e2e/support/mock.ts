import type { Page } from '@playwright/test'
import { test as base, expect } from './step'
import { installMock as rawInstallMock, fixtures, PASSWORD, TOTP } from './mock/mock.js'

export type Mock = Awaited<ReturnType<typeof rawInstallMock>>
export type MockOptions = { as?: string; loggedIn?: boolean; mfa?: boolean; empty?: boolean; state?: unknown; role?: string; quiet?: boolean; onboarding?: boolean }

export const installMock = (page: Page, options: MockOptions = {}): Promise<Mock> => rawInstallMock(page, options as Record<string, never>)

export const test = base.extend<{ mockOptions: MockOptions; mock: Mock }>({
  mockOptions: [{ loggedIn: false }, { option: true }],
  mock: async ({ page, mockOptions }, use) => {
    const { onboarding, ...options } = mockOptions
    await page.addInitScript((auto) => {
      try {
        if (!localStorage.getItem('sb.theme')) localStorage.setItem('sb.theme', 'light')
        if (auto && !localStorage.getItem('sb.tour.auto')) localStorage.setItem('sb.tour.auto', 'on')
      } catch {}
    }, onboarding === true)
    await use(await installMock(page, { quiet: true, ...options }))
  }
})

export { expect, fixtures, PASSWORD, TOTP }

export const T = (page: Page, id: string) => page.getByTestId(id)

export async function signIn(page: Page, pseudonym: string, opts: { code?: string; remember?: boolean; next?: string } = {}): Promise<void> {
  await page.goto(opts.next ? `/connexion?suite=${encodeURIComponent(opts.next)}` : '/connexion')
  await T(page, 'auth.login.login').fill(pseudonym)
  await T(page, 'auth.login.password').fill(PASSWORD)
  if (opts.remember) await page.getByLabel('Rester connecté').check()
  await T(page, 'auth.login.submit').click()
  if (opts.code) {
    await T(page, 'auth.mfa.code').fill(opts.code)
    await T(page, 'auth.mfa.submit').click()
  }
  await expect(T(page, 'topbar.account')).toBeVisible()
  if (opts.next) {
    await page.goto(opts.next)
    await expect(T(page, 'topbar.account')).toBeVisible()
  }
}

export async function mapReady(page: Page): Promise<void> {
  await expect(T(page, 'ws.map')).toHaveAttribute('data-ready', 'true', { timeout: 30_000 })
}

import { test, expect } from './support/step'
import { byKey, typeInto } from './support/flutter'
import { password } from './support/seed'

async function login(page: import('@playwright/test').Page, email: string, pwd: string) {
  await typeInto(page, 'auth.login.email', email)
  await typeInto(page, 'auth.login.password', pwd)
  await byKey(page, 'auth.login.submit').click()
}

async function logout(page: import('@playwright/test').Page) {
  await byKey(page, 'shell.nav.settings').click()
  await byKey(page, 'settings.logout').click()
  await expect(byKey(page, 'auth.login.screen')).toBeVisible()
}

test('P02 Connexion, erreurs, re-consentement @web-app', async ({ page, step }) => {
  await page.goto('/')
  await expect(byKey(page, 'auth.login.screen')).toBeVisible({ timeout: 30_000 })

  await step('P02.01', 'Mauvais mot de passe', async () => {
    await login(page, 'alice@example.test', 'mauvais-mdp-123')
    await expect(byKey(page, 'auth.error')).toContainText('Email ou mot de passe incorrect')
  })
  await step('P02.02', 'Bon mot de passe', async () => {
    await typeInto(page, 'auth.login.password', password)
    await byKey(page, 'auth.login.submit').click()
    await expect(byKey(page, 'shell.nav.map')).toBeVisible({ timeout: 20_000 })
  })
  await step('P02.03', 'Compte à re-consentir', async () => {
    await logout(page)
    await login(page, 'ancien@example.test', password)
    await expect(byKey(page, 'consent.screen')).toBeVisible({ timeout: 20_000 })
  })
  await step('P02.04', 'Accepter la nouvelle politique', async () => {
    await byKey(page, 'consent.accept').click()
    await expect(byKey(page, 'shell.nav.map')).toBeVisible({ timeout: 20_000 })
    await logout(page)
    await login(page, 'ancien@example.test', password)
    await expect(byKey(page, 'shell.nav.map')).toBeVisible({ timeout: 20_000 })
    await expect(byKey(page, 'consent.screen')).toHaveCount(0)
  })
})

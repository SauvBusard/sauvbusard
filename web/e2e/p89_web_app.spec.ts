import { readFileSync } from 'node:fs'
import { join } from 'node:path'
import type { Page } from '@playwright/test'
import { test, expect } from './support/step'
import { byKey, typeInto } from './support/flutter'
import { apiLogin, apiUrl, password } from './support/seed'
import { download } from './support/web'

const harrier = join(__dirname, '..', '..', 'qa', 'seed', 'images', 'harrier_1.jpg')
const tile = Buffer.from(
  'iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAYAAAAfFcSJAAAADUlEQVR42mNk+M9QDwADhgGAWjR9awAAAABJRU5ErkJggg==',
  'base64'
)

type Stored = { id: string; notes: string | null; photos: { id: string }[] }

async function myObservations(): Promise<Stored[]> {
  const token = await apiLogin('obs_alice')
  const res = await fetch(`${apiUrl}/api/v1/observations?mine=true&limit=100`, { headers: { authorization: `Bearer ${token}` } })
  expect(res.status).toBe(200)
  const items = ((await res.json()) as { items: Stored[] }).items
  return items
}

async function reveal(page: Page, key: string): Promise<void> {
  const target = byKey(page, key)
  const height = page.viewportSize()?.height ?? 0
  await expect
    .poll(
      async () => {
        const box = await target.boundingBox()
        if (box && box.y >= 0 && box.y + box.height <= height - 110) return true
        await page.mouse.move(200, 400)
        await page.mouse.wheel(0, 300)
        return false
      },
      { timeout: 10_000 }
    )
    .toBe(true)
}

async function save(page: Page, notes: string): Promise<void> {
  await byKey(page, 'capture.fab').click()
  await expect(byKey(page, 'capture.screen')).toBeVisible()
  await expect(byKey(page, 'capture.location.summary')).toContainText('GPS')
  await byKey(page, 'capture.species.option.pygargus').click()
  await typeInto(page, 'capture.notes', notes)
}

test('P89 App terrain sur le web (téléphones anciens) @web-app', async ({ page, context, step }) => {
  const problems: string[] = []
  let offline = false
  page.on('console', (m) => {
    if (m.type() !== 'error' && m.type() !== 'warning') return
    if (offline && /ERR_INTERNET_DISCONNECTED/.test(m.text())) return
    if (/GL Driver Message/.test(m.text())) return
    if (/status of 401/.test(m.text())) return
    problems.push(`console ${m.type()}: ${m.text()}`)
  })
  page.on('pageerror', (e) => problems.push(`pageerror: ${e.message}`))
  await page.addInitScript(() => {
    document.addEventListener('securitypolicyviolation', (e) => {
      console.error(`CSP ${e.violatedDirective} ${e.blockedURI}`)
    })
  })
  await context.route(/tiles\.openfreemap\.org|data\.geopf\.fr/, (route) => route.fulfill({ status: 200, contentType: 'image/png', body: tile }))

  const run = Date.now().toString(36)
  const online = `QA web-app en ligne ${run}`
  const later = `QA web-app hors ligne ${run}`

  await step('P89.01', 'Ouvrir la racine : écran de connexion et service worker actif', async () => {
    await page.goto('/')
    await expect(byKey(page, 'auth.login.screen')).toBeVisible({ timeout: 60_000 })
    await expect
      .poll(() => page.evaluate(async () => (await navigator.serviceWorker.getRegistration())?.active?.state ?? null), { timeout: 60_000 })
      .toBe('activated')
    expect(new URL(page.url()).pathname).toBe('/')
  })

  await step('P89.02', 'Se connecter avec obs_alice : carte et première synchro', async () => {
    await typeInto(page, 'auth.login.email', 'obs_alice')
    await typeInto(page, 'auth.login.password', password)
    await page.keyboard.press('Enter')
    await expect(byKey(page, 'tutorial.welcome')).toBeVisible({ timeout: 30_000 })
    await byKey(page, 'tutorial.welcome.later').click()
    await expect(byKey(page, 'shell.nav.map')).toBeVisible({ timeout: 30_000 })
    await expect(byKey(page, 'map.view')).toBeVisible()
    await expect(page.getByRole('button', { name: /Filtres\. Observations : \d{3}/ })).toBeVisible({ timeout: 30_000 })
    await expect(byKey(page, 'shell.sync_now')).toHaveText('À jour', { timeout: 30_000 })
  })

  await step('P89.03', 'Nouvelle observation : position GPS du navigateur, espèce, une photo', async () => {
    await save(page, online)
    await expect(byKey(page, 'capture.location.summary')).toContainText(/±\s*8/)
    await expect(page.locator('[flt-semantics-identifier="capture.video.add"]')).toHaveCount(0)
    await reveal(page, 'capture.photo.add')
    await byKey(page, 'capture.photo.add').click()
    const [chooser] = await Promise.all([page.waitForEvent('filechooser'), byKey(page, 'capture.photo.source.gallery').click()])
    await chooser.setFiles(harrier)
    await expect(byKey(page, 'photo_editor.screen')).toBeVisible()
    await byKey(page, 'photo_editor.done_bar').click()
    await expect(byKey(page, 'capture.photo.thumb.0')).toBeVisible({ timeout: 30_000 })
    await expect(page.getByText('1 / 6 photos', { exact: true })).toBeVisible()
  })

  await step('P89.04', 'Enregistrer : envoyée, présente sur le serveur avec sa photo', async () => {
    await byKey(page, 'capture.save').click()
    await expect(byKey(page, 'capture.saved')).toBeVisible()
    await expect(byKey(page, 'shell.sync_now')).toHaveText('À jour', { timeout: 30_000 })
    await expect
      .poll(async () => (await myObservations()).find((o) => o.notes === online)?.photos.length ?? -1, { timeout: 30_000 })
      .toBe(1)
  })

  await step('P89.05', 'Hors ligne puis rechargement : l\'application démarre depuis le service worker, session gardée', async () => {
    offline = true
    await context.setOffline(true)
    await page.reload()
    await expect(byKey(page, 'shell.nav.map')).toBeVisible({ timeout: 60_000 })
    await expect(byKey(page, 'auth.login.screen')).toHaveCount(0)
    await expect(byKey(page, 'shell.sync_now')).toContainText('Hors ligne', { timeout: 30_000 })
  })

  await step('P89.06', 'Hors ligne : créer une observation, une saisie non envoyée', async () => {
    await save(page, later)
    await byKey(page, 'capture.save').click()
    await expect(byKey(page, 'capture.saved')).toBeVisible()
    await byKey(page, 'shell.nav.mine').click()
    await expect(byKey(page, 'mine.unsent_banner')).toBeVisible()
    await expect(page.getByRole('group', { name: /^1 saisie sur le téléphone, pas encore envoyée/ })).toBeVisible()
    expect((await myObservations()).some((o) => o.notes === later)).toBe(false)
  })

  await step('P89.07', 'Réseau rétabli : synchronisation, l\'observation arrive sur le serveur', async () => {
    await context.setOffline(false)
    offline = false
    await expect(page.locator('[flt-semantics-identifier="mine.unsent_banner"]')).toHaveCount(0, { timeout: 45_000 })
    await expect(byKey(page, 'shell.sync_now')).toHaveText('À jour', { timeout: 30_000 })
    await expect.poll(async () => (await myObservations()).some((o) => o.notes === later), { timeout: 30_000 }).toBe(true)
  })

  await step('P89.08', 'Export de mes données : téléchargement par le navigateur', async () => {
    await byKey(page, 'shell.nav.settings').click()
    const file = await download(page, () => byKey(page, 'settings.export_data').click())
    expect(file.name).toBe('sauvbusard-export.json')
    const json = JSON.parse(readFileSync(file.path, 'utf8')) as { user: { pseudonym: string }; observations: { notes: string | null }[] }
    expect(json.user.pseudonym).toBe('obs_alice')
    expect(json.observations.map((o) => o.notes)).toContain(later)
  })

  await step('P89.09', 'Aucune erreur de console ni violation de CSP pendant tout le parcours', async () => {
    expect(problems).toEqual([])
  })
})

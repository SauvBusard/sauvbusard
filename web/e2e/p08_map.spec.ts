import { test, expect } from './support/step'
import { byKey, typeInto } from './support/flutter'
import { password } from './support/seed'
import type { Page } from '@playwright/test'

type Counts = { observations: number; nests: number }

const counts = async (page: Page): Promise<Counts> => {
  const node = byKey(page, 'map.count')
  const text = ((await node.textContent()) ?? '') + ' ' + ((await node.getAttribute('aria-label')) ?? '')
  const m = /Observations : (\d+) · Nids : (\d+)/.exec(text)
  if (!m) throw new Error(`compteur illisible : ${text}`)
  return { observations: Number(m[1]), nests: Number(m[2]) }
}

const countsWhere = async (page: Page, accept: (c: Counts) => boolean): Promise<Counts> => {
  await expect.poll(async () => accept(await counts(page).catch(() => ({ observations: -1, nests: -1 }))), { timeout: 15_000 }).toBe(true)
  return counts(page)
}

const scrollTo = async (page: Page, key: string) => {
  const target = byKey(page, key)
  await byKey(page, 'map.legend.panel').hover()
  await expect
    .poll(async () => {
      if ((await target.count()) > 0) return true
      await page.mouse.wheel(0, 300)
      return false
    }, { timeout: 15_000 })
    .toBe(true)
}

test('P08 Carte communautaire, légende, filtres @web-app', async ({ page, step }) => {
  let initial: Counts = { observations: 0, nests: 0 }

  await step('P08.01', 'Onglet Carte : compteur et regroupement', async () => {
    await page.goto('/')
    await expect(byKey(page, 'auth.login.screen')).toBeVisible({ timeout: 30_000 })
    await typeInto(page, 'auth.login.email', 'alice@example.test')
    await typeInto(page, 'auth.login.password', password)
    await byKey(page, 'auth.login.submit').click()
    await expect(byKey(page, 'shell.nav.map')).toBeVisible({ timeout: 20_000 })
    initial = await countsWhere(page, (c) => c.observations >= 100)
    expect(initial.nests).toBeGreaterThan(0)
  })
  await step('P08.02', 'Ouvrir la légende', async () => {
    await byKey(page, 'map.legend.toggle').click()
    await expect(byKey(page, 'map.legend.panel')).toBeVisible()
    for (const code of ['pygargus', 'cyaneus', 'aeruginosus', 'macrourus', 'maillardi', 'unknown']) {
      await expect(byKey(page, `map.layer.species.${code}`)).toBeVisible()
    }
  })
  await step('P08.03', 'Décocher Busard cendré', async () => {
    await byKey(page, 'map.layer.species.pygargus').click()
    await countsWhere(page, (c) => c.observations < initial.observations)
  })
  await step('P08.04', 'Décocher les nids', async () => {
    await scrollTo(page, 'map.layer.nests')
    await byKey(page, 'map.layer.nests').click()
    await countsWhere(page, (c) => c.nests === 0)
  })
  await step('P08.05', 'Activer Secteurs puis fermer la légende', async () => {
    await scrollTo(page, 'map.layer.sectors')
    await byKey(page, 'map.layer.sectors').click()
    await byKey(page, 'map.legend.toggle').click()
    await expect(byKey(page, 'map.legend.panel')).toBeHidden()
  })
  await step('P08.06', 'Filtres de période', async () => {
    const before = await counts(page)
    await byKey(page, 'map.filter.period.30d').click()
    await countsWhere(page, (c) => c.observations !== before.observations)
    await byKey(page, 'map.filter.period.season').click()
    await expect(byKey(page, 'map.count')).toBeVisible()
  })
  await step('P08.07', 'Fonds Orthophoto puis Plan', async () => {
    await byKey(page, 'map.basemap.ortho').click()
    await expect(byKey(page, 'map.view')).toBeVisible()
    await byKey(page, 'map.basemap.plan').click()
    await expect(byKey(page, 'map.view')).toBeVisible()
  })
})

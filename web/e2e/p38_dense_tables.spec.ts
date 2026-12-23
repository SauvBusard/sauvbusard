import { test, expect, T, fixtures, signIn } from './support/mock'
import { download, readText } from './support/web'

test('P38 Tableaux denses et vues enregistrées @web-mock', async ({ page, mock, step }) => {
  const alice = mock.state.users.find((u: { key: string }) => u.key === 'alice')
  const mine = () => mock.state.observations.filter((o: { author_id: string; deleted_at: string | null }) => o.author_id === alice.id && !o.deleted_at)
  for (const o of mine().slice(0, 3)) o.wing_tag_code = 'R12'
  await signIn(page, 'obs_alice', { next: '/observations?mes=1' })

  await step('P38.01', 'Mes observations', async () => {
    await expect(T(page, 'grid')).toBeVisible()
    await expect(T(page, 'grid.rowcount')).toContainText(String(mine().length))
    await expect(T(page, 'grid')).toHaveAttribute('aria-rowcount', String(mine().length + 1))
  })

  await step('P38.02', 'Tri espèce puis date', async () => {
    await T(page, 'grid.header.species').click()
    await T(page, 'grid.header.observed_at').click({ modifiers: ['Shift'] })
    await expect(page).toHaveURL(/tri=species(%2C|,)observed_at/)
    await expect(T(page, 'grid.header.species')).toHaveAttribute('aria-sort', 'ascending')
    await expect(T(page, 'grid.header.observed_at')).toHaveAttribute('aria-sort', /ascending|descending/)
  })

  await step('P38.03', 'Colonnes : retirer Score, ajouter Bague avant Marque', async () => {
    await T(page, 'grid.columns').click()
    await T(page, 'grid.columns.option.score').uncheck()
    await T(page, 'grid.columns.option.ring_number').check()
    const showAll = T(page, 'grid.columns.show_all')
    if (await showAll.isVisible()) await showAll.click()
    const up = page.getByRole('button', { name: 'Monter la colonne Bague' })
    for (let i = 0; i < 12; i++) {
      const order = await page.locator('[role="columnheader"]').allInnerTexts()
      if (order.findIndex((t) => /Bague/.test(t)) < order.findIndex((t) => /Marque/.test(t))) break
      await up.click()
    }
    await page.keyboard.press('Escape')
    await expect(page).toHaveURL(/cols=/)
    const order = await page.locator('[role="columnheader"]').allInnerTexts()
    const iBague = order.findIndex((t) => /Bague/.test(t))
    const iMarque = order.findIndex((t) => /Marque/.test(t))
    expect(iBague).toBeGreaterThan(-1)
    expect(iBague).toBeLessThan(iMarque)
    expect(order.some((t) => /Score/.test(t))).toBe(false)
  })

  await step('P38.04', 'Densité compacte', async () => {
    await T(page, 'grid.density').click()
    await T(page, 'grid.density.compact').click()
    await expect.poll(() => page.locator('[data-testid^="grid.row."]').first().evaluate((el) => Math.round(el.getBoundingClientRect().height))).toBe(28)
  })

  await step('P38.05', 'Filtre texte R12', async () => {
    const before = await T(page, 'grid.rowcount').innerText()
    await page.keyboard.press('/')
    await expect(T(page, 'filters.text')).toBeFocused()
    await page.keyboard.type('R12')
    await expect(T(page, 'grid.rowcount')).not.toHaveText(before)
    await expect(page).toHaveURL(/q=R12/)
  })

  let viewName = 'Marques lues R12'
  await step('P38.06', 'Enregistrer la vue', async () => {
    await T(page, 'views.menu').click()
    await T(page, 'views.save').click()
    await T(page, 'views.name').fill(viewName)
    await T(page, 'views.pinned').check()
    await T(page, 'views.confirm').click()
    const created = () => mock.callsTo('POST', '/me/views').at(-1)
    await expect.poll(() => created()?.status).toBe(201)
    const view = mock.state.views.find((v: { name: string }) => v.name === viewName)
    expect(view).toBeTruthy()
    await expect(T(page, `sidebar.view.${view.id}`)).toBeVisible()
  })

  await step('P38.07', 'Effacer les filtres puis rouvrir la vue', async () => {
    const filtered = await T(page, 'grid.rowcount').innerText()
    await T(page, 'filters.clear').click()
    await expect(T(page, 'grid.rowcount')).not.toHaveText(filtered)
    const view = mock.state.views.find((v: { name: string }) => v.name === viewName)
    await T(page, `sidebar.view.${view.id}`).click()
    await expect(T(page, 'grid.rowcount')).toHaveText(filtered)
    await expect(page).toHaveURL(/q=R12/)
    await expect(page).toHaveURL(/tri=species/)
    await expect(page).toHaveURL(/cols=/)
  })

  await step('P38.08', 'Exporter CSV', async () => {
    const shown = (await T(page, 'grid.rowcount').innerText()).match(/\d+/)![0]
    const file = await download(page, () => T(page, 'grid.export_csv').click())
    expect(file.name).toMatch(/^sauvbusard_[a-z0-9-]+_[a-z0-9-]+_\d{4}-\d{2}-\d{2}\.csv$/)
    const lines = readText(file.path).replace(/^\uFEFF/, '').split(/\r?\n/).filter((l) => l.length > 0)
    expect(lines[0]).toMatch(/^"?id"?[,;]/)
    expect(lines[0]).toContain('Bague')
    expect(lines[0]).not.toContain('Score')
    expect(lines.length - 1).toBe(Number(shown))
  })

  await step('P38.09', 'Clavier : j j k Entrée . , Échap', async () => {
    await T(page, 'filters.clear').click()
    await page.locator('[data-testid^="grid.row."]').first().focus()
    const active = async () => page.locator('[data-testid^="grid.row."][data-active]').first().getAttribute('data-row-id')
    await page.keyboard.press('j')
    const first = await active()
    await page.keyboard.press('j')
    const second = await active()
    expect(second).not.toBe(first)
    await page.keyboard.press('k')
    expect(await active()).toBe(first)
    await page.keyboard.press('Enter')
    await expect(T(page, 'panel.obs')).toBeVisible()
    await expect(page).toHaveURL(new RegExp(`fiche=o%3A${first}`))
    await page.keyboard.press('.')
    await expect(page).not.toHaveURL(new RegExp(`fiche=o%3A${first}`))
    await page.keyboard.press(',')
    await expect(page).toHaveURL(new RegExp(`fiche=o%3A${first}`))
    await page.keyboard.press('Escape')
    await expect(T(page, 'panel.obs')).toBeHidden()
    await expect(T(page, `grid.row.${first}`)).toBeFocused()
  })

  await step('P38.10', 'Virtualisation de 2 500 observations', async () => {
    const template = mine()[0]
    const base = mock.state.observations.length
    for (let i = 0; i < 2500; i++) {
      mock.state.observations.push({ ...template, id: `019b0002-0000-7000-8000-${(0xa00000 + base + i).toString(16).padStart(12, '0')}`, observed_at: new Date(Date.UTC(2026, 5, 1) + i * 60_000).toISOString() })
    }
    await page.goto('/observations?mes=1')
    const total = mine().length
    await expect(T(page, 'grid.rowcount')).toContainText(new RegExp(String(total).replace(/(\d)(?=(\d{3})+$)/g, '$1\\s')))
    await expect(T(page, 'grid')).toHaveAttribute('aria-rowcount', String(total + 1))
    await page.locator('[data-testid^="grid.row."]').first().hover()
    await page.mouse.wheel(0, 10_000_000)
    await expect.poll(() => page.locator('[data-testid^="grid.row."]').evaluateAll((rows) => Math.max(...rows.map((r) => Number(r.getAttribute('aria-rowindex'))))), { timeout: 20_000 }).toBe(total + 1)
    expect(await page.locator('[data-testid^="grid.row."]').count()).toBeLessThanOrEqual(80)
  })

  await step('P38.11', 'Comportement : jamais un chiffre seul, ni dans le tableau ni dans le panneau', async () => {
    await page.goto('/observations?mes=1')
    await T(page, 'ws.split.mode.table').click()
    const cells = page.locator('[data-testid^="grid.cell."][data-testid$=".breeding_index"]')
    await expect(cells.first()).toBeVisible()
    const texts = await cells.allInnerTexts()
    expect(texts.length).toBeGreaterThan(3)
    for (const text of texts) expect(text.trim(), text).toMatch(/^\D{4,} · \d$/)
    await expect(T(page, 'grid.header.breeding_index')).toContainText('Comportement')
    await page.locator('[data-testid^="grid.row."]').first().focus()
    await page.keyboard.press('Enter')
    await expect(T(page, 'panel.obs')).toBeVisible()
    await expect(T(page, 'panel.obs')).toContainText(/\D{4,} · \d/)
    await page.keyboard.press('Escape')
  })
})

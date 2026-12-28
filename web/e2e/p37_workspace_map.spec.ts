import { download, isPng } from './support/web'
import { test, expect, T, fixtures, installMock, signIn, mapReady } from './support/mock'

const ids = fixtures.ids

async function project(page: import('@playwright/test').Page, id: string) {
  const found = await page.evaluate((i) => (window as unknown as { __sbQa: { map: { project: (id: string) => { x: number; y: number; visible: boolean } | null } } }).__sbQa.map.project(i), id)
  return found ?? { x: 0, y: 0, visible: false }
}

async function settled(page: import('@playwright/test').Page) {
  await expect.poll(() => page.evaluate(() => (window as unknown as { __sbQa: { map: { settled: () => boolean } } }).__sbQa.map.settled()), { message: 'carte stable (plus de mouvement, tuiles chargées)' }).toBe(true)
}

test('P37 Espace carte : carte et tableau synchronisés @web-mock', async ({ page, mock, step, context }) => {
  let target = ''
  const missingImages: string[] = []
  page.on('console', (msg) => {
    if (msg.text().includes('could not be loaded')) missingImages.push(msg.text())
  })
  await signIn(page, 'coord_chloe', { next: '/carte' })

  await step('P37.01', 'Ouvrir /carte', async () => {
    await mapReady(page)
    await expect(T(page, 'ws.table')).toBeVisible()
    await expect(T(page, 'ws.tab.observations')).toBeVisible()
    await expect(T(page, 'ws.tab.nests')).toBeVisible()
    await expect(T(page, 'ws.count')).toContainText(/\d+ observations\s.\s\d+ nids/)
    await expect(T(page, 'ws.create')).toHaveText('Nouvelle observation')
    await expect(T(page, 'ws.create')).toHaveAttribute('href', /\/observations\/nouvelle$/)
    await expect(T(page, 'ws.map')).toHaveAttribute('data-feature-count', /^[1-9]\d*$/)
  })

  await step('P37.15', 'Icônes de la carte fournies avant le rendu', async () => {
    await settled(page)
    expect(missingImages).toEqual([])
  })

  await step('P37.02', 'Séparateur glissé, URL et rechargement', async () => {
    const split = T(page, 'ws.split')
    const box = (await split.boundingBox())!
    const mapBefore = (await T(page, 'ws.map').boundingBox())!.width
    await page.mouse.move(box.x + box.width / 2, box.y + box.height / 2)
    await page.mouse.down()
    await page.mouse.move(box.x - 200, box.y + box.height / 2, { steps: 8 })
    await page.mouse.up()
    await expect.poll(async () => (await T(page, 'ws.map').boundingBox())!.width).toBeLessThan(mapBefore - 100)
    await expect(page).toHaveURL(/partage=/)
    const share = new URL(page.url()).searchParams.get('partage')
    const width = (await T(page, 'ws.map').boundingBox())!.width
    await page.reload()
    await mapReady(page)
    expect(new URL(page.url()).searchParams.get('partage')).toBe(share)
    await expect.poll(async () => Math.abs((await T(page, 'ws.map').boundingBox())!.width - width)).toBeLessThan(4)
  })

  await step('P37.03', 'Survol de la ligne NEST_BRUNO', async () => {
    await T(page, 'ws.tab.nests').click()
    const row = T(page, `grid.row.${ids.nestBruno}`)
    await expect(row).toBeVisible()
    await expect(row.locator('svg.mark').first()).toBeVisible()
    await row.hover()
    await expect(T(page, 'ws.map')).toHaveAttribute('data-hover-id', ids.nestBruno)
  })

  await step('P37.04', 'Clic sur un pictogramme', async () => {
    const sector = fixtures.ids.sectors.nord
    const candidate = mock.state.nests.find((n: { sector_id: string; id: string; deleted_at: string | null; farmer_contact: string | null }) => n.sector_id === sector && !n.deleted_at && n.id !== ids.nestBruno && n.farmer_contact)
    target = candidate.id
    await T(page, `grid.row.${target}`).click()
    await expect(T(page, 'panel.nest')).toBeVisible()
    await expect(T(page, `grid.row.${target}`)).toHaveAttribute('data-active', '')
    await expect(T(page, `grid.check.${target}`)).not.toBeChecked()
    await expect(T(page, 'ws.actions')).toHaveCount(0)
    await page.keyboard.press('f')
    await page.keyboard.press('Escape')
    await page.keyboard.press('Escape')
    await expect(T(page, `grid.row.${target}`)).toHaveAttribute('aria-selected', 'false')
    await expect.poll(async () => (await project(page, target)).visible).toBe(true)
    await settled(page)
    const pos = await project(page, target)
    await page.mouse.move(pos.x, pos.y)
    await expect(T(page, 'ws.map')).toHaveAttribute('data-hover-id', target)
    await settled(page)
    expect(await project(page, target), 'le pictogramme a bougé avant le clic').toMatchObject({ x: pos.x, y: pos.y })
    await page.mouse.click(pos.x, pos.y)
    await expect(T(page, `grid.row.${target}`)).toHaveAttribute('data-active', '')
    await expect(T(page, `grid.row.${target}`)).toHaveAttribute('aria-selected', 'false')
    await expect(T(page, 'ws.actions')).toHaveCount(0)
    await expect(T(page, `grid.row.${target}`)).toBeInViewport()
    await expect(T(page, 'panel.nest')).toBeVisible()
    await expect(T(page, 'panel.directions')).toBeVisible()
    await expect(T(page, 'panel.farmer_contact')).toBeVisible()
    await expect(page).toHaveURL(/fiche=n%3A/)
  })

  await step('P37.05', 'Ctrl+clic : deux éléments sélectionnés', async () => {
    await T(page, `grid.row.${ids.nestBruno}`).click({ modifiers: ['Control'] })
    await T(page, `grid.row.${target}`).click({ modifiers: ['Control'] })
    await expect(T(page, 'ws.selection.count')).toContainText('2 sélectionnés')
    await expect(T(page, 'ws.actions')).toBeVisible()
  })

  await step('P37.06', 'Maj+glisser un rectangle autour du secteur', async () => {
    await T(page, 'ws.actions.clear').click()
    await page.keyboard.press('Escape')
    await expect(T(page, 'panel.nest')).toBeHidden()
    await T(page, 'ws.fit').click()
    const inSector = mock.state.nests.filter((n: { sector_id: string; deleted_at: string | null }) => n.sector_id === fixtures.ids.sectors.nord && !n.deleted_at)
    const all = mock.state.nests.filter((n: { deleted_at: string | null }) => !n.deleted_at)
    await expect.poll(async () => (await project(page, inSector[0].id)).visible).toBe(true)
    await settled(page)
    const pts = new Map<string, { x: number; y: number; visible: boolean }>()
    for (const n of all) pts.set(n.id, await project(page, n.id))
    const sectorPts = inSector.map((n: { id: string }) => pts.get(n.id)!).filter((p: { visible: boolean }) => p.visible)
    const x0 = Math.min(...sectorPts.map((p: { x: number }) => p.x)) - 8
    const x1 = Math.max(...sectorPts.map((p: { x: number }) => p.x)) + 8
    const y0 = Math.min(...sectorPts.map((p: { y: number }) => p.y)) - 8
    const y1 = Math.max(...sectorPts.map((p: { y: number }) => p.y)) + 8
    const inside = all.filter((n: { id: string }) => {
      const p = pts.get(n.id)!
      return p.visible && p.x >= x0 && p.x <= x1 && p.y >= y0 && p.y <= y1
    })
    const box = (await T(page, 'ws.map').boundingBox())!
    expect(x0).toBeGreaterThan(box.x)
    await page.keyboard.down('Shift')
    await page.mouse.move(x0, y0)
    await page.mouse.down()
    await page.mouse.move(x1, y1, { steps: 10 })
    await page.mouse.up()
    await page.keyboard.up('Shift')
    await expect(T(page, 'ws.selection.count')).toContainText(`${inside.length} sélectionné`)
    for (const n of inside.slice(0, 5)) await expect(T(page, `grid.check.${n.id}`)).toBeChecked()
    await T(page, 'ws.actions.clear').click()
  })

  await step('P37.07', 'Filtres espèce et statut', async () => {
    if (await T(page, 'panel.close').isVisible()) await T(page, 'panel.close').click()
    await T(page, 'filters.add').click()
    await T(page, 'filters.option.add.species').click()
    await T(page, 'filters.option.pygargus').click()
    await page.keyboard.press('Escape')
    await T(page, 'filters.add').click()
    await T(page, 'filters.option.add.status').click()
    await T(page, 'filters.option.protected').click()
    await page.keyboard.press('Escape')
    await expect(T(page, 'filters.chip.species')).toBeVisible()
    await expect(T(page, 'filters.chip.status')).toBeVisible()
    await expect(page).toHaveURL(/esp=pygargus/)
    await expect(page).toHaveURL(/statut=protected/)
    await expect(T(page, 'ws.count')).not.toContainText('145 observations')
  })

  await step('P37.08', 'Copier le lien de la vue puis l’ouvrir dans un nouvel onglet', async () => {
    await context.grantPermissions(['clipboard-read', 'clipboard-write'])
    const countBefore = await T(page, 'ws.count').innerText()
    await page.keyboard.press('Control+k')
    await T(page, 'palette.input').pressSequentially('lien')
    await T(page, 'palette.action.copy_link').click()
    const link = await page.evaluate(() => navigator.clipboard.readText())
    expect(link).toContain('esp=pygargus')
    const other = await context.newPage()
    await installMock(other, { state: mock.state, as: 'coord_chloe' })
    await other.goto(link)
    await expect(T(other, 'ws.count')).toHaveText(countBefore)
    await expect(T(other, 'filters.chip.species')).toBeVisible()
    await expect(T(other, 'filters.chip.status')).toBeVisible()
    expect(new URL(other.url()).searchParams.get('liste')).toBe('nids')
    await other.close()
  })

  await step('P37.09', 'Orthophoto, secteurs et carte de chaleur', async () => {
    await T(page, 'ws.layers').click()
    await T(page, 'ws.basemap.ortho').click()
    await expect(T(page, 'ws.map')).toHaveAttribute('data-basemap', 'ortho')
    await T(page, 'ws.layer.secteurs').check()
    await T(page, 'ws.layer.densite').check()
    await expect(page).toHaveURL(/fond=ortho/)
    await expect(T(page, 'ws.layer.secteurs')).toBeChecked()
    await expect(T(page, 'ws.layer.densite')).toBeChecked()
    await page.keyboard.press('Escape')
  })

  await step('P37.10', 'Touche f : cadrer la sélection', async () => {
    await T(page, `grid.row.${target}`).click()
    const before = new URL(page.url()).searchParams.get('vue')
    await T(page, 'ws.zoom_out').click()
    await expect.poll(() => new URL(page.url()).searchParams.get('vue')).not.toBe(before)
    const zoomed = new URL(page.url()).searchParams.get('vue')
    await page.keyboard.press('f')
    await expect.poll(() => new URL(page.url()).searchParams.get('vue')).not.toBe(zoomed)
  })

  await step('P37.11', 'Touches m, t, t', async () => {
    await page.keyboard.press('m')
    await expect(T(page, 'ws.split.mode.map')).toHaveAttribute('aria-pressed', 'true')
    await page.keyboard.press('t')
    await expect(T(page, 'ws.split.mode.table')).toHaveAttribute('aria-pressed', 'true')
    await page.keyboard.press('t')
    await expect(T(page, 'ws.split.mode.both')).toHaveAttribute('aria-pressed', 'true')
  })

  await step('P37.12', 'Exporter PNG de la carte', async () => {
    const file = await download(page, () => T(page, 'ws.export_png').click())
    expect(file.name).toMatch(/^sauvbusard_[a-z0-9-]+_[a-z0-9-]+_\d{4}-\d{2}-\d{2}\.png$/)
    expect(file.size).toBeGreaterThan(0)
    expect(isPng(file.path)).toBe(true)
  })

  await step('P37.19', 'Regroupement des marqueurs et zoom au clic', async () => {
    await page.keyboard.press('m')
    await page.goto('/carte')
    await mapReady(page)
    await settled(page)
    type Cluster = { x: number; y: number; count: number }
    const clusters = () => page.evaluate(() => (window as unknown as { __sbQa: { map: { clusters: () => Cluster[] } } }).__sbQa.map.clusters())
    await expect.poll(async () => (await clusters()).length).toBeGreaterThan(0)
    const all = await clusters()
    for (const [i, a] of all.entries()) {
      for (const b of all.slice(i + 1)) expect(Math.hypot(a.x - b.x, a.y - b.y), `bulles ${a.count} et ${b.count} qui se chevauchent`).toBeGreaterThanOrEqual(32)
    }
    const first = all.sort((a, b) => b.count - a.count)[0]!
    expect(first.count).toBeGreaterThan(1)
    const before = Number(new URL(page.url()).searchParams.get('vue')?.split(',')[2] ?? 0)
    await page.mouse.click(first.x, first.y)
    await expect.poll(() => Number(new URL(page.url()).searchParams.get('vue')?.split(',')[2] ?? 0)).toBeGreaterThan(before)
    await expect(T(page, 'ws.layer.bounds')).toBeVisible()
  })

  await step('P37.18', 'Actualiser la carte recharge observations et nids', async () => {
    const nests = mock.callsTo('GET', '/nests').length
    const observations = mock.callsTo('GET', '/observations').length
    await T(page, 'ws.refresh').click()
    await expect.poll(() => mock.callsTo('GET', '/nests').length).toBeGreaterThan(nests)
    await expect.poll(() => mock.callsTo('GET', '/observations').length).toBeGreaterThan(observations)
    await expect(T(page, 'ws.map')).toHaveAttribute('data-feature-count', /^[1-9]\d*$/)
  })

  await step('P37.16', 'Légende : croix, Échap et clic extérieur la ferment', async () => {
    const toggle = T(page, 'ws.legend.toggle')
    await toggle.click()
    await expect(T(page, 'ws.legend')).toBeVisible()
    const close = (await T(page, 'ws.legend.close').boundingBox())!
    const content = (await T(page, 'ws.legend').boundingBox())!
    expect(close.y + close.height).toBeLessThanOrEqual(content.y)
    await T(page, 'ws.legend.close').click()
    await expect(T(page, 'ws.legend')).toHaveCount(0)
    await expect(toggle).toBeFocused()
    await toggle.click()
    await expect(T(page, 'ws.legend')).toBeVisible()
    await page.keyboard.press('Escape')
    await expect(T(page, 'ws.legend')).toHaveCount(0)
    await toggle.click()
    await expect(T(page, 'ws.legend')).toBeVisible()
    await T(page, 'ws.count').click()
    await expect(T(page, 'ws.legend')).toHaveCount(0)
  })

  await step('P37.17', 'Légende : un pictogramme par espèce et par statut de nid', async () => {
    await T(page, 'ws.legend.toggle').click()
    const legend = T(page, 'ws.legend')
    await expect(legend).toBeVisible()
    await expect(legend.locator('svg.mark')).toHaveCount(14)
    for (const name of ['Busard cendré', 'Busard Saint-Martin', 'Busard des roseaux', 'Busard pâle', 'Busard de Maillard', 'Indéterminé', 'Nid supposé', 'Jalonné', 'Protégé en échec', 'Nid en échec']) {
      await expect(legend).toContainText(name)
    }
    await expect(legend).toContainText("le rapace vu, dans la couleur de son espèce, avec la lettre de l'espèce")
    await expect(legend).toContainText("une coupe de nid dans la couleur de l'espèce")
    await expect(legend).toContainText("l'œuf posé dedans donne l'état")
    await page.keyboard.press('Escape')
    await expect(legend).toHaveCount(0)
  })

  await step('P37.14', 'Paramètres d’URL conservés au rechargement et à la navigation', async () => {
    await page.goto('/carte?esp=pygargus&statut=protected&fond=ortho')
    await expect(T(page, 'filters.chip.species')).toBeVisible()
    await expect(T(page, 'ws.count')).toHaveText(/\d+ observations\s.\s\d+ nids/)
    const count = await T(page, 'ws.count').innerText()
    await page.reload()
    await expect(T(page, 'filters.chip.species')).toBeVisible()
    await expect(T(page, 'filters.chip.status')).toBeVisible()
    await expect(T(page, 'ws.count')).toHaveText(count)
    await expect(page).toHaveURL(/esp=pygargus/)
    await expect(page).toHaveURL(/statut=protected/)
    await expect(page).toHaveURL(/fond=ortho/)
    await T(page, 'filters.clear').click()
    await expect(T(page, 'filters.chip.species')).toHaveCount(0)
    await expect(page).not.toHaveURL(/esp=/)
    await page.goBack()
    await expect(T(page, 'filters.chip.species')).toBeVisible()
    await expect(page).toHaveURL(/esp=pygargus/)
    await page.goForward()
    await expect(T(page, 'filters.chip.species')).toHaveCount(0)
  })

  await step('P37.13', 'obs_alice : position exacte du nid d’autrui, pas de contact', async () => {
    const aliceCtx = await context.browser()!.newContext({ viewport: { width: 1440, height: 900 }, locale: 'fr-FR' })
    const alice = await aliceCtx.newPage()
    await installMock(alice, { state: mock.state, as: 'alice' })
    await alice.goto(`/carte?fiche=n%3A${ids.nestBruno}&liste=nids`)
    await expect(T(alice, 'panel.nest')).toBeVisible()
    const nestBruno = mock.state.nests.find((n: { id: string }) => n.id === ids.nestBruno)
    await expect(T(alice, 'panel.nest')).toContainText(nestBruno.lieu_dit)
    await expect(T(alice, 'panel.nest')).toContainText(nestBruno.local_code)
    await expect(T(alice, 'panel.directions')).toBeVisible()
    await expect(T(alice, 'panel.farmer_contact')).toHaveCount(0)
    await expect(T(alice, 'panel.edit')).toHaveCount(0)
    await expect(T(alice, 'ws.map')).not.toHaveAttribute('data-blurred-count', /.*/)
    await aliceCtx.close()
  })
})

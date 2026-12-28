import { readFileSync } from 'node:fs'
import { join } from 'node:path'
import { test, expect } from './support/step'
import { download, isPng, readText, tid } from './support/web'
import { TOTP_SECRET_EMMA, freshTotp, login } from './support/real'

const speciesSql = 'SELECT species, count(*) n FROM observations GROUP BY 1 ORDER BY 2 DESC'
const editorInput = (page: import('@playwright/test').Page) => tid(page, 'sql.editor').locator('.cm-content')

async function replaceEditor(page: import('@playwright/test').Page, text: string) {
  await editorInput(page).click()
  await page.keyboard.press('Control+a')
  await page.keyboard.press('Delete')
  if (text) await page.keyboard.insertText(text)
}

test('P17 Atelier SQL @web', async ({ page, step, context }) => {
  test.setTimeout(300_000)

  await step('P17.01', 'Exemple « Bilan par département »', async () => {
    await login(page, 'gest_emma', { code: await freshTotp(TOTP_SECRET_EMMA), next: '/analyse' })
    await expect(tid(page, 'sidebar.item.sql')).toBeVisible({ timeout: 30_000 })
    await tid(page, 'sidebar.item.sql').click()
    await tid(page, 'sql.examples').click()
    await tid(page, 'sql.example.0').click()
    await expect(editorInput(page)).toContainText('departement_code')
  })

  await step('P17.02', 'Ctrl+Entrée', async () => {
    await editorInput(page).click()
    await page.keyboard.press('Control+Enter')
    await expect(tid(page, 'sql.result.table')).toBeVisible({ timeout: 60_000 })
    expect(parseInt(await tid(page, 'sql.result.rowcount').innerText(), 10)).toBeGreaterThan(0)
  })

  await step('P17.03', 'Complétion des tables', async () => {
    await replaceEditor(page, '')
    await page.keyboard.type('SELECT species, count(*) n FROM obs')
    await expect(tid(page, 'sql.completion')).toContainText('observations')
    await tid(page, 'sql.completion').getByRole('option', { name: /^observations/ }).click()
    await expect(editorInput(page)).toContainText('FROM observations')
  })

  await step('P17.03b', 'Complétion des codes de liste', async () => {
    await replaceEditor(page, '')
    await page.keyboard.type("SELECT * FROM nests WHERE species = 'py")
    await expect(tid(page, 'sql.completion')).toContainText('pygargus')
    await tid(page, 'sql.completion').getByRole('option', { name: /pygargus/ }).click()
    await expect(editorInput(page)).toContainText("'pygargus")
  })

  await step('P17.03c', 'Entrée et Tab acceptent la complétion', async () => {
    await replaceEditor(page, '')
    await page.keyboard.type('SELECT * FROM obs')
    await expect(tid(page, 'sql.completion')).toContainText('observations')
    await page.keyboard.press('Enter')
    await expect(editorInput(page)).toContainText('FROM observations')
    await expect(editorInput(page).locator('.cm-line')).toHaveCount(1)
    await replaceEditor(page, '')
    await page.keyboard.type('SELECT * FROM obs')
    await expect(tid(page, 'sql.completion')).toContainText('observations')
    await page.keyboard.press('Tab')
    await expect(editorInput(page)).toContainText('FROM observations')
    await expect(editorInput(page).locator('.cm-line')).toHaveCount(1)
    await page.keyboard.press('Enter')
    await expect(editorInput(page).locator('.cm-line')).toHaveCount(2)
  })

  await step('P17.04', 'Requête par espèce', async () => {
    await replaceEditor(page, speciesSql)
    await page.keyboard.press('Control+Enter')
    await expect(tid(page, 'sql.result.rowcount')).toHaveText(/^[1-6] ligne/, { timeout: 60_000 })
  })

  await step('P17.05', 'Schéma : déplier nests, cliquer habitat', async () => {
    await expect(tid(page, 'sql.schema.gloss.nests')).toHaveText('Nids (bordereau)')
    await expect(tid(page, 'sql.schema.gloss.chicks')).toHaveText('Poussins bagués')
    await expect(tid(page, 'sql.schema.gloss.nest_visits')).toHaveText('Visites de nid')
    await tid(page, 'sql.schema.table.nests').click()
    await editorInput(page).click()
    await page.keyboard.press('Control+End')
    await tid(page, 'sql.schema.column.nests.habitat').click()
    await expect(editorInput(page)).toContainText('habitat')
    await expect(tid(page, 'sql.schema.column.nests.habitat')).toHaveAttribute('title', /habitat : .*(culture|milieu)/i)
  })

  await step('P17.06', 'Graphe en barres', async () => {
    await replaceEditor(page, speciesSql)
    await page.keyboard.press('Control+Enter')
    await expect(tid(page, 'sql.result.rowcount')).toHaveText(/^[1-6] ligne/, { timeout: 60_000 })
    await tid(page, 'sql.tab.chart').click()
    await tid(page, 'sql.chart.type').selectOption('bar')
    await tid(page, 'sql.chart.x').selectOption('species')
    await tid(page, 'sql.chart.y').selectOption('n')
    const chart = tid(page, 'sql.chart')
    await expect(chart.locator('svg')).toBeVisible()
    expect(await chart.locator('svg rect').count()).toBeGreaterThan(0)
  })

  await step('P17.07', 'Exports CSV, Parquet, PNG', async () => {
    const csv = await download(page, () => tid(page, 'sql.export_csv').click())
    expect(csv.name).toMatch(/^sauvbusard_[a-z0-9-]+_[a-z0-9-]+_\d{4}-\d{2}-\d{2}\.csv$/)
    expect(csv.size).toBeGreaterThan(0)
    expect(readText(csv.path)).toContain('species')
    const parquet = await download(page, () => tid(page, 'sql.export_parquet').click())
    expect(parquet.name).toMatch(/^sauvbusard_[a-z0-9-]+_[a-z0-9-]+_\d{4}-\d{2}-\d{2}\.parquet$/)
    expect(parquet.size).toBeGreaterThan(0)
    const png = await download(page, () => tid(page, 'sql.export_png').click())
    expect(png.name).toMatch(/^sauvbusard_[a-z0-9-]+_[a-z0-9-]+_\d{4}-\d{2}-\d{2}\.png$/)
    expect(png.size).toBeGreaterThan(0)
    expect(isPng(png.path)).toBe(true)
  })

  await step('P17.08', 'Requête invalide « SELEC x »', async () => {
    await replaceEditor(page, 'SELEC x')
    await page.keyboard.press('Control+Enter')
    await expect(tid(page, 'sql.error')).toBeVisible()
    await expect(tid(page, 'sql.error')).not.toBeEmpty()
    await expect(tid(page, 'sql.error')).toHaveAttribute('data-position', /\d/)
    await expect(tid(page, 'sql.run')).toBeEnabled()
  })

  await step('P17.09', 'Lien de partage dans un nouvel onglet', async () => {
    await replaceEditor(page, speciesSql)
    await tid(page, 'sql.share').click()
    await expect(tid(page, 'toast').last()).toBeVisible()
    const link = await tid(page, 'sql.share').getAttribute('data-href')
    expect(link).toMatch(/\/sql#q=/)
    const other = await context.newPage()
    await other.goto(link!)
    await expect(tid(other, 'sql.editor').locator('.cm-content')).toContainText('GROUP BY 1 ORDER BY 2 DESC', { timeout: 30_000 })
    await other.close()
  })

  await step('P17.11', 'Historique', async () => {
    await tid(page, 'sql.tab.history').click()
    await expect(tid(page, 'sql.history.row.0')).toContainText('GROUP BY 1 ORDER BY 2 DESC')
    const last = page.locator('[data-testid^="sql.history.row."]').last()
    const head = (await last.innerText()).split('\n')[0].slice(0, 25)
    await replaceEditor(page, 'SELECT 1')
    await last.click()
    await expect(editorInput(page)).toContainText(head)
  })

  await step('P17.12', 'Enregistrer sous « Bilan 54 » (navigateur)', async () => {
    await tid(page, 'sql.save').click()
    await tid(page, 'views.name').fill('Bilan 54')
    await tid(page, 'views.confirm').click()
    await tid(page, 'sql.saved').click()
    await expect(tid(page, 'sql.saved.row.0')).toContainText('Bilan 54')
    await page.keyboard.press('Escape')
  })

  await step('P17.12b', 'Supprimer une requête enregistrée, puis annuler', async () => {
    await tid(page, 'sql.saved').click()
    await tid(page, 'sql.saved.manage').click()
    await expect(tid(page, 'sql.saved.manage.dialog')).toBeVisible()
    await tid(page, 'sql.saved.delete.0').click()
    await expect(tid(page, 'sql.saved.delete.confirm.dialog')).toContainText('Bilan 54')
    await tid(page, 'sql.saved.delete.confirm.ok').click()
    await expect(tid(page, 'sql.saved.manage.dialog')).toContainText('Aucune requête enregistrée')
    const undo = tid(page, 'sql.saved.manage.dialog').getByTestId('toast.undo')
    await undo.focus()
    await expect(undo).toBeFocused()
    await undo.click()
    await expect(tid(page, 'sql.saved.manage.dialog')).not.toContainText('Aucune requête enregistrée')
    await page.keyboard.press('Escape')
    await tid(page, 'sql.saved').click()
    await expect(tid(page, 'sql.saved.row.0')).toContainText('Bilan 54')
    await page.keyboard.press('Escape')
  })

  await step('P17.13', 'Fichier CSV local', async () => {
    await tid(page, 'sql.load_file.input').setInputFiles(join(process.env.QA_SEED_DIR ?? '', '..', 'fixtures', 'local.csv'))
    await expect(tid(page, 'sql.local_banner')).toContainText('Données privées')
    await expect(tid(page, 'sql.schema.table.fichier_local')).toBeVisible()
    await replaceEditor(page, 'SELECT count(*) AS n FROM fichier_local')
    await page.keyboard.press('Control+Enter')
    await expect(tid(page, 'sql.result.table')).toContainText('3', { timeout: 30_000 })
    const href = await tid(page, 'sql.share').getAttribute('data-href')
    expect(href).not.toMatch(/fichier|Plaine/)
  })

  await step('P17.03d', 'Entrée accepte la complétion sur une page neuve', async () => {
    await page.goto('/sql')
    await editorInput(page).click()
    await page.keyboard.press('Control+a')
    await page.keyboard.type('SELECT species, count(*) n FROM obs')
    await expect(tid(page, 'sql.completion')).toContainText('observations')
    await page.keyboard.press('Enter')
    await expect(editorInput(page)).toContainText('FROM observations', { timeout: 2000 })
  })
})

const availableMb = (): number => {
  try {
    const m = /MemAvailable:\s+(\d+) kB/.exec(readFileSync('/proc/meminfo', 'utf8'))
    return m ? Number(m[1]) / 1024 : Infinity
  } catch {
    return Infinity
  }
}

test('P17 Atelier SQL : grosse requête @web', async ({ page, step }) => {
  test.setTimeout(300_000)
  test.skip(availableMb() < 3000, 'moins de 3 Go de mémoire disponible : une requête de 1 000 000 de lignes fait tomber Chromium')
  await login(page, 'gest_emma', { code: await freshTotp(TOTP_SECRET_EMMA), next: '/sql' })
  await expect(tid(page, 'sql.editor')).toBeVisible({ timeout: 60_000 })
  await step('P17.10', 'Grosse requête : troncature, annulation, défilement', async () => {
    await replaceEditor(page, 'SELECT * FROM range(1000000)')
    await page.evaluate(() => {
      const w = window as unknown as { __cancelSeen: boolean }
      w.__cancelSeen = false
      new MutationObserver(() => {
        if (document.querySelector('[data-testid="sql.cancel"]')) w.__cancelSeen = true
      }).observe(document.body, { childList: true, subtree: true })
    })
    await tid(page, 'sql.run').click()
    await expect(tid(page, 'sql.result.truncated')).toContainText('100', { timeout: 180_000 })
    await expect(tid(page, 'sql.result.truncated')).toContainText('premières lignes affichées')
    expect(await page.evaluate(() => (window as unknown as { __cancelSeen: boolean }).__cancelSeen)).toBe(true)
    const grid = tid(page, 'sql.result.table')
    await grid.hover()
    await page.mouse.wheel(0, 50_000_000)
    await expect(grid).toContainText('99999')
  })
})

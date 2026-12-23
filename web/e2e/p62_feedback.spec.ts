import { copyFileSync, mkdirSync, writeFileSync } from 'node:fs'
import { join } from 'node:path'
import type { Page } from '@playwright/test'
import { test, expect } from './support/step'
import { tid } from './support/web'
import { adminLogin, cardFile } from './support/card'
import { login, logout, runDir } from './support/real'

const github = process.env.QA_FAKE_GITHUB_URL ?? 'http://127.0.0.1:9'
const shots = '/tmp/claude-1000/s/089509418801/scratchpad/feedback'

type Recorded = { method: string; path: string; authorization: string | null; body: any }

const recorded = async (): Promise<Recorded[]> => (await (await fetch(`${github}/__requests`)).json()) as Recorded[]
const issues = async () => (await recorded()).filter((r) => r.method === 'POST' && /\/issues$/.test(r.path))
const contents = async () => (await recorded()).filter((r) => r.method === 'PUT' && r.path.includes('/contents/'))

async function shot(page: Page, name: string): Promise<void> {
  const path = join(runDir, 'web', `p62-${name}.png`)
  await page.screenshot({ path })
  try {
    mkdirSync(shots, { recursive: true })
    copyFileSync(path, join(shots, `web-${name}.png`))
  } catch {}
}

async function openFromHelp(page: Page): Promise<void> {
  await tid(page, 'sidebar.help').click()
  await expect(tid(page, 'onboarding.dialog')).toBeVisible()
  await tid(page, 'feedback.open').click()
  await expect(tid(page, 'feedback.dialog')).toBeVisible()
}

test('P62 Signaler un problème ou donner un avis @web', async ({ page, step }) => {
  test.setTimeout(180_000)
  await fetch(`${github}/__requests`, { method: 'DELETE' })
  let first = 0

  await step('P62.01', 'Aide et tutoriels : entrée « Signaler un problème ou donner un avis »', async () => {
    await login(page, 'obs_alice', { next: '/carte' })
    await expect(tid(page, 'topbar.account')).toBeVisible()
    await openFromHelp(page)
    await expect(tid(page, 'feedback.category.bug')).toBeChecked()
    await expect(tid(page, 'feedback.logs')).toBeChecked()
    await expect(tid(page, 'feedback.send')).toBeDisabled()
    await shot(page, 'dialog')
  })

  await step('P62.02', 'Aperçu : contexte et journal désensibilisés', async () => {
    await tid(page, 'feedback.preview').locator('summary').click()
    const context = JSON.parse((await tid(page, 'feedback.preview.context').textContent()) ?? '{}')
    expect(context.platform).toBe('web')
    expect(context.route).toBe('/carte')
    expect(Object.keys(context).sort()).toEqual(['app_version', 'device_class', 'locale', 'network', 'os_version', 'platform', 'route', 'screen', 'theme'])
    const logs = (await tid(page, 'feedback.preview.logs').textContent()) ?? ''
    expect(logs).toMatch(/ GET \/api\/v1\/\S+ 200 \d+ ms/)
    expect(logs).not.toMatch(/[0-9a-f]{8}-[0-9a-f]{4}-/)
    expect(logs).not.toContain('obs_alice')
    expect(logs).not.toMatch(/Bearer|eyJ|\?[a-z_]+=/)
    await shot(page, 'preview')
  })

  await step('P62.03', 'Capture jointe : avertissement, retrait, nouvel ajout', async () => {
    await tid(page, 'feedback.screenshot.input').setInputFiles(cardFile('harrier_1.jpg'))
    await expect(tid(page, 'feedback.screenshot.warning')).toContainText('La capture peut montrer des positions de nids')
    await tid(page, 'feedback.screenshot.remove').click()
    await expect(tid(page, 'feedback.screenshot')).toHaveCount(0)
    await tid(page, 'feedback.screenshot.input').setInputFiles(cardFile('harrier_1.jpg'))
    await expect(tid(page, 'feedback.screenshot')).toBeVisible()
  })

  await step('P62.04', 'Idée envoyée : numéro de retour affiché, sans lien', async () => {
    await tid(page, 'feedback.category.idea').check()
    await tid(page, 'feedback.description').fill('Pouvoir filtrer la carte par commune depuis la recherche')
    await tid(page, 'feedback.steps').fill('1. Ouvrir la carte\n2. Chercher une commune')
    await tid(page, 'feedback.send').click()
    await expect(tid(page, 'feedback.reference')).toContainText(/Merci ! Retour n° \d+ envoyé\./)
    await expect(tid(page, 'feedback.issue_link')).toHaveCount(0)
    first = Number(/n° (\d+)/.exec((await tid(page, 'feedback.reference').textContent()) ?? '')![1])
    await shot(page, 'confirmation')
  })

  await step('P62.05', 'Faux GitHub : média sans EXIF, ticket privé sans pseudonyme ni secret', async () => {
    const puts = await contents()
    expect(puts).toHaveLength(1)
    expect(puts[0]!.path).toMatch(/\/repos\/SauvBusard\/retours\/contents\/media\/\d{4}\/\d{2}\/[0-9a-f-]{36}\/1\.jpg$/)
    expect(puts[0]!.body.content_magic.startsWith('ffd8')).toBe(true)
    expect(puts[0]!.body.content_has_exif).toBe(false)
    const [issue] = await issues()
    expect(issue!.authorization).toContain('qa-only-fake-github-token')
    expect(issue!.body.title).toBe('[site] Idée : Pouvoir filtrer la carte par commune depuis la recherche')
    expect([...issue!.body.labels].sort()).toEqual(['retour', 'site'])
    const body: string = issue!.body.body
    for (const part of ['Description', 'Étapes pour reproduire', 'Contexte technique', 'Journal technique', '<details>', 'Médias']) expect(body).toContain(part)
    expect(body).toMatch(/Auteur : r-[0-9a-f]{12}/)
    expect(body).toContain('1.jpg')
    expect(body).not.toContain('obs_alice')
    expect(body).not.toMatch(/Bearer|eyJ|sbp_|-?\d{1,3}\.\d{4,}/)
    const sent = JSON.stringify(await recorded())
    expect(sent).not.toContain('obs_alice')
    writeBody(body)
  })

  await step('P62.06', 'Journal décoché : bug envoyé sans journal ni média', async () => {
    await page.keyboard.press('Escape')
    await expect(tid(page, 'feedback.dialog')).toBeHidden()
    await openFromHelp(page)
    await tid(page, 'feedback.description').fill('Le bouton exporter ne répond pas')
    await tid(page, 'feedback.logs').uncheck()
    await tid(page, 'feedback.send').click()
    await expect(tid(page, 'feedback.reference')).toContainText(`Retour n° ${first + 1} envoyé`)
    const all = await issues()
    const last = all[all.length - 1]!
    expect(last.body.title).toBe('[site] Bug : Le bouton exporter ne répond pas')
    expect([...last.body.labels].sort()).toEqual(['bug', 'site'])
    expect(last.body.body).not.toContain('Journal technique')
    expect(await contents()).toHaveLength(1)
    await page.keyboard.press('Escape')
  })

  await step('P62.07', 'Palette de commandes : « Signaler un problème ou donner un avis »', async () => {
    await page.keyboard.press('Control+k')
    await expect(tid(page, 'palette.dialog')).toBeVisible()
    await tid(page, 'palette.input').pressSequentially('signaler')
    await tid(page, 'palette.action.feedback').click()
    await expect(tid(page, 'feedback.dialog')).toBeVisible()
    await expect(tid(page, 'feedback.description')).toHaveValue('')
    await page.keyboard.press('Escape')
  })

  await step('P62.08', 'Administration › Retours : numéro, catégorie, origine et pseudonyme', async () => {
    await logout(page)
    await adminLogin(page)
    await page.goto('/admin/retours')
    await expect(tid(page, 'admin.feedback.screen')).toBeVisible()
    const row = tid(page, `admin.feedback.row.${first}`)
    await expect(row).toContainText('obs_alice')
    await expect(row).toContainText('Idée ou amélioration')
    await expect(row).toContainText('Site')
    await expect(tid(page, `admin.feedback.row.${first + 1}`)).toContainText('Bug')
    await shot(page, 'admin')
  })
})

function writeBody(body: string): void {
  try {
    mkdirSync(shots, { recursive: true })
    writeFileSync(join(shots, 'web-issue-body.md'), body)
  } catch {}
}

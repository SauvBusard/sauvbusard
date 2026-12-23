import { copyFileSync, mkdirSync, writeFileSync } from 'node:fs'
import { join } from 'node:path'
import type { Page } from '@playwright/test'
import { test, expect } from './support/step'
import { tid } from './support/web'
import { adminLogin, call, cardBytes, cardFile, token } from './support/card'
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
  test.setTimeout(240_000)
  await fetch(`${github}/__requests`, { method: 'DELETE' })
  let first = 0
  let pendingId = ''

  await step('P62.01', 'Aide et tutoriels : entrée « Signaler un problème ou donner un avis »', async () => {
    await login(page, 'obs_alice', { next: '/carte' })
    await expect(tid(page, 'topbar.account')).toBeVisible()
    await openFromHelp(page)
    await expect(tid(page, 'feedback.category.bug')).toBeChecked()
    await expect(tid(page, 'feedback.logs')).toBeChecked()
    await expect(tid(page, 'feedback.send')).toBeDisabled()
    await expect(tid(page, 'feedback.public_notice')).toContainText('Ce retour sera publié publiquement sur GitHub (sans votre pseudonyme ni positions).')
    await shot(page, 'dialog')
  })

  await step('P62.02', 'Aperçu : texte public exact rendu par le serveur, sans pseudonyme ni secret', async () => {
    await tid(page, 'feedback.description').fill('Pouvoir filtrer la carte par commune depuis la recherche')
    await tid(page, 'feedback.preview').locator('summary').click()
    await expect(tid(page, 'feedback.preview.title')).toHaveText('[site] Bug : Pouvoir filtrer la carte par commune depuis la recherche')
    const body = (await tid(page, 'feedback.preview.body').textContent()) ?? ''
    for (const part of ['Description', 'Contexte technique', 'Journal technique', '/carte']) expect(body).toContain(part)
    expect(body).toMatch(/ GET \/api\/v1\/\S+ 200 \d+ ms/)
    expect(body).not.toMatch(/[0-9a-f]{8}-[0-9a-f]{4}-/)
    expect(body).not.toContain('obs_alice')
    expect(body).not.toMatch(/Bearer|eyJ|sbp_/)
    await shot(page, 'preview')
  })

  await step('P62.03', 'Capture jointe : avertissement de vérification, retrait, nouvel ajout', async () => {
    await tid(page, 'feedback.screenshot.input').setInputFiles(cardFile('harrier_1.jpg'))
    await expect(tid(page, 'feedback.screenshot.warning')).toHaveText('Les photos et vidéos jointes seront vérifiées par un administrateur avant publication.')
    await tid(page, 'feedback.screenshot.remove').click()
    await expect(tid(page, 'feedback.screenshot')).toHaveCount(0)
    await tid(page, 'feedback.screenshot.input').setInputFiles(cardFile('harrier_1.jpg'))
    await expect(tid(page, 'feedback.screenshot')).toBeVisible()
    await expect(tid(page, 'feedback.preview.body')).toContainText('1 pièce(s) jointe(s) en attente de vérification')
  })

  await step('P62.04', 'Idée envoyée : numéro de retour et lien « Voir le ticket »', async () => {
    await tid(page, 'feedback.category.idea').check()
    await tid(page, 'feedback.steps').fill('1. Ouvrir la carte\n2. Chercher une commune')
    await expect(tid(page, 'feedback.preview.title')).toHaveText(/^\[site\] Idée : /)
    await tid(page, 'feedback.send').click()
    await expect(tid(page, 'feedback.reference')).toContainText(/Merci ! Retour n° \d+ envoyé\./)
    first = Number(/n° (\d+)/.exec((await tid(page, 'feedback.reference').textContent()) ?? '')![1])
    await expect(tid(page, 'feedback.issue_link')).toHaveAttribute('href', `https://github.com/SauvBusard/sauvbusard/issues/${first}`)
    await shot(page, 'confirmation')
  })

  await step('P62.05', 'Faux GitHub : ticket public sans média, sans pseudonyme ni secret', async () => {
    expect(await contents()).toHaveLength(0)
    const [issue] = await issues()
    expect(issue!.path).toBe('/repos/SauvBusard/sauvbusard/issues')
    expect(issue!.authorization).toContain('qa-only-fake-github-token')
    expect(issue!.body.title).toBe('[site] Idée : Pouvoir filtrer la carte par commune depuis la recherche')
    expect([...issue!.body.labels].sort()).toEqual(['enhancement', 'feedback', 'site'])
    const body: string = issue!.body.body
    for (const part of ['Description', 'Étapes pour reproduire', 'Contexte technique', 'Journal technique', '<details>', '1 pièce(s) jointe(s) en attente de vérification']) expect(body).toContain(part)
    expect(body).not.toContain('obs_alice')
    expect(body).not.toMatch(/Bearer|eyJ|sbp_|-?\d{1,3}\.\d{4,}/)
    expect(JSON.stringify(await recorded())).not.toContain('obs_alice')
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
    expect([...last.body.labels].sort()).toEqual(['bug', 'feedback', 'site'])
    expect(last.body.body).not.toContain('Journal technique')
    expect(last.body.body).not.toContain('en attente de vérification')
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

  await step('P62.08', 'Administration › Retours : pièce jointe vue puis publiée sur le ticket', async () => {
    await logout(page)
    await adminLogin(page)
    await page.goto('/admin/retours')
    await expect(tid(page, 'admin.feedback.screen')).toBeVisible()
    await expect(tid(page, 'sidebar.count.feedback')).toHaveText('1')
    const row = tid(page, `admin.feedback.row.${first}`)
    await expect(row).toContainText('obs_alice')
    await expect(row).toContainText('Idée ou amélioration')
    await expect(row).toContainText('Site')
    await expect(tid(page, `admin.feedback.row.${first + 1}`)).toContainText('Bug')
    const pending = page.locator('[data-testid^="admin.feedback.media.row."]')
    await expect(pending).toHaveCount(1)
    await expect(pending).toContainText(`n° ${first}`)
    pendingId = ((await pending.getAttribute('data-testid')) ?? '').replace('admin.feedback.media.row.', '')
    await tid(page, `admin.feedback.media.preview.${pendingId}`).click()
    await expect(tid(page, 'admin.feedback.media.viewer').locator('img')).toHaveJSProperty('complete', true)
    expect(await tid(page, 'admin.feedback.media.viewer').locator('img').evaluate((img: HTMLImageElement) => img.naturalWidth)).toBeGreaterThan(0)
    await shot(page, 'admin')
    await tid(page, `admin.feedback.media.approve.${pendingId}`).click()
    await expect(tid(page, `admin.feedback.media.row.${pendingId}`)).toHaveCount(0)
    await expect(tid(page, 'admin.feedback.media.empty')).toBeVisible()
    await expect(tid(page, 'sidebar.count.feedback')).toHaveCount(0)
    const puts = await contents()
    expect(puts).toHaveLength(1)
    expect(puts[0]!.path).toMatch(new RegExp(`^/repos/SauvBusard/sauvbusard/contents/\\d{4}/\\d{2}/[0-9a-f-]{36}/1\\.jpg$`))
    expect(puts[0]!.body.branch).toBe('feedback-media')
    expect(puts[0]!.body.content_magic.startsWith('ffd8')).toBe(true)
    expect(puts[0]!.body.content_has_exif).toBe(false)
    const patch = (await recorded()).filter((r) => r.method === 'PATCH' && r.path === `/repos/SauvBusard/sauvbusard/issues/${first}`).at(-1)
    expect(patch!.body.body).toContain('https://github.com/SauvBusard/sauvbusard/raw/feedback-media/')
    expect(patch!.body.body).not.toContain('en attente')
  })

  await step('P62.09', 'Pièce jointe refusée : retirée de la file, jamais publiée', async () => {
    const bearer = await token('obs_alice')
    const form = new FormData()
    for (const [k, v] of Object.entries({ id: crypto.randomUUID(), surface: 'site', category: 'bug', description: 'Photo de test à refuser', context: JSON.stringify({ platform: 'web' }) })) form.set(k, v)
    form.append('media', new Blob([new Uint8Array(cardBytes('membership_card.jpg'))], { type: 'image/jpeg' }), 'photo.jpg')
    const sent = await call('/feedback', bearer, { method: 'POST', body: form })
    expect(sent.status).toBe(201)
    await page.reload()
    const pending = page.locator('[data-testid^="admin.feedback.media.row."]')
    await expect(pending).toHaveCount(1)
    await expect(pending).toContainText(`n° ${sent.json.reference}`)
    const id = ((await pending.getAttribute('data-testid')) ?? '').replace('admin.feedback.media.row.', '')
    await tid(page, `admin.feedback.media.reject.${id}`).click()
    await expect(tid(page, `admin.feedback.media.row.${id}`)).toHaveCount(0)
    expect(await contents()).toHaveLength(1)
    const bodies = JSON.stringify((await recorded()).map((r) => r.body))
    for (const leak of ['obs_alice', 'admin_dan', 'Bearer', 'eyJ', 'sbp_']) expect(bodies).not.toContain(leak)
    expect(bodies).not.toMatch(/-?\d{1,3}\.\d{4,}/)
  })
})

function writeBody(body: string): void {
  try {
    mkdirSync(shots, { recursive: true })
    writeFileSync(join(shots, 'web-issue-body.md'), body)
  } catch {}
}

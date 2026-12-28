import { mkdirSync } from 'node:fs'
import { join } from 'node:path'
import type { Page } from '@playwright/test'
import { test, expect, T, TOTP, PASSWORD, signIn } from './support/mock'

type Rec = { id: string; author_id: string; deleted_at: string | null; sector_id: string | null; location_precision?: string; lieu_dit?: string }

const shots = process.env.P74_SHOTS
if (shots) mkdirSync(shots, { recursive: true })
const shot = async (page: Page, name: string) => {
  if (shots) await page.screenshot({ path: join(shots, `${name}.png`) })
}

async function logout(page: Page) {
  await T(page, 'topbar.account').click()
  await T(page, 'account.logout').click()
  await expect(T(page, 'auth.login.screen')).toBeVisible()
}

const ANALYSIS_ITEMS = ['phenology', 'reproduction', 'effort', 'compare', 'tags', 'quality', 'sql', 'data', 'ai_help']

test('P74 Grades : accès au site selon le grade @web-mock', async ({ page, mock, step }) => {

  await step('P74.01', 'Observateur : connexion au site refusée, page avec liens des stores', async () => {
    await page.goto('/connexion', { waitUntil: 'domcontentloaded' })
    await T(page, 'auth.login.login').fill('obs_terrain')
    await T(page, 'auth.login.password').fill(PASSWORD)
    await T(page, 'auth.login.submit').click()
    await expect(T(page, 'auth.grade_refused')).toBeVisible()
    await expect(T(page, 'auth.grade_refused.message')).toHaveText("Votre grade (Observateur) donne accès à l'application mobile. Demandez à un administrateur l'accès au site.")
    await expect(T(page, 'auth.grade_refused.stores')).toBeVisible()
    await expect(T(page, 'topbar.account')).toHaveCount(0)
    await shot(page, 'observateur-refuse')
  })

  await step('P74.02', 'Observateur confirmé : menu de base, sans analyses avancées', async () => {
    await signIn(page, 'obs_alice')
    await expect(T(page, 'sidebar.item.analysis')).toBeVisible()
    for (const item of ANALYSIS_ITEMS) await expect(T(page, `sidebar.item.${item}`)).toHaveCount(0)
    await expect(T(page, 'sidebar.group.admin')).toHaveCount(0)
    await shot(page, 'menu-observateur-confirme')
  })

  await step('P74.03', 'Observateur confirmé : /sql affiche l’explication du grade requis', async () => {
    await page.goto('/sql', { waitUntil: 'domcontentloaded' })
    await expect(T(page, 'shell.grade_insufficient')).toBeVisible()
    await expect(T(page, 'shell.grade_insufficient')).toContainText('Réservé aux manageurs de données')
    await expect(T(page, 'shell.grade_insufficient')).toContainText('Observateur confirmé')
    await expect(T(page, 'sql.screen')).toHaveCount(0)
    await shot(page, 'grade-insuffisant')
    await page.goto('/analyse/qualite', { waitUntil: 'domcontentloaded' })
    await expect(T(page, 'shell.grade_insufficient')).toBeVisible()
    await page.keyboard.press('Control+k')
    await T(page, 'palette.input').pressSequentially('SQL')
    await expect(T(page, 'palette.empty')).toBeVisible()
    await page.keyboard.press('Escape')
    await page.goto('/compte', { waitUntil: 'domcontentloaded' })
    await expect(T(page, 'account.profile.grade')).toHaveText('Observateur confirmé')
    await expect(T(page, 'account.profile.grade.description')).toContainText('site web de base')
    await page.goto('/compte/securite', { waitUntil: 'domcontentloaded' })
    await expect(T(page, 'account.mfa')).toBeVisible()
    await expect(T(page, 'account.tokens')).toHaveCount(0)
    await logout(page)
  })
})

test('P74 Grades : manageur de données avec 2FA @web-mock', async ({ page, mock, step }) => {
  const user = (key: string) => mock.state.users.find((u: { key: string }) => u.key === key)
  const bruno = user('bruno')

  await step('P74.04', 'Manageur de données avec 2FA : menu complet d’analyse et corbeille de tous', async () => {
    await signIn(page, 'gest_emma', { code: TOTP })
    for (const item of ['quality', 'sql', 'ai_help', 'data']) await expect(T(page, `sidebar.item.${item}`)).toBeVisible()
    await expect(T(page, 'sidebar.group.admin')).toBeVisible()
    await expect(T(page, 'admin.nav.trash')).toBeVisible()
    await expect(T(page, 'admin.nav.users')).toHaveCount(0)
    await shot(page, 'menu-manageur')
    await page.goto('/sql', { waitUntil: 'domcontentloaded' })
    await expect(T(page, 'topbar.breadcrumbs')).toContainText('Atelier SQL')
    await expect(T(page, 'shell.grade_insufficient')).toHaveCount(0)
    await page.goto('/admin/utilisateurs', { waitUntil: 'domcontentloaded' })
    await expect(T(page, 'admin.forbidden')).toBeVisible()
  })

  await step('P74.05', 'Manageur de données : corrige l’observation d’un autre membre', async () => {
    const foreign = (mock.state.observations as Rec[]).find((o) => o.author_id === bruno.id && !o.deleted_at)!
    await page.goto('/observations', { waitUntil: 'domcontentloaded' })
    await T(page, `grid.check.${foreign.id}`).check()
    await expect(T(page, 'ws.actions.edit_field')).toBeEnabled()
    await T(page, 'ws.actions.edit_field').click()
    await T(page, 'batch_edit.field').selectOption('sex')
    await T(page, 'batch_edit.value').selectOption('female')
    await T(page, 'batch_edit.apply').click()
    await expect.poll(() => (mock.state.observations as (Rec & { sex: string })[]).find((o) => o.id === foreign.id)!.sex).toBe('female')
  })

  await step('P74.06', 'Manageur de données : met à la corbeille puis restaure le contenu d’un autre', async () => {
    const foreign = (mock.state.observations as Rec[]).find((o) => o.author_id === bruno.id && !o.deleted_at)!
    await page.goto('/observations', { waitUntil: 'domcontentloaded' })
    await T(page, `grid.check.${foreign.id}`).check()
    await expect(T(page, 'ws.actions.trash')).toBeEnabled()
    await page.keyboard.press('Delete')
    await T(page, 'confirm.ok').click()
    await expect.poll(() => (mock.state.observations as Rec[]).find((o) => o.id === foreign.id)!.deleted_at).toBeTruthy()
    await page.goto('/admin/corbeille', { waitUntil: 'domcontentloaded' })
    await expect(T(page, 'admin.trash.screen')).toBeVisible()
    await T(page, `admin.trash.restore.observation.${foreign.id}`).click()
    await expect.poll(() => (mock.state.observations as Rec[]).find((o) => o.id === foreign.id)!.deleted_at).toBeNull()
    await logout(page)
  })
})

test('P74 Grades : administration des grades @web-mock', async ({ page, mock, step }) => {
  const user = (key: string) => mock.state.users.find((u: { key: string }) => u.key === key)
  const bruno = user('bruno')

  await step('P74.07', 'Administrateur : change le grade d’un membre dans sa fiche', async () => {
    await signIn(page, 'admin_dan', { code: TOTP, next: '/admin/utilisateurs' })
    await T(page, 'admin.users.search').fill('obs_bruno')
    await T(page, `admin.users.row.${bruno.id}`).click()
    await expect(T(page, 'admin.user.role')).toBeVisible()
    await T(page, 'admin.user.role').selectOption('data_manager')
    await expect(page.getByText('Application + site complet')).toBeVisible()
    await expect(T(page, 'admin.user.sectors')).toBeVisible()
    await shot(page, 'selecteur-grade-fiche')
    await T(page, 'admin.user.role.save').click()
    await expect.poll(() => bruno.role).toBe('data_manager')
    await expect(T(page, 'admin.user.role')).toHaveValue('data_manager')
    await expect(T(page, 'admin.user.role.save')).toBeDisabled()
    await T(page, 'admin.user.role').selectOption('observer')
    await expect(T(page, 'admin.user.sectors')).toHaveCount(0)
    await T(page, 'admin.user.role.save').click()
    await expect.poll(() => bruno.role).toBe('observer')
    await expect(T(page, 'admin.user.role')).toHaveValue('observer')
    await expect(T(page, 'admin.user.role.save')).toBeDisabled()
    await T(page, 'admin.user.role').selectOption('confirmed_observer')
    await T(page, 'admin.user.role.save').click()
    await expect.poll(() => bruno.role).toBe('confirmed_observer')
    await expect(T(page, 'admin.user.role')).toHaveValue('confirmed_observer')
    await expect(T(page, 'admin.user.role.save')).toBeDisabled()
  })

  await step('P74.08', 'Administrateur : valide un compte en attente avec le grade choisi', async () => {
    const pending = user('attente2')
    await page.goto('/admin/validations', { waitUntil: 'domcontentloaded' })
    await expect(T(page, 'admin.approvals.grades')).toHaveCount(0)
    await T(page, 'admin.approvals.grades_help').click()
    await expect(T(page, 'admin.approvals.grades')).toContainText('Manageur de données')
    await page.keyboard.press('Escape')
    await expect(T(page, 'admin.approvals.grades')).toHaveCount(0)
    await expect(T(page, `admin.approvals.grade.${pending.id}`)).toHaveValue('observer')
    await T(page, `admin.approvals.grade.${pending.id}`).selectOption('confirmed_observer')
    await shot(page, 'selecteur-grade-validations')
    await T(page, `admin.approvals.approve.${pending.id}`).click()
    await expect.poll(() => pending.status).toBe('active')
    expect(pending.role).toBe('confirmed_observer')
    const approved = mock.state.events.find((e: { action: string; target_id: string }) => e.action === 'user_approved' && e.target_id === pending.id)
    expect(approved.detail.role).toBe('confirmed_observer')
    await logout(page)
  })
})

test('P74 Grades : grade abaissé en cours de session @web-mock', async ({ page, mock, step }) => {
  const user = (key: string) => mock.state.users.find((u: { key: string }) => u.key === key)

  await step('P74.09', 'Grade abaissé en cours de session : retour à la page de refus', async () => {
    await signIn(page, 'obs_louise')
    user('louise').role = 'observer'
    await page.reload()
    await expect(T(page, 'auth.grade_refused')).toBeVisible()
    await expect(T(page, 'topbar.account')).toHaveCount(0)
  })
})

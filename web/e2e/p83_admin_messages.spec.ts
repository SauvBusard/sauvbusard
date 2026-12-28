import { test as realTest, expect as realExpect } from './support/step'
import { test, expect, T, TOTP, signIn } from './support/mock'
import { freshTotp, login } from './support/real'

type Stored = { id: string; title: string; body: string; audience: string; grades: string[]; status: string; targeted_accounts: number; devices_targeted: number; author_pseudonym: string }

const input = (page: import('@playwright/test').Page, id: string) => page.locator(`input[data-testid="${id}"], textarea[data-testid="${id}"]`).first()

test('P83 Messages aux membres et état des notifications @web-mock', async ({ page, mock, step }) => {
  test.setTimeout(240_000)
  const stored = () => mock.state.adminNotifications as Stored[]
  const posts = () => mock.callsTo('POST', '/admin/notifications')
  const activeOf = (grades: string[] | null) => mock.state.users.filter((u: { status: string; role: string; deletion_due_at?: string | null }) => u.status === 'active' && !u.deletion_due_at && (!grades || grades.includes(u.role))).length

  await step('P83.01', 'Observateur : page refusée ; admin : entrée « Messages » dans la navigation', async () => {
    await signIn(page, 'obs_alice')
    await page.goto('/admin/messages')
    await expect(T(page, 'admin.forbidden')).toBeVisible()
    await T(page, 'topbar.account').click()
    await T(page, 'account.logout').click()
    await signIn(page, 'admin_dan', { code: TOTP, next: '/admin/messages' })
    await expect(T(page, 'admin.messages.screen')).toBeVisible()
    await expect(T(page, 'admin.nav.messages')).toBeVisible()
    await expect(T(page, 'admin.messages.history')).toContainText('Aucun message envoyé')
  })

  await step('P83.02', 'Formulaire : compteurs, rappel « pas de donnée personnelle », Aperçu inactif tant que le message est vide', async () => {
    await expect(T(page, 'admin.messages.hint')).toContainText('Pas de donnée personnelle, ni position ou code de nid.')
    await expect(T(page, 'admin.messages.preview')).toBeDisabled()
    await input(page, 'admin.messages.title').fill('Réunion de printemps')
    await expect(T(page, 'admin.messages.title')).toBeVisible()
    await expect(page.getByText('20 / 60')).toBeVisible()
    await input(page, 'admin.messages.body').fill('Rendez-vous samedi à 14 h à la maison de la nature.')
    await expect(page.getByText('51 / 300')).toBeVisible()
    const top = async (text: string) => (await page.getByText(text).boundingBox())!.y
    const fieldY = async (id: string) => (await input(page, id).boundingBox())!.y
    expect(await top('20 / 60')).toBeLessThan(await fieldY('admin.messages.title'))
    expect(await top('51 / 300')).toBeLessThan(await fieldY('admin.messages.body'))
    await expect(T(page, 'admin.messages.preview')).toBeEnabled()
    await expect(input(page, 'admin.messages.title')).toHaveAttribute('maxlength', '60')
    await expect(input(page, 'admin.messages.body')).toHaveAttribute('maxlength', '300')
  })

  await step('P83.03', 'Public : « Tout le monde » coché, sinon grades ; sans grade l’aperçu est inactif', async () => {
    await expect(T(page, 'admin.messages.audience.all')).toBeChecked()
    await expect(T(page, 'admin.messages.audience.admin')).toHaveCount(0)
    await T(page, 'admin.messages.audience.all').uncheck()
    await expect(T(page, 'admin.messages.preview')).toBeDisabled()
    for (const g of ['observer', 'confirmed_observer', 'data_manager', 'admin']) await expect(T(page, `admin.messages.audience.${g}`)).toBeVisible()
    await T(page, 'admin.messages.audience.all').check()
  })

  await step('P83.04', 'Aperçu : carte du message, nombre de comptes et d’appareils, bouton « Envoyer à N comptes (M appareils) »', async () => {
    await T(page, 'admin.messages.preview').click()
    const n = activeOf(null)
    await expect(T(page, 'admin.messages.preview.card')).toContainText('Réunion de printemps')
    await expect(T(page, 'admin.messages.preview.card')).toContainText('Rendez-vous samedi à 14 h')
    await expect(T(page, 'admin.messages.preview.counts')).toContainText(`${n} comptes, ${n} appareils`)
    await expect(T(page, 'admin.messages.send')).toContainText(`Envoyer à ${n} comptes (${n} appareils)`)
    await expect(T(page, 'admin.messages.send')).toBeDisabled()
    await expect(T(page, 'admin.confirm.dialog')).toContainText('Saisissez « ENVOYER » pour confirmer')
    await T(page, 'admin.confirm.typed').fill('envoyer')
    await expect(T(page, 'admin.messages.send')).toBeDisabled()
    await T(page, 'admin.confirm.typed').fill('ENVOYER')
    await expect(T(page, 'admin.messages.send')).toBeEnabled()
    expect(posts()).toHaveLength(0)
  })

  await step('P83.05', 'Envoi : ligne « Envoi en cours » dans l’historique, formulaire vidé', async () => {
    await T(page, 'admin.messages.send').click()
    await expect(T(page, 'admin.confirm.dialog')).toHaveCount(0)
    const row = stored()[0]!
    expect(row).toMatchObject({ title: 'Réunion de printemps', audience: 'all', author_pseudonym: 'admin_dan', status: 'sending' })
    expect(posts()).toHaveLength(1)
    expect(posts()[0]!.status).toBe(202)
    const line = T(page, `admin.messages.row.${row.id}`)
    await expect(line).toContainText('Réunion de printemps')
    await expect(line).toContainText('admin_dan')
    await expect(line).toContainText('Tout le monde')
    await expect(line).toContainText('Envoi en cours')
    await expect(input(page, 'admin.messages.title')).toHaveValue('')
    await expect(input(page, 'admin.messages.body')).toHaveValue('')
  })

  await step('P83.06', 'Rafraîchir : statut « Envoyé » et compteurs d’appareils remis et en échec', async () => {
    const row = stored()[0]!
    await T(page, 'admin.messages.refresh').click()
    const line = T(page, `admin.messages.row.${row.id}`)
    await expect(line).toContainText('Envoyé')
    await expect(line).toContainText(`${row.devices_targeted - 1} remis sur ${row.devices_targeted}, 1 échec`)
  })

  await step('P83.07', 'Même message dans les 24 h : refus « déjà été envoyé », rien de plus dans l’historique', async () => {
    mock.state.notificationCooldown = false
    await input(page, 'admin.messages.title').fill('Réunion de printemps')
    await input(page, 'admin.messages.body').fill('Rendez-vous samedi à 14 h à la maison de la nature.')
    await T(page, 'admin.messages.preview').click()
    await T(page, 'admin.confirm.typed').fill('ENVOYER')
    await T(page, 'admin.messages.send').click()
    await expect(T(page, 'admin.confirm.dialog')).toContainText('Ce message a déjà été envoyé dans les dernières 24 heures.')
    expect(stored()).toHaveLength(1)
    await T(page, 'admin.confirm.cancel').click()
  })

  await step('P83.08', 'Deuxième message à un grade, moins d’une minute après : refus « patientez », puis envoi accepté', async () => {
    await T(page, 'admin.messages.audience.all').uncheck()
    await T(page, 'admin.messages.audience.confirmed_observer').check()
    await input(page, 'admin.messages.title').fill('Rappel des relevés')
    await input(page, 'admin.messages.body').fill('Pensez à saisir vos relevés de la semaine.')
    await T(page, 'admin.messages.preview').click()
    const n = activeOf(['confirmed_observer'])
    await expect(T(page, 'admin.messages.send')).toContainText(`Envoyer à ${n} comptes (${n} appareils)`)
    mock.state.notificationCooldown = true
    await T(page, 'admin.confirm.typed').fill('ENVOYER')
    await T(page, 'admin.messages.send').click()
    await expect(T(page, 'admin.confirm.dialog')).toContainText('patientez une minute')
    expect(stored()).toHaveLength(1)
    const firstId = posts().at(-1)!.body as { id: string }
    mock.state.notificationCooldown = false
    await T(page, 'admin.messages.send').click()
    await expect(T(page, 'admin.confirm.dialog')).toHaveCount(0)
    expect((posts().at(-1)!.body as { id: string }).id).toBe(firstId.id)
    expect(stored()).toHaveLength(2)
    expect(stored()[0]).toMatchObject({ title: 'Rappel des relevés', audience: 'grades', grades: ['confirmed_observer'] })
    await expect(T(page, `admin.messages.row.${stored()[0]!.id}`)).toContainText('Observateur confirmé')
  })

  await step('P83.09', 'Pagination : « Charger plus » ajoute les messages suivants', async () => {
    const base = stored()[1]!
    for (let i = 0; i < 52; i++) stored().push({ ...base, id: `00000000-0000-4000-8000-${String(i).padStart(12, '0')}`, title: `Ancien message ${i}`, status: 'sent' })
    await T(page, 'admin.messages.refresh').click()
    await expect(T(page, 'admin.messages.more')).toBeVisible()
    await expect(page.locator('[data-testid^="admin.messages.row."]')).toHaveCount(20)
    await T(page, 'admin.messages.more').click()
    await expect(page.locator('[data-testid^="admin.messages.row."]')).toHaveCount(40)
    await T(page, 'admin.messages.more').click()
    await expect(page.locator('[data-testid^="admin.messages.row."]')).toHaveCount(54)
    await expect(T(page, 'admin.messages.more')).toHaveCount(0)
  })

  await step('P83.10', 'État du serveur : carte « Notifications push » avec APNs non configuré, FCM configuré, derniers résultats', async () => {
    await T(page, 'admin.nav.health').click()
    await expect(T(page, 'admin.health.push')).toBeVisible()
    await expect(T(page, 'admin.health.push.apns')).toContainText('Non configuré : APNS_KEY_PATH absent')
    await expect(T(page, 'admin.health.push.apns')).toContainText('Environnement production, sujet org.sauvbusard.app')
    await expect(T(page, 'admin.health.push.fcm')).toContainText('Configuré')
    await expect(T(page, 'admin.health.push.fcm')).toContainText('Projet sauvbusard-qa')
    await expect(T(page, 'admin.health.push.fcm')).toContainText('message, remise, HTTP 200')
    await expect(T(page, 'admin.health.push.fcm')).toContainText('test, appareil disparu, HTTP 404, UNREGISTERED')
  })
})

realTest('P83 Messages aux membres sur le serveur réel @web', async ({ page, step }) => {
  realTest.setTimeout(240_000)
  const title = `Test QA ${Date.now()}`

  await step('P83.11', 'admin_dan envoie un message au grade Administrateur, ligne dans l’historique', async () => {
    await login(page, 'admin_dan', { code: await freshTotp(), next: '/admin/messages' })
    await realExpect(page.getByTestId('admin.messages.screen')).toBeVisible()
    await page.getByTestId('admin.messages.title').fill(title)
    await page.getByTestId('admin.messages.body').fill('Message de vérification de la chaîne de notifications.')
    await page.getByTestId('admin.messages.audience.all').uncheck()
    await page.getByTestId('admin.messages.audience.admin').check()
    await page.getByTestId('admin.messages.preview').click()
    await realExpect(page.getByTestId('admin.messages.preview.counts')).toContainText(/\d+ comptes?, \d+ appareils?/)
    await page.getByTestId('admin.confirm.typed').fill('ENVOYER')
    await page.getByTestId('admin.messages.send').click()
    const row = page.locator('[data-testid^="admin.messages.row."]', { hasText: title })
    await realExpect(row).toBeVisible()
    await realExpect(row).toContainText('admin_dan')
    await realExpect(row).toContainText('Administrateur')
  })

  await step('P83.12', 'État du serveur : carte « Notifications push »', async () => {
    await page.getByTestId('admin.nav.health').click()
    await realExpect(page.getByTestId('admin.health.push')).toBeVisible()
    await realExpect(page.getByTestId('admin.health.push.apns')).toContainText('Environnement')
    await realExpect(page.getByTestId('admin.health.push.fcm')).toContainText('Dernier échec')
  })
})

import { test, expect, T, signIn } from './support/mock'

type Rec = { id: string; author_id: string; deleted_at: string | null; sensitive?: boolean; observation_id?: string; lat: number; lon: number; notes?: string }

test('P44 Communauté, signalement et masquage au bureau @web-mock', async ({ page, context, mock, step }) => {
  const user = (key: string) => mock.state.users.find((u: { key: string }) => u.key === key)
  const alice = user('alice')
  const bruno = user('bruno')
  const live = (o: Rec) => !o.deleted_at && !o.sensitive
  const target: Rec = mock.state.observations.find((o: Rec) => o.author_id === bruno.id && live(o))
  const photo: Rec = mock.state.photos.find((p: Rec) => p.observation_id && !p.deleted_at && mock.state.observations.some((o: Rec) => o.id === p.observation_id && live(o) && o.author_id === bruno.id))
  const sensitive: Rec = mock.state.observations.find((o: Rec) => o.author_id !== alice.id && o.sensitive && !o.deleted_at)
  const reportsOf = (id: string) => mock.state.reports.filter((r: { target_id: string; reporter_id: string; status: string }) => r.target_id === id && r.reporter_id === alice.id && r.status === 'open')

  await step('P44.01', 'Votes : fiable, douteuse, retrait', async () => {
    await signIn(page, 'obs_alice', { next: `/observations/${target.id}` })
    await expect(T(page, 'panel.vote_up')).toBeVisible()
    const score = await T(page, 'panel.score').innerText()
    await T(page, 'panel.vote_up').click()
    await expect(T(page, 'panel.vote_up')).toHaveAttribute('aria-pressed', 'true')
    await T(page, 'panel.vote_down').click()
    await expect(T(page, 'panel.vote_down')).toHaveAttribute('aria-pressed', 'true')
    await expect(T(page, 'panel.vote_up')).toHaveAttribute('aria-pressed', 'false')
    await T(page, 'panel.vote_down').click()
    await expect(T(page, 'panel.vote_down')).toHaveAttribute('aria-pressed', 'false')
    await expect(T(page, 'panel.score')).toHaveText(score)
  })

  await step('P44.02', 'Auteur : profil, réputation, recommandation puis retrait', async () => {
    await T(page, 'panel.author').click()
    await expect(T(page, 'user.screen')).toBeVisible()
    await expect(T(page, 'user.reputation')).toBeVisible()
    const before = await T(page, 'user.endorse_count').innerText()
    await T(page, 'user.endorse').click()
    await expect(T(page, 'user.endorse_count')).not.toHaveText(before)
    await T(page, 'user.endorse').click()
    await expect(T(page, 'user.endorse_count')).toHaveText(before)
  })

  await step('P44.03', 'Signaler : « Autre » sans commentaire, limite de 500, envoi', async () => {
    await page.goto(`/observations/${target.id}`)
    await T(page, 'panel.more').click()
    await T(page, 'panel.report').click()
    await T(page, 'mod.report.reason.other').check()
    await T(page, 'mod.report.submit').click()
    await expect(T(page, 'mod.report.comment.error')).toContainText('Précisez le motif')
    await T(page, 'mod.report.comment').fill('x'.repeat(501))
    await expect(T(page, 'mod.report.comment.counter')).toHaveText('500/500')
    await T(page, 'mod.report.comment').fill('Texte fictif de test')
    await T(page, 'mod.report.submit').click()
    await expect(T(page, 'mod.report.done')).toContainText('Signalement envoyé. Un administrateur l’examinera sous 24 h.')
    await expect(T(page, 'mod.report.block_too')).toBeVisible()
    await T(page, 'mod.report.close').click()
  })

  await step('P44.04', 'Signaler de nouveau : même message, un seul signalement ouvert', async () => {
    await T(page, 'panel.more').click()
    await T(page, 'panel.report').click()
    await T(page, 'mod.report.reason.other').check()
    await T(page, 'mod.report.comment').fill('Texte fictif de test')
    await T(page, 'mod.report.submit').click()
    await expect(T(page, 'mod.report.done')).toBeVisible()
    expect(reportsOf(target.id)).toHaveLength(1)
    await T(page, 'mod.report.close').click()
  })

  await step('P44.05', 'Photo : signaler depuis la visionneuse', async () => {
    await page.goto(`/observations/${photo.observation_id}`)
    await T(page, 'panel.photo.0').click()
    await T(page, 'lightbox.more').click()
    await T(page, 'lightbox.report').click()
    await T(page, 'mod.report.reason.inappropriate').check()
    await T(page, 'mod.report.submit').click()
    await expect(T(page, 'mod.report.done')).toBeVisible()
    expect(mock.callsTo('POST', '/reports').at(-1).body).toMatchObject({ target_type: 'photo', target_id: photo.id, reason: 'inappropriate' })
    await T(page, 'mod.report.close').click()
    await page.keyboard.press('Escape')
  })

  await step('P44.06', 'Profil de Bruno : masquer, confirmer, démasquer', async () => {
    await page.goto(`/utilisateurs/${bruno.id}`)
    await T(page, 'user.more').click()
    await T(page, 'user.block').click()
    await T(page, 'mod.block.confirm').click()
    await expect(T(page, 'user.blocked')).toBeVisible()
    await expect(T(page, 'user.unblock')).toBeVisible()
  })

  await step('P44.07', 'Lignes de Bruno masquées, nids visibles', async () => {
    await page.goto(`/observations/${target.id}`)
    await expect(T(page, 'panel.author_hidden')).toBeVisible()
    await expect(T(page, 'panel.notes')).toHaveCount(0)
    await expect(T(page, 'panel.tab.media')).toHaveCount(0)
  })

  await step('P44.08', 'Mes signalements', async () => {
    await page.goto('/compte/signalements')
    const rows = page.locator('[data-testid^="account.reports.row."]:not([data-testid$=".status"])')
    await expect(rows.first()).toBeVisible()
    await expect(page.locator('[data-testid$=".status"]').first()).toContainText(/En cours d’examen|Mesure prise|Sans suite/)
  })

  await step('P44.09', 'Utilisateurs masqués : ne plus masquer', async () => {
    await page.goto('/compte/masques')
    await T(page, `account.blocked.row.${bruno.id}.unblock`).click()
    await expect(T(page, 'account.blocked.empty')).toBeVisible()
    expect(alice.blocked).toEqual([])
  })

  await step('P44.10', 'Son propre profil : ni signaler ni masquer', async () => {
    await page.goto(`/utilisateurs/${alice.id}`)
    await expect(T(page, 'user.screen')).toBeVisible()
    await expect(T(page, 'user.report')).toHaveCount(0)
    await expect(T(page, 'user.block')).toHaveCount(0)
  })

  await step('P44.11', 'Itinéraire et envoi au téléphone', async () => {
    await page.goto(`/observations/${target.id}`)
    const popup = context.waitForEvent('page')
    await T(page, 'panel.directions').click()
    const tab = await popup
    expect(tab.url()).toContain('openstreetmap.org/directions')
    expect(tab.url()).toContain(String(target.lat).slice(0, 6))
    await tab.close()
    await T(page, 'panel.more').click()
    await T(page, 'panel.send_to_phone').click()
    await expect(T(page, 'panel.qr')).toBeVisible()
    await page.keyboard.press('Escape')
  })

  await step('P44.12', 'Observation sensible d’autrui : position exacte, itinéraire et notes visibles', async () => {
    expect(sensitive.notes?.trim()).toBeTruthy()
    await page.goto(`/observations/${sensitive.id}`)
    await expect(T(page, 'panel.directions')).toBeVisible()
    await expect(T(page, 'panel.copy_coordinates')).toBeVisible()
    await expect(T(page, 'panel.notes')).toContainText(sensitive.notes!)
    const popup = page.waitForEvent('popup')
    await T(page, 'panel.directions').click()
    const tab = await popup
    expect(tab.url()).toContain(`${sensitive.lat.toFixed(5)},${sensitive.lon.toFixed(5)}`)
    await tab.close()
  })
})

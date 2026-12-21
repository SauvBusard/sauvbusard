import { test, expect, T, signIn } from './support/mock'

test('P44 Signaler et masquer un utilisateur @web-mock', async ({ page, mock, step }) => {
  const bruno = mock.state.users.find((u: { key: string }) => u.key === 'bruno')
  const target = mock.state.observations.find((o: { author_id: string; deleted_at: string | null }) => o.author_id === bruno.id && !o.deleted_at)
  const reportsBefore = mock.state.reports.length

  await step('P44.03', 'Signaler une observation d’autrui : motif obligatoire', async () => {
    await signIn(page, 'obs_alice', { next: `/observations/${target.id}` })
    await T(page, 'panel.more').click()
    await T(page, 'panel.report').click()
    await expect(T(page, 'mod.report.dialog')).toBeVisible()
    await expect(T(page, 'mod.report.submit')).toBeDisabled()
    await T(page, 'mod.report.reason.false_data').check()
    await expect(T(page, 'mod.report.submit')).toBeEnabled()
  })

  await step('P44.04', 'Commentaire compté, envoi, confirmation', async () => {
    await T(page, 'mod.report.comment').fill('Espèce incohérente.')
    await expect(T(page, 'mod.report.comment.counter')).toContainText('19/')
    await T(page, 'mod.report.submit').click()
    await expect(T(page, 'mod.report.done')).toBeVisible()
    expect(mock.state.reports.length).toBe(reportsBefore + 1)
    expect(mock.callsTo('POST', '/reports').at(-1).body).toMatchObject({ target_type: 'observation', target_id: target.id, reason: 'false_data' })
  })

  await step('P44.05', 'Masquer aussi l’utilisateur depuis la confirmation', async () => {
    await T(page, 'mod.report.block_too').click()
    await expect(T(page, 'mod.report.block_too')).toContainText('Utilisateur masqué')
    expect(mock.callsTo('PUT', `/me/blocks/${bruno.id}`).length).toBe(1)
    await T(page, 'mod.report.close').click()
    await expect(T(page, 'mod.report.dialog')).toBeHidden()
  })

  await step('P44.06', 'Masquage : la fiche de Bruno est restreinte', async () => {
    await page.goto(`/observations/${target.id}`)
    await expect(T(page, 'topbar.account')).toBeVisible()
    await expect(page.getByText('Utilisateur masqué').first()).toBeVisible()
  })
})

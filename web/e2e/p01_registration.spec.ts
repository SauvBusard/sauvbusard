import { test, expect } from './support/step'
import { byKey, typeInto } from './support/flutter'
import { password } from './support/seed'

test('P01 Inscription et consentement @web-app', async ({ page, step }) => {
  const run = Date.now().toString(36)
  const email = `qa_${run}@example.test`
  const pseudonym = `qa_${run}`

  await step('P01.01', 'Lancer l\'app', async () => {
    await page.goto('/')
    await expect(byKey(page, 'auth.login.screen')).toBeVisible({ timeout: 30_000 })
  })
  await step('P01.02', 'Appuyer « Créer un compte »', async () => {
    await byKey(page, 'auth.login.to_register').click()
    await expect(byKey(page, 'auth.register.screen')).toBeVisible()
  })
  await step('P01.03', 'Mot de passe trop court', async () => {
    await typeInto(page, 'auth.register.email', email)
    await typeInto(page, 'auth.register.pseudonym', pseudonym)
    await typeInto(page, 'auth.register.password', 'court')
    await expect(byKey(page, 'auth.register.password')).toContainText('10 caractères minimum')
    await expect(byKey(page, 'auth.register.submit')).toBeDisabled()
  })
  await step('P01.04', 'Mot de passe valide', async () => {
    await typeInto(page, 'auth.register.password', password)
    await expect(byKey(page, 'auth.register.password')).not.toContainText('10 caractères minimum')
    await expect(byKey(page, 'auth.register.submit')).toBeDisabled()
  })
  await step('P01.05', 'Politique de confidentialité', async () => {
    await byKey(page, 'auth.register.policy_link').click()
    await expect(byKey(page, 'privacy.policy.version')).toBeVisible()
    await expect(byKey(page, 'privacy.policy.version')).toContainText(/\d{4}-\d{2}-\d{2}/)
  })
  await step('P01.06', 'Revenir et cocher le consentement', async () => {
    await page.goBack()
    await expect(byKey(page, 'auth.register.screen')).toBeVisible()
    await byKey(page, 'auth.register.consent').click()
    await expect(byKey(page, 'auth.register.submit')).toBeEnabled()
  })
  await step('P01.07', 'Créer le compte', async () => {
    await byKey(page, 'auth.register.submit').click()
    await expect(byKey(page, 'shell.nav.map')).toBeVisible({ timeout: 20_000 })
  })
  await step('P01.08', 'Se déconnecter puis réinscrire le même pseudonyme', async () => {
    await byKey(page, 'shell.nav.settings').click()
    await byKey(page, 'settings.logout').click()
    await expect(byKey(page, 'auth.login.screen')).toBeVisible()
    await byKey(page, 'auth.login.to_register').click()
    await typeInto(page, 'auth.register.email', `qa_${run}_bis@example.test`)
    await typeInto(page, 'auth.register.pseudonym', pseudonym)
    await typeInto(page, 'auth.register.password', password)
    await byKey(page, 'auth.register.consent').click()
    await byKey(page, 'auth.register.submit').click()
    await expect(byKey(page, 'auth.error')).toContainText('Ce pseudonyme est déjà pris')
  })
})

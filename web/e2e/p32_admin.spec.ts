import type { Page } from '@playwright/test'
import { test, expect, T, TOTP, PASSWORD, signIn } from './support/mock'
import { download, readText } from './support/web'

const userOf = (mock: { state: { users: { key: string; id: string; pseudonym: string }[] } }, key: string) => mock.state.users.find((u) => u.key === key)!

async function logout(page: Page) {
  await T(page, 'topbar.account').click()
  await T(page, 'account.logout').click()
  await expect(T(page, 'auth.login.screen')).toBeVisible()
}

test('P32 Administration @web-mock', async ({ page, mock, step }) => {
  test.setTimeout(240_000)
  const batches = () => mock.callsTo('POST', '/batch')

  await step('P32.01', 'Sans session puis observateur', async () => {
    await page.goto('/admin')
    await expect(page).toHaveURL(/\/connexion\?suite=%2Fadmin/)
    await signIn(page, 'obs_alice')
    await page.goto('/admin')
    await expect(T(page, 'admin.forbidden')).toBeVisible()
    await expect(T(page, 'admin.forbidden')).toContainText('Accès réservé aux administrateurs')
    await expect(T(page, 'sidebar.group.admin')).toHaveCount(0)
  })

  await step('P32.02', 'Connexion admin_dan avec TOTP', async () => {
    await logout(page)
    await signIn(page, 'admin_dan', { code: TOTP })
    await page.goto('/admin')
    await expect(T(page, 'admin.summary.pending')).toContainText(/\d+/)
    const pending = (await T(page, 'admin.summary.pending').innerText()).match(/\d+/)![0]
    expect(Number(pending)).toBeGreaterThanOrEqual(3)
    await expect(T(page, 'admin.summary.storage')).toBeVisible()
    await expect(T(page, 'admin.summary.health')).toBeVisible()
    await expect(T(page, 'sidebar.count.approvals')).toBeVisible()
    await expect(T(page, 'admin.summary.last_export')).toHaveText(/^Dernier export des données : \d{2}\/\d{2} à \d{2}:\d{2}$/)
    const events = T(page, 'admin.summary.events')
    await expect(events).toContainText(/\d{2}\/\d{2}\/\d{4}/)
    expect(await events.innerText()).not.toMatch(/\b[0-9a-f]{8}\b/)
    const stamps = await events.locator('li .when').allInnerTexts()
    const asDate = (t: string) => { const [d, m, y] = t.slice(0, 10).split('/'); return `${y}${m}${d}${t.slice(11)}` }
    expect(stamps.map(asDate)).toEqual([...stamps.map(asDate)].sort().reverse())
  })

  const target = userOf(mock, 'attente2')
  await step('P32.03', 'Validation au clavier', async () => {
    await T(page, 'admin.nav.approvals').click()
    const row = T(page, `admin.approvals.row.${target.id}`)
    await expect(row).toBeVisible()
    await expect(row).toContainText('Ornithologue amateur')
    await expect(T(page, `admin.approvals.name.${target.id}`)).toHaveText('Yanis Imaginaire')
    await expect(T(page, `admin.approvals.email.${target.id}`)).toHaveCount(0)
    await expect(T(page, `admin.approvals.approve.${target.id}`)).toBeInViewport({ ratio: 1 })
    await expect(T(page, `admin.approvals.more.${target.id}`)).toBeInViewport({ ratio: 1 })
    await T(page, `admin.approvals.open.${target.id}`).click()
    await expect(page).toHaveURL(/\/admin\/validations/)
    await expect(T(page, 'admin.approvals.fiche')).toBeVisible()
    await expect(T(page, 'admin.user.email')).toHaveText('yanis.imaginaire@example.test')
    await expect(row).toBeVisible()
    await T(page, 'panel.close').click()
    await expect(T(page, 'admin.approvals.fiche')).toHaveCount(0)
    await page.locator('[data-testid^="admin.approvals.row."]').first().focus()
    const isActive = () => row.evaluate((e) => e.hasAttribute('data-active') || e === document.activeElement || e.contains(document.activeElement))
    for (let i = 0; i < 10 && !(await isActive()); i++) await page.keyboard.press('j')
    expect(await isActive()).toBe(true)
    await page.keyboard.press('a')
    await expect(row).toHaveCount(0)
    expect(target && mock.state.users.find((u: { id: string }) => u.id === target.id).status).toBe('active')
    await expect(page.locator('[data-testid^="admin.approvals.row."]:focus, [data-testid^="admin.approvals.row."][data-active]').first()).toBeVisible()
  })

  const refused = userOf(mock, 'attente')
  await step('P32.04', 'Refus avec motif', async () => {
    const row = T(page, `admin.approvals.row.${refused.id}`)
    await T(page, `admin.approvals.more.${refused.id}`).click()
    await expect(T(page, 'admin.approvals.menu')).toBeVisible()
    await page.keyboard.press('Escape')
    await expect(T(page, 'admin.approvals.menu')).toHaveCount(0)
    await expect(T(page, `admin.approvals.more.${refused.id}`)).toBeFocused()
    await T(page, `admin.approvals.more.${refused.id}`).click()
    await T(page, `admin.approvals.reject.${refused.id}`).click()
    await expect(T(page, 'admin.confirm.dialog')).toContainText('Refuser la demande de @obs_attente')
    await T(page, 'admin.approvals.motif.expired').click()
    await expect(T(page, 'admin.approvals.reason')).toHaveValue('Carte expirée')
    await T(page, 'admin.approvals.reason').fill('')
    await expect(T(page, 'admin.confirm.dialog')).toContainText('La personne verra ce motif et pourra corriger puis renvoyer sa demande.')
    await expect(T(page, 'admin.confirm')).toBeDisabled()
    await T(page, 'admin.approvals.reason').fill('   ')
    await expect(T(page, 'admin.confirm')).toBeDisabled()
    await T(page, 'admin.approvals.reason').fill('Doublon')
    await expect(T(page, 'admin.confirm')).toBeEnabled()
    await T(page, 'admin.confirm').click()
    await expect(row).toHaveCount(0)
    const u = mock.state.users.find((x: { id: string }) => x.id === refused.id)
    expect(u.status).toBe('rejected')
    expect(u.status_reason).toBe('Doublon')
  })

  await step('P32.04b', 'Identité visible des administrateurs : recherche par prénom, fiche', async () => {
    await T(page, 'admin.nav.users').click()
    await T(page, 'admin.users.search').fill('Nina')
    await T(page, `admin.users.row.${refused.id}`).click()
    await expect(T(page, 'admin.user.first_name')).toHaveText('Nina')
    await expect(T(page, 'admin.user.last_name')).toHaveText('Exemple')
    await expect(T(page, 'admin.user.email')).toHaveText('nina.exemple@example.test')
    await expect(T(page, 'admin.user.status')).toContainText('Refusé')
  })

  const bruno = userOf(mock, 'bruno')
  await step('P32.05', 'Suspendre puis réactiver Bruno', async () => {
    await T(page, 'admin.nav.users').click()
    await T(page, 'admin.users.search').fill('obs_bruno')
    const seen = T(page, `admin.users.row.${bruno.id}`).locator('.when').first()
    await expect(seen).not.toHaveText(/\d{2}\/\d{2}\/\d{4}/)
    await expect(seen).toHaveAttribute('title', /\d{2}\/\d{2}\/\d{4}/)
    await T(page, `admin.users.row.${bruno.id}`).click()
    await expect(T(page, 'admin.user.panel')).toBeVisible()
    await expect(T(page, 'admin.user.email')).toHaveText('Non renseigné')
    await T(page, 'admin.user.suspend').click()
    await T(page, 'admin.user.reason').fill('Test de suspension')
    await T(page, 'admin.confirm').click()
    await expect(T(page, 'admin.user.status')).toContainText('Suspendu')
    expect(mock.state.users.find((u: { id: string }) => u.id === bruno.id).status).toBe('suspended')
    await T(page, 'admin.user.reactivate').click()
    await expect(T(page, 'admin.user.status')).toContainText('Actif')
    expect(mock.state.users.find((u: { id: string }) => u.id === bruno.id).status).toBe('active')
  })

  await step('P32.06', 'Code de réinitialisation', async () => {
    await T(page, 'admin.user.reset_code').click()
    await expect(T(page, 'admin.user.reset_code.value')).toHaveText(/^[A-Z0-9]{5}-[A-Z0-9]{5}$/)
    const code = await T(page, 'admin.user.reset_code.value').innerText()
    await page.keyboard.press('Escape')
    await expect(T(page, 'admin.user.reset_code.value')).toBeHidden()
    expect(page.url()).not.toContain(code)
    expect(await page.evaluate(() => JSON.stringify([localStorage, sessionStorage, history.state]))).not.toContain(code)
    await expect.poll(() => page.content()).not.toContain(code)
  })

  await step('P32.07', 'Comptes inactifs en attente depuis plus de 14 jours', async () => {
    const stale = userOf(mock, 'attente_vieux')
    await T(page, 'admin.nav.dead').click()
    await T(page, 'admin.dead.filter.pending_stale').click()
    await expect(T(page, `admin.dead.row.${stale.id}`)).toBeVisible()
    await T(page, 'admin.dead.select_all').click()
    await T(page, 'admin.dead.bulk_delete').click()
    const count = (await T(page, 'admin.confirm.dialog').locator('h2').innerText()).match(/\d+/)![0]
    await T(page, 'admin.confirm.typed').fill(`effacer ${count}`)
    await T(page, 'admin.confirm').click()
    await expect(T(page, `admin.dead.row.${stale.id}`)).toHaveCount(0)
  })

  await step('P32.08', 'Stockage', async () => {
    await T(page, 'admin.nav.storage').click()
    await expect(T(page, 'admin.storage.total')).toBeVisible()
    await expect(T(page, 'admin.storage.cap')).toContainText('20')
    await expect(T(page, `admin.storage.user.${bruno.id}`)).toBeVisible()
  })

  await step('P32.09', 'État du serveur', async () => {
    await T(page, 'admin.nav.health').click()
    await expect(T(page, 'admin.health.version')).toBeVisible()
    await expect(T(page, 'admin.health.database')).toBeVisible()
    await expect(T(page, 'admin.health.store')).toBeVisible()
    await expect(T(page, 'admin.health.backup')).toBeVisible()
    await expect(page.getByText(/Relevé le \d{2}\/\d{2}\/\d{4} à \d{2}:\d{2}/)).toBeVisible()
  })

  await step('P32.10', 'Corbeille : restaurer, supprimer, lot', async () => {
    await T(page, 'admin.nav.trash').click()
    const rows = page.locator('[data-testid^="admin.trash.row."]')
    await expect(rows.first()).toBeVisible()
    const total = await rows.count()
    expect(total).toBeGreaterThanOrEqual(4)
    const testidOf = async (i: number) => (await rows.nth(i).getAttribute('data-testid'))!.replace('admin.trash.row.', '')
    const first = await testidOf(0)
    await T(page, `admin.trash.restore.${first}`).click()
    await expect(T(page, `admin.trash.row.${first}`)).toHaveCount(0)
    const second = await testidOf(0)
    await T(page, `admin.trash.purge.${second}`).click()
    await T(page, 'admin.confirm.typed').fill('PURGER')
    await T(page, 'admin.confirm').click()
    await expect(T(page, `admin.trash.row.${second}`)).toHaveCount(0)
    const a = await testidOf(0)
    const b = await testidOf(1)
    const before = batches().length
    await T(page, `admin.trash.select.${a}`).check()
    await T(page, `admin.trash.select.${b}`).check()
    await T(page, 'admin.trash.bulk_restore').click()
    await expect(T(page, `admin.trash.row.${a}`)).toHaveCount(0)
    await expect(T(page, `admin.trash.row.${b}`)).toHaveCount(0)
    expect(batches().length).toBe(before + 1)
  })

  await step('P32.11', 'Journal des actions', async () => {
    await T(page, 'admin.nav.audit').click()
    await expect(T(page, 'admin.audit.tab.events')).toBeVisible()
    await expect(T(page, 'admin.audit.row.0')).toContainText('admin_dan')
    await expect(T(page, 'admin.audit.row.0')).toContainText(/estaur/)
    await T(page, 'admin.audit.row.0').click()
    await expect(T(page, 'admin.audit.detail')).toBeVisible()
    await page.keyboard.press('Escape')
    const file = await download(page, () => T(page, 'admin.audit.export_csv').click())
    expect(file.name).toMatch(/^sauvbusard_[a-z0-9-]+_[a-z0-9-]+_\d{4}-\d{2}-\d{2}\.csv$/)
    expect(readText(file.path).split(/\r?\n/).length).toBeGreaterThan(2)
  })

  await step('P32.12', 'Rechargement : toujours connecté', async () => {
    await page.goto('/admin')
    await expect(T(page, 'admin.summary.pending')).toBeVisible()
  })

  await step('P32.15', 'Coquille plein écran, viewport court ou large, barre repliée ou dépliée', async () => {
    const routes = ['/carte', '/observations', '/corbeille', '/admin/corbeille', '/admin/journal']
    for (const [width, height] of [[1240, 455], [1280, 600], [1440, 900], [1920, 1080]]) {
      await page.setViewportSize({ width, height })
      for (const rail of [false, true]) {
        await page.evaluate((v) => localStorage.setItem('sb.u.sidebar', v), rail ? '1' : '0')
        for (const route of routes) {
          await page.goto(route)
          await expect(T(page, 'topbar.account')).toBeVisible()
          const nav = T(page, rail ? 'sidebar.rail' : 'sidebar')
          await expect(nav).toBeVisible()
          await page.evaluate(() => window.scrollTo(10_000, 10_000))
          const m = await page.evaluate(() => {
            const main = document.getElementById('contenu')!
            const shell = main.closest('.shell')!.getBoundingClientRect()
            const navs = document.querySelectorAll('nav[aria-label="Navigation principale"]')
            return {
              shell: [shell.x, shell.y, shell.width, shell.height],
              page: [document.documentElement.scrollWidth, document.documentElement.scrollHeight],
              scroll: [window.scrollX, window.scrollY],
              mains: document.querySelectorAll('#contenu').length,
              navs: navs.length,
              navRight: navs[0]!.getBoundingClientRect().right,
              mainLeft: main.getBoundingClientRect().left
            }
          })
          const where = `${route} ${width}×${height} ${rail ? 'repliée' : 'dépliée'}`
          expect(m.shell, where).toEqual([0, 0, width, height])
          expect(m.page, where).toEqual([width, height])
          expect(m.scroll, where).toEqual([0, 0])
          expect(m.mains, where).toBe(1)
          expect(m.navs, where).toBe(1)
          expect(m.mainLeft, where).toBe(m.navRight)
        }
      }
    }
    await page.evaluate(() => localStorage.removeItem('sb.u.sidebar'))
    await page.setViewportSize({ width: 1440, height: 900 })
  })

  await step('P32.15b', 'Barre latérale à 1440×900 : groupe Administration entier, Analyse repliée, bascule mémorisée', async () => {
    await page.evaluate(() => localStorage.removeItem('sb.u.sidebar.groups'))
    await page.goto('/admin/journal')
    const nav = T(page, 'sidebar')
    await expect(T(page, 'sidebar.group.admin.toggle')).toHaveAttribute('aria-expanded', 'true')
    await expect(T(page, 'sidebar.group.analysis.toggle')).toHaveAttribute('aria-expanded', 'false')
    await expect(T(page, 'admin.nav.home')).toContainText('Vue d’ensemble')
    await expect(T(page, 'admin.nav.trash')).toContainText('Corbeille de l’association')
    for (const id of ['admin.nav.home', 'admin.nav.users', 'admin.nav.messages', 'admin.nav.health', 'admin.nav.trash', 'admin.nav.audit', 'admin.nav.versions']) {
      await expect(T(page, id)).toBeInViewport({ ratio: 1 })
    }
    expect(await nav.locator('h2').first().evaluate((el) => parseFloat(getComputedStyle(el).fontSize))).toBeGreaterThanOrEqual(12)
    await T(page, 'sidebar.group.analysis.toggle').click()
    await expect(T(page, 'sidebar.item.analysis')).toBeVisible()
    await page.reload()
    await expect(T(page, 'sidebar.group.analysis.toggle')).toHaveAttribute('aria-expanded', 'true')
    await T(page, 'sidebar.group.analysis.toggle').click()
    await page.evaluate(() => localStorage.removeItem('sb.u.sidebar.groups'))
  })

  await step('P32.13', 'Déconnexion', async () => {
    await logout(page)
    expect(mock.user).toBeNull()
  })

  await step('P32.14', 'Ancienne adresse /admin/approvals', async () => {
    await signIn(page, 'admin_dan', { code: TOTP })
    await page.goto('/admin/approvals')
    await expect(page).toHaveURL(/\/admin\/validations/)
    expect(PASSWORD).toBeTruthy()
  })

  await step('P32.16', 'Compte refusé : motif, demande corrigée et renvoyée', async () => {
    await logout(page)
    await signIn(page, 'obs_attente')
    await expect(T(page, 'gate.rejected')).toBeVisible()
    await expect(T(page, 'gate.rejected.reason')).toHaveText('Doublon')
    await T(page, 'gate.rejected.resubmit').click()
    await expect(T(page, 'auth.resubmit.first_name')).toHaveValue('Nina')
    await expect(T(page, 'auth.resubmit.email')).toHaveValue('nina.exemple@example.test')
    await T(page, 'auth.resubmit.email').fill('yanis.imaginaire@example.test')
    await T(page, 'auth.resubmit.submit').click()
    await expect(T(page, 'auth.resubmit.screen')).toContainText('Cette adresse e-mail est déjà utilisée par un autre compte.')
    await T(page, 'auth.resubmit.email').fill('nina.exemple2@example.test')
    await T(page, 'auth.resubmit.note').fill('Je ne suis pas un doublon : nouveau compte après un changement de téléphone.')
    await T(page, 'auth.resubmit.submit').click()
    await expect(T(page, 'gate.pending')).toBeVisible()
    await expect(T(page, 'gate.pending.resubmitted')).toHaveText('Demande renvoyée. Un administrateur va l’examiner.')
    const u = mock.state.users.find((x: { id: string }) => x.id === refused.id)
    expect(u).toMatchObject({ status: 'pending', status_reason: null, email: 'nina.exemple2@example.test' })
    expect(u.resubmitted_at).toBeTruthy()
  })

  await step('P32.17', 'Demande renvoyée : signalée dans la file de validation', async () => {
    await logout(page)
    await signIn(page, 'admin_dan', { code: TOTP })
    await page.goto('/admin/validations')
    await expect(T(page, `admin.approvals.resubmitted.${refused.id}`)).toHaveText('Demande renvoyée')
    await T(page, `admin.approvals.open.${refused.id}`).click()
    await expect(T(page, 'admin.approvals.fiche')).toBeVisible()
    await expect(T(page, 'admin.user.resubmitted')).toContainText('Demande renvoyée le')
  })
})

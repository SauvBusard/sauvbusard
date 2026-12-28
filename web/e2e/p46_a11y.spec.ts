import { test, expect, T, PASSWORD, TOTP, signIn } from './support/mock'

const ratio = (a: number[], b: number[]) => {
  const lum = ([r, g, bl]: number[]) => {
    const c = [r, g, bl].map((v) => {
      const s = v / 255
      return s <= 0.03928 ? s / 12.92 : ((s + 0.055) / 1.055) ** 2.4
    })
    return 0.2126 * c[0] + 0.7152 * c[1] + 0.0722 * c[2]
  }
  const [hi, lo] = [lum(a), lum(b)].sort((x, y) => y - x)
  return (hi + 0.05) / (lo + 0.05)
}

test('P46 Clavier seul, accessibilité, largeurs, thème @web-mock', async ({ page, mock, step }) => {
  const alice = mock.state.users.find((u: { key: string }) => u.key === 'alice')
  const mine = () => mock.state.observations.filter((o: { author_id: string; deleted_at: string | null }) => o.author_id === alice.id && !o.deleted_at)
  const noOverflow = async () => expect.poll(() => page.evaluate(() => document.documentElement.scrollWidth <= document.documentElement.clientWidth)).toBe(true)

  await step('P46.01', 'Connexion au clavier seul, lien d’évitement', async () => {
    await page.goto('/connexion')
    await T(page, 'auth.login.login').focus()
    await page.keyboard.type('obs_alice')
    await page.keyboard.press('Tab')
    await page.keyboard.type(PASSWORD)
    await page.keyboard.press('Enter')
    await expect(T(page, 'topbar.account')).toBeVisible()
    await page.goto('/observations')
    await page.keyboard.press('Tab')
    await expect(T(page, 'topbar.skip_link')).toBeFocused()
    await expect(T(page, 'topbar.skip_link')).toBeVisible()
  })

  await step('P46.02', 'g o, j, Entrée, e, effectif, Ctrl+Entrée, Échap', async () => {
    await page.goto('/carte')
    await expect(T(page, 'topbar.account')).toBeVisible()
    await page.locator('body').click({ position: { x: 700, y: 20 } })
    await page.keyboard.press('g')
    await page.keyboard.press('o')
    await expect(page).toHaveURL(/\/observations/)
    await page.goto('/observations?mes=1')
    await page.locator('[data-testid^="grid.row."]').first().focus()
    await page.keyboard.press('j')
    const id = await page.locator('[data-testid^="grid.row."][data-active]').first().getAttribute('data-row-id')
    await page.keyboard.press('Enter')
    await expect(T(page, 'panel.obs')).toBeVisible()
    await page.keyboard.press('e')
    await expect(page).toHaveURL(new RegExp(`/observations/${id}/modifier`))
    await page.locator('input[data-testid="entry.obs.count"], [data-testid="entry.obs.count"] input').first().fill('4')
    await page.keyboard.press('Control+Enter')
    await expect.poll(() => mock.state.observations.find((o: { id: string }) => o.id === id)?.count).toBe(4)
    await page.goto('/observations?mes=1')
    await page.locator(`[data-testid="grid.row.${id}"]`).focus()
    await page.keyboard.press('Enter')
    await expect(T(page, 'panel.obs')).toBeVisible()
    await page.keyboard.press('Escape')
    await expect(T(page, 'panel.obs')).toBeHidden()
    await expect(T(page, `grid.row.${id}`)).toBeFocused()
  })

  await step('P46.03', 'Dialogue de confirmation : focus piégé, Échap rend le focus', async () => {
    const o = mine()[0]
    o.deleted_at = new Date().toISOString()
    await page.goto('/corbeille')
    const purge = T(page, `trash.purge.${o.id}`)
    await purge.focus()
    await page.keyboard.press('Enter')
    await expect(T(page, 'confirm.dialog')).toBeVisible()
    for (let i = 0; i < 6; i++) {
      await page.keyboard.press('Tab')
      expect(await page.evaluate(() => document.activeElement === document.body || !!document.activeElement?.closest('dialog'))).toBe(true)
    }
    await page.keyboard.press('Escape')
    await expect(T(page, 'confirm.dialog')).toBeHidden()
    await expect(purge).toBeFocused()
    o.deleted_at = null
  })

  await step('P46.04', 'Mouvement réduit : transitions à 0 s', async () => {
    await page.emulateMedia({ reducedMotion: 'reduce' })
    await page.goto('/observations')
    await page.locator('[data-testid^="grid.row."]').first().click()
    await page.keyboard.press('Enter')
    await expect(T(page, 'panel.obs')).toBeVisible()
    const durations = await T(page, 'panel.obs').evaluate((el) => getComputedStyle(el).transitionDuration.split(',').map((d) => parseFloat(d)))
    expect(durations.every((d) => d === 0)).toBe(true)
    await page.emulateMedia({ reducedMotion: 'no-preference' })
  })

  await step('P46.05', 'Thème sombre : jetons de contraste et absence de débordement', async () => {
    await page.goto('/carte')
    await page.evaluate(() => document.documentElement.setAttribute('data-theme', 'dark'))
    const tokens = await page.evaluate(() => {
      const probe = document.createElement('span')
      document.body.append(probe)
      const rgb = (v: string) => {
        probe.style.color = `var(${v})`
        return getComputedStyle(probe).color.match(/\d+(\.\d+)?/g)!.slice(0, 3).map(Number)
      }
      const out = { text: rgb('--text'), muted: rgb('--text-muted'), surface: rgb('--surface'), bg: rgb('--bg') }
      probe.remove()
      return out
    })
    expect(ratio(tokens.text, tokens.surface)).toBeGreaterThanOrEqual(4.5)
    expect(ratio(tokens.muted, tokens.surface)).toBeGreaterThanOrEqual(4.5)
    await noOverflow()
    await page.evaluate(() => document.documentElement.setAttribute('data-theme', 'light'))
  })

  await step('P46.06', '1024 px : rail, modes carte / tableau / les deux', async () => {
    await page.setViewportSize({ width: 1024, height: 768 })
    await page.goto('/carte')
    await expect(T(page, 'sidebar.rail')).toBeVisible()
    for (const mode of ['map', 'both', 'table']) {
      await T(page, `ws.split.mode.${mode}`).click()
      await expect(T(page, `ws.split.mode.${mode}`)).toHaveAttribute('aria-pressed', 'true')
    }
    await noOverflow()
  })

  await step('P46.07', '390 px : bandeau mobile et écran trop étroit', async () => {
    await page.setViewportSize({ width: 390, height: 844 })
    await page.goto('/carte')
    await expect(T(page, 'gate.narrow')).toBeVisible()
    await expect(T(page, 'gate.narrow')).toContainText('Pour le terrain, utilisez l’application mobile')
    await expect(T(page, 'gate.narrow.install')).toHaveAttribute('href', /\/$/)
    await T(page, 'gate.narrow.continue').click()
    await expect(T(page, 'gate.narrow')).toBeHidden()
    await expect(T(page, 'banner.mobile_apps')).toHaveCount(0)
  })

  await step('P46.08', '390 px : administrateur, validations', async () => {
    await page.setViewportSize({ width: 1440, height: 900 })
    await page.goto('/carte')
    await T(page, 'topbar.account').click()
    await T(page, 'account.logout').click()
    await expect(T(page, 'auth.login.screen')).toBeVisible()
    await signIn(page, 'admin_dan', { code: TOTP, next: '/admin/validations' })
    await page.setViewportSize({ width: 390, height: 844 })
    await page.reload()
    const gate = T(page, 'gate.narrow.continue')
    if (await gate.isVisible()) await gate.click()
    await expect(page.locator('[data-testid^="admin.approvals.row."]').first()).toBeVisible()
    await noOverflow()
  })

  await step('P46.09', 'Zoom 200 % : /connexion et /compte sans défilement horizontal', async () => {
    await page.setViewportSize({ width: 720, height: 450 })
    for (const path of ['/compte', '/connexion']) {
      await page.goto(path)
      await expect(page.locator('main, [role=main]').first()).toBeVisible()
      await noOverflow()
    }
    await page.setViewportSize({ width: 1440, height: 900 })
  })

  await step('P46.10', 'Arbre d’accessibilité de /observations', async () => {
    await page.goto('/observations')
    await expect(page.locator('[data-testid^="grid.row."]').first()).toBeVisible()
    const snapshot = await page.locator('body').ariaSnapshot()
    for (const role of ['navigation', 'banner', 'main']) expect(snapshot).toContain(`- ${role}`)
    await expect(T(page, 'grid')).toHaveAttribute('aria-rowcount', /\d+/)
    const unnamed = await page.locator('button, a[href], input, select, textarea, [role=button]').evaluateAll((els) =>
      els.filter((el) => {
        const e = el as HTMLElement
        if (e.hidden || e.getAttribute('aria-hidden') === 'true' || (e as HTMLInputElement).type === 'hidden') return false
        if (e.offsetParent === null && getComputedStyle(e).position !== 'fixed') return false
        const label = e.getAttribute('aria-label') || e.getAttribute('aria-labelledby') || e.getAttribute('title') || e.textContent?.trim() || (e as HTMLInputElement).labels?.length || e.getAttribute('placeholder')
        return !label
      }).map((e) => e.outerHTML.slice(0, 100))
    )
    expect(unnamed).toEqual([])
  })

  await step('P46.11', 'e pressé pendant le chargement de la fiche : la modification s’ouvre dès qu’elle est prête', async () => {
    let release: () => void = () => {}
    const gate = new Promise<void>((resolve) => (release = resolve))
    const held = /\/api\/v1\/observations\/[^/?]+$/
    await page.route(held, async (route) => {
      await gate
      await route.fallback()
    })
    await page.goto('/observations?mes=1')
    await page.locator('[data-testid^="grid.row."]').first().focus()
    const id = await page.locator('[data-testid^="grid.row."]').first().getAttribute('data-row-id')
    await page.keyboard.press('Enter')
    await expect(T(page, 'panel.obs')).toBeVisible()
    await page.keyboard.press('e')
    await expect(page).not.toHaveURL(/modifier/)
    release()
    await expect(page).toHaveURL(new RegExp(`/observations/${id}/modifier`))
    await page.unroute(held)
  })

  await step('P46.12', 'Aide « ? » et glossaire : contrastes clair et sombre, 390 px, 200 %', async () => {
    const rgb = (text: string) => (text.match(/\d+(\.\d+)?/g) ?? []).slice(0, 3).map(Number)
    const contrast = async () => {
      const pair = await T(page, 'glossary.popover').evaluate((el) => ({ bg: getComputedStyle(el).backgroundColor, fg: getComputedStyle(el.querySelector('p')!).color }))
      expect(ratio(rgb(pair.fg), rgb(pair.bg))).toBeGreaterThanOrEqual(4.5)
    }
    const open = async () => {
      await page.goto('/nids/nouveau')
      await expect(T(page, 'glossary.help.nest_type').or(T(page, 'gate.narrow'))).toBeVisible()
      if (await T(page, 'gate.narrow').isVisible()) await T(page, 'gate.narrow.continue').click()
      await T(page, 'glossary.help.nest_type').click()
      await expect(T(page, 'glossary.popover')).toBeVisible()
    }
    await page.setViewportSize({ width: 1440, height: 900 })
    await open()
    await contrast()
    await page.evaluate(() => document.documentElement.setAttribute('data-theme', 'dark'))
    await contrast()
    await page.evaluate(() => document.documentElement.removeAttribute('data-theme'))
    await page.setViewportSize({ width: 390, height: 844 })
    await open()
    const box = (await T(page, 'glossary.popover').boundingBox())!
    expect(box.x).toBeGreaterThanOrEqual(0)
    expect(box.x + box.width).toBeLessThanOrEqual(390)
    await page.keyboard.press('Escape')
    await noOverflow()
    await page.goto('/glossaire')
    await expect(T(page, 'glossary.screen')).toBeVisible()
    await noOverflow()
    await page.setViewportSize({ width: 720, height: 450 })
    await page.goto('/glossaire')
    await expect(T(page, 'glossary.screen')).toBeVisible()
    await noOverflow()
    await page.setViewportSize({ width: 1440, height: 900 })
  })
})

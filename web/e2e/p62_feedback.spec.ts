import type { Page } from '@playwright/test'
import { test, expect } from './support/step'
import { tid } from './support/web'
import { login } from './support/real'

const repo = process.env.VITE_CODE_URL ?? 'https://github.com/SauvBusard/sauvbusard'

async function stubOpen(page: Page): Promise<void> {
  await page.evaluate(() => {
    const w = window as unknown as { __opened: string[] }
    w.__opened = []
    window.open = ((url: string) => {
      w.__opened.push(String(url))
      return {} as Window
    }) as typeof window.open
  })
}

const opened = (page: Page) => page.evaluate(() => (window as unknown as { __opened: string[] }).__opened)

async function openFromHelp(page: Page): Promise<void> {
  await tid(page, 'sidebar.help').click()
  await expect(tid(page, 'onboarding.dialog')).toBeVisible()
  await tid(page, 'feedback.open').click()
  await expect(tid(page, 'feedback.dialog')).toBeVisible()
}

test('P62 Signaler un problème ou donner un avis @web', async ({ page, step }) => {
  test.setTimeout(240_000)

  await step('P62.01', 'Aide et tutoriels : entrée « Signaler un problème ou donner un avis », notice avant de quitter le site', async () => {
    await login(page, 'obs_alice', { next: '/carte' })
    await expect(tid(page, 'topbar.account')).toBeVisible()
    await stubOpen(page)
    await openFromHelp(page)
    await expect(tid(page, 'feedback.category.bug')).toBeChecked()
    const notice = tid(page, 'feedback.public_notice')
    for (const part of ['Il sera public', 'ni noms, ni lieux précis, ni position de nid', 'localiser un nid']) await expect(notice).toContainText(part)
  })

  await step('P62.02', 'Sans description rien ne s’ouvre', async () => {
    await tid(page, 'feedback.send').click()
    await expect(tid(page, 'feedback.error')).toBeVisible()
    expect(await opened(page)).toEqual([])
  })

  await step('P62.03', 'Bug : GitHub s’ouvre avec un ticket prérempli sans donnée personnelle', async () => {
    await tid(page, 'feedback.description').fill('La carte reste blanche près de 48.69214, 6.18432 au nid 26CP10175A, vu par obs_alice')
    await tid(page, 'feedback.steps').fill('Ouvrir la carte puis zoomer')
    await tid(page, 'feedback.send').click()
    await expect(tid(page, 'feedback.dialog')).toBeHidden()
    const [target] = await opened(page)
    const url = new URL(target!)
    expect(url.origin + url.pathname).toBe(`${repo}/issues/new`)
    expect(url.searchParams.get('labels')).toBe('feedback,bug,site')
    expect(url.searchParams.get('title')).toMatch(/^\[site\] Bug : La carte reste blanche/)
    const body = url.searchParams.get('body') ?? ''
    for (const part of ['Ouvrir la carte puis zoomer', '- Type : bug', '- Version : ', '- Plateforme : web ', '- Écran : /carte']) expect(body).toContain(part)
    for (const leak of ['48.69214', '6.18432', '26CP10175A', 'obs_alice']) expect(target).not.toContain(leak)
    expect(target!.length).toBeLessThanOrEqual(6000)
  })

  await step('P62.04', 'Idée : étiquette enhancement', async () => {
    await openFromHelp(page)
    await tid(page, 'feedback.category.idea').check()
    await tid(page, 'feedback.description').fill('Pouvoir filtrer la carte par commune')
    await tid(page, 'feedback.send').click()
    const url = new URL((await opened(page)).at(-1)!)
    expect(url.searchParams.get('labels')).toBe('feedback,enhancement,site')
    expect(url.searchParams.get('title')).toMatch(/^\[site\] Idée ou amélioration : Pouvoir filtrer/)
  })

  await step('P62.05', 'Ctrl+K, « signaler » : la fenêtre s’ouvre vide', async () => {
    await page.keyboard.press('Control+k')
    await expect(tid(page, 'palette.dialog')).toBeVisible()
    await tid(page, 'palette.input').pressSequentially('signaler')
    await tid(page, 'palette.action.feedback').click()
    await expect(tid(page, 'feedback.dialog')).toBeVisible()
    await expect(tid(page, 'feedback.description')).toHaveValue('')
  })
})

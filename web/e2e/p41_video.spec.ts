import { tmpdir } from 'node:os'
import { join } from 'node:path'
import { test, expect, T, signIn } from './support/mock'
import { makeClip } from './support/media'

test('P41 Vidéo au bureau @web-chrome', async ({ page, mock, step }) => {
  const clip = makeClip(join(tmpdir(), 'sauvbusard-qa-media'))
  const alice = mock.state.users.find((u: { key: string }) => u.key === 'alice')
  const target = mock.state.observations.find((o: { author_id: string; deleted_at: string | null }) => o.author_id === alice.id && !o.deleted_at)

  await step('P41.06', 'Vidéo de 45 s : frise de découpe de 30 s', async () => {
    await signIn(page, 'obs_alice', { next: `/observations/${target.id}/modifier` })
    await T(page, 'upload.dropzone').locator('input[type=file]').setInputFiles(clip)
    await expect(T(page, 'upload.video.trim')).toBeVisible({ timeout: 60_000 })
  })

  await step('P41.07', 'Début à 10 s, transcoder, enregistrer', async () => {
    const handle = T(page, 'upload.video.start')
    await handle.focus()
    await page.keyboard.press('Home')
    await page.keyboard.press('Shift+ArrowRight')
    await page.keyboard.press('Shift+ArrowRight')
    await expect(handle).toHaveAttribute('data-start', '10.00')
    await expect(handle).toHaveAttribute('aria-valuenow', '10')
    await T(page, 'upload.video.transcode').click()
    await expect(T(page, 'upload.item.0.duration')).toContainText('0:30', { timeout: 180_000 })
    await T(page, 'entry.obs.save').click()
    await expect.poll(() => mock.state.videos.filter((v: { status: string }) => v.status === 'ready').length, { timeout: 60_000 }).toBe(1)
    const video = mock.state.videos[0]
    expect(video.codec).toMatch(/^avc1\./)
    expect(video._probe.streams).toEqual(['video'])
    expect(Math.max(video.width, video.height)).toBeLessThanOrEqual(1920)
    expect(video.duration_ms).toBeGreaterThan(29_000)
    expect(video.duration_ms).toBeLessThanOrEqual(30_500)
  })

  await step('P41.08', 'Visionneuse : lecture, suivant, fermeture', async () => {
    await page.goto(`/observations/${target.id}`)
    await T(page, 'panel.video.0').click()
    await expect(T(page, 'lightbox')).toBeVisible()
    await page.keyboard.press('Space')
    await expect(T(page, 'lightbox.video')).toBeVisible()
    await page.keyboard.press('ArrowRight')
    await page.keyboard.press('Escape')
    await expect(T(page, 'lightbox')).toBeHidden()
    await expect(T(page, 'panel.video.0')).toBeFocused()
  })
})

import { test, expect, T, signIn } from './support/mock'
import { makeMedia } from './support/media'
import { oddFile, renamedAsJpg } from './support/oddImages'
import { tmpdir } from 'node:os'
import { join } from 'node:path'

const dir = join(tmpdir(), 'sauvbusard-qa-media')

test('P41 Médias au bureau @web-mock', async ({ page, mock, step }) => {
  const media = makeMedia(dir)
  const alice = mock.state.users.find((u: { key: string }) => u.key === 'alice')
  const target = mock.state.observations.find((o: { id: string; author_id: string; deleted_at: string | null }) => o.author_id === alice.id && !o.deleted_at && !mock.state.photos.some((p: { observation_id: string }) => p.observation_id === o.id))
  let sof = false
  const drop = () => T(page, 'upload.dropzone').locator('input[type=file]')

  await step('P41.01', 'Modifier : déposer une photo, encodage puis taille', async () => {
    await signIn(page, 'obs_alice', { next: `/observations/${target.id}/modifier` })
    await drop().setInputFiles(media.jpg)
    await expect(T(page, 'upload.item.0')).toBeVisible()
    await expect(T(page, 'upload.item.0.status')).toContainText(/Kio/, { timeout: 60_000 })
    await expect(T(page, 'upload.item.0.status')).toContainText('Prêt')
  })

  await step('P41.02', 'Retoucher : rotation, recadrage, luminosité, valider', async () => {
    await T(page, 'upload.item.0.retouch').click()
    await expect(T(page, 'editor.screen')).toBeVisible()
    await expect(T(page, 'editor.preview')).toHaveAttribute('data-rotation', '0')
    await T(page, 'editor.rotate').click()
    await expect(T(page, 'editor.preview')).toHaveAttribute('data-rotation', '90')
    const crop = T(page, 'editor.crop')
    const box0 = (await crop.boundingBox())!
    await crop.focus()
    await page.keyboard.press('ArrowLeft')
    await page.keyboard.press('ArrowLeft')
    const box1 = (await crop.boundingBox())!
    expect(box1.x).not.toBe(box0.x)
    await T(page, 'editor.brightness').fill('20')
    await expect(T(page, 'editor.preview')).toHaveAttribute('data-brightness', '20')
    await T(page, 'editor.done').click()
    await expect(T(page, 'editor.screen')).toBeHidden()
    await expect(T(page, 'upload.item.0.status')).toContainText('Prêt', { timeout: 60_000 })
  })

  await step('P41.03', 'Enregistrer : JPEG progressif nettoyé, vignette cohérente', async () => {
    await T(page, 'entry.obs.save').click()
    await expect.poll(() => mock.state.photos.filter((p: { observation_id: string }) => p.observation_id === target.id).length).toBe(1)
    const photo = mock.state.photos.find((p: { observation_id: string }) => p.observation_id === target.id)
    const scan = (bytes: Buffer) => {
      const markers: number[] = []
      let size = { w: 0, h: 0 }
      let i = 2
      while (i < bytes.length - 4 && bytes[i] === 0xff) {
        const m = bytes[i + 1]
        markers.push(m)
        if (m === 0xc2 || m === 0xc0) size = { h: bytes.readUInt16BE(i + 5), w: bytes.readUInt16BE(i + 7) }
        if (m === 0xda) break
        i += 2 + bytes.readUInt16BE(i + 2)
      }
      return { markers, size }
    }
    const full = scan(photo._full as Buffer)
    expect((photo._full as Buffer).subarray(0, 2).toString('hex')).toBe('ffd8')
    expect(full.markers.filter((m) => m === 0xe0)).toHaveLength(1)
    for (const m of [0xe1, 0xe2, 0xfe]) expect(full.markers).not.toContain(m)
    expect(Math.max(full.size.w, full.size.h)).toBeLessThanOrEqual(2048)
    const thumb = scan(photo._thumb as Buffer)
    expect(Math.max(thumb.size.w, thumb.size.h)).toBeLessThanOrEqual(400)
    expect(thumb.size.w / thumb.size.h).toBeCloseTo(full.size.w / full.size.h, 1)
    await page.goto(`/observations/${target.id}`)
    await expect(T(page, 'panel.photo.0')).toBeVisible()
    sof = (photo._full as Buffer).includes(Buffer.from([0xff, 0xc2]))
  })

  await step('P41.03b', 'Le JPEG envoyé est progressif', async () => {
    expect(sof).toBe(true)
  })

  await step('P41.04', 'Photo floue : avertissement non bloquant', async () => {
    await page.goto(`/observations/${target.id}/modifier`)
    await drop().setInputFiles(media.blurry)
    await expect(T(page, 'upload.item.0.blur_warning')).toBeVisible({ timeout: 60_000 })
    await expect(T(page, 'upload.item.0.status')).toContainText('Prêt', { timeout: 60_000 })
  })

  await step('P41.05', 'HEIC refusé', async () => {
    test.skip(!media.heic, 'aucun encodeur HEIC local')
    await drop().setInputFiles(media.heic!)
    await expect(T(page, 'upload.item.1.error')).toContainText('Format HEIC non pris en charge par ce navigateur')
    await expect(T(page, 'upload.item.2')).toHaveCount(0)
  })

  await step('P41.09', 'Quitter pendant un envoi : confirmation du navigateur', async () => {
    const dialogs: string[] = []
    page.once('dialog', (d) => d.accept())
    await page.goto(`/observations/${target.id}/modifier`)
    page.once('dialog', async (d) => {
      dialogs.push(d.type())
      await d.dismiss()
    })
    await drop().setInputFiles(media.many[0])
    await T(page, 'sidebar.item.map').click()
    await expect.poll(() => dialogs).toEqual(['beforeunload'])
    await expect(page).toHaveURL(/modifier/)
  })

  await step('P41.10', 'Sept images : limite de six', async () => {
    page.on('dialog', (d) => d.accept())
    await page.goto(`/observations/${target.id}/modifier`)
    await drop().setInputFiles(media.many)
    await expect(T(page, 'upload.limit')).toContainText('6 photos maximum')
    await expect(page.locator('[data-testid^="upload.item."]:not([data-testid*=".status"]):not([data-testid*=".retouch"]):not([data-testid*=".remove"]):not([data-testid*=".progress"]):not([data-testid*=".error"]):not([data-testid*=".blur"]):not([data-testid*=".retry"]):not([data-testid*=".duration"])')).toHaveCount(6 - mock.state.photos.filter((p: { observation_id: string }) => p.observation_id === target.id).length)
  })

  await step('P41.11', 'Photothèque : mes médias, corbeille puis annuler', async () => {
    await page.goto('/medias')
    await expect(T(page, 'library.grid')).toBeVisible()
    await T(page, 'library.filter.mine').click()
    const first = page.locator('[data-testid^="library.select."]').first()
    await first.check()
    const count = await page.locator('[data-testid^="library.item."]').count()
    await T(page, 'library.trash').click()
    await expect(page.locator('[data-testid^="library.item."]')).toHaveCount(count - 1)
    await T(page, 'toast.undo').click()
    await expect(page.locator('[data-testid^="library.item."]')).toHaveCount(count)
  })

  await step('P41.12', 'Formats atypiques : PNG transparent, EXIF, CMYK acceptés ; PDF et fichier vide reconnus au contenu', async () => {
    await page.goto(`/observations/${target.id}/modifier`)
    await drop().setInputFiles([oddFile('png_alpha.png'), oddFile('exif_rotated.jpg'), oddFile('cmyk.jpg')])
    for (const i of [0, 1, 2]) await expect(T(page, `upload.item.${i}.status`)).toContainText('Prêt', { timeout: 60_000 })
    await drop().setInputFiles(renamedAsJpg(join(dir, 'odd'), 'document.pdf', 'carte.jpg'))
    await expect(T(page, 'upload.item.3.error')).toContainText('n’est pas une image')
    await drop().setInputFiles(renamedAsJpg(join(dir, 'odd'), 'empty.bin', 'vide.jpg'))
    await expect(T(page, 'upload.item.4.error')).toContainText('Le fichier est vide')
  })
})

import { test, expect } from './support/step'
import { tid } from './support/web'
import { call, token } from './support/card'
import { login } from './support/real'

async function observe(observedAt: string): Promise<string> {
  const id = crypto.randomUUID()
  const stamp = new Date(Date.now() - 60_000).toISOString()
  const res = await call('/observations', await token('obs_alice'), {
    method: 'POST',
    body: JSON.stringify({ id, created_at: stamp, updated_at: stamp, observed_at: observedAt, lat: 48.69012, lon: 6.18234, location_source: 'gps', species: 'cyaneus', sex: 'male', breeding_index: 0, tag_status: 'undefined', melanistic: false, count: 1, notes: '' }),
  })
  expect(res.status).toBe(201)
  return id
}

test('P72 Filtres de date : jours entiers à l’heure de Paris sur le serveur réel @web', async ({ page, step }) => {
  const afterMidnight = await observe('2026-06-09T22:30:00Z')
  const beforeMidnight = await observe('2026-06-09T21:30:00Z')
  const day = (d: string) => `/observations?mes=1&du=${d}&au=${d}`

  await step('P72.01', 'Une observation de 00 h 30 (heure de Paris) apparaît sous son jour', async () => {
    await login(page, 'obs_alice', { next: day('2026-06-10') })
    await expect(tid(page, `grid.row.${afterMidnight}`)).toBeVisible()
    await expect(tid(page, `grid.row.${beforeMidnight}`)).toHaveCount(0)
  })

  await step('P72.02', 'La veille garde l’observation de 23 h 30 et pas celle de 00 h 30', async () => {
    await page.goto(day('2026-06-09'))
    await expect(tid(page, `grid.row.${beforeMidnight}`)).toBeVisible()
    await expect(tid(page, `grid.row.${afterMidnight}`)).toHaveCount(0)
  })
})

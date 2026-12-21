import { readFileSync, existsSync } from 'node:fs'
import { dirname, join } from 'node:path'
import { fileURLToPath } from 'node:url'
import { Ajv2020 } from 'ajv/dist/2020.js'
import addFormats from 'ajv-formats'
import { parse } from 'yaml'
import { zoneOf } from './zones.mjs'

const here = dirname(fileURLToPath(import.meta.url))
const root = join(here, '..', '..')
const dataset = JSON.parse(readFileSync(join(here, 'dataset.json'), 'utf8'))
const ids = JSON.parse(readFileSync(join(here, 'ids.json'), 'utf8'))
const openapi = parse(readFileSync(join(root, 'docs', 'api', 'openapi.yaml'), 'utf8'))

const ajv = new Ajv2020({ strict: false, allErrors: true })
addFormats.default ? addFormats.default(ajv) : addFormats(ajv)
ajv.addSchema({ $id: 'openapi', components: openapi.components })

const errors = []
const fail = (msg) => errors.push(msg)

function check(schemaName, rows, collection) {
  const validate = ajv.getSchema(`openapi#/components/schemas/${schemaName}`)
  for (const row of rows) {
    const { author_id, ...rest } = row
    if (!validate(rest)) {
      for (const e of validate.errors) fail(`${collection} ${row.id ?? row.name}: ${e.instancePath || '/'} ${e.message}`)
    }
  }
}

check('ObservationInput', dataset.observations, 'observations')
check('NestInput', dataset.nests, 'nests')
check('NestVisitInput', dataset.nest_visits, 'nest_visits')
check('NestChickInput', dataset.nest_chicks, 'nest_chicks')
check('SectorInput', dataset.sectors, 'sectors')

const userIds = new Set(dataset.users.map((u) => u.id))
const nestIds = new Set(dataset.nests.map((n) => n.id))
const obsIds = new Set(dataset.observations.map((o) => o.id))
const all = [...dataset.users, ...dataset.sectors, ...dataset.observations, ...dataset.nests, ...dataset.nest_visits, ...dataset.nest_chicks]
if (new Set(all.map((r) => r.id)).size !== all.length) fail('duplicate ids')
for (const r of all) if (!/^[0-9a-f]{8}-[0-9a-f]{4}-7[0-9a-f]{3}-[89ab][0-9a-f]{3}-[0-9a-f]{12}$/.test(r.id)) fail(`not a UUIDv7: ${r.id}`)
for (const r of [...dataset.observations, ...dataset.nests, ...dataset.nest_visits, ...dataset.nest_chicks]) if (!userIds.has(r.author_id)) fail(`unknown author ${r.author_id}`)
for (const r of [...dataset.nest_visits, ...dataset.nest_chicks]) if (!nestIds.has(r.nest_id)) fail(`unknown nest ${r.nest_id}`)
for (const v of dataset.votes) if (!obsIds.has(v.observation_id) || !userIds.has(v.voter_id)) fail('dangling vote')
for (const e of dataset.endorsements) if (!userIds.has(e.user_id) || !userIds.has(e.endorser_id)) fail('dangling endorsement')
for (const s of dataset.sectors) for (const c of s.coordinator_ids) if (!userIds.has(c)) fail(`unknown coordinator ${c}`)
for (const u of dataset.users) {
  if (!u.email.endsWith('@example.test')) fail(`non fictitious email ${u.email}`)
  if (u.password !== 'Busard-QA-2026!') fail(`unexpected password for ${u.pseudonym}`)
}
for (const [name, value] of Object.entries(ids)) if (!all.some((r) => r.id === value)) fail(`ids.json entry without record: ${name}`)

const byPseudonym = (p) => dataset.users.find((u) => u.pseudonym === p).id
const countBy = (p) => dataset.observations.filter((o) => o.author_id === byPseudonym(p)).length
if (countBy('obs_alice') !== 6) fail('obs_alice must have 6 observations')
if (countBy('obs_novice') !== 0) fail('obs_novice must have 0 observations')
if (dataset.observations.find((o) => o.id === ids.OBS_BRUNO_PUBLIC).breeding_index !== 1) fail('OBS_BRUNO_PUBLIC must have breeding_index 1')
if (dataset.observations.find((o) => o.id === ids.OBS_BRUNO_SENSIBLE).breeding_index !== 6) fail('OBS_BRUNO_SENSIBLE must have breeding_index 6')
if (dataset.observations.some((o) => o.observed_at > '2026-06-15T10:00:00Z')) fail('observation after the fake clock')
const bruno = dataset.nests.find((n) => n.id === ids.NEST_BRUNO)
if (bruno.status !== 'protected' || !bruno.farmer_contact.includes('00 00 00 00 00')) fail('NEST_BRUNO shape')
if (dataset.nests.some((n) => n.season_year === 2026 && n.species === 'pygargus' && n.commune_insee === '54528')) fail('commune 54528 reserved for P12')
if (dataset.nests.length < 40 || dataset.observations.length < 200) fail('dataset too small')

for (const r of [...dataset.observations, ...dataset.nests]) {
  if (!zoneOf(r.lat, r.lon)) fail(`point outside known zones: ${r.id}`)
}

const geojsonPath = join(root, 'server', 'assets', 'departements.geojson')
let geoStatus = 'skipped (server/assets/departements.geojson absent)'
if (existsSync(geojsonPath)) {
  const geo = JSON.parse(readFileSync(geojsonPath, 'utf8'))
  const inRing = (x, y, ring) => {
    let inside = false
    for (let i = 0, j = ring.length - 1; i < ring.length; j = i++) {
      const [xi, yi] = ring[i]
      const [xj, yj] = ring[j]
      if (yi > y !== yj > y && x < ((xj - xi) * (y - yi)) / (yj - yi) + xi) inside = !inside
    }
    return inside
  }
  const inGeom = (x, y, g) => {
    const polys = g.type === 'Polygon' ? [g.coordinates] : g.coordinates
    return polys.some((p) => inRing(x, y, p[0]) && !p.slice(1).some((h) => inRing(x, y, h)))
  }
  let checked = 0
  for (const r of [...dataset.observations, ...dataset.nests]) {
    const expected = zoneOf(r.lat, r.lon).departement
    const f = geo.features.find((feat) => inGeom(r.lon, r.lat, feat.geometry))
    const code = f?.properties.code
    if (code !== expected) fail(`departement mismatch for ${r.id}: seed says ${expected}, geojson says ${code}`)
    checked++
  }
  geoStatus = `checked ${checked} points`
}

if (errors.length) {
  console.error(errors.slice(0, 50).join('\n'))
  console.error(`${errors.length} error(s)`)
  process.exit(1)
}
console.log(`dataset valid (${dataset.observations.length} observations, ${dataset.nests.length} nests); geo: ${geoStatus}`)

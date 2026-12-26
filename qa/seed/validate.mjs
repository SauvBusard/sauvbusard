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
check('FieldDayInput', dataset.field_days, 'field_days')

const userIds = new Set(dataset.users.map((u) => u.id))
const nestIds = new Set(dataset.nests.map((n) => n.id))
const obsIds = new Set(dataset.observations.map((o) => o.id))
const all = [...dataset.users, ...dataset.sectors, ...dataset.observations, ...dataset.nests, ...dataset.nest_visits, ...dataset.nest_chicks, ...dataset.photos, ...dataset.reports, ...dataset.field_days]
if (new Set(all.map((r) => r.id)).size !== all.length) fail('duplicate ids')
for (const r of all) if (!/^[0-9a-f]{8}-[0-9a-f]{4}-7[0-9a-f]{3}-[89ab][0-9a-f]{3}-[0-9a-f]{12}$/.test(r.id)) fail(`not a UUIDv7: ${r.id}`)
for (const r of [...dataset.observations, ...dataset.nests, ...dataset.nest_visits, ...dataset.nest_chicks, ...dataset.field_days]) if (!userIds.has(r.author_id)) fail(`unknown author ${r.author_id}`)
for (const r of [...dataset.nest_visits, ...dataset.nest_chicks]) if (!nestIds.has(r.nest_id)) fail(`unknown nest ${r.nest_id}`)
for (const v of dataset.votes) if (!obsIds.has(v.observation_id) || !userIds.has(v.voter_id)) fail('dangling vote')
for (const e of dataset.endorsements) if (!userIds.has(e.user_id) || !userIds.has(e.endorser_id)) fail('dangling endorsement')
for (const s of dataset.sectors) for (const c of s.coordinator_ids) if (!userIds.has(c)) fail(`unknown coordinator ${c}`)
const sectorIds = new Set(dataset.sectors.map((s) => s.id))
const seenDays = new Set()
for (const f of dataset.field_days) {
  if (f.sector_id && !sectorIds.has(f.sector_id)) fail(`field day ${f.id}: unknown sector`)
  if (f.day > '2026-06-15') fail(`field day ${f.id} after the fake clock`)
  const key = `${f.author_id}|${f.day}`
  if (seenDays.has(key)) fail(`field day ${f.id}: duplicate day for the author`)
  seenDays.add(key)
}
const STATUSES = ['pending', 'active', 'rejected', 'suspended']
const REASONS = ['inappropriate', 'harassment', 'personal_data', 'false_data', 'spam', 'other']
const ISO = /^\d{4}-\d{2}-\d{2}T\d{2}:\d{2}:\d{2}Z$/
for (const u of dataset.users) {
  if ('email' in u && !/^[a-z0-9.]+@example\.test$/.test(u.email)) fail(`user ${u.pseudonym}: email must be fictional (@example.test)`)
  if (('first_name' in u || 'last_name' in u || 'email' in u) && !(u.first_name && u.last_name && u.email)) fail(`user ${u.pseudonym}: first_name, last_name and email go together`)
  if (u.password !== 'Busard-QA-2026!') fail(`unexpected password for ${u.pseudonym}`)
  if (!STATUSES.includes(u.status)) fail(`invalid status for ${u.pseudonym}`)
  if (!/^[A-Za-z0-9_]{3,32}$/.test(u.pseudonym)) fail(`invalid pseudonym ${u.pseudonym}`)
  if ('staff' in u && typeof u.staff !== 'boolean') fail(`staff must be a boolean for ${u.pseudonym}`)
  if (u.created_at && !ISO.test(u.created_at)) fail(`invalid created_at for ${u.pseudonym}`)
  if ((u.status === 'rejected' || u.status === 'suspended') && !u.status_reason) fail(`status_reason missing for ${u.pseudonym}`)
  if (u.status === 'rejected' && !u.status_changed_at) fail(`status_changed_at missing for ${u.pseudonym}`)
  if (u.recovery_codes && (u.recovery_codes.length !== 10 || new Set(u.recovery_codes).size !== 10 || !u.recovery_codes.every((c) => /^[a-z2-7]{4}-[a-z2-7]{4}-[a-z2-7]{4}$/.test(c)))) fail(`invalid recovery codes for ${u.pseudonym}`)
  if (u.totp_secret && !/^[A-Z2-7]{32}$/.test(u.totp_secret)) fail(`invalid totp_secret for ${u.pseudonym}`)
}
const CARD_STATES = ['not_required', 'missing', 'submitted', 'verified', 'requested']
for (const u of dataset.users) {
  const c = u.membership_card
  if (!c) continue
  if (!CARD_STATES.includes(c.state)) fail(`invalid card state for ${u.pseudonym}`)
  if (c.resubmit_reason && !['unreadable', 'invalid', 'expired'].includes(c.resubmit_reason)) fail(`invalid card reason for ${u.pseudonym}`)
  if (!['not_required', 'missing', 'requested'].includes(c.state) && !c.file) fail(`card file missing for ${u.pseudonym}`)
  if (c.file && !existsSync(join(here, c.file))) fail(`card file not found: ${c.file}`)
  if (c.verified_by && !userIds.has(c.verified_by)) fail(`unknown card verifier for ${u.pseudonym}`)
  for (const k of ['submitted_at', 'requested_at', 'verified_at']) if (c[k] && !ISO.test(c[k])) fail(`invalid card ${k} for ${u.pseudonym}`)
}
const photoIds = new Set(dataset.photos.map((p) => p.id))
for (const p of dataset.photos) {
  if (!obsIds.has(p.observation_id) || !userIds.has(p.author_id)) fail(`dangling photo ${p.id}`)
  if (!existsSync(join(here, p.file))) fail(`photo file missing: ${p.file}`)
}
const reportKeys = new Set()
for (const r of dataset.reports) {
  if (!userIds.has(r.reporter_id) || !userIds.has(r.target_author_id)) fail(`dangling report ${r.id}`)
  if (!REASONS.includes(r.reason) || (r.reason === 'other' && !r.comment)) fail(`invalid report reason ${r.id}`)
  if (r.target_type === 'photo' && !photoIds.has(r.target_id)) fail(`report target missing ${r.id}`)
  if (r.reporter_id === r.target_author_id) fail(`self report ${r.id}`)
  const key = `${r.reporter_id}/${r.target_type}/${r.target_id}`
  if (reportKeys.has(key)) fail(`duplicate open report ${r.id}`)
  reportKeys.add(key)
}
for (const [name, value] of Object.entries(ids)) if (!all.some((r) => r.id === value)) fail(`ids.json entry without record: ${name}`)

const user = (p) => dataset.users.find((u) => u.pseudonym === p)
const statusOf = { obs_attente: 'pending', obs_attente2: 'pending', obs_attente_vieux: 'pending', obs_refuse: 'rejected', obs_suspendu: 'suspended', obs_regles: 'active', obs_temoin1: 'active', obs_temoin2: 'active' }
for (const [p, st] of Object.entries(statusOf)) if (user(p)?.status !== st) fail(`${p} must be ${st}`)
if (!user('admin_dan').totp_secret) fail('admin_dan needs a totp_secret')
for (const p of ['obs_alice', 'obs_bruno']) if (user(p).recovery_codes?.length !== 10) fail(`${p} needs 10 recovery codes`)
if (user('obs_regles').terms_version !== '2026-01-01') fail('obs_regles terms_version')
if (user('obs_attente').registration_note !== 'Bénévole fictif du groupe local') fail('obs_attente registration_note')
if (user('obs_refuse').status_reason !== 'Compte de test refusé') fail('obs_refuse status_reason')
const ageDays = (p) => (Date.parse('2026-06-15T10:00:00Z') - Date.parse(user(p).created_at)) / 86400e3
if (Math.round(ageDays('obs_attente_vieux')) !== 20) fail('obs_attente_vieux must be 20 days old at the seed clock')
const cardOf = (p) => user(p)?.membership_card
for (const [p, st, status] of [['obs_carte', 'submitted', 'pending'], ['obs_sans_carte', 'missing', 'pending'], ['obs_carte_demandee', 'requested', 'pending'], ['obs_carte_active', 'submitted', 'active'], ['obs_carte_expiree', 'verified', 'active']]) {
  if (cardOf(p)?.state !== st || user(p).status !== status) fail(`${p} must be ${status} with card ${st}`)
}
if (cardOf('obs_carte_demandee').resubmit_reason !== 'unreadable') fail('obs_carte_demandee reason')
if (dataset.users.some((u) => u.membership_card && u.pseudonym.startsWith('obs_') && !u.pseudonym.startsWith('obs_carte') && u.pseudonym !== 'obs_sans_carte')) fail('existing accounts must stay without membership_card')
if (dataset.reports.filter((r) => r.target_id === ids.PHOTO_BRUNO_1).length !== 2) fail('PHOTO_BRUNO_1 must have 2 reports')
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

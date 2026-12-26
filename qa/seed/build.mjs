import { createHash } from 'node:crypto'
import { mkdirSync, writeFileSync } from 'node:fs'
import { dirname, join } from 'node:path'
import { fileURLToPath } from 'node:url'
import { ZONES } from './zones.mjs'

const here = dirname(fileURLToPath(import.meta.url))

function mulberry32(seed) {
  let a = seed >>> 0
  return () => {
    a = (a + 0x6d2b79f5) >>> 0
    let t = a
    t = Math.imul(t ^ (t >>> 15), t | 1)
    t ^= t + Math.imul(t ^ (t >>> 7), t | 61)
    return ((t ^ (t >>> 14)) >>> 0) / 4294967296
  }
}

const rnd = mulberry32(20260615)
const pick = (list) => list[Math.floor(rnd() * list.length)]
const between = (lo, hi) => lo + Math.floor(rnd() * (hi - lo + 1))
const weighted = (pairs) => {
  const total = pairs.reduce((s, [, w]) => s + w, 0)
  let r = rnd() * total
  for (const [v, w] of pairs) {
    r -= w
    if (r < 0) return v
  }
  return pairs[pairs.length - 1][0]
}
const round5 = (x) => Math.round(x * 1e5) / 1e5

const registry = new Map()
function id(name) {
  if (registry.has(name)) return registry.get(name)
  const n = registry.size
  const h = createHash('sha256').update(name).digest('hex')
  const ts = (0x019b00000000 + n).toString(16).padStart(12, '0')
  const variant = (8 + (parseInt(h[3], 16) & 3)).toString(16)
  const value = `${ts.slice(0, 8)}-${ts.slice(8)}-7${h.slice(0, 3)}-${variant}${h.slice(4, 7)}-${h.slice(8, 20)}`
  registry.set(name, value)
  return value
}

function point(dept) {
  const b = ZONES[dept].boxes[0]
  return [round5(b.lat[0] + rnd() * (b.lat[1] - b.lat[0])), round5(b.lon[0] + rnd() * (b.lon[1] - b.lon[0]))]
}

const iso = (d) => d.toISOString().replace('.000Z', 'Z')
function dayIso(year, month, day, hour = 8) {
  return iso(new Date(Date.UTC(year, month - 1, day, hour, between(0, 59), 0)))
}
const dateOnly = (year, month, day) => new Date(Date.UTC(year, month - 1, day)).toISOString().slice(0, 10)
const plusHours = (s, h) => iso(new Date(new Date(s).getTime() + h * 3600e3))

const PASSWORD = 'Busard-QA-2026!'
const TOTP_SECRET_DAN = 'QABUSARDQAFAKE2FAQABUSARDQAFAKE2'
const TOTP_SECRET_EMMA = 'QABUSARDQAGESTIONQABUSARDQAFAKE2'
const BASE32 = 'abcdefghijklmnopqrstuvwxyz234567'
const argAfter = (flag) => (process.argv.includes(flag) ? process.argv[process.argv.indexOf(flag) + 1] : null)
const outDir = argAfter('--out') ?? here
const NOW = process.argv.includes('--now') ? process.argv[process.argv.indexOf('--now') + 1] : '2026-06-15T10:00:00Z'
const daysAgo = (n) => iso(new Date(new Date(NOW).getTime() - n * 86400e3))
function recoveryCodes(seed) {
  return Array.from({ length: 10 }, (_, i) => {
    const bytes = createHash('sha256').update(`recovery:${seed}:${i}`).digest()
    const chars = Array.from({ length: 12 }, (_, j) => BASE32[bytes[j] & 31])
    return `${chars.slice(0, 4).join('')}-${chars.slice(4, 8).join('')}-${chars.slice(8).join('')}`
  })
}
const users = []
function user(key, pseudonym, role, extra = {}) {
  users.push({ id: id(key), pseudonym, password: PASSWORD, role, status: 'active', ...extra })
}
user('USER_ALICE', 'obs_alice', 'confirmed_observer', { created_at: '2026-04-16T08:00:00Z', recovery_codes: recoveryCodes('obs_alice'), national_volunteer_id: '9001' })
user('USER_BRUNO', 'obs_bruno', 'confirmed_observer', { created_at: '2026-01-10T08:00:00Z', recovery_codes: recoveryCodes('obs_bruno') })
user('USER_CHLOE', 'coord_chloe', 'confirmed_observer', { created_at: '2026-01-05T08:00:00Z', national_volunteer_id: '9002' })
user('USER_DAN', 'admin_dan', 'admin', { created_at: '2026-01-05T08:00:00Z', totp_secret: TOTP_SECRET_DAN, staff: true })
user('USER_NOVICE', 'obs_novice', 'confirmed_observer')
user('USER_ANCIEN', 'obs_ancien', 'confirmed_observer', { created_at: '2025-02-01T08:00:00Z', consent_version: '2025-01-01' })
user('USER_PARTANT', 'obs_partant', 'confirmed_observer', { created_at: '2025-12-01T08:00:00Z' })
user('USER_PARTANT2', 'obs_partant2', 'confirmed_observer', { created_at: '2025-12-01T08:00:00Z' })
user('USER_EXTRA1', 'obs_extra_1', 'confirmed_observer', { created_at: '2025-03-01T08:00:00Z' })
user('USER_EXTRA2', 'obs_extra_2', 'confirmed_observer', { created_at: '2025-03-01T08:00:00Z' })
user('USER_EXTRA3', 'obs_extra_3', 'confirmed_observer', { created_at: '2025-03-01T08:00:00Z' })

const sectors = [
  {
    id: id('SECTOR_NORD'),
    name: 'Secteur Nord (test)',
    geometry: {
      type: 'Polygon',
      coordinates: [[[5.85, 48.85], [6.35, 48.85], [6.35, 49.15], [5.85, 49.15], [5.85, 48.85]]]
    },
    coordinator_ids: [id('USER_CHLOE')]
  }
]

const observations = []
function observation(name, author, over) {
  const observedAt = over.observed_at
  const base = {
    id: id(name),
    created_at: plusHours(observedAt, 1),
    updated_at: plusHours(observedAt, 1),
    observed_at: observedAt,
    lat: 48.68,
    lon: 5.89,
    location_source: 'gps',
    gps_accuracy_m: 8,
    species: 'pygargus',
    sex: 'unknown',
    breeding_index: 1,
    tag_status: 'undefined',
    wing_tag_code: null,
    ring_number: null,
    melanistic: false,
    count: 1,
    notes: 'Observation fictive de test',
    author_id: id(author)
  }
  const o = { ...base, ...over }
  if (o.tag_status !== 'read') {
    o.wing_tag_code = null
    o.ring_number = null
  }
  observations.push(o)
}

observation('OBS_ALICE_1', 'USER_ALICE', { observed_at: '2026-05-20T09:30:00Z', lat: 48.6812, lon: 5.8902, species: 'pygargus', sex: 'male', breeding_index: 2, count: 1 })
observation('OBS_ALICE_2', 'USER_ALICE', { observed_at: '2026-05-24T07:10:00Z', lat: 48.6755, lon: 5.9011, species: 'cyaneus', sex: 'female', breeding_index: 1 })
observation('OBS_ALICE_3', 'USER_ALICE', { observed_at: '2026-05-31T14:45:00Z', lat: 48.6901, lon: 5.8755, species: 'pygargus', sex: 'pair', breeding_index: 4, count: 2 })
observation('OBS_ALICE_4', 'USER_ALICE', { observed_at: '2026-06-02T06:50:00Z', lat: 48.6644, lon: 5.9122, species: 'unknown', sex: 'unknown', breeding_index: 0 })
observation('OBS_ALICE_5', 'USER_ALICE', { observed_at: '2026-06-07T10:05:00Z', lat: 48.6702, lon: 5.8688, species: 'aeruginosus', sex: 'female_type', breeding_index: 1 })
observation('OBS_ALICE_6', 'USER_ALICE', { observed_at: '2026-06-10T16:20:00Z', lat: 48.6833, lon: 5.9205, species: 'pygargus', sex: 'immature', breeding_index: 9, count: 3, melanistic: true })

observation('OBS_BRUNO_PUBLIC', 'USER_BRUNO', { observed_at: '2026-06-01T08:15:00Z', lat: 48.699, lon: 5.905, species: 'pygargus', sex: 'male', breeding_index: 1, notes: 'Vol de chasse au-dessus d\'un champ' })
observation('OBS_BRUNO_SENSIBLE', 'USER_BRUNO', { observed_at: '2026-06-03T09:40:00Z', lat: 48.7122, lon: 5.9433, species: 'pygargus', sex: 'pair', breeding_index: 6, count: 2, notes: 'Adulte gagnant un nid, secteur sensible' })

const authors = ['USER_BRUNO', 'USER_CHLOE', 'USER_EXTRA1', 'USER_EXTRA2', 'USER_EXTRA3']
const bulkPlan = [
  [2023, 30],
  [2024, 45],
  [2025, 55],
  [2026, 58]
]
let bulkIndex = 0
for (const [year, count] of bulkPlan) {
  for (let i = 0; i < count; i++) {
    bulkIndex++
    const dept = weighted([['54', 50], ['55', 25], ['88', 25]])
    const [lat, lon] = point(dept)
    const month = year === 2026 ? between(4, 6) : between(4, 8)
    const lastDay = year === 2026 && month === 6 ? 12 : 28
    const species = weighted([['pygargus', 45], ['cyaneus', 30], ['aeruginosus', 15], ['macrourus', 3], ['unknown', 7]])
    const breeding = weighted([[0, 10], [1, 35], [2, 15], [3, 10], [4, 8], [5, 7], [6, 5], [7, 4], [8, 3], [9, 3]])
    const tagged = rnd() < 0.12
    observation(`OBS_BULK_${String(bulkIndex).padStart(3, '0')}`, pick(authors), {
      observed_at: dayIso(year, month, between(1, lastDay), between(5, 17)),
      lat,
      lon,
      species,
      sex: pick(['male', 'female', 'pair', 'immature', 'female_type', 'unknown']),
      breeding_index: breeding,
      tag_status: tagged ? 'read' : weighted([['undefined', 60], ['no', 25], ['unread', 15]]),
      wing_tag_code: tagged ? pick(['B07', 'V33', 'K19']) : null,
      ring_number: tagged && rnd() < 0.5 ? `FRP-${String(between(1, 999)).padStart(4, '0')}` : null,
      count: weighted([[1, 70], [2, 20], [3, 7], [4, 3]]),
      melanistic: rnd() < 0.04,
      gps_accuracy_m: between(5, 40)
    })
  }
}
for (const [name, author, when, dept] of [
  ['OBS_TAG_R12_A', 'USER_EXTRA1', '2024-06-04T08:00:00Z', '54'],
  ['OBS_TAG_R12_B', 'USER_EXTRA2', '2025-05-20T09:00:00Z', '55'],
  ['OBS_TAG_R12_C', 'USER_EXTRA1', '2025-07-02T10:00:00Z', '54']
]) {
  const [lat, lon] = point(dept)
  observation(name, author, { observed_at: when, lat, lon, species: 'pygargus', sex: 'male', breeding_index: 2, tag_status: 'read', wing_tag_code: 'R12', ring_number: 'FRP-0012' })
}
observation('OBS_PARTANT_1', 'USER_PARTANT', { observed_at: '2024-05-12T08:00:00Z', lat: 48.5987, lon: 6.1042, species: 'cyaneus', breeding_index: 1 })
observation('OBS_PARTANT_2', 'USER_PARTANT', { observed_at: '2024-06-19T11:00:00Z', lat: 48.6102, lon: 6.0733, species: 'pygargus', breeding_index: 2 })
observation('OBS_PARTANT_3', 'USER_PARTANT', { observed_at: '2025-05-03T07:30:00Z', lat: 48.6215, lon: 6.0911, species: 'pygargus', breeding_index: 1 })
observation('OBS_PARTANT2_1', 'USER_PARTANT2', { observed_at: '2025-06-08T07:30:00Z', lat: 48.7204, lon: 5.2144, species: 'cyaneus', breeding_index: 1 })

const nests = []
const COMMUNES = { 54: ['54395', '54323'], 55: ['55029', '55273'], 88: ['88160', '88413'] }
function nest(name, author, over) {
  const year = over.season_year
  const base = {
    id: id(name),
    created_at: `${year}-05-10T08:00:00Z`,
    updated_at: `${year}-05-10T08:00:00Z`,
    species: 'pygargus',
    season_year: year,
    sheet_type: 'NID',
    nest_type: 'birth',
    status: 'suspected',
    local_code: null,
    lat: 48.68,
    lon: 5.89,
    commune_insee: null,
    lieu_dit: null,
    pair_found_on: null,
    nest_found_on: null,
    first_visit_on: null,
    laying_estimated_on: null,
    fledging_on: null,
    harvest_on: null,
    harvest_precision: 'exact',
    brood_stage_first_visit: null,
    drone_used: false,
    drone_flights: 0,
    eggs_count: null,
    laying_code: null,
    eggs_unhatched: null,
    chicks_max: null,
    chicks_dead_in_nest: null,
    chicks_missing: null,
    chicks_ringed: null,
    fledged_before_harvest: null,
    fledged_after_harvest: null,
    fledged_ringed: null,
    dead_after_fledging: null,
    failure_cause: null,
    habitat: null,
    protection_method: 'NON',
    stakes: false,
    protection_installed_on: null,
    protection_removed_on: null,
    protection_moves: [],
    male_identity: 'unknown',
    male_tag_code: null,
    male_ring: null,
    male_melanistic: false,
    female_identity: 'unknown',
    female_tag_code: null,
    female_ring: null,
    female_melanistic: false,
    farmer_agreement: 'pending',
    farmer_contacted_on: null,
    farmer_contact: null,
    remarks: null,
    author_id: id(author)
  }
  const n = { ...base, ...over }
  nests.push(n)
  return n
}

const HABITATS = ['BLE', 'BLB', 'COL', 'FRI', 'LUZ', 'PRA', 'AVO', 'CF', 'DAC', null]
const PROTECTIONS = ['CGT', 'CAG', 'CEL', 'SA', 'JAL', 'DEG', 'NTM']
const nestAuthors = ['USER_BRUNO', 'USER_CHLOE', 'USER_EXTRA1', 'USER_EXTRA2', 'USER_EXTRA3']
const yearPlan = {
  2023: ['fledged_cleared', 'fledged_cleared', 'failed', 'failed_protected', 'fledged_cleared', 'suspected'],
  2024: ['fledged_cleared', 'fledged_cleared', 'fledged_cleared', 'failed', 'failed_protected', 'fledged', 'fledged_cleared', 'failed', 'suspected', 'fledged_cleared'],
  2025: ['fledged_cleared', 'fledged_cleared', 'fledged_cleared', 'failed', 'failed_protected', 'fledged_cleared', 'fledged', 'failed', 'fledged_cleared', 'located', 'fledged_cleared', 'failed'],
  2026: ['located', 'marked', 'protected', 'protected', 'fledged', 'suspected', 'failed', 'protected', 'marked', 'suspected', 'located']
}
let nestIndex = 0
for (const [yearKey, statuses] of Object.entries(yearPlan)) {
  const year = Number(yearKey)
  for (const status of statuses) {
    nestIndex++
    const dept = weighted([['54', 45], ['55', 25], ['88', 30]])
    const [lat, lon] = point(dept)
    const species = weighted([['pygargus', 55], ['cyaneus', 30], ['aeruginosus', 15]])
    const over = {
      season_year: year,
      status,
      species,
      lat,
      lon,
      habitat: pick(HABITATS),
      sheet_type: rnd() < 0.9 ? 'NID' : 'CPL',
      commune_insee: rnd() < 0.5 ? pick(COMMUNES[dept]) : null,
      lieu_dit: rnd() < 0.5 ? `Lieu fictif ${nestIndex}` : null,
      local_code: `T-${String(nestIndex).padStart(2, '0')}`,
      drone_used: rnd() < 0.6,
      drone_flights: between(0, 3),
      pair_found_on: dateOnly(year, 5, between(1, 10)),
      nest_found_on: dateOnly(year, 5, between(11, 25)),
      first_visit_on: dateOnly(year, 5, between(15, 28)),
      laying_estimated_on: dateOnly(year, 5, between(5, 25)),
      male_identity: pick(['unknown', 'not_ringed', 'tagged_read']),
      female_identity: pick(['unknown', 'not_ringed', 'ringed']),
      farmer_agreement: pick(['yes', 'yes', 'pending', 'no'])
    }
    if (['protected', 'fledged', 'fledged_cleared', 'failed_protected'].includes(status)) {
      over.protection_method = pick(PROTECTIONS)
      over.stakes = true
      over.protection_installed_on = dateOnly(year, 6, between(1, 10))
      over.farmer_agreement = 'yes'
      over.eggs_count = between(3, 5)
      over.laying_code = pick(['OBS', 'DED'])
    }
    if (status === 'marked') {
      over.stakes = true
      over.farmer_agreement = 'yes'
    }
    if (status === 'fledged' || status === 'fledged_cleared') {
      const before = between(1, 3)
      const after = between(0, 1)
      over.chicks_max = before + after + between(0, 1)
      over.fledged_before_harvest = before
      over.fledged_after_harvest = after
      over.fledging_on = dateOnly(year, 7, between(1, 20))
      over.harvest_on = dateOnly(year, 7, between(10, 28))
      over.harvest_precision = pick(['exact', 'before', 'after'])
      if (status === 'fledged_cleared') over.protection_removed_on = dateOnly(year, 7, between(21, 28))
    }
    if (status === 'failed' || status === 'failed_protected') {
      over.failure_cause = pick(['Prédation', 'Moisson précoce', 'Abandon', 'Intempéries'])
      over.chicks_max = between(0, 2)
      over.fledged_before_harvest = 0
      over.fledged_after_harvest = 0
    }
    nest(`NEST_BULK_${String(nestIndex).padStart(2, '0')}`, pick(nestAuthors), over)
  }
}

nest('NEST_BRUNO', 'USER_BRUNO', {
  season_year: 2026,
  species: 'pygargus',
  status: 'protected',
  lat: 48.9512,
  lon: 6.0488,
  commune_insee: '54395',
  lieu_dit: 'Lieu fictif Bruno',
  local_code: 'B-01',
  habitat: 'BLE',
  drone_used: true,
  drone_flights: 2,
  pair_found_on: '2026-05-04',
  nest_found_on: '2026-05-12',
  first_visit_on: '2026-05-14',
  laying_estimated_on: '2026-05-08',
  eggs_count: 4,
  laying_code: 'OBS',
  protection_method: 'CAG',
  stakes: true,
  protection_installed_on: '2026-05-20',
  protection_moves: [10],
  male_identity: 'tagged_read',
  male_tag_code: 'B07',
  farmer_agreement: 'yes',
  farmer_contacted_on: '2026-05-13',
  farmer_contact: 'Agriculteur Fictif 00 00 00 00 00'
})
nest('NEST_TAG_R12', 'USER_EXTRA1', {
  season_year: 2025,
  species: 'pygargus',
  status: 'fledged_cleared',
  lat: 48.6401,
  lon: 6.2288,
  habitat: 'BLE',
  nest_found_on: '2025-05-18',
  laying_estimated_on: '2025-05-10',
  fledging_on: '2025-07-05',
  harvest_on: '2025-07-15',
  chicks_max: 3,
  fledged_before_harvest: 3,
  fledged_after_harvest: 0,
  protection_method: 'CAG',
  stakes: true,
  protection_installed_on: '2025-06-01',
  protection_removed_on: '2025-07-20',
  male_identity: 'tagged_read',
  male_tag_code: 'R12',
  male_ring: 'FRP-0012',
  farmer_agreement: 'yes'
})
nest('NEST_PARTANT_1', 'USER_PARTANT', {
  season_year: 2025,
  species: 'cyaneus',
  status: 'located',
  lat: 48.6155,
  lon: 6.0822,
  nest_found_on: '2025-05-20'
})
const nestVisits = []
const nestChicks = []
const fledgedNests = nests.filter((n) => n.status === 'fledged_cleared' && n.season_year === 2025).slice(0, 3)
for (const n of [nests.find((x) => x.id === id('NEST_BRUNO')), nests.find((x) => x.id === id('NEST_TAG_R12')), ...fledgedNests]) {
  for (let v = 0; v < 2; v++) {
    const vid = `VISIT_${nestVisits.length + 1}`
    const at = dayIso(n.season_year, 6, 5 + v * 10, 9)
    nestVisits.push({
      id: id(vid),
      created_at: plusHours(at, 1),
      updated_at: plusHours(at, 1),
      nest_id: n.id,
      visited_at: at,
      eggs_seen: v === 0 ? 4 : 1,
      chicks_seen: v === 0 ? 0 : 3,
      notes: 'Visite fictive',
      author_id: n.author_id
    })
  }
}
const chickNests = [nests.find((x) => x.id === id('NEST_TAG_R12')), ...fledgedNests.slice(0, 2)]
let chickNo = 0
for (const n of chickNests) {
  for (let c = 0; c < 2; c++) {
    chickNo++
    const at = dayIso(n.season_year, 6, 28, 9)
    nestChicks.push({
      id: id(`CHICK_${chickNo}`),
      created_at: plusHours(at, 1),
      updated_at: plusHours(at, 1),
      nest_id: n.id,
      ring_number: `FRP-${String(200 + chickNo).padStart(4, '0')}`,
      weight_g: between(200, 320),
      sex: pick(['?', 'female_probable', 'male_probable']),
      wing_mm: between(90, 140),
      ringed_on: dateOnly(n.season_year, 6, 28),
      author_id: n.author_id
    })
  }
}

const votes = [
  { observation_id: id('OBS_BRUNO_PUBLIC'), voter_id: id('USER_EXTRA1'), value: 1 },
  { observation_id: id('OBS_BRUNO_PUBLIC'), voter_id: id('USER_EXTRA2'), value: 1 },
  { observation_id: id('OBS_BRUNO_PUBLIC'), voter_id: id('USER_EXTRA3'), value: -1 },
  { observation_id: id('OBS_ALICE_1'), voter_id: id('USER_EXTRA1'), value: 1 },
  { observation_id: id('OBS_ALICE_2'), voter_id: id('USER_BRUNO'), value: 1 }
]
const endorsements = [
  { user_id: id('USER_BRUNO'), endorser_id: id('USER_EXTRA1') },
  { user_id: id('USER_BRUNO'), endorser_id: id('USER_EXTRA2') },
  { user_id: id('USER_ALICE'), endorser_id: id('USER_BRUNO') }
]

user('USER_ATTENTE', 'obs_attente', 'observer', { first_name: 'Camille', last_name: 'Fictif', email: 'camille.fictif@example.test', status: 'pending', registration_note: 'Bénévole fictif du groupe local', created_at: daysAgo(1) })
user('USER_ATTENTE2', 'obs_attente2', 'observer', { first_name: 'Dominique', last_name: 'Exemple', email: 'dominique.exemple@example.test', status: 'pending', registration_note: 'Bénévole fictif, présenté par le groupe local', created_at: daysAgo(2) })
user('USER_ATTENTE_VIEUX', 'obs_attente_vieux', 'observer', { status: 'pending', created_at: daysAgo(20) })
user('USER_REFUSE', 'obs_refuse', 'observer', { first_name: 'Alix', last_name: 'Testeur', email: 'alix.testeur@example.test', status: 'rejected', status_reason: 'Compte de test refusé', status_changed_at: daysAgo(3), created_at: daysAgo(5) })
user('USER_SUSPENDU', 'obs_suspendu', 'confirmed_observer', { status: 'suspended', status_reason: 'Compte de test suspendu', status_changed_at: daysAgo(10), created_at: '2026-03-01T08:00:00Z' })
user('USER_TEMOIN1', 'obs_temoin1', 'confirmed_observer', { created_at: '2026-03-02T08:00:00Z' })
user('USER_TEMOIN2', 'obs_temoin2', 'confirmed_observer', { created_at: '2026-03-02T08:00:00Z' })
user('USER_REGLES', 'obs_regles', 'confirmed_observer', { created_at: '2026-03-03T08:00:00Z', terms_version: '2026-01-01' })

const photos = [
  {
    id: id('PHOTO_BRUNO_1'),
    observation_id: id('OBS_BRUNO_PUBLIC'),
    author_id: id('USER_BRUNO'),
    width: 1600,
    height: 1200,
    file: 'images/harrier_1.jpg',
    created_at: '2026-06-01T09:00:00Z'
  }
]
const reports = ['USER_TEMOIN1', 'USER_TEMOIN2'].map((reporter, i) => ({
  id: id(`REPORT_PHOTO_BRUNO_1_${i + 1}`),
  reporter_id: id(reporter),
  target_type: 'photo',
  target_id: id('PHOTO_BRUNO_1'),
  target_author_id: id('USER_BRUNO'),
  reason: 'inappropriate',
  created_at: daysAgo(2 - i)
}))

user('USER_ADMIN_SANS2FA', 'admin_sans2fa', 'admin', { created_at: '2026-01-05T08:00:00Z' })
nest('NEST_SUD', 'USER_BRUNO', {
  season_year: 2026,
  species: 'pygargus',
  status: 'located',
  lat: 48.35231,
  lon: 5.69417,
  nest_found_on: '2026-05-21'
})

const dan = id('USER_DAN')
user('USER_OBS_CARTE', 'obs_carte', 'observer', {
  status: 'pending',
  first_name: 'Sacha',
  last_name: 'Carte',
  email: 'sacha.carte@example.test',
  registration_note: 'Bénévole fictif, carte jointe',
  created_at: daysAgo(1),
  membership_card: { state: 'submitted', file: 'images/membership_card.jpg', submitted_at: daysAgo(1) }
})
user('USER_OBS_SANS_CARTE', 'obs_sans_carte', 'observer', {
  status: 'pending',
  created_at: daysAgo(1),
  membership_card: { state: 'missing' }
})
user('USER_OBS_CARTE_DEMANDEE', 'obs_carte_demandee', 'observer', {
  status: 'pending',
  created_at: daysAgo(3),
  membership_card: {
    state: 'requested',
    file: 'images/membership_card.jpg',
    resubmit_reason: 'unreadable',
    submitted_at: daysAgo(3),
    requested_at: daysAgo(2)
  }
})
user('USER_OBS_CARTE_ACTIVE', 'obs_carte_active', 'confirmed_observer', {
  created_at: daysAgo(450),
  membership_card: {
    state: 'submitted',
    file: 'images/membership_card_2.jpg',
    submitted_at: daysAgo(1),
    verified_at: daysAgo(400),
    verified_by: dan
  }
})
user('USER_OBS_CARTE_EXPIREE', 'obs_carte_expiree', 'confirmed_observer', {
  created_at: daysAgo(100),
  membership_card: {
    state: 'verified',
    file: 'images/membership_card.jpg',
    submitted_at: daysAgo(100),
    verified_at: daysAgo(90),
    verified_by: dan
  }
})
user('USER_TERRAIN', 'obs_terrain', 'observer', { created_at: '2026-03-04T08:00:00Z' })
user('USER_EMMA', 'gest_emma', 'data_manager', { created_at: '2026-01-06T08:00:00Z', totp_secret: TOTP_SECRET_EMMA })

const fieldDays = []
function fieldDay(key, author, day, mode, km, durationMin, sectorKey, notes, createdAt) {
  fieldDays.push({
    id: id(key),
    author_id: id(author),
    day,
    km,
    duration_min: durationMin,
    mode,
    sector_id: sectorKey ? id(sectorKey) : null,
    notes,
    created_at: createdAt,
    updated_at: createdAt
  })
}
fieldDay('FIELD_DAY_BRUNO_1', 'USER_BRUNO', '2026-06-10', 'car', 80, 360, 'SECTOR_NORD', 'Prospection fictive nord', '2026-06-10T18:00:00Z')
fieldDay('FIELD_DAY_BRUNO_2', 'USER_BRUNO', '2026-06-11', 'carpool_passenger', 40, 240, 'SECTOR_NORD', '', '2026-06-11T18:00:00Z')
fieldDay('FIELD_DAY_CHLOE_1', 'USER_CHLOE', '2026-06-12', 'bike', 15, 120, 'SECTOR_NORD', '', '2026-06-12T18:00:00Z')
fieldDay('FIELD_DAY_DAN_1', 'USER_DAN', '2026-05-20', 'car', 120, 480, null, '', '2026-05-20T18:00:00Z')

const dataset = { users, sectors, observations, nests, nest_visits: nestVisits, nest_chicks: nestChicks, votes, endorsements, photos, reports, field_days: fieldDays }

mkdirSync(outDir, { recursive: true })
writeFileSync(join(outDir, 'dataset.json'), JSON.stringify(dataset, null, 2) + '\n')
writeFileSync(join(outDir, 'ids.json'), JSON.stringify(Object.fromEntries(registry), null, 2) + '\n')
console.log(`dataset.json: ${users.length} users, ${observations.length} observations, ${nests.length} nests, ${nestVisits.length} visits, ${nestChicks.length} chicks`)

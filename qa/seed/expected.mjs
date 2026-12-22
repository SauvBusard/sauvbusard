import { readFileSync, writeFileSync } from 'node:fs'
import { dirname, join } from 'node:path'
import { fileURLToPath } from 'node:url'
import { zoneOf } from './zones.mjs'

const here = dirname(fileURLToPath(import.meta.url))
const dataset = JSON.parse(readFileSync(join(here, 'dataset.json'), 'utf8'))

const withZone = (r) => ({ ...r, ...zoneOf(r.lat, r.lon) })
const nests = dataset.nests.filter((n) => !n.deleted_at).map(withZone)
const observations = dataset.observations.filter((o) => !o.deleted_at).map((o) => ({ ...withZone(o), year: new Date(o.observed_at).getUTCFullYear() }))

const fledgedTotal = (n) => (n.fledged_before_harvest ?? 0) + (n.fledged_after_harvest ?? 0)
const rate = (success, failed, digits = 3) => (success + failed === 0 ? null : Number((success / (success + failed)).toFixed(digits)))

function matches(r, year, f) {
  if (year != null && (r.season_year ?? r.year) !== year) return false
  if (f.species && !f.species.includes(r.species)) return false
  if (f.region && r.region !== f.region) return false
  if (f.departement && r.departement !== f.departement) return false
  return true
}

function speciesRow(species, ns, os) {
  const success = ns.filter((n) => ['fledged', 'fledged_cleared'].includes(n.status)).length
  const failed = ns.filter((n) => ['failed', 'failed_protected'].includes(n.status)).length
  const observers = new Set([...os.map((o) => o.author_id), ...ns.map((n) => n.author_id)])
  return {
    species,
    pairs_observed: ns.length,
    nests_located: ns.filter((n) => n.sheet_type === 'NID' && n.status !== 'suspected').length,
    nests_with_intervention: ns.filter((n) => n.protection_method !== 'NON').length,
    nests_failed: failed,
    nests_success: success,
    success_rate: rate(success, failed),
    fledged_total: ns.reduce((s, n) => s + fledgedTotal(n), 0),
    fledged_thanks_to_protection: ns.filter((n) => !['NON', 'NTM'].includes(n.protection_method)).reduce((s, n) => s + fledgedTotal(n), 0),
    observations: os.length,
    observers: observers.size
  }
}

function summary(year, f = {}) {
  const ns = nests.filter((n) => matches(n, year, f))
  const os = observations.filter((o) => matches(o, year, f))
  const codes = [...new Set([...ns.map((n) => n.species), ...os.map((o) => o.species)])].sort()
  return {
    year: year ?? null,
    species: codes.map((s) => speciesRow(s, ns.filter((n) => n.species === s), os.filter((o) => o.species === s))),
    totals: speciesRow(null, ns, os)
  }
}

function areaRows(level, year, f = {}) {
  const ns = nests.filter((n) => matches(n, year, f))
  const os = observations.filter((o) => matches(o, year, f))
  const key = level === 'region' ? 'region' : 'departement'
  const codes = [...new Set([...ns.map((n) => n[key]), ...os.map((o) => o[key])])].sort()
  return codes.map((code) => {
    const an = ns.filter((n) => n[key] === code)
    const ao = os.filter((o) => o[key] === code)
    const row = speciesRow(null, an, ao)
    return {
      code,
      observations: row.observations,
      observers: row.observers,
      nests: row.pairs_observed,
      nests_success: row.nests_success,
      nests_failed: row.nests_failed,
      success_rate: row.success_rate,
      fledged_total: row.fledged_total
    }
  })
}

function yearRows(f = {}) {
  const years = [...new Set([...nests.map((n) => n.season_year), ...observations.map((o) => o.year)])].sort()
  return years.map((year) => {
    const row = speciesRow(null, nests.filter((n) => matches(n, year, f)), observations.filter((o) => matches(o, year, f)))
    return {
      year,
      observations: row.observations,
      observers: row.observers,
      nests: row.pairs_observed,
      nests_success: row.nests_success,
      nests_failed: row.nests_failed,
      success_rate: row.success_rate,
      fledged_total: row.fledged_total,
      fledged_per_success: row.nests_success === 0 ? null : Number((row.fledged_total / row.nests_success).toFixed(2))
    }
  })
}

function breakdown(field, year, f = {}) {
  const ns = nests.filter((n) => matches(n, year, f))
  const codes = [...new Set(ns.map((n) => n[field] ?? null))]
  return codes
    .map((code) => {
      const g = ns.filter((n) => (n[field] ?? null) === code)
      const row = speciesRow(null, g, [])
      return { code, nests: g.length, nests_success: row.nests_success, nests_failed: row.nests_failed, success_rate: row.success_rate, fledged_total: row.fledged_total }
    })
    .sort((a, b) => b.nests - a.nests || String(a.code).localeCompare(String(b.code)))
}

const Z = 1.96
const MIN_N = 5
const r3 = (v) => (v === null ? null : Number(v.toFixed(3)))
const r2 = (v) => (v === null ? null : Number(v.toFixed(2)))
const r1 = (v) => (v === null ? null : Number(v.toFixed(1)))

function wilson(k, n) {
  if (n === 0) return { low: null, high: null }
  const p = k / n
  const d = 1 + (Z * Z) / n
  const c = (p + (Z * Z) / (2 * n)) / d
  const h = (Z * Math.sqrt((p * (1 - p)) / n + (Z * Z) / (4 * n * n))) / d
  return { low: Math.max(0, c - h), high: Math.min(1, c + h) }
}

function byar(k) {
  const low = k <= 0 ? 0 : k * Math.pow(1 - 1 / (9 * k) - Z / (3 * Math.sqrt(k)), 3)
  const k1 = k + 1
  return { low: Math.max(0, low), high: k1 * Math.pow(1 - 1 / (9 * k1) + Z / (3 * Math.sqrt(k1)), 3) }
}

const parisDay = (iso) => new Intl.DateTimeFormat('en-CA', { timeZone: 'Europe/Paris' }).format(new Date(iso))

function intervalRows(year, f = {}) {
  return breakdown('habitat', year, f).map((h) => {
    const n = h.nests_success + h.nests_failed
    const w = wilson(h.nests_success, n)
    return { code: h.code, finished: n, success_rate: h.success_rate, low: r3(w.low), high: r3(w.high), small: n < MIN_N }
  })
}

function effortRows(key) {
  const out = {}
  for (const dep of [...new Set(observations.map((o) => o[key]).filter(Boolean))].sort()) {
    out[dep] = [...new Set(observations.map((o) => o.year))].sort().map((year) => {
      const os = observations.filter((o) => o[key] === dep && o.year === year && o.author_id)
      const days = new Set(os.map((o) => `${o.author_id}|${parisDay(o.observed_at)}`)).size
      const k = os.length
      const b = byar(k)
      return { year, k, days, index: days > 0 ? r2((k / days) * 100) : null, low: days > 0 ? r2((b.low / days) * 100) : null, high: days > 0 ? r2((b.high / days) * 100) : null }
    })
  }
  return out
}

function compareRows(year) {
  const out = {}
  const deps = [...new Set(nests.map((n) => n.departement).filter(Boolean))].sort()
  const eff = effortRows('departement')
  for (const dep of deps) {
    const rows = [...new Set(nests.filter((n) => n.departement === dep).map((n) => n.season_year))].sort().map((y) => {
      const ns = nests.filter((n) => n.departement === dep && n.season_year === y)
      const row = speciesRow(null, ns, [])
      return { year: y, nests: ns.length, finished: row.nests_success + row.nests_failed, rate: row.success_rate === null ? null : row.nests_success / (row.nests_success + row.nests_failed), fledged: row.fledged_total }
    })
    const baseline = (pick, list) => {
      const vals = list.filter((r) => r.year < year && r.year >= year - 3).map(pick).filter((v) => v !== null)
      return vals.length ? vals.reduce((a, b) => a + b, 0) / vals.length : null
    }
    const cur = rows.find((r) => r.year === year)
    const effList = (eff[dep] ?? []).filter((r) => r.days > 0).map((r) => ({ year: r.year, v: (r.k / r.days) * 100 }))
    const effCur = effList.find((r) => r.year === year)
    out[dep] = {
      nests: { value: cur?.nests ?? null, baseline: r3(baseline((r) => r.nests, rows)) },
      rate: { value: r3(cur?.rate ?? null), baseline: r3(baseline((r) => r.rate, rows)) },
      fledged: { value: cur?.fledged ?? null, baseline: r3(baseline((r) => r.fledged, rows)) },
      effort: { value: r1(effCur?.v ?? null), baseline: r1(baseline((r) => r.v, effList.map((r) => ({ ...r, year: r.year })))) }
    }
  }
  return out
}

const cases = [
  ['y2026', 2026, {}],
  ['y2025', 2025, {}],
  ['y2024', 2024, {}],
  ['y2026.d54', 2026, { departement: '54' }],
  ['y2026.d54.cyaneus', 2026, { departement: '54', species: ['cyaneus'] }],
  ['y2025.d88', 2025, { departement: '88' }],
  ['y2026.r44', 2026, { region: '44' }],
  ['y2025.r44', 2025, { region: '44' }]
]

const expected = {
  note: 'Computed from dataset.json with the Stats* definitions of docs/api/openapi.yaml. Seed state only.',
  summary: Object.fromEntries(cases.map(([k, y, f]) => [k, summary(y, f)])),
  areas: {
    'departement.y2026': areaRows('departement', 2026),
    'departement.y2025': areaRows('departement', 2025),
    'region.y2026': areaRows('region', 2026)
  },
  years: { all: yearRows(), d54: yearRows({ departement: '54' }), cyaneus: yearRows({ species: ['cyaneus'] }) },
  habitats: Object.fromEntries(cases.filter(([k]) => !k.includes('cyaneus')).map(([k, y, f]) => [k, breakdown('habitat', y, f)])),
  intervals: Object.fromEntries(cases.filter(([k]) => !k.includes('cyaneus')).map(([k, y, f]) => [k, intervalRows(y, f)])),
  compare: { 'departement.y2026': compareRows(2026) },
  effort: { departement: effortRows('departement') },
  protections: Object.fromEntries(cases.filter(([k]) => !k.includes('cyaneus')).map(([k, y, f]) => [k, breakdown('protection_method', y, f)]))
}

const text = JSON.stringify(expected, null, 2) + '\n'
const target = join(here, 'expected.json')
if (process.argv.includes('--check')) {
  let current = ''
  try {
    current = readFileSync(target, 'utf8')
  } catch {}
  if (current !== text) {
    console.error('expected.json is out of date: run `node seed/expected.mjs`')
    process.exit(1)
  }
  console.log('expected.json up to date')
} else {
  writeFileSync(target, text)
  console.log('expected.json written')
}

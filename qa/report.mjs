import { existsSync, readFileSync, writeFileSync, readdirSync } from 'node:fs'
import { join, resolve } from 'node:path'
import { fileURLToPath } from 'node:url'

export const TARGETS = ['app', 'web-app', 'web']

export function parseJsonl(text, target) {
  const steps = []
  for (const line of text.split('\n')) {
    if (!line.trim()) continue
    let raw
    try {
      raw = JSON.parse(line)
    } catch {
      steps.push({ id: `${target}.jsonl`, target, title: 'Ligne JSONL illisible', status: 'fail', duration_ms: 0, screenshot: null, error: line.slice(0, 200) })
      continue
    }
    steps.push({
      id: String(raw.id),
      target: raw.target ?? target,
      title: raw.title ?? '',
      status: ['pass', 'fail', 'skip'].includes(raw.status) ? raw.status : 'fail',
      duration_ms: Math.round(raw.duration_ms ?? 0),
      screenshot: raw.screenshot ?? null,
      error: raw.error ?? null
    })
  }
  return steps
}

export function failedPlaywrightTests(json, target) {
  const failed = []
  const walk = (suite, trail) => {
    const path = suite.title ? [...trail, suite.title] : trail
    for (const spec of suite.specs ?? []) {
      for (const t of spec.tests ?? []) {
        const results = t.results ?? []
        const last = results[results.length - 1]
        if (last && ['failed', 'timedOut', 'interrupted'].includes(last.status)) {
          const message = (last.error?.message ?? last.errors?.[0]?.message ?? last.status).replace(/\u001b\[[0-9;]*m/g, '')
          failed.push({ spec: spec.title, title: spec.title, duration_ms: Math.round(last.duration ?? 0), error: message, target })
        }
      }
    }
    for (const child of suite.suites ?? []) walk(child, path)
  }
  for (const suite of json.suites ?? []) walk(suite, [])
  return failed
}

const scenarioOf = (id) => (/^(P\d+)/.exec(id) ?? [, id])[1]

export function mergeRun({ jsonl = {}, playwright = {}, exitCodes = {}, expectedTargets = [] }) {
  const steps = []
  for (const [target, text] of Object.entries(jsonl)) steps.push(...parseJsonl(text, target))
  for (const [target, json] of Object.entries(playwright)) {
    for (const f of failedPlaywrightTests(json, target)) {
      const scenario = scenarioOf(f.spec.split(' ')[0])
      const covered = steps.some((s) => s.target === target && s.status === 'fail' && scenarioOf(s.id) === scenario)
      if (!covered) steps.push({ id: `${scenario}.test`, target, title: f.title, status: 'fail', duration_ms: f.duration_ms, screenshot: null, error: f.error })
    }
  }
  for (const target of expectedTargets) {
    const code = exitCodes[target]
    const hasFail = steps.some((s) => s.target === target && s.status === 'fail')
    const hasSteps = steps.some((s) => s.target === target)
    if (!hasSteps) {
      steps.push({ id: `${target}.run`, target, title: 'Exécution de la cible', status: 'fail', duration_ms: 0, screenshot: null, error: 'Aucune étape enregistrée' + (code != null ? ` (code de sortie ${code})` : '') })
    } else if (code != null && code !== 0 && !hasFail) {
      steps.push({ id: `${target}.run`, target, title: 'Exécution de la cible', status: 'fail', duration_ms: 0, screenshot: null, error: `Code de sortie ${code} sans étape en échec` })
    }
  }
  return steps
}

export function totals(steps) {
  const t = { total: steps.length, pass: 0, fail: 0, skip: 0, duration_ms: 0 }
  for (const s of steps) {
    t[s.status]++
    t.duration_ms += s.duration_ms
  }
  return t
}

const cell = (text) => String(text ?? '').replace(/\r?\n/g, ' ').replace(/\|/g, '\\|').slice(0, 240)

export function renderMarkdown({ run, steps }) {
  const t = totals(steps)
  const lines = []
  lines.push(`# Rapport QA ${run}`, '')
  lines.push(`Total ${t.total} : ${t.pass} réussies, ${t.fail} en échec, ${t.skip} ignorées (${(t.duration_ms / 1000).toFixed(1)} s cumulées).`, '')
  const failures = steps.filter((s) => s.status === 'fail')
  lines.push('## Échecs', '')
  if (failures.length === 0) lines.push('Aucun.', '')
  else {
    for (const f of failures) lines.push(`- \`${f.id}\` (${f.target}) ${f.title} : ${cell(f.error)}`)
    lines.push('')
  }
  const groups = new Map()
  for (const s of steps) {
    const key = `${scenarioOf(s.id)} (${s.target})`
    if (!groups.has(key)) groups.set(key, [])
    groups.get(key).push(s)
  }
  for (const [key, group] of [...groups].sort(([a], [b]) => a.localeCompare(b, 'en', { numeric: true }))) {
    lines.push(`## ${key}`, '', '| Étape | Description | Statut | Durée (ms) | Capture | Erreur |', '|---|---|---|---|---|---|')
    for (const s of group) {
      const shot = s.screenshot ? `[${s.screenshot}](${s.screenshot})` : ''
      lines.push(`| ${cell(s.id)} | ${cell(s.title)} | ${s.status} | ${s.duration_ms} | ${shot} | ${cell(s.error)} |`)
    }
    lines.push('')
  }
  return lines.join('\n')
}

function readIf(path) {
  return existsSync(path) ? readFileSync(path, 'utf8') : null
}

export function loadRun(dir, expectedTargets) {
  const jsonl = {}
  const playwright = {}
  const exitCodes = {}
  for (const target of TARGETS) {
    const j = readIf(join(dir, target, 'steps.jsonl'))
    if (j != null) jsonl[target] = j
    const p = readIf(join(dir, target, 'playwright.json'))
    if (p != null) {
      try {
        playwright[target] = JSON.parse(p)
      } catch {}
    }
    const c = readIf(join(dir, target, 'exit_code'))
    if (c != null) exitCodes[target] = Number(c.trim())
  }
  return mergeRun({ jsonl, playwright, exitCodes, expectedTargets })
}

function main() {
  const args = process.argv.slice(2)
  const dir = resolve(args.find((a) => !a.startsWith('--')) ?? '.')
  const targetsArg = args.find((a) => a.startsWith('--targets='))
  const expectedTargets = targetsArg ? targetsArg.slice('--targets='.length).split(',').filter(Boolean) : TARGETS.filter((t) => existsSync(join(dir, t)))
  const run = dir.split('/').pop()
  const steps = loadRun(dir, expectedTargets)
  const t = totals(steps)
  const json = { run, generated_at: new Date().toISOString(), totals: t, steps }
  writeFileSync(join(dir, 'report.json'), JSON.stringify(json, null, 2) + '\n')
  writeFileSync(join(dir, 'report.md'), renderMarkdown({ run, steps }) + '\n')
  console.log(`${t.pass} pass, ${t.fail} fail, ${t.skip} skip -> ${join(dir, 'report.md')}`)
  process.exit(t.fail > 0 ? 1 : 0)
}

if (process.argv[1] && resolve(process.argv[1]) === fileURLToPath(import.meta.url)) main()

import { appendFileSync, copyFileSync, existsSync, mkdirSync, readdirSync, readFileSync, statSync, writeFileSync } from 'node:fs'
import { basename, join, resolve } from 'node:path'
import { fileURLToPath } from 'node:url'
import { TARGETS, loadRun, renderMarkdown, totals } from './report.mjs'

const LOGS = new Set(['server.log', 'static.log'])

function copyTree(from, to, shard) {
  mkdirSync(to, { recursive: true })
  for (const name of readdirSync(from)) {
    const src = join(from, name)
    const dst = join(to, name)
    if (statSync(src).isDirectory()) copyTree(src, dst, shard)
    else if (LOGS.has(name)) {
      mkdirSync(join(to, '..', 'logs'), { recursive: true })
      copyFileSync(src, join(to, '..', 'logs', `${shard}-${name}`))
    } else if (name !== 'steps.jsonl' && name !== 'playwright.json' && name !== 'exit_code' && !existsSync(dst)) copyFileSync(src, dst)
  }
}

export function addEvidence(evidenceDir, outDir) {
  if (!existsSync(evidenceDir)) return
  for (const shard of readdirSync(evidenceDir).sort()) {
    const base = join(evidenceDir, shard)
    if (!statSync(base).isDirectory()) continue
    for (const target of TARGETS) if (existsSync(join(base, target))) copyTree(join(base, target), join(outDir, target), shard)
  }
}

export function mergeShards(shardsDir, outDir) {
  mkdirSync(outDir, { recursive: true })
  const ran = new Set()
  for (const shard of readdirSync(shardsDir).sort()) {
    const base = join(shardsDir, shard)
    if (resolve(base) === resolve(outDir) || !statSync(base).isDirectory()) continue
    const root = base
    for (const target of TARGETS) {
      const src = join(root, target)
      if (!existsSync(src)) continue
      ran.add(target)
      const dst = join(outDir, target)
      mkdirSync(dst, { recursive: true })
      copyTree(src, dst, shard)
      const jsonl = join(src, 'steps.jsonl')
      if (existsSync(jsonl)) appendFileSync(join(dst, 'steps.jsonl'), readFileSync(jsonl, 'utf8'))
      const pw = join(src, 'playwright.json')
      if (existsSync(pw)) {
        const target_json = join(dst, 'playwright.json')
        const merged = existsSync(target_json) ? JSON.parse(readFileSync(target_json, 'utf8')) : { suites: [] }
        merged.suites.push(...(JSON.parse(readFileSync(pw, 'utf8')).suites ?? []))
        writeFileSync(target_json, JSON.stringify(merged))
      }
      const code = join(src, 'exit_code')
      if (existsSync(code)) {
        const prev = existsSync(join(dst, 'exit_code')) ? Number(readFileSync(join(dst, 'exit_code'), 'utf8')) : 0
        writeFileSync(join(dst, 'exit_code'), `${Math.max(prev, Number(readFileSync(code, 'utf8').trim()) || 0)}\n`)
      }
    }
  }
  return [...ran]
}

const scenarioOf = (id) => (/^(P\d+)/.exec(id) ?? [, id])[1]

export function renderSummary(steps, runUrl, brokenJobs) {
  const rows = new Map()
  for (const s of steps) {
    const key = `${scenarioOf(s.id)}|${s.target}`
    const r = rows.get(key) ?? { pass: 0, fail: 0, skip: 0, failing: [] }
    r[s.status]++
    if (s.status === 'fail') r.failing.push(s.id)
    rows.set(key, r)
  }
  const t = totals(steps)
  const out = [`## QA : ${t.pass} réussies, ${t.fail} en échec, ${t.skip} ignorées`, '']
  if (brokenJobs.length) out.push(`Jobs non réussis : ${brokenJobs.map((j) => `\`${j}\``).join(', ')}`, '')
  out.push(`Artefacts : [${runUrl}](${runUrl}) (\`qa-merged\` : report.md, report.json, captures).`, '')
  out.push('| Scénario | Cible | Statut | Réussies | Échecs | Ignorées | Étapes en échec |', '|---|---|---|---|---|---|---|')
  const sorted = [...rows].sort(([a], [b]) => a.localeCompare(b, 'en', { numeric: true }))
  for (const [key, r] of sorted) {
    const [scenario, target] = key.split('|')
    const status = r.fail ? 'fail' : r.pass ? 'pass' : 'skip'
    out.push(`| ${scenario} | ${target} | ${status} | ${r.pass} | ${r.fail} | ${r.skip} | ${r.failing.map((i) => `\`${i}\``).join(' ')} |`)
  }
  return out.join('\n') + '\n'
}

function main() {
  const [shardsDir, outDir, evidenceDir] = process.argv.slice(2).map((p) => resolve(p))
  const ran = mergeShards(shardsDir, outDir)
  if (evidenceDir) addEvidence(evidenceDir, outDir)
  const broken = Object.entries(JSON.parse(process.env.QA_NEEDS ?? '{}'))
    .filter(([, v]) => v.result !== 'success' && v.result !== 'skipped')
    .map(([k, v]) => `${k}=${v.result}`)
  if (ran.length === 0) {
    console.error('no shard result found')
    process.exit(1)
  }
  const steps = loadRun(outDir, ran)
  const t = totals(steps)
  writeFileSync(join(outDir, 'report.json'), JSON.stringify({ run: basename(outDir), generated_at: new Date().toISOString(), totals: t, steps }, null, 2) + '\n')
  writeFileSync(join(outDir, 'report.md'), renderMarkdown({ run: basename(outDir), steps }) + '\n')
  const failing = steps.filter((s) => s.status === 'fail').map((s) => ({ id: s.id, target: s.target, title: s.title, error: s.error }))
  writeFileSync(join(outDir, 'failures.json'), JSON.stringify({ totals: t, broken_jobs: broken, failing }, null, 2) + '\n')
  const runUrl = `${process.env.GITHUB_SERVER_URL ?? ''}/${process.env.GITHUB_REPOSITORY ?? ''}/actions/runs/${process.env.GITHUB_RUN_ID ?? ''}`
  const md = renderSummary(steps, runUrl, broken)
  writeFileSync(join(outDir, 'summary.md'), md)
  console.log(`${t.pass} pass, ${t.fail} fail, ${t.skip} skip, ${broken.length} broken job(s)`)
  for (const f of failing) console.log(`FAILING ${f.id} (${f.target}) ${f.title}`)
  for (const b of broken) console.log(`BROKEN JOB ${b}`)
  process.exit(t.fail > 0 || broken.length > 0 ? 1 : 0)
}

if (process.argv[1] && resolve(process.argv[1]) === fileURLToPath(import.meta.url)) main()

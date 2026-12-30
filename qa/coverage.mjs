import { existsSync, readdirSync, readFileSync, statSync } from 'node:fs'
import { dirname, join, resolve } from 'node:path'
import { fileURLToPath } from 'node:url'

const KEY_SHAPE = /^[a-z][a-z0-9_]*(\.[A-Za-z0-9_<>$\-{}]+)+$/
const PARAM = /<[^>]+>|\$\{[^}]*\}|\$[A-Za-z_][A-Za-z0-9_]*/g

function walk(dir, accept) {
  if (!existsSync(dir)) return []
  const out = []
  for (const name of readdirSync(dir)) {
    if (name === 'node_modules' || name === '.dart_tool' || name === 'build') continue
    const full = join(dir, name)
    if (statSync(full).isDirectory()) out.push(...walk(full, accept))
    else if (accept(full)) out.push(full)
  }
  return out
}

const normalize = (key) => key.replace(PARAM, '*')
const toRegex = (key) => new RegExp('^' + normalize(key).split('*').map((p) => p.replace(/[.+?^${}()|[\]\\]/g, '\\$&')).join('.+') + '$')
const hasWildcard = (key) => normalize(key).includes('*')

export function keyMatches(a, b) {
  const na = normalize(a)
  const nb = normalize(b)
  if (na === nb) return true
  if (hasWildcard(a) && toRegex(a).test(nb.replace(/\*/g, 'x'))) return true
  if (hasWildcard(b) && toRegex(b).test(na.replace(/\*/g, 'x'))) return true
  return false
}

export function parseParcours(text) {
  const scenarios = []
  const matrix = []
  const docKeys = new Set()
  const appKeys = new Set()
  const webKeys = new Set()
  let current = null
  let section = ''
  for (const line of text.split('\n')) {
    const h2 = /^## (.*)/.exec(line)
    if (h2) {
      section = h2[1]
      current = null
      continue
    }
    const h3 = /^### (P\d+) (.*?)(?: — (.*))?$/.exec(line)
    if (h3) {
      current = { id: h3[1], title: h3[2], targets: (h3[3] ?? '').split(',').map((s) => s.trim()).filter(Boolean), steps: [], exempt: new Set() }
      scenarios.push(current)
      continue
    }
    const exempt = /^Non automatisé : (\d+[a-z]?(?:, ?\d+[a-z]?)*)(?: \(.+\))?\.?$/.exec(line)
    if (current && exempt) current.exempt = new Set(exempt[1].split(',').map((n) => `${current.id}.${n.trim().padStart(2, '0')}`))
    const backticked = [...line.matchAll(/`([^`]+)`/g)].map((m) => m[1]).filter((t) => KEY_SHAPE.test(t))
    for (const k of backticked) docKeys.add(k)
    if (section.startsWith('2.')) for (const k of backticked) appKeys.add(k)
    if (current && section.startsWith('1.')) {
      const cells = line.split('|').map((c) => c.trim())
      if (cells.length >= 5 && /^\d+[a-z]?$/.test(cells[1])) {
        const keys = [...cells[cells.length - 2].matchAll(/`([^`]+)`/g)].map((m) => m[1]).filter((t) => KEY_SHAPE.test(t))
        current.steps.push({ id: `${current.id}.${cells[1].replace(/^\d+/, (d) => d.padStart(2, '0'))}`, keys })
        const isWeb = current.targets.includes('web')
        const isApp = current.targets.includes('app') || current.targets.includes('web-app')
        for (const k of keys) {
          if (isApp) appKeys.add(k)
          if (isWeb) webKeys.add(k)
        }
      }
    }
    if (section.startsWith('3.')) {
      const cells = line.split('|').map((c) => c.trim())
      if (cells.length >= 4 && cells[1] && !/^(Fonctionnalité|-+)$/.test(cells[1]) && !/^-+$/.test(cells[2])) {
        matrix.push({ feature: cells[1], scenarios: [...cells[2].matchAll(/P\d+/g)].map((m) => m[0]) })
      }
    }
  }
  return { scenarios, matrix, docKeys, appKeys, webKeys }
}

export function collectCodeKeys(root) {
  const appLib = join(root, 'app', 'lib')
  const webSrc = join(root, 'web', 'src')
  const declared = new Set()
  const anywhereApp = new Set()
  const composedSuffixes = new Set()
  const webIds = new Set()
  const literal = /(['"`])([a-z][a-z0-9_]*(?:\.[A-Za-z0-9_<>$\-{}]+)+)\1/g
  for (const file of walk(appLib, (f) => f.endsWith('.dart'))) {
    const text = readFileSync(file, 'utf8')
    for (const m of text.matchAll(literal)) anywhereApp.add(m[2])
    for (const m of text.matchAll(/['"`]\$\{[^}]+\}\.([a-z][a-z0-9_]*)['"`]/g)) composedSuffixes.add(m[1])
    if (file.endsWith('_keys.dart')) for (const m of text.matchAll(literal)) declared.add(m[2])
    for (const m of text.matchAll(/QaId\(\s*(?:key:\s*)?(['"])([^'"]+)\1/g)) declared.add(m[2])
  }
  for (const file of walk(webSrc, (f) => /\.(ts|svelte)$/.test(f))) {
    const text = readFileSync(file, 'utf8')
    for (const m of text.matchAll(literal)) webIds.add(m[2])
    for (const m of text.matchAll(/data-testid=["']([^"']+)["']/g)) webIds.add(m[1])
    for (const m of text.matchAll(/data-testid=\{`([^`]+)`\}/g)) webIds.add(m[1])
  }
  return { declared, anywhereApp, composedSuffixes, webIds, hasApp: existsSync(appLib), hasWeb: existsSync(webSrc) }
}

export function collectAutomatedSteps(root) {
  const stepLiteral = /['"](P\d+\.\d{2}[a-z]?)['"]/g
  const collect = (dir, accept) => {
    const ids = new Set()
    for (const file of walk(dir, accept)) for (const m of readFileSync(file, 'utf8').matchAll(stepLiteral)) ids.add(m[1])
    return ids
  }
  return {
    app: collect(join(root, 'app', 'integration_test'), (f) => f.endsWith('.dart')),
    web: collect(join(root, 'web', 'e2e'), (f) => f.endsWith('.ts'))
  }
}

export function checkCoverage({ parcoursText, root, allowMissingTests = false, only = null }) {
  const errors = []
  const warnings = []
  const parcours = parseParcours(parcoursText)
  const code = collectCodeKeys(root)

  if (only === 'web') warnings.push('--only web : contrôles côté app ignorés')
  else if (code.hasApp) {
    for (const k of code.declared) {
      if (![...parcours.docKeys].some((d) => keyMatches(k, d))) errors.push(`(1) clé ${k} utilisée dans app/lib absente de docs/qa/parcours.md`)
    }
    for (const k of parcours.appKeys) {
      if (!code.composedSuffixes.has(k.split('.').pop()) && ![...code.declared, ...code.anywhereApp].some((c) => keyMatches(k, c))) errors.push(`(2) clé ${k} du livre absente de app/lib`)
    }
  } else warnings.push('app/lib absent : contrôles (1) et (2) côté app ignorés')

  if (code.hasWeb) {
    for (const k of parcours.webKeys) {
      if (![...code.webIds].some((c) => keyMatches(k, c))) errors.push(`(2) testid ${k} du livre absent de web/src`)
    }
  } else warnings.push('web/src absent : contrôle (2) côté web ignoré')

  const steps = collectAutomatedSteps(root)
  const missing = []
  for (const s of parcours.scenarios) {
    const wantsApp = s.targets.includes('app') && only !== 'web'
    const wantsWeb = (s.targets.includes('web') || s.targets.includes('web-app')) && only !== 'app'
    for (const step of s.steps) {
      if (s.exempt.has(step.id)) continue
      if (wantsApp && !steps.app.has(step.id)) missing.push(`(3) étape ${step.id} sans qaStep dans app/integration_test`)
      if (wantsWeb && !steps.web.has(step.id)) missing.push(`(3) étape ${step.id} sans step dans web/e2e`)
    }
  }
  if (allowMissingTests) {
    if (missing.length) warnings.push(`${missing.length} étape(s) du livre sans test automatisé (tolérées par --allow-missing-tests)`)
  } else errors.push(...missing)

  const known = new Set(parcours.scenarios.map((s) => s.id))
  if (parcours.matrix.length === 0) errors.push('(4) matrice de couverture introuvable')
  for (const row of parcours.matrix) {
    if (row.scenarios.length === 0) errors.push(`(4) fonctionnalité sans scénario : ${row.feature}`)
    for (const id of row.scenarios) if (!known.has(id)) errors.push(`(4) scénario ${id} inconnu (ligne « ${row.feature} »)`)
  }
  return { errors, warnings, scenarios: parcours.scenarios.length, matrixRows: parcours.matrix.length }
}

function main() {
  const args = process.argv.slice(2)
  const rootArg = args.indexOf('--root')
  const root = resolve(rootArg >= 0 ? args[rootArg + 1] : join(dirname(fileURLToPath(import.meta.url)), '..'))
  const parcoursText = readFileSync(join(root, 'docs', 'qa', 'parcours.md'), 'utf8')
  const result = checkCoverage({ parcoursText, root, allowMissingTests: args.includes('--allow-missing-tests'), only: args.includes('--only') ? args[args.indexOf('--only') + 1] : null })
  for (const w of result.warnings) console.warn(`warn: ${w}`)
  if (result.errors.length) {
    for (const e of result.errors.slice(0, 200)) console.error(e)
    if (result.errors.length > 200) console.error(`... ${result.errors.length - 200} de plus`)
    console.error(`${result.errors.length} écart(s) de couverture QA`)
    process.exit(1)
  }
  console.log(`couverture QA ok (${result.scenarios} scénarios, ${result.matrixRows} lignes de matrice)`)
}

if (process.argv[1] && resolve(process.argv[1]) === fileURLToPath(import.meta.url)) main()

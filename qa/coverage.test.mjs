import { test } from 'node:test'
import assert from 'node:assert/strict'
import { mkdtempSync, mkdirSync, writeFileSync } from 'node:fs'
import { tmpdir } from 'node:os'
import { join } from 'node:path'
import { checkCoverage, keyMatches, parseParcours } from './coverage.mjs'

const doc = `# Livre

## 1. Parcours

### P01 Connexion — app

| # | Action | Attendu | Clé |
|---|---|---|---|
| 1 | Lancer | Écran | \`auth.login.screen\` |
| 2 | Choisir | Espèce | \`capture.species.option.<code>\` |

### P02 Site — web

| # | Action | Attendu | testid |
|---|---|---|---|
| 1 | Ouvrir | Tuiles | \`dash.tile.pairs_observed\` |

## 2. Clés transverses

\`shell.nav.map\`

## 3. Matrice de couverture

| Fonctionnalité | Scénarios |
|---|---|
| Connexion | P01 |
| Site | P02 |
`

function tree(files) {
  const root = mkdtempSync(join(tmpdir(), 'cov-'))
  for (const [path, content] of Object.entries(files)) {
    const full = join(root, path)
    mkdirSync(join(full, '..'), { recursive: true })
    writeFileSync(full, content)
  }
  return root
}

const good = {
  'app/lib/features/auth/auth_keys.dart': "const a = 'auth.login.screen'; const b = 'shell.nav.map'; String o(String c) => 'capture.species.option.$c';",
  'web/src/lib/testids.ts': "export const t = { tile: 'dash.tile.pairs_observed' }",
  'app/integration_test/p01_test.dart': "qaStep(t, 'P01.01', 'a'); qaStep(t, 'P01.02', 'b');",
  'web/e2e/p01.spec.ts': "step('P01.01', 'a'); step('P01.02', 'b'); step('P02.01', 'c');"
}

test('parseParcours extracts scenarios, steps, keys and matrix', () => {
  const p = parseParcours(doc)
  assert.equal(p.scenarios.length, 2)
  assert.deepEqual(p.scenarios[0].steps.map((s) => s.id), ['P01.01', 'P01.02'])
  assert.ok(p.appKeys.has('shell.nav.map'))
  assert.ok(p.webKeys.has('dash.tile.pairs_observed'))
  assert.equal(p.matrix.length, 2)
})

test('keyMatches handles parameters on both sides', () => {
  assert.ok(keyMatches('capture.species.option.$code', 'capture.species.option.pygargus'))
  assert.ok(keyMatches('map.marker.<id>', 'map.marker.${obs.id}'))
  assert.ok(!keyMatches('map.marker.<id>', 'map.layer.nests'))
})

test('consistent tree passes', () => {
  const r = checkCoverage({ parcoursText: doc, root: tree(good) })
  assert.deepEqual(r.errors, [])
})

test('code key absent from the book is rule 1', () => {
  const root = tree({ ...good, 'app/lib/x_keys.dart': "const z = 'capture.mystery_key';" })
  const r = checkCoverage({ parcoursText: doc, root })
  assert.ok(r.errors.some((e) => e.startsWith('(1)') && e.includes('capture.mystery_key')))
})

test('book key absent from the code is rule 2', () => {
  const root = tree({ ...good, 'app/lib/features/auth/auth_keys.dart': "const a = 'auth.login.screen';" })
  const r = checkCoverage({ parcoursText: doc, root })
  assert.ok(r.errors.some((e) => e.startsWith('(2)') && e.includes('shell.nav.map')))
})

test('step without automation is rule 3 unless allowed', () => {
  const root = tree({ ...good, 'app/integration_test/p01_test.dart': "qaStep(t, 'P01.01', 'a');" })
  assert.ok(checkCoverage({ parcoursText: doc, root }).errors.some((e) => e.startsWith('(3)') && e.includes('P01.02')))
  const lenient = checkCoverage({ parcoursText: doc, root, allowMissingTests: true })
  assert.deepEqual(lenient.errors, [])
  assert.equal(lenient.warnings.length, 1)
})

test('matrix row without scenario is rule 4', () => {
  const bad = doc.replace('| Site | P02 |', '| Site | |')
  const r = checkCoverage({ parcoursText: bad, root: tree(good) })
  assert.ok(r.errors.some((e) => e.startsWith('(4)') && e.includes('Site')))
})

test('missing source trees are skipped with a warning', () => {
  const r = checkCoverage({ parcoursText: doc, root: tree({}), allowMissingTests: true })
  assert.deepEqual(r.errors, [])
  assert.ok(r.warnings.length >= 2)
})

test('--only web ignores app steps and keys', () => {
  const root = tree({ ...good, 'app/integration_test/p01_test.dart': "qaStep(t, 'P01.01', 'a');", 'app/lib/features/auth/auth_keys.dart': "const a = 'other.key';" })
  const all = checkCoverage({ parcoursText: doc, root })
  assert.ok(all.errors.some((e) => e.includes('P01.02')))
  const web = checkCoverage({ parcoursText: doc, root, only: 'web' })
  assert.deepEqual(web.errors, [])
})

test('a step declared « Non automatisé » is exempt and others are still required', () => {
  const text = doc.replace('| 1 | Ouvrir | Tuiles | `dash.tile.pairs_observed` |', '| 1 | Ouvrir | Tuiles | `dash.tile.pairs_observed` |\n| 2 | Fermer | Rien | `dash.tile.pairs_observed` |\n\nNon automatisé : 2 (raison).')
  const root = tree(good)
  const r = checkCoverage({ parcoursText: text, root, only: 'web' })
  assert.deepEqual(r.errors, [])
  const strict = checkCoverage({ parcoursText: text.replace('Non automatisé : 2 (raison).', ''), root, only: 'web' })
  assert.ok(strict.errors.some((e) => e.includes('P02.02')))
})

test('lettered steps are matched with their two-digit id', () => {
  const lettered = doc.replace('| 2 | Choisir', '| 1b | Aide | Texte | `auth.login.screen` |\n| 2 | Choisir')
  const p = parseParcours(lettered)
  assert.deepEqual(p.scenarios[0].steps.map((s) => s.id), ['P01.01', 'P01.01b', 'P01.02'])
  const missing = checkCoverage({ parcoursText: lettered, root: tree(good) })
  assert.ok(missing.errors.some((e) => e.startsWith('(3)') && e.includes('P01.01b')))
  const root = tree({ ...good, 'app/integration_test/p01_test.dart': "qaStep(t, 'P01.01', 'a'); qaBug(t, 'P01.01b', 'x', 'y', () {}); qaStep(t, 'P01.02', 'b');" })
  assert.deepEqual(checkCoverage({ parcoursText: lettered, root }).errors, [])
})

test('a web-app scenario needs its steps in web/e2e and its keys in app/lib', () => {
  const text = doc.replace('## 2. Clés transverses', '### P03 Application sur le web — web-app\n\n| # | Action | Attendu | Clé |\n|---|---|---|---|\n| 1 | Ouvrir | Écran | `auth.login.screen` |\n| 2 | Saisir | Champ | `capture.missing.key` |\n\n## 2. Clés transverses').replace('| Site | P02 |', '| Site | P02 |\n| Web | P03 |')
  const p = parseParcours(text)
  assert.deepEqual(p.scenarios[2].targets, ['web-app'])
  const r = checkCoverage({ parcoursText: text, root: tree(good) })
  assert.ok(r.errors.some((e) => e.includes('capture.missing.key')))
  assert.ok(r.errors.some((e) => e.includes('P03.01')))
  const fixed = tree({ ...good, 'app/lib/features/auth/auth_keys.dart': good['app/lib/features/auth/auth_keys.dart'] + " const m = 'capture.missing.key';", 'web/e2e/p03.spec.ts': "step('P03.01', 'a'); step('P03.02', 'b');" })
  assert.deepEqual(checkCoverage({ parcoursText: text, root: fixed }).errors, [])
})

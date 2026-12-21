import { test } from 'node:test'
import assert from 'node:assert/strict'
import { mergeRun, parseJsonl, renderMarkdown, totals, failedPlaywrightTests } from './report.mjs'

const line = (o) => JSON.stringify(o)

test('parseJsonl reads steps and flags unreadable lines', () => {
  const text = [line({ id: 'P00.01', title: 'Lancement', status: 'pass', duration_ms: 12, screenshot: 'app/P00.01.png' }), 'not json', ''].join('\n')
  const steps = parseJsonl(text, 'app')
  assert.equal(steps.length, 2)
  assert.equal(steps[0].target, 'app')
  assert.equal(steps[0].screenshot, 'app/P00.01.png')
  assert.equal(steps[1].status, 'fail')
})

test('mergeRun combines targets and adds a synthetic failure for an empty target', () => {
  const steps = mergeRun({
    jsonl: { app: line({ id: 'P00.01', title: 'a', status: 'pass', duration_ms: 1 }) },
    expectedTargets: ['app', 'web'],
    exitCodes: { app: 0, web: 1 }
  })
  assert.equal(steps.length, 2)
  const synthetic = steps.find((s) => s.id === 'web.run')
  assert.equal(synthetic.status, 'fail')
  assert.match(synthetic.error, /code de sortie 1/)
})

test('mergeRun flags a non zero exit code without failing step', () => {
  const steps = mergeRun({
    jsonl: { app: line({ id: 'P00.01', title: 'a', status: 'pass', duration_ms: 1 }) },
    expectedTargets: ['app'],
    exitCodes: { app: 3 }
  })
  assert.equal(totals(steps).fail, 1)
})

test('failed playwright tests without a failing step are reported', () => {
  const json = {
    suites: [{ title: 'p01.spec.ts', suites: [], specs: [{ title: 'P01 inscription @web-app', tests: [{ results: [{ status: 'failed', duration: 40, error: { message: 'boom' } }] }] }] }]
  }
  assert.equal(failedPlaywrightTests(json, 'web-app').length, 1)
  const steps = mergeRun({ playwright: { 'web-app': json }, expectedTargets: [] })
  assert.equal(steps[0].id, 'P01.test')
  assert.equal(steps[0].status, 'fail')
})

test('a failed playwright test covered by a failing step is not duplicated', () => {
  const json = {
    suites: [{ title: 'f', specs: [{ title: 'P01 inscription', tests: [{ results: [{ status: 'failed', duration: 1, error: { message: 'x' } }] }] }] }]
  }
  const steps = mergeRun({
    jsonl: { web: line({ id: 'P01.03', title: 'a', status: 'fail', duration_ms: 1, error: 'x' }) },
    playwright: { web: json },
    expectedTargets: []
  })
  assert.equal(steps.length, 1)
})

test('renderMarkdown lists totals, failures and escapes pipes', () => {
  const steps = [
    { id: 'P03.01', target: 'app', title: 'ouvrir', status: 'pass', duration_ms: 10, screenshot: 'app/P03.01.png', error: null },
    { id: 'P03.02', target: 'app', title: 'saisir', status: 'fail', duration_ms: 20, screenshot: null, error: 'a | b\nsecond line' }
  ]
  const md = renderMarkdown({ run: '20260101-000000', steps })
  assert.match(md, /Total 2 : 1 réussies, 1 en échec, 0 ignorées/)
  assert.match(md, /## Échecs/)
  assert.match(md, /a \\\| b second line/)
  assert.match(md, /\[app\/P03.01.png\]\(app\/P03.01.png\)/)
})

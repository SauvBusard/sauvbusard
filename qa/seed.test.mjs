import { test } from 'node:test'
import assert from 'node:assert/strict'
import { execFileSync } from 'node:child_process'
import { mkdtempSync, readFileSync, rmSync } from 'node:fs'
import { tmpdir } from 'node:os'
import { dirname, join } from 'node:path'
import { fileURLToPath } from 'node:url'

const here = dirname(fileURLToPath(import.meta.url))
const committed = JSON.parse(readFileSync(join(here, 'seed/dataset.json'), 'utf8'))

const REFERENCE_DATES = ['2026-01-01T00:00:00Z', '2028-02-29T12:00:00Z', '2026-06-30T23:59:59Z', '2026-12-31T23:59:59Z', '2027-01-01T00:00:00Z']

test('nests and observations, hence expected.json, do not depend on the reference date', () => {
  for (const now of REFERENCE_DATES) {
    const out = mkdtempSync(join(tmpdir(), 'seed-'))
    try {
      execFileSync('node', [join(here, 'seed/build.mjs'), '--now', now, '--out', out], { stdio: 'pipe' })
      const built = JSON.parse(readFileSync(join(out, 'dataset.json'), 'utf8'))
      assert.deepEqual(built.nests, committed.nests, now)
      assert.deepEqual(built.observations, committed.observations, now)
    } finally {
      rmSync(out, { recursive: true, force: true })
    }
  }
})

test('expected.json is up to date with dataset.json', () => {
  execFileSync('node', [join(here, 'seed/expected.mjs'), '--check'], { stdio: 'pipe' })
})

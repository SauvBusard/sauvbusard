import { test } from 'node:test'
import assert from 'node:assert/strict'
import { execFileSync } from 'node:child_process'
import { readFileSync } from 'node:fs'
import { dirname, join } from 'node:path'
import { fileURLToPath } from 'node:url'

const here = dirname(fileURLToPath(import.meta.url))
const script = readFileSync(join(here, 'run.sh'), 'utf8')
const serverEnv = script.match(/^server_env\(\) \{\n[\s\S]*?^\}$/m)?.[0]

function envOf(dir) {
  const out = execFileSync('bash', ['-c', `${serverEnv}\nserver_env "$1"\nenv`, 'bash', dir], {
    env: { PATH: process.env.PATH, API_PORT: '1', WEB_PORT: '2', GEO_PORT: '3' },
    encoding: 'utf8',
  })
  return Object.fromEntries(out.split('\n').filter((l) => l.includes('=')).map((l) => [l.slice(0, l.indexOf('=')), l.slice(l.indexOf('=') + 1)]))
}

test('each QA server writes its partial video uploads in its own directory', () => {
  assert.ok(serverEnv, 'server_env is defined in run.sh')
  const a = envOf('/tmp/qa-a')
  const b = envOf('/tmp/qa-b')
  assert.equal(a.MEDIA_UPLOAD_DIR, '/tmp/qa-a/uploads')
  assert.equal(b.MEDIA_UPLOAD_DIR, '/tmp/qa-b/uploads')
})

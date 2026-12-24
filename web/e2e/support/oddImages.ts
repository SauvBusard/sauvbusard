import { copyFileSync, mkdirSync } from 'node:fs'
import { join } from 'node:path'

const corpus = process.env.QA_FIXTURE_DIR ?? join(process.cwd(), '..', 'app', 'test', 'fixtures', 'images')

export const oddFile = (name: string): string => join(corpus, name)

export function renamedAsJpg(dir: string, name: string, as: string): string {
  mkdirSync(dir, { recursive: true })
  const out = join(dir, as)
  copyFileSync(oddFile(name), out)
  return out
}

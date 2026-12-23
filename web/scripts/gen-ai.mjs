import { mkdir, writeFile } from 'node:fs/promises';
import { dirname, resolve } from 'node:path';
import { fileURLToPath } from 'node:url';
import { buildLlmsTxt, buildSchema, loadGuide } from './guide.mjs';

const root = resolve(dirname(fileURLToPath(import.meta.url)), '..');

export function buildFiles(guide = loadGuide()) {
  return {
    'llms.txt': buildLlmsTxt(guide),
    'llms-full.txt': guide.markdown,
    'ai/schema.json': `${JSON.stringify(buildSchema(guide), null, 2)}\n`,
  };
}

export async function generate(outDir = resolve(root, 'public')) {
  const files = buildFiles();
  for (const [name, content] of Object.entries(files)) {
    const target = resolve(outDir, name);
    await mkdir(dirname(target), { recursive: true });
    await writeFile(target, content);
  }
  return Object.keys(files);
}

if (process.argv[1] === fileURLToPath(import.meta.url)) {
  const written = await generate();
  console.log(`${written.join(', ')} générés depuis docs/ai/sql-guide.md`);
}

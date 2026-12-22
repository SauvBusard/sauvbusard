import { mkdir, readFile, stat, writeFile } from 'node:fs/promises';
import { dirname, resolve } from 'node:path';
import { fileURLToPath, pathToFileURL } from 'node:url';
import openapiTS, { astToString } from 'openapi-typescript';

const root = resolve(dirname(fileURLToPath(import.meta.url)), '..');
const source = resolve(root, '../docs/api/openapi.yaml');
const target = resolve(root, 'src/lib/api/schema.gen.ts');
const banner = '// Généré par scripts/gen-api.mjs depuis docs/api/openapi.yaml : ne pas modifier.\n';

async function mtime(path) {
  try {
    return (await stat(path)).mtimeMs;
  } catch {
    return 0;
  }
}

export async function generate({ force = false } = {}) {
  const [src, out] = await Promise.all([mtime(source), mtime(target)]);
  if (!force && out > src) return false;
  const ast = await openapiTS(pathToFileURL(source), { alphabetize: true });
  await mkdir(dirname(target), { recursive: true });
  const next = `${banner}${astToString(ast)}`;
  const previous = await readFile(target, 'utf8').catch(() => '');
  if (previous !== next) await writeFile(target, next);
  return true;
}

if (process.argv[1] === fileURLToPath(import.meta.url)) {
  const changed = await generate({ force: process.argv.includes('--force') });
  console.log(changed ? 'schema.gen.ts généré' : 'schema.gen.ts à jour');
}

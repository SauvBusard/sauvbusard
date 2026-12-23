import { mkdir, writeFile } from 'node:fs/promises';
import { dirname, join } from 'node:path';
import { fileURLToPath } from 'node:url';
import { buildFiles } from '../../web/scripts/gen-ai.mjs';

const root = join(dirname(fileURLToPath(import.meta.url)), '..');
const out = join(root, 'src', 'generated', 'fallback.ts');
const files = buildFiles();

if (process.argv.includes('--fixtures')) {
  const fixtures = join(root, 'test', 'fixtures');
  await writeFile(join(fixtures, 'llms-full.txt'), files['llms-full.txt']);
  await writeFile(join(fixtures, 'schema.json'), files['ai/schema.json']);
}

const examples = JSON.parse(files['ai/schema.json']).examples.map((e) => ({
  id: e.id,
  title: e.title,
  description: e.question,
  sql: e.sql.trim(),
  reading: e.reading,
}));

const guide = `> Version embarquée dans sauvbusard-mcp, générée depuis \`docs/ai/sql-guide.md\` : elle sert quand le site est injoignable. Appelez \`get_schema\` pour le schéma réel (colonnes, types, effectifs) du snapshot chargé ; les coordonnées lat/lon des tables nests et observations y sont exactes, telles que publiées dans le snapshot.

${files['llms-full.txt']}`;

await mkdir(dirname(out), { recursive: true });
await writeFile(
  out,
  `export const FALLBACK_GUIDE: string = ${JSON.stringify(guide)};\nexport const FALLBACK_EXAMPLES: { id: string; title: string; description: string; sql: string; reading?: string }[] = ${JSON.stringify(examples, null, 2)};\n`,
);

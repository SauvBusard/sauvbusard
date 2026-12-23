import { mkdir, readFile, writeFile } from 'node:fs/promises';
import { dirname, join } from 'node:path';
import { fileURLToPath } from 'node:url';

const root = join(dirname(fileURLToPath(import.meta.url)), '..');
const source = join(root, '..', 'docs', 'analytics.md');
const out = join(root, 'src', 'generated', 'fallback.ts');

const slug = (text) =>
  text
    .normalize('NFD')
    .replace(/[\u0300-\u036f]/g, '')
    .toLowerCase()
    .replace(/[^a-z0-9]+/g, '-')
    .replace(/^-|-$/g, '');

const markdown = await readFile(source, 'utf8');

const examples = [];
for (const match of markdown.matchAll(/```sql\n([\s\S]*?)```/g)) {
  const sql = match[1].trim();
  const title = /^--\s*(.+)$/m.exec(sql)?.[1]?.trim();
  if (!title) continue;
  const id = slug(title);
  const body = sql.replace(/^--.*\n/, '').trim();
  examples.push({ id, title, description: title, sql: body });
}

const guide = `# Guide SQL SauvBusard (version embarquée)

Ce texte est la version embarquée, générée depuis \`docs/analytics.md\`. Le guide complet est publié sur le site (\`/llms-full.txt\`) ; appelez \`get_schema\` pour le schéma réel (colonnes, types, effectifs) du snapshot chargé.

Les données sont réservées aux membres inscrits et validés (jeton d'accès personnel) ; cette version embarquée ne contient aucune donnée. Moteur : DuckDB. Les coordonnées lat/lon des tables nests et observations sont arrondies à 0,1 degré par ce serveur. Tables : observations, nests, nest_visits, chicks, departements, species, codes. Les codes (espèces, statuts, cultures...) se décodent avec la table codes (list, code, label_fr).

${markdown.slice(markdown.indexOf('\n## 1.') + 1, markdown.indexOf('\n## 5.'))}`;

await mkdir(dirname(out), { recursive: true });
await writeFile(
  out,
  `export const FALLBACK_GUIDE: string = ${JSON.stringify(guide)};\nexport const FALLBACK_EXAMPLES: { id: string; title: string; description: string; sql: string }[] = ${JSON.stringify(examples, null, 2)};\n`,
);

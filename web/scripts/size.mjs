import { readFileSync, existsSync, readdirSync } from 'node:fs';
import { join } from 'node:path';
import { brotliCompressSync, constants } from 'node:zlib';

const KIB = 1024;
const dist = new URL('../dist/', import.meta.url).pathname;
const manifestPath = join(dist, '.vite/manifest.json');
if (!existsSync(manifestPath)) {
  console.error('dist/.vite/manifest.json absent : lancer `pnpm build` d’abord.');
  process.exit(2);
}
const manifest = JSON.parse(readFileSync(manifestPath, 'utf8'));

const cache = new Map();
function brotli(file) {
  if (!cache.has(file)) {
    const bytes = readFileSync(join(dist, file));
    cache.set(file, brotliCompressSync(bytes, { params: { [constants.BROTLI_PARAM_QUALITY]: 11 } }).length);
  }
  return cache.get(file);
}

function closure(keys, { dynamic = false, skip = () => false } = {}) {
  const seen = new Set();
  const stack = [...keys];
  while (stack.length) {
    const key = stack.pop();
    if (seen.has(key) || !manifest[key] || skip(key)) continue;
    seen.add(key);
    stack.push(...(manifest[key].imports ?? []));
    if (dynamic) stack.push(...(manifest[key].dynamicImports ?? []));
  }
  return seen;
}

const files = (keys, kind) => [...new Set([...keys].flatMap((k) => (kind === 'css' ? manifest[k].css ?? [] : [manifest[k].file])))];
const total = (list) => list.reduce((sum, f) => sum + brotli(f), 0);

const entries = Object.keys(manifest).filter((k) => manifest[k].isEntry);
const initial = closure(entries);
const byName = (prefix) => Object.keys(manifest).filter((k) => manifest[k].file.includes(`/${prefix}-`));

const dynamicEntries = Object.keys(manifest).filter((k) => manifest[k].isDynamicEntry);
const isAdmin = (k) =>
  (/src\/features\/admin\//.test(k) || /src\/features\/moderation\/(ReportsPage|reports\/)/.test(k)) && !/(routes|testids)\.ts$/.test(k);
const adminReach = closure(dynamicEntries.filter(isAdmin));
const otherReach = closure([...entries, ...dynamicEntries.filter((k) => !isAdmin(k))], { dynamic: true, skip: isAdmin });
const adminOnly = new Set([...adminReach].filter((k) => !otherReach.has(k)));
const leaked = [...initial].filter((k) => isAdmin(k));

const rows = [
  { name: 'JS initial', budget: 90, size: total(files(initial, 'js')) },
  { name: 'CSS initial', budget: 20, size: total(files(initial, 'css')) },
  { name: 'Carte (MapLibre)', budget: 260, size: total(files(byName('vendor-map'), 'js')) },
  { name: 'Graphes (Plot)', budget: 110, size: total(files(byName('vendor-charts'), 'js')) },
  { name: 'Éditeur SQL (CodeMirror)', budget: 140, size: total(files(byName('vendor-sql-editor'), 'js')) },
  { name: 'Administration', budget: 70, size: total(files(adminOnly, 'js')) },
  { name: 'Mediabunny', budget: 120, size: total(files(byName('vendor-mediabunny'), 'js')) },
];

const fmt = (bytes) => `${(bytes / KIB).toFixed(1).replace('.', ',')} Kio`;
let failed = false;
console.log('Morceau'.padEnd(28), 'Brotli'.padStart(12), 'Budget'.padStart(10));
for (const row of rows) {
  const over = row.size > row.budget * KIB;
  failed ||= over;
  console.log(row.name.padEnd(28), fmt(row.size).padStart(12), `${row.budget} Kio`.padStart(10), over ? 'DÉPASSÉ' : row.size ? 'ok' : '-');
}
const geodata = Object.values(manifest).find((c) => /places\.bin-[^/]*\.gz$/.test(c.file));
if (geodata) console.log('Communes et lieux-dits (gzip, à la demande)'.padEnd(28), fmt(readFileSync(join(dist, geodata.file)).length).padStart(12));
const font = Object.values(manifest)
  .flatMap((c) => c.assets ?? [])
  .find((a) => a.endsWith('.woff2'));
if (font) console.log('Police (préchargée)'.padEnd(28), fmt(readFileSync(join(dist, font)).length).padStart(12));
if (leaked.length) {
  failed = true;
  console.error(`Code d’administration dans le JS initial : ${leaked.join(', ')}`);
}
const shipped = readdirSync(dist, { recursive: true }).filter((f) => !String(f).startsWith(".vite/") && /(^|\/)(sample-snapshot|snapshot)(\/|$)|(^|\/)(manifest|observations|nests|nest_visits|chicks)\.(json|csv|geojson)$/.test(String(f)));
if (shipped.length) {
  failed = true;
  console.error(`Données d’exemple embarquées dans le site (réservé aux membres) : ${shipped.join(', ')}`);
}
if (failed) {
  console.error('Budget de taille dépassé (docs/design/web.md §11).');
  process.exit(1);
}

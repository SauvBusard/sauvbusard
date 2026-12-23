import { readFileSync } from 'node:fs';
import { dirname, resolve } from 'node:path';
import { fileURLToPath } from 'node:url';

export const SITE_URL = 'https://bird.bb-bbb.com';
export const GUIDE_PATH = resolve(dirname(fileURLToPath(import.meta.url)), '../../docs/ai/sql-guide.md');

const cells = (line) =>
  line
    .trim()
    .replace(/^\|/, '')
    .replace(/\|$/, '')
    .split(/(?<!\\)\|/)
    .map((c) => c.trim().replace(/\\\|/g, '|'));

const isSeparator = (line) => /^\|?\s*:?-{3,}/.test(line.trim());

function tableAt(lines, start) {
  const rows = [];
  let i = start;
  while (i < lines.length && lines[i].trim().startsWith('|')) {
    if (!isSeparator(lines[i])) rows.push(cells(lines[i]));
    i++;
  }
  return { header: rows[0] ?? [], rows: rows.slice(1), end: i };
}

const ticks = (text) => [...text.matchAll(/`([^`]+)`/g)].map((m) => m[1]);
const strip = (text) => text.replace(/`/g, '');

export function parseGuide(markdown) {
  const lines = markdown.split('\n');
  const title = /^# (.+)$/m.exec(markdown)?.[1] ?? '';
  const summary = /^> (.+)$/m.exec(markdown)?.[1] ?? '';
  const headings = [];
  const blocks = [];
  let fence = null;
  let h2 = '';
  lines.forEach((line, i) => {
    const f = /^```(\S*)/.exec(line);
    if (f) {
      if (!fence) fence = { lang: f[1], start: i, body: [], section: h2 };
      else {
        blocks.push({ ...fence, code: fence.body.join('\n'), end: i });
        fence = null;
      }
      return;
    }
    if (fence) return void fence.body.push(line);
    const h = /^(#{2,3}) (.+)$/.exec(line);
    if (!h) return;
    if (h[1] === '##') h2 = h[2];
    headings.push({ level: h[1].length, title: h[2], parent: h2, line: i });
  });
  const toc = headings.filter((h) => h.level === 2).map((h) => h.title);
  const tables = [];
  const vocabularies = {};
  const examples = [];
  headings.forEach((h, idx) => {
    if (h.level !== 3) return;
    const next = headings.slice(idx + 1).find((x) => x.level <= 3);
    const section = lines.slice(h.line + 1, next ? next.line : lines.length);
    if (/Tables et colonnes/.test(h.parent)) tables.push(parseTable(h.title, section));
    else if (/Vocabulaires/.test(h.parent)) vocabularies[strip(h.title)] = parseVocabulary(section);
    else if (/Exemples/.test(h.parent)) examples.push(parseExample(h.title, section));
  });
  return { title, summary, toc, tables, vocabularies, examples, blocks };
}

function parseTable(heading, section) {
  const name = strip(heading);
  const bullets = Object.fromEntries(
    section
      .filter((l) => /^- [A-Za-zÀ-ÿ ]+ : /.test(l))
      .map((l) => {
        const m = /^- ([A-Za-zÀ-ÿ ]+) : (.*)$/.exec(l);
        return [m[1].trim(), m[2].trim()];
      }),
  );
  const tableStart = section.findIndex((l) => l.trim().startsWith('|'));
  const table = tableAt(section, tableStart);
  const description = section.find((l) => l.trim() && !l.startsWith('- ') && !l.startsWith('|')) ?? '';
  const columns = table.rows.map(([colName, type, nullable, unit, values, text]) => ({
    name: strip(colName),
    type: strip(type),
    nullable: nullable.trim() === 'oui',
    unit: unit.trim() === '—' ? null : unit.trim(),
    values: parseValues(values),
    description: text,
  }));
  return {
    name,
    file: strip(bullets['Fichier'] ?? ''),
    key: strip(bullets['Clé'] ?? ''),
    grain: bullets['Grain'] ?? '',
    references: (bullets['Références'] ?? '')
      .split(';')
      .map((r) => /`([^`]+)`\s*→\s*`([^`.]+)\.([^`]+)`/.exec(r))
      .filter(Boolean)
      .map((m) => ({ column: m[1], table: m[2], target: m[3] })),
    description,
    columns,
  };
}

function parseValues(text) {
  const t = text.trim();
  if (t === '—' || t === '') return { kind: 'none' };
  const list = /^liste `([a-z_]+)`$/.exec(t);
  if (list) return { kind: 'list', list: list[1] };
  return { kind: 'enum', values: ticks(t) };
}

function parseVocabulary(section) {
  const start = section.findIndex((l) => l.trim().startsWith('|'));
  return tableAt(section, start).rows.map(([code, label]) => ({ code: strip(code), label_fr: label }));
}

function parseExample(heading, section) {
  const m = /^(E\d+)\. (.+)$/.exec(heading);
  const text = section.join('\n');
  const sql = /```sql\n([\s\S]*?)\n```/.exec(text)?.[1] ?? '';
  const question = /^Question : (.+)$/m.exec(text)?.[1] ?? '';
  const reading = /^Lecture : ([\s\S]+?)(?=\n\n(?:Attention|Variante) :|\s*$)/m.exec(text)?.[1].trim().replace(/\n/g, ' ') ?? '';
  return { id: m?.[1] ?? heading, title: m?.[2] ?? heading, question, sql, reading };
}

export function loadGuide(path = GUIDE_PATH) {
  const markdown = readFileSync(path, 'utf8');
  return { markdown, ...parseGuide(markdown) };
}

export function buildSchema(guide) {
  return {
    schema_version: 1,
    title: guide.title,
    summary: guide.summary,
    access: 'Données réservées aux membres inscrits et validés ; ce fichier ne contient que de la documentation.',
    guide_url: `${SITE_URL}/llms-full.txt`,
    page_url: `${SITE_URL}/analyse/aide-ia`,
    format: 'csv',
    tables: guide.tables.map((t) => ({
      name: t.name,
      file: t.file,
      key: t.key || null,
      grain: t.grain,
      description: t.description,
      references: t.references,
      columns: t.columns.map((c) => ({
        name: c.name,
        type: c.type,
        nullable: c.nullable,
        unit: c.unit,
        description: c.description,
        ...(c.values.kind === 'list' ? { vocabulary: c.values.list } : {}),
        ...(c.values.kind === 'enum' ? { values: c.values.values } : {}),
      })),
    })),
    vocabularies: guide.vocabularies,
    examples: guide.examples,
  };
}

export function buildLlmsTxt(guide) {
  return `# SauvBusard : guide SQL pour assistants IA

> ${guide.summary}

SauvBusard est l'application de suivi des busards de la LPO Meurthe-et-Moselle, Meuse, Vosges (association locale LPO). Le snapshot de données n'est accessible qu'aux membres inscrits et validés ; les fichiers listés ici ne contiennent que de la documentation (schéma, vocabulaires, règles métier, requêtes d'exemple). Lire le guide complet avant d'écrire une requête.

## Documentation

- [Guide SQL complet](${SITE_URL}/llms-full.txt): schéma, règles métier, dialecte DuckDB, pièges et ${guide.examples.length} exemples exécutables, en markdown autonome
- [Schéma et exemples en JSON](${SITE_URL}/ai/schema.json): tables, colonnes, types, vocabulaires et requêtes d'exemple lisibles par machine

## Optional

- [Page d'aide pour les membres](${SITE_URL}/analyse/aide-ia): mode d'emploi en trois étapes, copie du guide et du contexte
- [Atelier SQL](${SITE_URL}/sql): DuckDB dans le navigateur, réservé aux membres validés
- [Dépôt du projet](https://github.com/SauvBusard/sauvbusard): code et documentation
`;
}

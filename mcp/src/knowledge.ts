import { join } from 'node:path';
import { createHash } from 'node:crypto';
import type { Config } from './config.js';
import { fetchTextCached } from './http.js';
import { FALLBACK_EXAMPLES, FALLBACK_GUIDE } from './generated/fallback.js';
import { log } from './log.js';

export interface Example {
  id: string;
  title: string;
  description: string;
  sql: string;
  reading?: string;
}

export interface SchemaDoc {
  tables: Map<string, { description?: string; columns: Map<string, string> }>;
  examples: Example[];
}

export interface Guide {
  source: 'site' | 'cache' | 'bundled';
  etag: string | null;
  content: string;
  warning?: string;
}

export interface Section {
  title: string;
  level: number;
  slug: string;
}

export const slugify = (text: string) =>
  text
    .normalize('NFD')
    .replace(/[\u0300-\u036f]/g, '')
    .toLowerCase()
    .replace(/[^a-z0-9]+/g, '-')
    .replace(/^-|-$/g, '');

export function listSections(markdown: string): Section[] {
  const sections: Section[] = [];
  let fenced = false;
  for (const line of markdown.split('\n')) {
    if (/^```/.test(line)) fenced = !fenced;
    const match = !fenced && /^(#{1,4})\s+(.+?)\s*#*\s*$/.exec(line);
    if (match) sections.push({ level: match[1]!.length, title: match[2]!, slug: slugify(match[2]!) });
  }
  return sections;
}

export function extractSection(markdown: string, query: string): string | null {
  const wanted = slugify(query);
  const lines = markdown.split('\n');
  let start = -1;
  let level = 0;
  let fenced = false;
  for (let index = 0; index < lines.length; index++) {
    const line = lines[index]!;
    if (/^```/.test(line)) fenced = !fenced;
    const match = !fenced && /^(#{1,4})\s+(.+?)\s*#*\s*$/.exec(line);
    if (!match) continue;
    if (start >= 0 && match[1]!.length <= level) return lines.slice(start, index).join('\n').trimEnd();
    if (start < 0) {
      const slug = slugify(match[2]!);
      if (slug === wanted || slug.includes(wanted)) {
        start = index;
        level = match[1]!.length;
      }
    }
  }
  return start >= 0 ? lines.slice(start).join('\n').trimEnd() : null;
}

export async function loadGuide(config: Config): Promise<Guide> {
  const file = join(config.cacheDir, `site-${createHash('sha256').update(config.siteUrl).digest('hex').slice(0, 10)}`, 'llms-full.txt');
  const result = await fetchTextCached({ url: `${config.siteUrl}/llms-full.txt`, file, offline: config.offline, timeoutMs: config.fetchTimeoutMs });
  if (result.text !== null && result.text.trim() !== '') {
    return { source: result.origin === 'cache' ? 'cache' : 'site', etag: result.etag, content: result.text, warning: result.warning };
  }
  return { source: 'bundled', etag: null, content: FALLBACK_GUIDE, warning: result.warning ?? 'guide du site vide' };
}

const asString = (value: unknown): string | undefined => (typeof value === 'string' && value.trim() !== '' ? value : undefined);
const isRecord = (value: unknown): value is Record<string, unknown> => typeof value === 'object' && value !== null && !Array.isArray(value);

function entries(value: unknown): [string, unknown][] {
  if (Array.isArray(value)) {
    return value.flatMap((item) => {
      const name = isRecord(item) ? asString(item.name) ?? asString(item.id) : undefined;
      return name ? [[name, item] as [string, unknown]] : [];
    });
  }
  return isRecord(value) ? Object.entries(value) : [];
}

const describe = (value: unknown): string | undefined => {
  if (!isRecord(value)) return asString(value);
  const base = asString(value.description) ?? asString(value.comment) ?? asString(value.label);
  const extras = [
    asString(value.unit) ? `Unité : ${value.unit}.` : undefined,
    Array.isArray(value.values) ? `Valeurs : ${value.values.join(', ')}.` : undefined,
    asString(value.vocabulary) ? `Codes : liste « ${value.vocabulary} » de la table codes.` : undefined,
  ].filter(Boolean);
  const text = [base, ...extras].filter(Boolean).join(' ');
  return text === '' ? undefined : text;
};

export function parseSchemaDoc(raw: unknown): SchemaDoc {
  const doc: SchemaDoc = { tables: new Map(), examples: [] };
  if (!isRecord(raw)) return doc;
  for (const [name, table] of entries(raw.tables)) {
    const columns = new Map<string, string>();
    if (isRecord(table)) {
      for (const [column, definition] of entries(table.columns)) {
        const text = describe(definition);
        if (text) columns.set(column, text);
      }
    }
    doc.tables.set(name, { description: describe(table), columns });
  }
  const examples = raw.examples ?? raw.queries;
  for (const item of Array.isArray(examples) ? examples : []) {
    if (!isRecord(item)) continue;
    const sql = asString(item.sql) ?? asString(item.query);
    const title = asString(item.title) ?? asString(item.name) ?? asString(item.id);
    if (!sql || !title) continue;
    const reading = asString(item.reading);
    doc.examples.push({
      id: asString(item.id) ?? slugify(title),
      title,
      description: asString(item.question) ?? asString(item.description) ?? title,
      sql: sql.trim(),
      ...(reading ? { reading } : {}),
    });
  }
  return doc;
}

export async function loadSchemaDoc(config: Config): Promise<{ doc: SchemaDoc | null; warning?: string }> {
  const file = join(config.cacheDir, `site-${createHash('sha256').update(config.siteUrl).digest('hex').slice(0, 10)}`, 'schema.json');
  const result = await fetchTextCached({ url: `${config.siteUrl}/ai/schema.json`, file, offline: config.offline, timeoutMs: config.fetchTimeoutMs });
  if (result.text === null) return { doc: null, warning: result.warning };
  try {
    return { doc: parseSchemaDoc(JSON.parse(result.text)), warning: result.warning };
  } catch (error) {
    log(`ai/schema.json illisible : ${error instanceof Error ? error.message : String(error)}`);
    return { doc: null, warning: 'ai/schema.json illisible' };
  }
}

export function pickExamples(doc: SchemaDoc | null): { source: 'site' | 'bundled'; examples: Example[] } {
  return doc && doc.examples.length > 0 ? { source: 'site', examples: doc.examples } : { source: 'bundled', examples: FALLBACK_EXAMPLES };
}

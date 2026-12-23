import { readFile } from 'node:fs/promises';
import { buildFiles } from '../../web/scripts/gen-ai.mjs';
import { join } from 'node:path';
import { afterAll, beforeAll, describe, expect, it } from 'vitest';
import { extractSection, listSections, parseSchemaDoc } from '../src/knowledge.js';
import { configFor, connect, makeSite, MCP_ROOT, tempDir, type Session } from './helpers.js';

const fixture = (name: string) => readFile(join(MCP_ROOT, 'test', 'fixtures', name), 'utf8');

let session: Session;
let cleanup: () => Promise<void>;
let examples: { id: string; title: string; sql: string }[];

beforeAll(async () => {
  const schema = JSON.parse(await fixture('schema.json'));
  examples = schema.examples;
  const site = await makeSite({ guide: await fixture('llms-full.txt'), schema });
  cleanup = site.cleanup;
  session = await connect(configFor(site.origin, await tempDir()));
});

afterAll(async () => {
  await session.close();
  await cleanup();
});

describe('real generated documentation (copy of the site build output)', () => {
  it('fixtures match the site generator output (refresh with pnpm fixtures)', async () => {
    const files = buildFiles();
    expect(await fixture('llms-full.txt')).toBe(files['llms-full.txt']);
    expect(await fixture('schema.json')).toBe(files['ai/schema.json']);
  });

  it('parses the schema document strictly: 7 tables, E01 to E27, column details kept', async () => {
    const doc = parseSchemaDoc(JSON.parse(await fixture('schema.json')));
    expect([...doc.tables.keys()]).toEqual(['observations', 'nests', 'nest_visits', 'chicks', 'departements', 'species', 'codes']);
    expect(doc.examples.map((e) => e.id)).toEqual(Array.from({ length: 27 }, (_, i) => `E${String(i + 1).padStart(2, '0')}`));
    for (const example of doc.examples) {
      expect(example.sql.length, example.id).toBeGreaterThan(20);
      expect(example.description.length, example.id).toBeGreaterThan(5);
      expect(example.reading, example.id).toBeTruthy();
    }
    const nests = doc.tables.get('nests')!;
    expect(nests.description).toBeTruthy();
    expect(nests.columns.get('species')).toContain('Codes : liste « species »');
    expect(nests.columns.size).toBeGreaterThan(40);
  });

  it('serves the real guide with its sections and the MCP note', async () => {
    const result = await session.call('get_guide');
    expect(result.data.source).toBe('site');
    expect(result.text).toContain('Note du serveur MCP');
    expect(result.text).toContain('# Guide SQL SauvBusard pour assistants IA');
    expect(result.data.sections.map((s: { slug: string }) => s.slug)).toContain('9-pieges');
    const section = await session.call('get_guide', { section: 'pieges' });
    expect(section.text).toContain('## 9. Pièges');
    expect(listSections(await fixture('llms-full.txt')).length).toBeGreaterThan(30);
    expect(extractSection(await fixture('llms-full.txt'), 'Dialecte DuckDB')).toContain('## 8. Dialecte DuckDB');
  });

  it('merges the real schema descriptions into get_schema', async () => {
    const result = await session.call('get_schema', { table: 'nests' });
    const nests = result.data.tables[0];
    expect(nests.description).toBeTruthy();
    const lat = nests.columns.find((c: { name: string }) => c.name === 'lat');
    expect(lat.description).toContain('0,1 degré');
    expect(nests.columns.find((c: { name: string }) => c.name === 'species').description).toContain('Codes');
  });

  it('lists the 27 site examples', async () => {
    const list = await session.call('list_examples');
    expect(list.data.source).toBe('site');
    expect(list.data.examples).toHaveLength(27);
  });

  const NEEDS_FILES = new Set(['E01']);

  it.each(Array.from({ length: 27 }, (_, i) => `E${String(i + 1).padStart(2, '0')}`))('example %s runs through run_query with the coordinate guard on', async (id) => {
    const example = examples.find((e) => e.id === id)!;
    const detail = await session.call('get_example', { id });
    expect(detail.isError).toBe(false);
    const result = await session.call('run_query', { sql: example.sql, max_rows: 5000 });
    if (NEEDS_FILES.has(id)) {
      expect(result.isError).toBe(true);
      expect(detail.text).toContain('Note MCP');
      return;
    }
    expect(result.isError, `${id}: ${result.text}`).toBe(false);
    expect(result.data.notes.length > 0, id).toBe(id === 'E21');
  });
});

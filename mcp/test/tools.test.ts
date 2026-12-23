import { createHash } from 'node:crypto';
import { readFile, writeFile } from 'node:fs/promises';
import { join } from 'node:path';
import { afterEach, beforeEach, describe, expect, it } from 'vitest';
import { configFor, connect, makeSite, tempDir, TOKEN, type Session } from './helpers.js';

const GUIDE = '# Guide\n\nIntro.\n\n## Nids\n\nTable nests.\n\n### Statuts\n\nfledged.\n\n## Observations\n\nTable observations.\n';

let site: Awaited<ReturnType<typeof makeSite>>;
let cacheDir: string;
let session: Session | undefined;

async function start(overrides = {}) {
  session = await connect(configFor(site.origin, cacheDir, overrides));
  return session;
}

beforeEach(async () => {
  cacheDir = await tempDir();
});

afterEach(async () => {
  await session?.close();
  session = undefined;
  await site.cleanup();
});

describe('protocol surface', () => {
  beforeEach(async () => {
    site = await makeSite();
  });

  it('lists the tools with annotations, titles and schemas', async () => {
    const { client } = await start();
    const { tools } = await client.listTools();
    expect(tools.map((t) => t.name).sort()).toEqual(['add_chick', 'add_nest_visit', 'create_nest', 'create_observation', 'explain_query', 'find_nests', 'get_example', 'get_guide', 'get_nest', 'get_observation', 'get_schema', 'list_examples', 'list_my_observations', 'purge_cache', 'refresh_snapshot', 'restore_nest', 'restore_observation', 'run_query', 'snapshot_info', 'trash_nest', 'trash_observation', 'update_chick', 'update_nest', 'update_nest_visit', 'update_observation']);
    for (const tool of tools) {
      expect(tool.title, tool.name).toBeTruthy();
      expect(tool.description!.length, tool.name).toBeGreaterThan(40);
      expect(tool.annotations?.destructiveHint === true, tool.name).toBe(['purge_cache', 'trash_observation', 'trash_nest'].includes(tool.name));
    }
    const byName = Object.fromEntries(tools.map((t) => [t.name, t]));
    expect(byName.run_query!.annotations?.readOnlyHint).toBe(true);
    expect(byName.run_query!.annotations?.openWorldHint).toBe(false);
    expect(byName.refresh_snapshot!.annotations?.readOnlyHint).toBe(false);
    expect(byName.run_query!.description).toContain('ré-identifier');
    expect(byName.run_query!.description).toContain('membres inscrits et validés');
    expect(byName.run_query!.description).toContain('fournisseur d');
  });

  it('exposes the guide and the schema as resources and one prompt', async () => {
    const { client } = await start();
    const resources = await client.listResources();
    expect(resources.resources.map((r) => r.uri).sort()).toEqual(['sauvbusard://guide', 'sauvbusard://schema']);
    const guide = await client.readResource({ uri: 'sauvbusard://guide' });
    expect((guide.contents[0] as { text: string }).text).toContain('Guide SQL SauvBusard');
    const schema = await client.readResource({ uri: 'sauvbusard://schema' });
    expect(JSON.parse((schema.contents[0] as { text: string }).text).tables).toHaveLength(7);
    const prompts = await client.listPrompts();
    expect(prompts.prompts.map((p) => p.name)).toEqual(['ecrire_requete_sql']);
    const prompt = await client.getPrompt({ name: 'ecrire_requete_sql', arguments: { question: 'Combien de nids en 2026 ?' } });
    expect((prompt.messages[0]!.content as { text: string }).text).toContain('Combien de nids en 2026 ?');
  });
});

describe('get_schema', () => {
  it('describes the actual tables with types, row counts and date', async () => {
    site = await makeSite();
    const s = await start();
    const result = await s.call('get_schema');
    expect(result.isError).toBe(false);
    expect(result.data.data_available).toBe(true);
    expect(result.data.snapshot_date).toMatch(/^\d{4}-\d{2}-\d{2}T/);
    const tables = Object.fromEntries(result.data.tables.map((t: any) => [t.name, t]));
    expect(Object.keys(tables).sort()).toEqual(['chicks', 'codes', 'departements', 'nest_visits', 'nests', 'observations', 'species']);
    expect(tables.observations.rows).toBe(203);
    expect(tables.nests.rows).toBe(43);
    expect(tables.observations.columns[0]).toMatchObject({ name: 'obs_id', type: 'VARCHAR' });
    expect(tables.observations.columns.find((c: any) => c.name === 'observed_on').type).toBe('DATE');
    expect(tables.observations.columns.find((c: any) => c.name === 'lat')).toMatchObject({ type: 'DOUBLE' });
    expect(tables.observations.columns.find((c: any) => c.name === 'lat').description ?? '').not.toContain('0,1 degré');
    expect(result.text).toContain('observations (203 lignes)');
  });

  it('filters one table and rejects an unknown one', async () => {
    site = await makeSite();
    const s = await start();
    const one = await s.call('get_schema', { table: 'species' });
    expect(one.data.tables.map((t: any) => t.name)).toEqual(['species']);
    const unknown = await s.call('get_schema', { table: 'nope' });
    expect(unknown.isError).toBe(true);
    expect(unknown.text).toContain('observations');
  });

  it('merges descriptions from ai/schema.json in the two supported shapes', async () => {
    site = await makeSite({
      schema: {
        tables: [
          { name: 'nests', description: 'Bordereau des nids', columns: [{ name: 'status', description: 'Statut final du nid' }] },
          { name: 'species', columns: { code: 'Code espèce', label_fr: { description: 'Libellé français' } } },
        ],
      },
    });
    const s = await start();
    const result = await s.call('get_schema');
    const tables = Object.fromEntries(result.data.tables.map((t: any) => [t.name, t]));
    expect(tables.nests.description).toBe('Bordereau des nids');
    expect(tables.nests.columns.find((c: any) => c.name === 'status').description).toBe('Statut final du nid');
    expect(tables.nests.columns.find((c: any) => c.name === 'habitat').description).toBeNull();
    expect(tables.species.columns.find((c: any) => c.name === 'code').description).toBe('Code espèce');
    expect(tables.species.columns.find((c: any) => c.name === 'label_fr').description).toBe('Libellé français');
  });
});

describe('get_guide', () => {
  it('falls back to the bundled guide when the site has none', async () => {
    site = await makeSite();
    const s = await start();
    const result = await s.call('get_guide');
    expect(result.data.source).toBe('bundled');
    expect(result.data.warning).toContain('404');
    expect(result.text).toContain('observations');
    expect(result.data.sections.length).toBeGreaterThan(3);
  });

  it('serves the site guide, a section of it, and refuses an unknown section', async () => {
    site = await makeSite({ guide: GUIDE });
    const s = await start();
    const full = await s.call('get_guide');
    expect(full.data.source).toBe('site');
    expect(full.text.endsWith(GUIDE)).toBe(true);
    expect(full.text).toContain('Note du serveur MCP');
    expect(full.data.sections.map((x: any) => x.slug)).toEqual(['guide', 'nids', 'statuts', 'observations']);
    const nids = await s.call('get_guide', { section: 'nids' });
    expect(nids.text).toContain('Table nests.');
    expect(nids.text).toContain('fledged.');
    expect(nids.text).not.toContain('Table observations.');
    const statuts = await s.call('get_guide', { section: 'Statuts' });
    expect(statuts.text.endsWith('### Statuts\n\nfledged.')).toBe(true);
    const missing = await s.call('get_guide', { section: 'zzz' });
    expect(missing.isError).toBe(true);
    expect(missing.text).toContain('nids');
  });

  it('revalidates the cached guide with its ETag, never sends the token to the site, and keeps the guide when the site goes away', async () => {
    site = await makeSite({ guide: GUIDE });
    const first = await start();
    expect((await first.call('get_guide')).data.source).toBe('site');
    await first.close();
    const second = await start();
    expect((await second.call('get_guide')).text.endsWith(GUIDE)).toBe(true);
    const guideHits = site.origin.hits.filter((h) => h.path === '/site/llms-full.txt');
    expect(guideHits.map((h) => [h.status, h.conditional])).toEqual([[200, false], [304, true]]);
    expect(guideHits.every((h) => h.authorization === undefined)).toBe(true);
    await second.close();
    await site.origin.close();
    const offline = await connect(configFor(site.origin, cacheDir, { offline: true }));
    session = offline;
    const cached = await offline.call('get_guide');
    expect(cached.data.source).toBe('cache');
    expect(cached.text.endsWith(GUIDE)).toBe(true);
  });
});

describe('examples', () => {
  it('runs every bundled example against the sample snapshot', async () => {
    site = await makeSite();
    const s = await start();
    const list = await s.call('list_examples');
    expect(list.data.source).toBe('bundled');
    expect(list.data.examples.length).toBeGreaterThanOrEqual(20);
    for (const example of list.data.examples) {
      const detail = await s.call('get_example', { id: example.id });
      expect(detail.isError, example.id).toBe(false);
      const result = await s.call('run_query', { sql: detail.data.sql });
      expect(result.isError, `${example.id}: ${result.text}`).toBe(example.id === 'E01');
    }
  });

  it('prefers the examples of ai/schema.json and reports unknown ids', async () => {
    site = await makeSite({ schema: { tables: [], examples: [{ id: 'nids-par-annee', title: 'Nids par année', description: 'Compte', sql: 'SELECT season_year, count(*) FROM nests GROUP BY ALL' }] } });
    const s = await start();
    const list = await s.call('list_examples');
    expect(list.data.source).toBe('site');
    expect(list.data.examples).toEqual([{ id: 'nids-par-annee', title: 'Nids par année', description: 'Compte' }]);
    expect((await s.call('get_example', { id: 'nids-par-annee' })).data.sql).toContain('season_year');
    const unknown = await s.call('get_example', { id: 'x' });
    expect(unknown.isError).toBe(true);
    expect(unknown.text).toContain('nids-par-annee');
  });
});

describe('run_query', () => {
  beforeEach(async () => {
    site = await makeSite();
  });

  it('counts nests by species and year and returns rows, columns and a markdown table', async () => {
    const s = await start();
    const result = await s.call('run_query', { sql: 'SELECT species, season_year, count(*) AS nids FROM nests GROUP BY ALL ORDER BY ALL' });
    expect(result.isError).toBe(false);
    expect(result.data.columns).toEqual([
      { name: 'species', type: 'VARCHAR' },
      { name: 'season_year', type: 'INTEGER' },
      { name: 'nids', type: 'BIGINT' },
    ]);
    expect(result.data.truncated).toBe(false);
    expect(result.data.rows.reduce((sum: number, row: unknown[]) => sum + Number(row[2]), 0)).toBe(43);
    expect(result.text).toContain('| species | season_year | nids |');
    expect(result.text).toContain('| --- | --- | --- |');
  });

  it('truncates at max_rows and says so', async () => {
    const s = await start();
    const result = await s.call('run_query', { sql: 'SELECT obs_id FROM observations', max_rows: 5 });
    expect(result.data.rows).toHaveLength(5);
    expect(result.data.row_count).toBe(5);
    expect(result.data.truncated).toBe(true);
    expect(result.data.truncation_reason).toBe('max_rows');
    expect(result.text).toContain('tronqué');
  });

  it('applies the default cap of 200 rows', async () => {
    const s = await start();
    const result = await s.call('run_query', { sql: 'SELECT * FROM range(1000)' });
    expect(result.data.rows).toHaveLength(200);
    expect(result.data.truncated).toBe(true);
  });

  it('does not flag a result that has exactly max_rows rows', async () => {
    const s = await start();
    const result = await s.call('run_query', { sql: 'SELECT * FROM range(7)', max_rows: 7 });
    expect(result.data.rows).toHaveLength(7);
    expect(result.data.truncated).toBe(false);
  });

  it('rejects max_rows above 5000 at the schema level', async () => {
    const s = await start();
    const result = await s.call('run_query', { sql: 'SELECT 1', max_rows: 5001 });
    expect(result.isError).toBe(true);
  });

  it('interrupts a query that exceeds the timeout and stays usable', async () => {
    const s = await start();
    const slow = await s.call('run_query', { sql: 'SELECT count(*) FROM range(100000000000) a, range(1000) b', timeout_ms: 300 });
    expect(slow.isError).toBe(true);
    expect(slow.text).toContain('interrompue');
    const after = await s.call('run_query', { sql: 'SELECT 42' });
    expect(after.data.rows).toEqual([[42]]);
  });

  it('returns DuckDB errors verbatim with a hint to call get_schema', async () => {
    const s = await start();
    const result = await s.call('run_query', { sql: 'SELECT nope FROM nests' });
    expect(result.isError).toBe(true);
    expect(result.text).toContain('Binder Error');
    expect(result.text).toContain('nope');
    expect(result.text).toContain('get_schema');
    const syntax = await s.call('run_query', { sql: 'SELEC 1' });
    expect(syntax.text).toContain('Parser Error');
  });

  it('serialises dates, booleans, nulls and big integers as JSON', async () => {
    const s = await start();
    const result = await s.call('run_query', { sql: "SELECT DATE '2026-05-01' AS d, true AS b, NULL AS n, 12345678901234567890::HUGEINT AS h, [1, 2] AS l" });
    expect(result.isError).toBe(false);
    expect(JSON.stringify(result.data.rows)).toContain('2026-05-01');
    expect(result.data.rows[0][1]).toBe(true);
    expect(result.data.rows[0][2]).toBeNull();
  });

  it('serves queries issued concurrently one after the other', async () => {
    const s = await start();
    const results = await Promise.all([1, 2, 3, 4].map((n) => s.call('run_query', { sql: `SELECT ${n}` })));
    expect(results.map((r) => r.data.rows[0][0])).toEqual([1, 2, 3, 4]);
  });
});

describe('explain_query', () => {
  beforeEach(async () => {
    site = await makeSite();
  });

  it('validates without running and returns columns and a plan', async () => {
    const s = await start();
    const result = await s.call('explain_query', { sql: 'SELECT species, count(*) AS n FROM nests GROUP BY species' });
    expect(result.isError).toBe(false);
    expect(result.data.valid).toBe(true);
    expect(result.data.columns).toEqual([{ name: 'species', type: 'VARCHAR' }, { name: 'n', type: 'BIGINT' }]);
    expect(result.data.plan).toMatch(/Group By/);
  });

  it('reports binder errors and refuses a statement that is already an EXPLAIN', async () => {
    const s = await start();
    const bad = await s.call('explain_query', { sql: 'SELECT missing_column FROM nests' });
    expect(bad.isError).toBe(true);
    expect(bad.text).toContain('missing_column');
    const nested = await s.call('explain_query', { sql: 'EXPLAIN SELECT 1' });
    expect(nested.isError).toBe(true);
  });
});

async function republish(root: string, mutate: (observations: string) => string) {
  const dir = join(root, 'snapshot');
  const observations = mutate(await readFile(join(dir, 'observations.csv'), 'utf8'));
  await writeFile(join(dir, 'observations.csv'), observations);
  const manifest = JSON.parse(await readFile(join(dir, 'manifest.json'), 'utf8'));
  const entry = manifest.files.find((f: any) => f.name === 'observations.csv');
  entry.bytes = Buffer.byteLength(observations);
  entry.sha256 = createHash('sha256').update(observations).digest('hex');
  entry.rows += 1;
  manifest.generated_at = '2099-01-01T00:00:00Z';
  await writeFile(join(dir, 'manifest.json'), JSON.stringify(manifest));
}

describe('snapshot cache, refresh and offline mode', () => {
  beforeEach(async () => {
    site = await makeSite();
  });

  it('downloads once, then only revalidates the manifest', async () => {
    const first = await start();
    expect((await first.call('snapshot_info')).isError).toBe(false);
    await first.close();
    const downloads = site.origin.hits.filter((h) => h.path.endsWith('.csv') && h.status === 200).length;
    expect(downloads).toBe(7);
    site.origin.hits.length = 0;
    const second = await start();
    const info = await second.call('snapshot_info');
    expect(info.data.tables).toHaveLength(7);
    expect(site.origin.hits.map((h) => [h.path, h.status, h.conditional])).toEqual([['/snapshot/manifest.json', 304, true]]);
    expect(site.origin.hits.every((h) => h.authorization === `Bearer ${TOKEN}`)).toBe(true);
  });

  it('reports the snapshot metadata', async () => {
    const s = await start();
    const info = await s.call('snapshot_info');
    expect(info.data).toMatchObject({ schema_version: 1, offline: false });
    expect(info.data.source_url).toBe(`${site.origin.url}/snapshot/`);
    expect(info.data.cache_path.startsWith(cacheDir)).toBe(true);
    expect(info.data.cache_bytes).toBeGreaterThan(40000);
  });

  it('refresh re-downloads only the changed file', async () => {
    const s = await start();
    expect((await s.call('run_query', { sql: 'SELECT count(*) FROM observations' })).data.rows).toEqual([[203]]);
    const lines = (await readFile(join(site.origin.root, 'snapshot', 'observations.csv'), 'utf8')).trimEnd().split('\n');
    await republish(site.origin.root, (csv) => `${csv.trimEnd()}\n${lines[lines.length - 1]}\n`);
    site.origin.hits.length = 0;
    const refreshed = await s.call('refresh_snapshot');
    expect(refreshed.isError).toBe(false);
    expect(refreshed.data.downloaded).toEqual(['observations.csv']);
    expect(refreshed.data.snapshot_date).toBe('2099-01-01T00:00:00Z');
    expect(refreshed.data.previous_snapshot_date).not.toBe('2099-01-01T00:00:00Z');
    expect(site.origin.hits.filter((h) => h.path.endsWith('.csv')).map((h) => h.path)).toEqual(['/snapshot/observations.csv']);
    expect((await s.call('run_query', { sql: 'SELECT count(*) FROM observations' })).data.rows).toEqual([[204]]);
  });

  it('refresh with nothing new downloads nothing', async () => {
    const s = await start();
    await s.call('snapshot_info');
    site.origin.hits.length = 0;
    const refreshed = await s.call('refresh_snapshot');
    expect(refreshed.data.downloaded).toEqual([]);
    expect(site.origin.hits.map((h) => [h.path, h.status])).toEqual([['/snapshot/manifest.json', 304]]);
  });

  it('works offline from a warm cache without any network access', async () => {
    const warm = await start();
    await warm.call('snapshot_info');
    await warm.close();
    await site.origin.close();
    const offline = await connect(configFor(site.origin, cacheDir, { offline: true }));
    session = offline;
    const result = await offline.call('run_query', { sql: 'SELECT count(*) FROM nests' });
    expect(result.data.rows).toEqual([[43]]);
    const refresh = await offline.call('refresh_snapshot');
    expect(refresh.isError).toBe(true);
    expect(refresh.text).toContain('hors ligne');
  });

  it('fails clearly offline with a cold cache', async () => {
    const offline = await connect(configFor(site.origin, cacheDir, { offline: true }));
    session = offline;
    const result = await offline.call('run_query', { sql: 'SELECT 1' });
    expect(result.isError).toBe(true);
    expect(result.text).toContain('hors ligne');
    expect(site.origin.hits).toEqual([]);
  });

  it('keeps using a fresh cache when the source is unreachable', async () => {
    const warm = await start();
    await warm.call('snapshot_info');
    await warm.close();
    await site.origin.close();
    const again = await connect(configFor(site.origin, cacheDir, { fetchTimeoutMs: 1000 }));
    session = again;
    const result = await again.call('run_query', { sql: 'SELECT count(*) FROM nests' });
    expect(result.data.rows).toEqual([[43]]);
    expect((await again.call('snapshot_info')).data.warnings.join(' ')).toContain('cache utilisé');
  });

  it('rejects a downloaded file whose checksum differs from the manifest', async () => {
    const path = join(site.origin.root, 'snapshot', 'nest_visits.csv');
    await writeFile(path, `${await readFile(path, 'utf8')}tampered\n`);
    const s = await start();
    const info = await s.call('snapshot_info');
    expect(info.data.tables).not.toContain('nest_visits');
    expect(info.data.warnings.join(' ')).toContain('intégrité invalide');
    const result = await s.call('run_query', { sql: 'SELECT * FROM nest_visits' });
    expect(result.isError).toBe(true);
  });
});

import { mkdtemp, readFile, readdir, stat, writeFile } from 'node:fs/promises';
import { tmpdir } from 'node:os';
import { join } from 'node:path';
import { afterEach, beforeEach, describe, expect, it, vi } from 'vitest';
import { parseConfig } from '../src/config.js';
import { log } from '../src/log.js';
import { redact, registerSecret } from '../src/secret.js';
import { purgeCache } from '../src/snapshot.js';
import { configFor, connect, INACTIVE_TOKEN, makeSite, OTHER_TOKEN, tempDir, TOKEN, type Session } from './helpers.js';

let site: Awaited<ReturnType<typeof makeSite>>;
let cacheDir: string;
let session: Session | undefined;

const DAY = 86_400_000;

async function start(overrides = {}) {
  session = await connect(configFor(site.origin, cacheDir, overrides));
  return session;
}

const snapshotHits = () => site.origin.hits.filter((h) => h.path.startsWith('/snapshot/'));

beforeEach(async () => {
  site = await makeSite({ guide: '# Guide\n\n## Nids\n\nTable nests.\n' });
  cacheDir = await tempDir();
});

afterEach(async () => {
  await session?.close();
  session = undefined;
  await site.cleanup();
});

describe('without a token', () => {
  it('serves the documentation tools and the syntax check but no data, and never contacts the data origin', async () => {
    const s = await start({ token: null });
    expect((await s.call('get_guide')).data.source).toBe('site');
    expect((await s.call('list_examples')).isError).toBe(false);
    const example = (await s.call('list_examples')).data.examples[0].id;
    expect((await s.call('get_example', { id: example })).isError).toBe(false);

    const schema = await s.call('get_schema');
    expect(schema.isError).toBe(false);
    expect(schema.data.data_available).toBe(false);
    expect(schema.data.notice).toContain('SAUVBUSARD_TOKEN');
    expect(schema.data.tables.find((t: any) => t.name === 'nests').rows).toBeNull();
    expect(schema.data.tables.find((t: any) => t.name === 'nests').columns.length).toBeGreaterThan(40);

    const good = await s.call('explain_query', { sql: 'SELECT species, count(*) FROM nests GROUP BY species' });
    expect(good.isError).toBe(false);
    expect(good.data.columns[0]).toEqual({ name: 'species', type: 'VARCHAR' });
    const bad = await s.call('explain_query', { sql: 'SELECT nope FROM nests' });
    expect(bad.isError).toBe(true);
    expect(bad.text).toContain('nope');

    for (const tool of ['run_query', 'snapshot_info', 'refresh_snapshot']) {
      const result = await s.call(tool, tool === 'run_query' ? { sql: 'SELECT 1' } : {});
      expect(result.isError, tool).toBe(true);
      expect(result.text, tool).toContain('jeton');
      expect(result.text, tool).toContain("Jetons d'accès");
    }
    expect(snapshotHits()).toEqual([]);
  });
});

describe('server-side refusals', () => {
  it('turns a 401 into a precise message, tries once, and purges the cached data', async () => {
    const s = await start({ token: OTHER_TOKEN });
    for (let attempt = 0; attempt < 4; attempt++) {
      const result = await s.call('run_query', { sql: 'SELECT 1' });
      expect(result.isError).toBe(true);
      expect(result.text).toContain('invalide, expiré ou révoqué');
    }
    expect(snapshotHits()).toHaveLength(1);
    expect(snapshotHits()[0]!.status).toBe(401);
    const schema = await s.call('get_schema');
    expect(schema.data.data_available).toBe(false);
    expect(schema.data.notice).toContain('révoqué');
  });

  it.each([
    ['account_pending', 'en attente de validation'],
    ['account_rejected', 'Inscription refusée'],
    ['account_suspended', 'Compte suspendu'],
    ['account_deletion_pending', 'Suppression du compte en cours'],
    ['forbidden', 'HTTP 403, forbidden'],
  ])('turns a 403 %s into its own message', async (code, expected) => {
    site.origin.inactive.set(INACTIVE_TOKEN, code);
    const s = await start({ token: INACTIVE_TOKEN });
    const result = await s.call('run_query', { sql: 'SELECT 1' });
    expect(result.isError).toBe(true);
    expect(result.text).toContain(expected);
    expect(result.text).not.toContain('révoqué');
    expect(snapshotHits()).toHaveLength(1);
  });

  it('backs off once on a 429 with Retry-After and then succeeds', async () => {
    site.origin.throttle.remaining = 1;
    site.origin.throttle.retryAfter = '0';
    const s = await start();
    const result = await s.call('run_query', { sql: 'SELECT count(*) FROM nests' });
    expect(result.data.rows).toEqual([[43]]);
    expect(snapshotHits().slice(0, 2).map((h) => h.status)).toEqual([429, 200]);
  });

  it('reports a persistent 429 without hammering the server', async () => {
    site.origin.throttle.remaining = 100;
    site.origin.throttle.retryAfter = '0';
    const s = await start();
    const result = await s.call('run_query', { sql: 'SELECT 1' });
    expect(result.isError).toBe(true);
    expect(result.text).toContain('Limite de requêtes');
    expect(snapshotHits().map((h) => h.status)).toEqual([429, 429]);
  });

  it('reports a 429 without Retry-After immediately', async () => {
    site.origin.throttle.remaining = 100;
    const s = await start();
    const result = await s.call('run_query', { sql: 'SELECT 1' });
    expect(result.text).toContain('Limite de requêtes');
    expect(snapshotHits().map((h) => h.status)).toEqual([429]);
  });

  it('deletes the cached data as soon as the server refuses a previously valid token', async () => {
    const warm = await start();
    await warm.call('snapshot_info');
    await warm.close();
    expect((await readdir(cacheDir)).filter((e) => e.startsWith('snapshot-'))).toHaveLength(1);
    site.origin.valid.delete(TOKEN);
    const revoked = await start();
    const result = await revoked.call('run_query', { sql: 'SELECT count(*) FROM nests' });
    expect(result.isError).toBe(true);
    expect(result.text).toContain('révoqué');
    expect((await readdir(cacheDir)).filter((e) => e.startsWith('snapshot-'))).toEqual([]);
  });

  it('stops serving a running session once refresh_snapshot is refused', async () => {
    const s = await start();
    expect((await s.call('run_query', { sql: 'SELECT count(*) FROM nests' })).isError).toBe(false);
    site.origin.valid.delete(TOKEN);
    const refresh = await s.call('refresh_snapshot');
    expect(refresh.isError).toBe(true);
    expect(refresh.text).toContain('révoqué');
    const after = await s.call('run_query', { sql: 'SELECT count(*) FROM nests' });
    expect(after.isError).toBe(true);
  });
});

describe('cache permissions and purge', () => {
  it.skipIf(process.platform === 'win32')('creates the cache directories with 0700 and the files with 0600', async () => {
    const s = await start();
    const info = await s.call('snapshot_info');
    const modeOf = async (path: string) => (await stat(path)).mode & 0o777;
    expect(await modeOf(cacheDir)).toBe(0o700);
    expect(await modeOf(info.data.cache_path)).toBe(0o700);
    for (const entry of await readdir(info.data.cache_path)) {
      expect(await modeOf(join(info.data.cache_path, entry)), entry).toBe(0o600);
    }
    await s.call('get_guide');
    const siteDir = (await readdir(cacheDir)).find((e) => e.startsWith('site-'))!;
    expect(await modeOf(join(cacheDir, siteDir))).toBe(0o700);
    for (const entry of await readdir(join(cacheDir, siteDir))) expect(await modeOf(join(cacheDir, siteDir, entry)), entry).toBe(0o600);
  });

  it('never writes the token to the cache', async () => {
    const s = await start();
    await s.call('snapshot_info');
    await s.call('get_guide');
    for (const dir of await readdir(cacheDir)) {
      for (const entry of await readdir(join(cacheDir, dir))) {
        expect((await readFile(join(cacheDir, dir, entry))).includes(TOKEN), `${dir}/${entry}`).toBe(false);
      }
    }
  });

  it('purge_cache removes the cached data, unloads the engine and the next query downloads again', async () => {
    const s = await start();
    await s.call('snapshot_info');
    await s.call('get_guide');
    const purged = await s.call('purge_cache');
    expect(purged.isError).toBe(false);
    expect(purged.data.removed.length).toBe(2);
    expect(purged.data.bytes).toBeGreaterThan(40000);
    expect(await readdir(cacheDir)).toEqual([]);
    site.origin.hits.length = 0;
    const again = await s.call('run_query', { sql: 'SELECT count(*) FROM nests' });
    expect(again.data.rows).toEqual([[43]]);
    expect(snapshotHits().filter((h) => h.path.endsWith('.csv')).length).toBe(7);
  });

  it('purgeCache only removes the directories it owns', async () => {
    const dir = await mkdtemp(join(tmpdir(), 'sauvbusard-mcp-purge-'));
    await writeFile(join(dir, 'keep.txt'), 'x');
    await mkdtemp(join(dir, 'snapshot-'));
    const result = await purgeCache(dir);
    expect(result.removed).toEqual([]);
    expect((await readdir(dir)).sort()).toHaveLength(2);
  });

  it('--purge is parsed and needs no token', () => {
    const { config } = parseConfig(['--purge', '--cache-dir', cacheDir], {});
    expect(config.purge).toBe(true);
    expect(config.token).toBeNull();
  });
});

describe('maximum cache age', () => {
  async function warm() {
    const first = await start();
    await first.call('snapshot_info');
    await first.close();
    session = undefined;
  }

  it('refuses a cache older than the limit when the source is unreachable', async () => {
    await warm();
    await site.origin.close();
    const s = await connect(configFor(site.origin, cacheDir, { now: () => Date.now() + 8 * DAY, fetchTimeoutMs: 1000 }));
    session = s;
    const result = await s.call('run_query', { sql: 'SELECT 1' });
    expect(result.isError).toBe(true);
    expect(result.text).toContain('trop ancien');
  });

  it('refuses a cache older than the limit in offline mode, and accepts a younger one', async () => {
    await warm();
    const old = await connect(configFor(site.origin, cacheDir, { offline: true, now: () => Date.now() + 8 * DAY }));
    const refused = await old.call('run_query', { sql: 'SELECT 1' });
    await old.close();
    expect(refused.isError).toBe(true);
    expect(refused.text).toContain('trop ancien');
    const young = await connect(configFor(site.origin, cacheDir, { offline: true, now: () => Date.now() + 6 * DAY }));
    session = young;
    expect((await young.call('run_query', { sql: 'SELECT count(*) FROM nests' })).data.rows).toEqual([[43]]);
  });

  it('offline mode still requires a token', async () => {
    await warm();
    const s = await connect(configFor(site.origin, cacheDir, { offline: true, token: null }));
    session = s;
    const result = await s.call('run_query', { sql: 'SELECT 1' });
    expect(result.isError).toBe(true);
    expect(result.text).toContain('jeton');
  });

  it('revalidates an old cache online with a valid token and restarts the clock', async () => {
    await warm();
    const later = Date.now() + 30 * DAY;
    const s = await connect(configFor(site.origin, cacheDir, { now: () => later }));
    session = s;
    expect((await s.call('run_query', { sql: 'SELECT count(*) FROM nests' })).data.rows).toEqual([[43]]);
    const info = await s.call('snapshot_info');
    expect(Date.parse(info.data.synced_at)).toBe(later);
  });

  it('keeps a revoked member from reusing an old cache even when the server is reachable', async () => {
    await warm();
    site.origin.valid.delete(TOKEN);
    const s = await connect(configFor(site.origin, cacheDir, { now: () => Date.now() + 30 * DAY }));
    session = s;
    const result = await s.call('run_query', { sql: 'SELECT count(*) FROM nests' });
    expect(result.isError).toBe(true);
    expect(await readdir(cacheDir).then((e) => e.filter((x) => x.startsWith('snapshot-')))).toEqual([]);
  });
});

describe('token handling', () => {
  it('reads the token from a file and from the environment, and rejects a malformed one without echoing it', async () => {
    const dir = await mkdtemp(join(tmpdir(), 'sauvbusard-mcp-token-'));
    const file = join(dir, 'token');
    await writeFile(file, `${TOKEN}\n`, { mode: 0o600 });
    expect(parseConfig(['--token-file', file], {}).config.token).toBe(TOKEN);
    expect(parseConfig([], { SAUVBUSARD_TOKEN: OTHER_TOKEN }).config.token).toBe(OTHER_TOKEN);
    expect(parseConfig([], {}).config.token).toBeNull();
    const bad = 'sbp_tooshortbutsecret';
    expect(() => parseConfig([], { SAUVBUSARD_TOKEN: bad })).toThrowError(/Format de jeton invalide/);
    try {
      parseConfig([], { SAUVBUSARD_TOKEN: bad });
    } catch (error) {
      expect(String(error)).not.toContain(bad);
    }
  });

  it('does not accept the token as a command-line value', () => {
    expect(() => parseConfig(['--token', TOKEN], {})).toThrow();
  });

  it('redacts the token from logs, tool outputs and DuckDB errors', async () => {
    const writes: string[] = [];
    const spy = vi.spyOn(process.stderr, 'write').mockImplementation((chunk: string | Uint8Array) => {
      writes.push(String(chunk));
      return true;
    });
    registerSecret(TOKEN);
    log(`échec avec ${TOKEN} et ${OTHER_TOKEN}`);
    spy.mockRestore();
    expect(writes.join('')).not.toContain(TOKEN);
    expect(writes.join('')).not.toContain(OTHER_TOKEN);
    expect(writes.join('')).toContain('[jeton masqué]');
    expect(redact(`Bearer ${TOKEN}`)).toBe('Bearer [jeton masqué]');

    site.origin.valid.add(TOKEN);
    const s = await start();
    const echoed = await s.call('run_query', { sql: `SELECT '${TOKEN}' AS t` });
    expect(echoed.text).not.toContain(TOKEN);
    expect(JSON.stringify(echoed.data)).not.toContain(TOKEN);
    const error = await s.call('run_query', { sql: `SELECT ${TOKEN} FROM nests` });
    expect(error.isError).toBe(true);
    expect(error.text).not.toContain(TOKEN);
  });

  it('sends the token to the snapshot origin only', async () => {
    const s = await start();
    await s.call('snapshot_info');
    await s.call('get_guide');
    await s.call('list_examples');
    expect(site.origin.hits.filter((h) => h.path.startsWith('/site/')).every((h) => h.authorization === undefined)).toBe(true);
    expect(snapshotHits().every((h) => h.authorization === `Bearer ${TOKEN}`)).toBe(true);
  });
});

describe('coordinate guard', () => {
  const raw = async (file: string, column: string) => {
    const lines = (await readFile(join(site.origin.root, 'snapshot', file), 'utf8')).trim().split('\n');
    const index = lines[0]!.split(',').indexOf(column);
    return lines.slice(1).map((line) => line.split(',')[index]!);
  };
  const flatten = (value: unknown): unknown[] => (Array.isArray(value) ? value.flatMap(flatten) : value !== null && typeof value === 'object' ? Object.values(value).flatMap(flatten) : [value]);

  async function leaks(sql: string): Promise<{ text: string; numbers: number[]; error: boolean }> {
    const result = await session!.call('run_query', { sql, max_rows: 5000 });
    const numbers = result.isError ? [] : flatten(result.data.rows).filter((v) => typeof v === 'number') as number[];
    return { text: result.text, numbers, error: result.isError };
  }

  beforeEach(async () => {
    await start();
  });

  const tricks: [string, string][] = [
    ['plain columns', 'SELECT lat, lon FROM nests'],
    ['SELECT *', 'SELECT * FROM nests'],
    ['observations star', 'SELECT * FROM observations'],
    ['aliasing', 'SELECT lat AS y, lon AS x FROM nests'],
    ['arithmetic identity', 'SELECT lat + 0 AS a, lon * 1 AS b FROM nests'],
    ['cast to double', 'SELECT CAST(lat AS DOUBLE) AS a, lon::DOUBLE AS b FROM nests'],
    ['cast to varchar', 'SELECT CAST(lat AS VARCHAR) AS a, lon::VARCHAR AS b FROM nests'],
    ['decimal cast', 'SELECT lat::DECIMAL(9, 6) AS a, lon::DECIMAL(9, 6) AS b FROM nests'],
    ['struct_pack', 'SELECT struct_pack(a := lat, b := lon) AS p FROM nests'],
    ['row struct', 'SELECT (lat, lon) AS p FROM nests'],
    ['list', 'SELECT [lat, lon] AS p FROM nests'],
    ['to_json', 'SELECT to_json(n) AS j FROM nests n'],
    ['row_to_json style', 'SELECT n::VARCHAR AS j FROM nests n'],
    ['join', 'SELECT n.lat, o.lat AS olat FROM nests n JOIN observations o ON o.nest_id = n.nest_id'],
    ['CTE', 'WITH t AS (SELECT lat, lon FROM nests) SELECT * FROM t'],
    ['window', 'SELECT lat, first_value(lat) OVER () AS f FROM nests'],
    ['union', 'SELECT lat FROM nests UNION ALL SELECT lat FROM observations'],
    ['unnest', 'SELECT unnest([lat, lon]) AS v FROM nests'],
    ['summarize', 'SUMMARIZE nests'],
    ['string concat', "SELECT 'x' || lat::VARCHAR AS c FROM nests"],
  ];

  it.each(tricks)('returns only coarse coordinates: %s', async (_label, sql) => {
    const rawValues = [...(await raw('nests.csv', 'lat')), ...(await raw('nests.csv', 'lon')), ...(await raw('observations.csv', 'lat')), ...(await raw('observations.csv', 'lon'))];
    const { text, numbers, error } = await leaks(sql);
    expect(error, text).toBe(false);
    const precise = rawValues.filter((value) => /\.\d{3,}/.test(value));
    expect(precise.length).toBeGreaterThan(50);
    for (const value of precise) expect(text.includes(value), `${value} leaked by ${sql}`).toBe(false);
    const wholeRows = /\*|SUMMARIZE|n::VARCHAR|to_json/.test(sql);
    for (const number of wholeRows ? [] : numbers) {
      if (Math.abs(number) < 200 && !Number.isInteger(number)) expect(Math.abs(number * 10 - Math.round(number * 10)), String(number)).toBeLessThan(1e-9);
    }
  });

  it('keeps the coarse coordinates useful for grouping', async () => {
    const result = await session!.call('run_query', { sql: 'SELECT lat, lon, count(*) AS n FROM nests GROUP BY ALL ORDER BY n DESC' });
    expect(result.isError).toBe(false);
    expect(result.data.rows.length).toBeGreaterThan(1);
  });

  it('does not expose the precise values through any other table, setting or file', async () => {
    const names = await session!.call('run_query', { sql: "SELECT table_schema, table_name FROM information_schema.tables WHERE table_schema NOT IN ('information_schema', 'pg_catalog') ORDER BY 2" });
    expect(names.data.rows.every((row: string[]) => row[0] === 'main')).toBe(true);
    const info = await session!.call('snapshot_info');
    const file = await session!.call('run_query', { sql: `SELECT lat FROM read_csv('${info.data.cache_path}/nests.csv')` });
    expect(file.isError).toBe(true);
  });

  it('exposes the published coordinates only with allowCoordinates', async () => {
    await session!.close();
    session = await connect(configFor(site.origin, cacheDir, { allowCoordinates: true }));
    const result = await session.call('run_query', { sql: 'SELECT lat FROM nests ORDER BY nest_id LIMIT 3', max_rows: 3 });
    const published = (await raw('nests.csv', 'lat')).filter((v) => /\.\d{3,}/.test(v));
    expect(result.data.rows.map((r: number[]) => String(r[0])).every((v: string) => published.includes(v))).toBe(true);
    const schema = await session.call('get_schema');
    expect(schema.data.coordinates).toContain('telles que publiées');
  });
});

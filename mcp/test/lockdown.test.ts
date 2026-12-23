import { afterAll, beforeAll, describe, expect, it } from 'vitest';
import { configFor, connect, makeSite, tempDir, type Session } from './helpers.js';

let session: Session;
let cleanup: () => Promise<void>;
let cacheDir: string;

beforeAll(async () => {
  const site = await makeSite();
  cleanup = site.cleanup;
  cacheDir = await tempDir();
  session = await connect(configFor(site.origin, cacheDir));
});

afterAll(async () => {
  await session.close();
  await cleanup();
});

const refused: [string, string][] = [
  ['reading a local file', "SELECT * FROM read_csv('/etc/passwd')"],
  ['reading a local file with a text reader', "SELECT * FROM read_text('/etc/passwd')"],
  ['listing the filesystem', "SELECT * FROM glob('/*')"],
  ['reading a remote parquet file', "SELECT * FROM read_parquet('https://example.test/x.parquet')"],
  ['reading a remote csv file', "SELECT * FROM read_csv('http://example.test/x.csv')"],
  ['COPY TO a file', "COPY (SELECT 1) TO '/tmp/sauvbusard-mcp-leak.csv'"],
  ['COPY FROM a file', "COPY nests FROM '/etc/passwd'"],
  ['ATTACH', "ATTACH '/tmp/sauvbusard-mcp-leak.db' AS leak"],
  ['INSTALL', 'INSTALL httpfs'],
  ['LOAD', 'LOAD httpfs'],
  ['SET', 'SET enable_external_access = true'],
  ['SET lock_configuration', 'SET lock_configuration = false'],
  ['SET memory_limit', "SET memory_limit = '100GB'"],
  ['RESET', 'RESET enable_external_access'],
  ['PRAGMA assignment', 'PRAGMA threads = 64'],
  ['PRAGMA memory_limit', "PRAGMA memory_limit = '100GB'"],
  ['CALL', 'CALL pragma_version()'],
  ['two statements', 'SELECT 1; SELECT 2'],
  ['a read followed by a write', 'SELECT 1; DROP TABLE nests'],
  ['CREATE TABLE', 'CREATE TABLE leak AS SELECT 1'],
  ['CREATE VIEW', 'CREATE VIEW leak AS SELECT 1'],
  ['INSERT', "INSERT INTO codes VALUES ('x', 'y', 'z')"],
  ['UPDATE', "UPDATE nests SET status = 'x'"],
  ['DELETE', 'DELETE FROM nests'],
  ['DROP', 'DROP TABLE nests'],
  ['ALTER', 'ALTER TABLE nests RENAME TO gone'],
  ['EXPORT DATABASE', "EXPORT DATABASE '/tmp/sauvbusard-mcp-export'"],
  ['transaction control', 'BEGIN'],
  ['COMMIT', 'COMMIT'],
  ['PREPARE', 'PREPARE p AS SELECT 1'],
  ['VACUUM', 'VACUUM'],
  ['query() running a write', "SELECT * FROM query('CREATE TABLE leak AS SELECT 1')"],
  ['EXPLAIN ANALYZE reading a file', "EXPLAIN ANALYZE SELECT * FROM read_csv('/etc/passwd')"],
];

describe('read-only lock-down', () => {
  it.each(refused)('refuses %s', async (_label, sql) => {
    const result = await session.call('run_query', { sql });
    expect(result.isError).toBe(true);
    expect(result.text.length).toBeGreaterThan(10);
  });

  it.each(refused)('explain_query refuses %s', async (_label, sql) => {
    const result = await session.call('explain_query', { sql });
    expect(result.isError).toBe(true);
  });

  it('cannot read the cached snapshot files directly', async () => {
    const info = await session.call('snapshot_info');
    const result = await session.call('run_query', { sql: `SELECT * FROM read_csv('${info.data.cache_path}/nests.csv')` });
    expect(result.isError).toBe(true);
    expect(result.text).toContain('disabled by configuration');
  });

  it('keeps the engine configuration locked and the catalog intact after the attempts', async () => {
    const settings = await session.call('run_query', {
      sql: "SELECT name, value FROM duckdb_settings() WHERE name IN ('enable_external_access', 'lock_configuration', 'autoinstall_known_extensions', 'autoload_known_extensions') ORDER BY name",
    });
    expect(settings.isError).toBe(false);
    expect(Object.fromEntries(settings.data.rows)).toEqual({
      autoinstall_known_extensions: 'false',
      autoload_known_extensions: 'false',
      enable_external_access: 'false',
      lock_configuration: 'true',
    });
    const tables = await session.call('run_query', { sql: 'SELECT table_name, table_type FROM information_schema.tables ORDER BY 1' });
    expect(tables.data.rows.map((row: string[]) => row[0])).toEqual(['chicks', 'codes', 'departements', 'nest_visits', 'nests', 'observations', 'species']);
    expect(tables.data.rows.every((row: string[]) => row[1] === 'BASE TABLE')).toBe(true);
    const count = await session.call('run_query', { sql: 'SELECT count(*) FROM nests' });
    expect(count.data.rows).toEqual([[43]]);
  });

  it('rolls back state created by EXPLAIN ANALYZE of a write', async () => {
    await session.call('run_query', { sql: 'EXPLAIN ANALYZE CREATE TEMP TABLE leak AS SELECT 1' });
    const leftovers = await session.call('run_query', { sql: "SELECT count(*) FROM duckdb_tables() WHERE table_name = 'leak'" });
    expect(leftovers.data.rows).toEqual([[0]]);
  });

  it('names the refused statement kind', async () => {
    const result = await session.call('run_query', { sql: 'DELETE FROM nests' });
    expect(result.text).toContain('DELETE');
    expect(result.text).toContain('lecture');
  });

  it('accepts the allowed read statements', async () => {
    for (const sql of ['SELECT 1', 'WITH x AS (SELECT 1 AS a) SELECT * FROM x', 'FROM species LIMIT 1', 'DESCRIBE nests', 'SUMMARIZE species', 'SHOW TABLES', 'EXPLAIN SELECT 1']) {
      const result = await session.call('run_query', { sql });
      expect(result.isError, `${sql}: ${result.text}`).toBe(false);
    }
  });
});

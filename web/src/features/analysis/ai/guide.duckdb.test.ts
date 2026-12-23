import { createRequire } from 'node:module';
import { readFileSync } from 'node:fs';
import { dirname, resolve } from 'node:path';
import { fileURLToPath } from 'node:url';
import { afterAll, beforeAll, describe, expect, it } from 'vitest';
import { loadGuide } from '../../../../scripts/guide.mjs';
import { TABLES } from '../../../lib/opendata/schema';

const require = createRequire(import.meta.url);
const here = dirname(fileURLToPath(import.meta.url));
const snapshotDir = resolve(here, '../../../../public/sample-snapshot');
const guide = loadGuide();

interface Conn {
  query(sql: string): { toArray(): { toJSON(): Record<string, unknown> }[] };
}

let conn: Conn;
let db: { terminate?: () => void };

function rows(sql: string): Record<string, unknown>[] {
  return conn
    .query(sql)
    .toArray()
    .map((r) => Object.fromEntries(Object.entries(r.toJSON()).map(([k, v]) => [k, typeof v === 'bigint' ? Number(v) : v])));
}

const statements = (sql: string) => sql.split(/;\s*\n/).map((s) => s.trim()).filter(Boolean);

beforeAll(async () => {
  const duckdb = require('@duckdb/duckdb-wasm/dist/duckdb-node-blocking.cjs');
  const dist = dirname(require.resolve('@duckdb/duckdb-wasm/dist/duckdb-node-blocking.cjs'));
  const bundles = {
    mvp: { mainModule: resolve(dist, 'duckdb-mvp.wasm'), mainWorker: resolve(dist, 'duckdb-node-mvp.worker.cjs') },
    eh: { mainModule: resolve(dist, 'duckdb-eh.wasm'), mainWorker: resolve(dist, 'duckdb-node-eh.worker.cjs') },
  };
  const instance = await duckdb.createDuckDB(bundles, new duckdb.VoidLogger(), duckdb.NODE_RUNTIME);
  await instance.instantiate(() => undefined);
  instance.open({});
  db = instance;
  conn = instance.connect();
  for (const file of [...TABLES.map((t) => t.file), 'manifest.json']) {
    instance.registerFileText(file, readFileSync(resolve(snapshotDir, file), 'utf8'));
  }
  const setup = guide.blocks.find((b) => b.lang === 'sql' && b.section.includes('Charger'));
  if (!setup) throw new Error('bloc de chargement introuvable dans la section « Charger les données »');
  for (const statement of statements(setup.code)) conn.query(statement);
}, 120_000);

afterAll(() => db?.terminate?.());

describe('guide schema against the snapshot', () => {
  it('documents exactly the tables created by the site', () => {
    expect(guide.tables.map((t) => t.name).sort()).toEqual(TABLES.map((t) => t.name).sort());
    for (const t of guide.tables) expect(t.file, t.name).toBe(TABLES.find((x) => x.name === t.name)!.file);
  });

  for (const table of TABLES) {
    describe(table.name, () => {
      const doc = guide.tables.find((t) => t.name === table.name)!;

      it('lists the columns and types of DESCRIBE, in order', () => {
        const actual = rows(`DESCRIBE ${table.name}`).map((r) => [r.column_name, r.column_type]);
        expect(doc.columns.map((c) => [c.name, c.type])).toEqual(actual);
      });

      it('matches the CSV header and the types of the site', () => {
        const header = readFileSync(resolve(snapshotDir, table.file), 'utf8').split('\n')[0]!.trim().split(',');
        expect(doc.columns.map((c) => c.name)).toEqual(header);
        expect(doc.columns.map((c) => [c.name, c.type])).toEqual(table.columns);
      });

      it('never has NULL in a column documented as not nullable', () => {
        for (const col of doc.columns.filter((c) => !c.nullable)) {
          const [r] = rows(`SELECT count(*) FILTER (WHERE "${col.name}" IS NULL)::BIGINT AS n FROM ${table.name}`);
          expect(r!.n, `${table.name}.${col.name}`).toBe(0);
        }
      });

      it('only holds documented values', () => {
        for (const col of doc.columns) {
          const allowed =
            col.values.kind === 'enum' ? col.values.values : col.values.kind === 'list' ? guide.vocabularies[col.values.list]?.map((v) => v.code) : null;
          if (col.values.kind === 'list') expect(allowed, `liste ${col.values.list}`).toBeDefined();
          if (!allowed) continue;
          const found = rows(`SELECT DISTINCT "${col.name}"::VARCHAR AS v FROM ${table.name} WHERE "${col.name}" IS NOT NULL`).map((r) => r.v as string);
          expect(allowed, `${table.name}.${col.name}`).toEqual(expect.arrayContaining(found));
        }
      });
    });
  }

  it('has vocabularies identical to codes.csv', () => {
    const actual: Record<string, { code: string; label_fr: string }[]> = {};
    for (const r of rows('SELECT list, code, label_fr FROM codes')) (actual[r.list as string] ??= []).push({ code: r.code as string, label_fr: r.label_fr as string });
    expect(guide.vocabularies).toEqual(actual);
  });
});

describe('guide queries', () => {
  const queries = guide.blocks.filter((b) => b.lang === 'sql' && !b.section.includes('Charger'));

  it('contains at least 20 worked examples with a question, a query and a reading', () => {
    expect(guide.examples.length).toBeGreaterThanOrEqual(20);
    for (const e of guide.examples) {
      expect(e.question, e.id).not.toBe('');
      expect(e.sql, e.id).not.toBe('');
      expect(e.reading, e.id).not.toBe('');
    }
  });

  for (const block of queries) {
    const label = block.code.split('\n')[0]!.slice(0, 70);
    it(`runs and returns rows: ${label}`, () => {
      const result = conn.query(block.code.replace(/;\s*$/, ''));
      expect(result.toArray().length).toBeGreaterThan(0);
    });
  }
});

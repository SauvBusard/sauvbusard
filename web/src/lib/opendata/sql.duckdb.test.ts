import { createRequire } from 'node:module';
import { readFileSync } from 'node:fs';
import { dirname, resolve } from 'node:path';
import { fileURLToPath } from 'node:url';
import { afterAll, beforeAll, describe, expect, it } from 'vitest';
import { compareZone } from './compare';
import { FINISHED, NO_FILTERS, rateBySql, where, yearlyTilesSql, type Filters } from './queries';
import { compareEffortSql, compareNestsSql } from './queries.effort';
import { barsChartSpec, lossItems } from './charts.pages';
import { LIGHT } from './plot.svelte';
import { lossesSql } from './queries.repro';
import { createTableSql, TABLES } from './schema';

const require = createRequire(import.meta.url);
const here = dirname(fileURLToPath(import.meta.url));
const snapshotDir = resolve(here, '../../../fixtures/sample-snapshot');
const expected = JSON.parse(readFileSync(resolve(here, '../../../../qa/seed/expected.json'), 'utf8'));
const dataset = JSON.parse(readFileSync(resolve(here, '../../../../qa/seed/dataset.json'), 'utf8'));

interface Conn {
  query(sql: string): { toArray(): { toJSON(): Record<string, unknown> }[] };
}

let conn: Conn;
let db: { terminate?: () => void };

function rows<T = Record<string, number | string | null>>(sql: string): T[] {
  return conn.query(sql).toArray().map((r) => {
    const o = r.toJSON();
    return Object.fromEntries(Object.entries(o).map(([k, v]) => [k, typeof v === 'bigint' ? Number(v) : v])) as T;
  });
}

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
  for (const table of TABLES) {
    const file = resolve(snapshotDir, table.file);
    instance.registerFileText(table.file, readFileSync(file, 'utf8'));
    conn.query(createTableSql(table, table.file));
  }
}, 120_000);

afterAll(() => db?.terminate?.());

const f = (patch: Partial<Filters>): Filters => ({ ...NO_FILTERS, ...patch });

describe('sample snapshot', () => {
  it('holds the nests and observations of qa/seed/dataset.json (run web/scripts/refresh-sample.sh when it does not)', () => {
    const live = (list: { deleted_at?: string | null }[]) => list.filter((r) => !r.deleted_at).length;
    const [n] = rows<{ n: number }>('SELECT count(*)::BIGINT AS n FROM nests');
    const [o] = rows<{ n: number }>('SELECT count(*)::BIGINT AS n FROM observations');
    expect(n!.n, 'nests').toBe(live(dataset.nests));
    expect(o!.n, 'observations').toBe(live(dataset.observations));
  });
});

type Tiles = Record<string, number>;
const KEYS = ['pairs_observed', 'nests_located', 'nests_with_intervention', 'nests_failed', 'nests_success', 'fledged_total', 'fledged_thanks_to_protection'];

describe('tiles against qa/seed/expected.json', () => {
  const cases: [string, Partial<Filters>, string][] = [
    ['2024', { year: 2024 }, 'y2024'],
    ['2025', { year: 2025 }, 'y2025'],
    ['2026', { year: 2026 }, 'y2026'],
    ['2026 dep 54', { year: 2026, departement: '54' }, 'y2026.d54'],
    ['2025 dep 88', { year: 2025, departement: '88' }, 'y2025.d88'],
    ['2026 region 44', { year: 2026, region: '44' }, 'y2026.r44'],
    ['2026 cyaneus dep 54', { year: 2026, departement: '54', species: ['cyaneus'] }, 'y2026.d54.cyaneus'],
  ];
  for (const [name, patch, key] of cases) {
    it(name, () => {
      const filters = f(patch);
      const all = rows<Tiles>(yearlyTilesSql(filters));
      const row = all.find((r) => r.year === filters.year)!;
      const totals = expected.summary[key].totals;
      for (const k of KEYS) expect(row?.[k] ?? 0, k).toBe(totals[k]);
    });
  }
});

describe('groups against qa/seed/expected.json', () => {
  it('habitats per season', () => {
    for (const year of [2024, 2025, 2026]) {
      const got = rows<{ key: string; nests: number; successes: number; failures: number; fledged: number }>(rateBySql('habitat', f({ year })));
      for (const e of expected.habitats[`y${year}`].filter((r: { code: string | null }) => r.code)) {
        const g = got.find((r) => r.key === e.code)!;
        expect([g.nests, g.successes, g.failures, g.fledged], `${year} ${e.code}`).toEqual([e.nests, e.nests_success, e.nests_failed, e.fledged_total]);
      }
    }
  });

  it('protection methods per season', () => {
    for (const year of [2024, 2025, 2026]) {
      const got = rows<{ key: string; nests: number; successes: number; failures: number; fledged: number }>(rateBySql('protection_method', f({ year })));
      for (const e of expected.protections[`y${year}`]) {
        const g = got.find((r) => r.key === e.code)!;
        expect([g.nests, g.successes, g.failures, g.fledged], `${year} ${e.code}`).toEqual([e.nests, e.nests_success, e.nests_failed, e.fledged_total]);
      }
    }
  });

  it('departements and regions', () => {
    for (const y of [2025, 2026]) {
      const dep = rows<{ key: string; nests: number; successes: number; failures: number; fledged: number }>(rateBySql('departement_code', f({ year: y })));
      const obs = rows<{ code: string; n: number }>(`SELECT departement_code AS code, count(*)::BIGINT AS n FROM observations ${where(f({ year: y }), 'obs')} GROUP BY 1`);
      for (const e of expected.areas[`departement.y${y}`]) {
        const g = dep.find((r) => r.key === e.code)!;
        expect([g.nests, g.successes, g.failures, g.fledged]).toEqual([e.nests, e.nests_success, e.nests_failed, e.fledged_total]);
        expect(obs.find((r) => r.code === e.code)!.n).toBe(e.observations);
      }
    }
    const reg = rows<{ key: string; nests: number }>(rateBySql('region_code', f({ year: 2026 })));
    expect(reg.find((r) => r.key === '44')!.nests).toBe(expected.areas['region.y2026'][0].nests);
  });

  it('finished nests are successes plus failures', () => {
    const [r] = rows<{ finished: number; successes: number; failures: number }>(rateBySql('region_code', f({ year: 2025 }), { extra: [FINISHED] }));
    expect(r!.finished).toBe(r!.successes + r!.failures);
  });
});

describe('season against the three previous ones', () => {
  it('matches the yearly counts of expected.json for department 54', () => {
    const nests = rows<{ key: string; year: number; nests: number; successes: number; finished: number; s: number; q: number; fledged: number }>(compareNestsSql('departement_code', NO_FILTERS, 2026));
    const effort = rows<{ key: string; year: number; k: number; days: number }>(compareEffortSql('departement_code', NO_FILTERS, 2026));
    const dep = nests.filter((r) => r.key === '54');
    const c = compareZone(dep, effort.filter((r) => r.key === '54'), 2026);
    const years = expected.years.d54 as { year: number; nests: number; fledged_total: number }[];
    const prev = years.filter((y) => y.year < 2026);
    expect(c.nests.value).toBe(years.find((y) => y.year === 2026)!.nests);
    expect(c.nests.baseline).toBeCloseTo(prev.reduce((s, y) => s + y.nests, 0) / prev.length, 9);
    expect(c.fledged.baseline).toBeCloseTo(prev.reduce((s, y) => s + y.fledged_total, 0) / prev.length, 9);
    expect(c.nests.years).toEqual([2023, 2024, 2025]);
  });
});

describe('losses chart on the sample snapshot', () => {
  const parse = (line: string) => [...line.matchAll(/("([^"]|"")*"|[^,]*)(,|$)/g)].slice(0, -1).map((m) => m[1]!.replace(/^"|"$/g, '').replace(/""/g, '"'));
  const csv = readFileSync(resolve(snapshotDir, 'nests.csv'), 'utf8').trim().split('\n');
  const head = parse(csv[0]!);
  const nests = csv.slice(1).map((line) => Object.fromEntries(parse(line).map((v, i) => [head[i]!, v])));
  const finished = ['fledged', 'fledged_cleared', 'failed', 'failed_protected'];

  for (const year of [2023, 2024, 2025, 2026]) {
    it(`matches an independent sum of nests.csv for ${year}`, () => {
      const [l] = rows<{ nests: number; chicks_max: number; eggs_unhatched: number }>(lossesSql(f({ year })));
      const own = nests.filter((n) => Number(n.season_year) === year && finished.includes(n.status!));
      expect(l!.nests).toBe(own.length);
      expect(l!.chicks_max).toBe(own.reduce((s, n) => s + Number(n.chicks_max || 0), 0));
      expect(l!.eggs_unhatched).toBe(own.reduce((s, n) => s + Number(n.eggs_unhatched || 0), 0));
    });
  }

  it('draws zero-length bars on a 0 to 100 % scale instead of full-width bars', () => {
    const [l] = rows<Parameters<typeof lossItems>[0] & object>(lossesSql(f({ year: 2025 })));
    const items = lossItems(l as never);
    expect(items).toHaveLength(4);
    expect(items.every((i) => i.value === 0 && i.count === 0)).toBe(true);
    const spec = barsChartSpec({ title: 't', subtitle: 's', items, horizontal: true, percent: true, valueLabel: 'Part', countLabel: 'Effectif', summary: '' });
    expect((spec.options(LIGHT, 700).x as { domain: number[] }).domain).toEqual([0, 1]);
  });
});

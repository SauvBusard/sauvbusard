import { readFileSync } from 'node:fs';
import { describe, expect, it } from 'vitest';
import { BLOCKED_COLUMN, toCsv } from '../export/csv';
import { exportableColumns } from '../table/model';
import { nestColumns } from '../../features/nests/columns';
import { buildObservationColumns } from '../../features/observations/columns';
import { TABLES } from './schema';

const read = (f: string) => readFileSync(new URL(`../../../public/sample-snapshot/${f}`, import.meta.url), 'utf8');

describe('export privacy', () => {
  it('blocks the farmer contact in every CSV writer', () => {
    expect(toCsv(['id', 'farmer_contact'], [['1', '06 00 00 00 00']])).toBe('id\r\n1\r\n');
    expect(BLOCKED_COLUMN.test('farmer_contact')).toBe(true);
  });

  it('table exports carry no coordinate or contact column', () => {
    const nests = nestColumns(() => null);
    const obs = buildObservationColumns(() => null);
    for (const cols of [nests, obs]) {
      const keys = exportableColumns(cols as never, cols.map((c) => c.key)).map((c) => c.key);
      expect(keys.filter((k) => /^(lat|lon|latitude|longitude)$|contact|exact/i.test(k))).toEqual([]);
    }
  });

  it('the member snapshot has no contact column and carries exact positions', () => {
    const header = (f: string) => read(f).split('\n', 1)[0]!;
    for (const f of ['observations.csv', 'nests.csv', 'nest_visits.csv', 'chicks.csv']) expect(header(f)).not.toMatch(/contact|phone|email|address/i);
    const rows = read('observations.csv').trim().split('\n').slice(1);
    const at = header('observations.csv').split(',').indexOf('location_precision');
    const precisions = new Set(rows.map((r) => r.split(',')[at]));
    expect([...precisions]).toEqual(['exact']);
    const lat = header('observations.csv').split(',').indexOf('lat');
    expect(rows.some((r) => (r.split(',')[lat] ?? '').split('.')[1]?.length! > 2)).toBe(true);
    expect(JSON.parse(read('manifest.json'))).not.toHaveProperty('blur_grid_m');
    expect(JSON.stringify(TABLES)).not.toMatch(/farmer_contact/);
  });
});

import { describe, expect, it } from 'vitest';
import { buildListQuery, chooseMode, listKey, pageQuery, serverSortParam } from './list';
import type { ColumnDef } from './types';

const col = (key: string, serverSort?: string) => ({ key, serverSort }) as ColumnDef<unknown>;

describe('list helpers', () => {
  it('chooses client mode up to 20 000 rows', () => {
    expect(chooseMode(20000, 5000, true)).toBe('client');
    expect(chooseMode(20001, 5000, true)).toBe('server');
    expect(chooseMode(null, 5000, false)).toBe('client');
    expect(chooseMode(null, 5000, true)).toBeNull();
    expect(chooseMode(null, 20005, true)).toBe('server');
  });
  it('uses the first sort key that the server supports', () => {
    const cols = [col('date', 'observed_at'), col('marque')];
    expect(serverSortParam([{ key: 'marque', desc: false }, { key: 'date', desc: true }], cols)).toBe('-observed_at');
    expect(serverSortParam([{ key: 'marque', desc: false }], cols)).toBeNull();
    expect(serverSortParam([], cols)).toBeNull();
  });
  it('builds the query without sort, limit or view and adds extras', () => {
    const q = buildListQuery('observations', new URLSearchParams('esp=pygargus&tri=-date&q=R12'), { bbox: '1,2,3,4', nest_id: null });
    expect(q).toEqual({ species: 'pygargus', bbox: '1,2,3,4' });
  });
  it('builds page queries', () => {
    expect(pageQuery({ year: 2026 }, null, null, true)).toEqual({ year: 2026, view: 'summary', limit: 5000, include_total: true });
    expect(pageQuery({}, 'abc', '-updated_at', false)).toEqual({ view: 'summary', limit: 5000, cursor: 'abc', sort: '-updated_at' });
  });
  it('builds a stable key starting with the collection', () => {
    expect(listKey('nests', { b: 1, a: 'x' }, null)).toBe('nests?a=x&b=1');
    expect(listKey('nests', {}, '-status')).toBe('nests?sort=-status');
  });
});

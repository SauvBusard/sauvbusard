import { describe, expect, it } from 'vitest';
import { appendMore, dropRows, loadedRows, moreFor, nextCursor, patchRows, pruneSelection, selectionWithKind, shownData, type Loaded } from './listState';
import { parseSort, serializeSort } from './urlstate.svelte';

interface Row {
  id: string;
  n: number;
}
const rowId = (r: Row) => r.id;
const base = (rows: Row[], cursor: string | null = null): Loaded<Row> => ({ rows, total: rows.length, mode: 'server', cursor });
const rows = (...ids: string[]): Row[] => ids.map((id, n) => ({ id, n }));

describe('paging', () => {
  it('appends pages after the base and moves the cursor', () => {
    const b = base(rows('a', 'b'), 'c1');
    const more = appendMore(null, b, rows('c'), 'c2');
    expect(loadedRows(b, more, null).map(rowId)).toEqual(['a', 'b', 'c']);
    expect(nextCursor(b, more)).toBe('c2');
    const again = appendMore(more, b, rows('d'), null);
    expect(loadedRows(b, again, null).map(rowId)).toEqual(['a', 'b', 'c', 'd']);
    expect(nextCursor(b, again)).toBeNull();
  });
  it('ignores pages that belong to a previous base after a refetch', () => {
    const old = base(rows('a'), 'x');
    const more = appendMore(null, old, rows('b'), null);
    const fresh = base(rows('a', 'z'), null);
    expect(moreFor(more, fresh)).toBeNull();
    expect(loadedRows(fresh, moreFor(more, fresh), null).map(rowId)).toEqual(['a', 'z']);
  });
  it('shows partial rows while the first load runs', () => {
    expect(loadedRows(undefined, null, rows('a')).map(rowId)).toEqual(['a']);
    expect(loadedRows(undefined, null, null)).toEqual([]);
  });
});

describe('keepPrevious', () => {
  it('keeps the previous data while the new key loads', () => {
    expect(shownData(undefined, 'old', true)).toBe('old');
    expect(shownData(undefined, 'old', false)).toBeUndefined();
    expect(shownData('new', 'old', true)).toBe('new');
  });
});

describe('patch and remove', () => {
  it('patches one row without touching the others', () => {
    const out = patchRows(rows('a', 'b'), rowId, 'b', { n: 9 });
    expect(out.map((r) => r.n)).toEqual([0, 9]);
  });
  it('drops rows by id', () => {
    expect(dropRows(rows('a', 'b', 'c'), rowId, ['a', 'c']).map(rowId)).toEqual(['b']);
  });
});

describe('selection', () => {
  const keys = ['o:1', 'o:2', 'n:7'];
  it('replaces only the keys of one kind', () => {
    expect(selectionWithKind(keys, 'o:', ['3'])).toEqual(['n:7', 'o:3']);
    expect(selectionWithKind(keys, 'n:', [])).toEqual(['o:1', 'o:2']);
  });
  it('survives a refetch that still contains the rows', () => {
    const present = new Set(['1', '2', '5']);
    const next = pruneSelection(keys, 'o:', present);
    expect(next).toBe(keys);
  });
  it('drops a removed row and keeps the other kinds', () => {
    expect(pruneSelection(keys, 'o:', new Set(['2']))).toEqual(['o:2', 'n:7']);
  });
  it('keeps everything while the list is not fully loaded', () => {
    expect(pruneSelection(keys, 'o:', null)).toBe(keys);
  });
});

describe('sort in the URL', () => {
  it('round-trips the sort param', () => {
    for (const value of ['date', '-date', 'species,-updated_at', 'a,-b,c']) {
      expect(serializeSort(parseSort(value))).toBe(value.replace(/^date$/, 'observed_at').replace(/^-date$/, '-observed_at'));
    }
    expect(serializeSort(parseSort(null))).toBeNull();
    const sort = [{ key: 'status', desc: true }, { key: 'code', desc: false }];
    expect(parseSort(serializeSort(sort))).toEqual(sort);
  });
});

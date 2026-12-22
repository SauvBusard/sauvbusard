import { describe, expect, it } from 'vitest';
import { csvFileName, exportableColumns, filterRows, fitColumns, rangeIds, sortRows, toCsv } from './model';
import type { ColumnDef } from './types';

interface Row {
  id: string;
  species: string;
  date: string;
  count: number | null;
  notes: string;
  farmer_contact?: string;
}

const col = (key: keyof Row, extra: Partial<ColumnDef<Row>> = {}): ColumnDef<Row> => ({
  key,
  label: key === 'species' ? 'Espèce' : key,
  width: 100,
  defaultVisible: true,
  value: (r) => (r[key] as string | number | null | undefined) ?? null,
  text: (r) => String(r[key] ?? ''),
  ...extra,
});

const columns = [col('species', { searchable: true }), col('date'), col('count', { align: 'end' }), col('notes', { searchable: true }), col('farmer_contact', { searchable: true })];
const rows: Row[] = [
  { id: '1', species: 'Élan', date: '2026-06-14', count: 3, notes: 'chasse, colza', farmer_contact: 'Fictif 00' },
  { id: '2', species: 'Busard', date: '2026-06-13', count: null, notes: 'x' },
  { id: '3', species: 'Busard', date: '2026-06-15', count: 10, notes: 'R12' },
  { id: '4', species: 'Alouette', date: '2026-06-15', count: 2, notes: '' },
];

describe('sortRows', () => {
  it('sorts by several keys with French collation and nulls last', () => {
    const out = sortRows(rows, columns, [
      { key: 'species', desc: false },
      { key: 'date', desc: true },
    ]);
    expect(out.map((r) => r.id)).toEqual(['4', '3', '2', '1']);
  });
  it('puts nulls last in both directions and compares numbers numerically', () => {
    expect(sortRows(rows, columns, [{ key: 'count', desc: false }]).map((r) => r.id)).toEqual(['4', '1', '3', '2']);
    expect(sortRows(rows, columns, [{ key: 'count', desc: true }]).map((r) => r.id)).toEqual(['3', '1', '4', '2']);
  });
  it('is stable and returns the input without keys', () => {
    expect(sortRows(rows, columns, [])).toBe(rows);
  });
});

describe('filterRows', () => {
  it('matches accent-insensitively on visible searchable columns only', () => {
    expect(filterRows(rows, columns, ['species', 'notes'], 'elan').map((r) => r.id)).toEqual(['1']);
    expect(filterRows(rows, columns, ['species', 'notes'], 'r12').map((r) => r.id)).toEqual(['3']);
    expect(filterRows(rows, columns, ['date'], 'r12')).toHaveLength(4);
    expect(filterRows(rows, columns, ['species', 'notes'], 'Fictif')).toHaveLength(0);
  });
});

describe('toCsv', () => {
  it('starts with id then visible columns with French headers and never exports the farmer contact', () => {
    const csv = toCsv(rows, columns, (r) => r.id, ['species', 'farmer_contact', 'notes']);
    expect(csv.endsWith('\r\n')).toBe(true);
    const lines = csv.trim().split('\r\n');
    expect(lines[0]).toBe('id,Espèce,notes');
    expect(lines[1]).toBe('1,Élan,"chasse, colza"');
    expect(csv).not.toContain('Fictif');
    expect(csv).not.toContain('farmer_contact');
  });
  it('drops the farmer contact by column key whatever its French label', () => {
    const cols = [col('species'), col('farmer_contact', { label: 'Contact exploitant', exportable: true })];
    const csv = toCsv(rows, cols, (r) => r.id, ['species', 'farmer_contact']);
    expect(csv).not.toContain('Contact exploitant');
    expect(csv).not.toContain('Fictif');
  });
  it('skips columns flagged not exportable', () => {
    const cols = [col('species'), col('notes', { exportable: false })];
    expect(exportableColumns(cols, ['species', 'notes']).map((c) => c.key)).toEqual(['species']);
  });
  it('names the file after the noun and the Paris date', () => {
    expect(csvFileName('nids', new Date('2026-12-21T12:00:00Z'))).toBe('sauvbusard-nids-2026-12-21.csv');
  });
});

describe('rangeIds', () => {
  it('returns the inclusive range in either direction', () => {
    expect(rangeIds(['a', 'b', 'c', 'd'], 'b', 'd')).toEqual(['b', 'c', 'd']);
    expect(rangeIds(['a', 'b', 'c', 'd'], 'c', 'a')).toEqual(['a', 'b', 'c']);
  });
});

describe('fitColumns', () => {
  const mk = (key: string, priority?: number): ColumnDef<unknown> => ({ key, label: key, width: 100, defaultVisible: true, priority, value: () => null, text: () => '' });
  const cols = [mk('a'), mk('b', 1), mk('c', 2), mk('d', 2), mk('e', 3)];
  const w = (c: ColumnDef<unknown>) => c.width;

  it('keeps everything when it fits', () => {
    expect(fitColumns(cols, w, 500, 0)).toEqual([]);
  });
  it('hides the highest priority number first, the rightmost on ties', () => {
    expect(fitColumns(cols, w, 400, 0)).toEqual(['e']);
    expect(fitColumns(cols, w, 300, 0)).toEqual(['e', 'd']);
  });
  it('never hides columns without priority', () => {
    expect(fitColumns(cols, w, 10, 0)).toEqual(['e', 'd', 'c', 'b']);
  });
  it('counts the reserved width', () => {
    expect(fitColumns(cols, w, 500, 36)).toEqual(['e']);
  });
});

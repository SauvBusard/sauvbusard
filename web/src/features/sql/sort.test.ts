import { describe, expect, it } from 'vitest';
import { columnWidths, formatCell, nextSort, sortOrder } from './sort';

const rows = [
  ['b', 3],
  ['a', null],
  ['c', 1],
];

describe('sortOrder', () => {
  it('keeps the original order without sort', () => {
    expect([...sortOrder(rows, null)]).toEqual([0, 1, 2]);
  });
  it('sorts numbers ascending with nulls last', () => {
    expect([...sortOrder(rows, { col: 1, dir: 'asc' })]).toEqual([2, 0, 1]);
  });
  it('sorts descending with nulls last', () => {
    expect([...sortOrder(rows, { col: 1, dir: 'desc' })]).toEqual([0, 2, 1]);
  });
  it('sorts strings', () => {
    expect([...sortOrder(rows, { col: 0, dir: 'asc' })]).toEqual([1, 0, 2]);
  });
});

describe('helpers', () => {
  it('cycles the sort', () => {
    const a = nextSort(null, 0);
    const b = nextSort(a, 0);
    expect(a).toEqual({ col: 0, dir: 'asc' });
    expect(b).toEqual({ col: 0, dir: 'desc' });
    expect(nextSort(b, 0)).toBeNull();
  });
  it('rounds floats and blanks nulls', () => {
    expect(formatCell(1.234567)).toBe('1.2346');
    expect(formatCell(null)).toBe('');
    expect(formatCell(2026)).toBe('2026');
  });
  it('bounds column widths', () => {
    const w = columnWidths(['a', 'long_column_name'], [['x'.repeat(100), 1]]);
    expect(w[0]).toBe(320);
    expect(w[1]).toBeGreaterThanOrEqual(72);
  });
});

import type { Cell } from '../../lib/export/csv';

export type SortDir = 'asc' | 'desc';

export interface Sort {
  col: number;
  dir: SortDir;
}

function compare(a: Cell, b: Cell): number {
  if (a === b) return 0;
  if (a === null) return 1;
  if (b === null) return -1;
  if (typeof a === 'number' && typeof b === 'number') return a - b;
  return String(a).localeCompare(String(b), 'fr', { numeric: true });
}

export function sortOrder(rows: Cell[][], sort: Sort | null): Uint32Array {
  const order = new Uint32Array(rows.length);
  for (let i = 0; i < order.length; i++) order[i] = i;
  if (!sort) return order;
  const sign = sort.dir === 'asc' ? 1 : -1;
  const { col } = sort;
  return order.sort((x, y) => {
    const a = rows[x]![col] ?? null;
    const b = rows[y]![col] ?? null;
    if (a === null || b === null) return compare(a, b);
    return sign * compare(a, b) || x - y;
  });
}

export function nextSort(current: Sort | null, col: number): Sort | null {
  if (!current || current.col !== col) return { col, dir: 'asc' };
  if (current.dir === 'asc') return { col, dir: 'desc' };
  return null;
}

export function formatCell(cell: Cell): string {
  if (cell === null || cell === undefined) return '';
  if (typeof cell === 'number' && !Number.isInteger(cell)) return String(Math.round(cell * 10000) / 10000);
  return String(cell);
}

export function columnWidths(columns: string[], rows: Cell[][], min = 72, max = 320, char = 7.4): number[] {
  const sample = rows.slice(0, 200);
  return columns.map((name, i) => {
    let longest = name.length + 3;
    for (const r of sample) longest = Math.max(longest, formatCell(r[i] ?? null).length);
    return Math.min(max, Math.max(min, Math.round(longest * char + 24)));
  });
}

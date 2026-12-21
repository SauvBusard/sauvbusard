import { toCsv as csvText, type Cell } from '../export/csv';
import type { ColumnDef, SortKey } from './types';

const collator = new Intl.Collator('fr', { numeric: true, sensitivity: 'base' });

export function fold(text: string): string {
  return text
    .normalize('NFD')
    .replace(/\p{Diacritic}/gu, '')
    .toLowerCase();
}

function compareValues(a: string | number | null, b: string | number | null, desc: boolean): number {
  if (a === null && b === null) return 0;
  if (a === null) return 1;
  if (b === null) return -1;
  const r = typeof a === 'number' && typeof b === 'number' ? a - b : collator.compare(String(a), String(b));
  return desc ? -r : r;
}

export function sortRows<R>(rows: R[], columns: ColumnDef<R>[], sort: SortKey[]): R[] {
  const active = sort.map((s) => ({ col: columns.find((c) => c.key === s.key), desc: s.desc })).filter((s) => s.col);
  if (!active.length) return rows;
  const decorated = rows.map((row, index) => ({ row, index, keys: active.map((s) => s.col!.value(row)) }));
  decorated.sort((x, y) => {
    for (let i = 0; i < active.length; i++) {
      const r = compareValues(x.keys[i] ?? null, y.keys[i] ?? null, active[i]!.desc);
      if (r) return r;
    }
    return x.index - y.index;
  });
  return decorated.map((d) => d.row);
}

export function filterRows<R>(rows: R[], columns: ColumnDef<R>[], visible: string[], query: string): R[] {
  const needle = fold(query.trim());
  if (!needle) return rows;
  const searchable = columns.filter((c) => c.searchable && visible.includes(c.key));
  if (!searchable.length) return rows;
  return rows.filter((row) => searchable.some((c) => fold(c.text(row)).includes(needle)));
}

export function orderedColumns<R>(columns: ColumnDef<R>[], visible: string[]): ColumnDef<R>[] {
  return visible.map((key) => columns.find((c) => c.key === key)).filter((c): c is ColumnDef<R> => !!c);
}

const FORBIDDEN = new Set(['farmer_contact']);

export function exportableColumns<R>(columns: ColumnDef<R>[], visible: string[]): ColumnDef<R>[] {
  return orderedColumns(columns, visible).filter((c) => c.exportable !== false && !FORBIDDEN.has(c.key));
}

export function toCsv<R>(rows: R[], columns: ColumnDef<R>[], rowId: (r: R) => string, visible: string[]): string {
  const cols = exportableColumns(columns, visible);
  const header = ['id', ...cols.map((c) => c.label)];
  const body: Cell[][] = rows.map((row) => [rowId(row), ...cols.map((c) => (c.csv ? c.csv(row) : c.text(row)))]);
  return csvText(header, body);
}

export function csvFileName(noun: string, date: Date = new Date()): string {
  const iso = new Intl.DateTimeFormat('en-CA', { timeZone: 'Europe/Paris', year: 'numeric', month: '2-digit', day: '2-digit' }).format(date);
  return `sauvbusard-${noun}-${iso}.csv`;
}

export function rangeIds(ids: string[], from: string, to: string): string[] {
  const a = ids.indexOf(from);
  const b = ids.indexOf(to);
  if (a < 0 || b < 0) return [to];
  return ids.slice(Math.min(a, b), Math.max(a, b) + 1);
}

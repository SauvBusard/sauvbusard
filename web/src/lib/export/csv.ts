export type Cell = string | number | boolean | null;

export const BLOCKED_COLUMN = /farmer_contact/i;

const FORMULA = /^[=+@\t\r]|^-(?![\d.]+$)/;

export function csvCell(value: Cell): string {
  if (value === null || value === undefined) return '';
  let text = String(value);
  if (typeof value === 'string' && FORMULA.test(text)) text = `'${text}`;
  return /[",\r\n]/.test(text) ? `"${text.replace(/"/g, '""')}"` : text;
}

export function toCsv(columns: string[], rows: Cell[][]): string {
  const keep = columns.map((name) => !BLOCKED_COLUMN.test(name));
  const select = <T>(cells: T[]) => cells.filter((_, i) => keep[i] !== false);
  const lines = [select(columns), ...rows.map(select)].map((row) => row.map((c) => csvCell(c as Cell)).join(','));
  return `${lines.join('\r\n')}\r\n`;
}

export interface CsvColumn<R> {
  key: string;
  label: string;
  value(row: R): Cell;
}

export function tableToCsv<R>(columns: CsvColumn<R>[], rows: R[], visible?: readonly string[]): string {
  const byKey = new Map(columns.map((c) => [c.key, c]));
  const chosen = (visible ? visible.map((k) => byKey.get(k)) : columns).filter((c): c is CsvColumn<R> => !!c && !BLOCKED_COLUMN.test(c.key));
  return toCsv(
    chosen.map((c) => c.label),
    rows.map((row) => chosen.map((c) => c.value(row))),
  );
}

export function csvFilename(base: string, date: Date = new Date()): string {
  const day = date.toISOString().slice(0, 10);
  return `${base.replace(/[^a-z0-9_-]+/gi, '-').toLowerCase()}-${day}.csv`;
}

import type { ListMode } from './list';

export interface Loaded<R> {
  rows: R[];
  total: number | null;
  mode: ListMode;
  cursor: string | null;
}

export interface More<R> {
  base: Loaded<R>;
  rows: R[];
  cursor: string | null;
}

export function moreFor<R>(more: More<R> | null, base: Loaded<R> | undefined): More<R> | null {
  return more && more.base === base ? more : null;
}

export function appendMore<R>(current: More<R> | null, base: Loaded<R>, added: R[], cursor: string | null): More<R> {
  return { base, rows: [...(current?.rows ?? []), ...added], cursor };
}

export function loadedRows<R>(base: Loaded<R> | undefined, more: More<R> | null, partial: R[] | null): R[] {
  if (!base) return partial ?? [];
  return more ? [...base.rows, ...more.rows] : base.rows;
}

export function nextCursor<R>(base: Loaded<R> | undefined, more: More<R> | null): string | null {
  if (!base) return null;
  return more ? more.cursor : base.cursor;
}

export function patchRows<R>(rows: R[], rowId: (r: R) => string, id: string, changes: Partial<R>): R[] {
  return rows.map((r) => (rowId(r) === id ? { ...r, ...changes } : r));
}

export function dropRows<R>(rows: R[], rowId: (r: R) => string, ids: string[]): R[] {
  const set = new Set(ids);
  return rows.filter((r) => !set.has(rowId(r)));
}

export function selectionWithKind(keys: string[], prefix: string, ids: string[]): string[] {
  return [...keys.filter((k) => !k.startsWith(prefix)), ...ids.map((id) => `${prefix}${id}`)];
}

export function pruneSelection(keys: string[], prefix: string, present: ReadonlySet<string> | null): string[] {
  if (!present) return keys;
  const next = keys.filter((k) => !k.startsWith(prefix) || present.has(k.slice(prefix.length)));
  return next.length === keys.length ? keys : next;
}

export function shownData<T>(current: T | undefined, previous: T | undefined, keepPrevious: boolean): T | undefined {
  return current !== undefined || !keepPrevious ? current : previous;
}

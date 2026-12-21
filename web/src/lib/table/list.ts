import type { Query } from '../api';
import { filtersToApiQuery, type ListEntity } from './filters';
import type { ColumnDef, SortKey } from './types';

export const CLIENT_LIMIT = 20_000;
export const PAGE_SIZE = 5000;

export type ListMode = 'client' | 'server';

export function chooseMode(total: number | null, loaded: number, hasMore: boolean): ListMode | null {
  if (total !== null) return total <= CLIENT_LIMIT ? 'client' : 'server';
  if (!hasMore) return 'client';
  return loaded > CLIENT_LIMIT ? 'server' : null;
}

export function serverSortParam<R>(sort: SortKey[], columns: ColumnDef<R>[]): string | null {
  for (const s of sort) {
    const column = columns.find((c) => c.key === s.key);
    if (column?.serverSort) return `${s.desc ? '-' : ''}${column.serverSort}`;
  }
  return null;
}

export function buildListQuery(
  kind: ListEntity,
  params: URLSearchParams,
  extra: Record<string, string | number | boolean | null | undefined> = {},
): Query {
  const out: Query = { ...filtersToApiQuery(kind, params) };
  for (const [k, v] of Object.entries(extra)) if (v !== null && v !== undefined && v !== '') out[k] = v;
  return out;
}

export function pageQuery(base: Query, cursor: string | null, sort: string | null, first: boolean): Query {
  const out: Query = { ...base, view: 'summary', limit: PAGE_SIZE };
  if (first) out.include_total = true;
  if (cursor) out.cursor = cursor;
  if (sort) out.sort = sort;
  return out;
}

export function listKey(kind: ListEntity, query: Query, sort: string | null): string {
  const entries = Object.entries(query)
    .filter(([, v]) => v !== undefined && v !== null && v !== '')
    .map(([k, v]) => [k, Array.isArray(v) ? v.join(',') : String(v)] as const)
    .sort(([a], [b]) => a.localeCompare(b));
  const params = new URLSearchParams(entries as [string, string][]);
  if (sort) params.set('sort', sort);
  return `${kind}?${params.toString()}`;
}

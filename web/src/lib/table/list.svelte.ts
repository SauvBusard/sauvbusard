import { api } from '../api';
import { patchQueries, useQuery } from '../data';
import type { ListEntity } from './filters';
import { buildListQuery, chooseMode, listKey, pageQuery, serverSortParam, type ListMode } from './list';
import { appendMore, dropRows, loadedRows, moreFor, nextCursor, patchRows, type Loaded, type More } from './listState';
import { filterRows, sortRows } from './model';
import type { ColumnDef, SortKey } from './types';
import { currentParams, parseSort } from './urlstate.svelte';

export interface ListOptions<R> {
  kind: ListEntity;
  columns: ColumnDef<R>[];
  rowId: (row: R) => string;
  normalize: (raw: Record<string, unknown>) => R;
  extra?: () => Record<string, string | number | boolean | null | undefined>;
  clientFilter?: (row: R) => boolean;
  visibleKeys?: () => string[];
}

export interface ListController<R> {
  readonly rows: R[];
  readonly loadedIds: ReadonlySet<string> | null;
  readonly total: number | null;
  readonly loading: boolean;
  readonly error: Error | null;
  readonly mode: ListMode;
  readonly hasMore: boolean;
  readonly updatedAt: number | null;
  readonly sort: SortKey[];
  readonly text: string;
  byId(id: string): R | undefined;
  loadMore(): void;
  refresh(): Promise<void>;
  patch(id: string, changes: Partial<R>): () => void;
  remove(ids: string[]): () => void;
}

interface Page {
  items: Record<string, unknown>[];
  next_cursor: string | null;
  total?: number | null;
}

export function createListController<R>(opts: ListOptions<R>): ListController<R> {
  const path = `/${opts.kind}`;
  const state = $state({
    partial: null as { rows: R[]; total: number | null } | null,
    more: null as More<R> | null,
    paging: false,
  });

  const params = $derived(currentParams());
  const sort = $derived(parseSort(params.get('tri')));
  const text = $derived(params.get('q') ?? '');
  const query = $derived(buildListQuery(opts.kind, params, opts.extra?.()));
  const key = $derived(listKey(opts.kind, query, null));
  const serverSort = $derived(serverSortParam(sort, opts.columns));
  let lastMode: ListMode = 'client';

  async function fetchPage(signal: AbortSignal, cursor: string | null, first: boolean, sortParam: string | null): Promise<Page> {
    return api<Page>(path, { query: pageQuery(query, cursor, sortParam, first), signal });
  }

  const q = useQuery<Loaded<R>>(
    () => key,
    async (signal) => {
      const sortParam = lastMode === 'server' ? serverSort : null;
      let cursor: string | null = null;
      let first = true;
      let mode: ListMode | null = null;
      let total: number | null = null;
      const acc: R[] = [];
      try {
        for (;;) {
          const page: Page = await fetchPage(signal, cursor, first, sortParam);
          if (first) total = typeof page.total === 'number' ? page.total : null;
          for (const raw of page.items) acc.push(opts.normalize(raw));
          cursor = page.next_cursor;
          mode = chooseMode(total, acc.length, cursor !== null);
          first = false;
          state.partial = { rows: [...acc], total };
          if (mode === 'server' || cursor === null) break;
        }
      } catch (e) {
        state.partial = null;
        throw e;
      }
      state.partial = null;
      const done: ListMode = mode ?? 'client';
      lastMode = done;
      return { rows: acc, total: total ?? (cursor === null ? acc.length : null), mode: done, cursor: done === 'server' ? cursor : null };
    },
    { keepPrevious: true },
  );

  let previousSort: string | null | undefined;
  $effect(() => {
    const current = serverSort;
    if (previousSort === undefined) {
      previousSort = current;
      return;
    }
    if (current === previousSort) return;
    previousSort = current;
    if (lastMode === 'server') void q.refresh();
  });

  const base = $derived(q.data);
  const more = $derived(moreFor(state.more, base));
  const mode = $derived<ListMode>(base?.mode ?? 'client');
  const loaded = $derived(loadedRows(base, more, state.partial?.rows ?? null));
  const cursor = $derived(nextCursor(base, more));
  const visible = $derived(loaded.filter((r) => !opts.clientFilter || opts.clientFilter(r)));
  const rows = $derived.by(() => {
    const filtered = filterRows(visible, opts.columns, opts.visibleKeys?.() ?? opts.columns.map((c) => c.key), text);
    return mode === 'server' ? filtered : sortRows(filtered, opts.columns, sort);
  });

  function loadMore(): void {
    const current = base;
    if (!current || mode !== 'server' || !cursor || state.paging) return;
    const controller = new AbortController();
    state.paging = true;
    fetchPage(controller.signal, cursor, false, serverSort)
      .then((page) => {
        if (q.data !== current) return;
        const added = page.items.map((raw) => opts.normalize(raw));
        state.more = appendMore(more, current, added, page.next_cursor);
      })
      .catch(() => {})
      .finally(() => {
        state.paging = false;
      });
  }

  function mapRows(fn: (rows: R[]) => R[]): () => void {
    const undoCache = patchQueries<Loaded<R>>(opts.kind, (data, k) => (k === key ? { ...data, rows: fn(data.rows) } : undefined));
    return undoCache;
  }

  return {
    get rows() {
      return rows;
    },
    get loadedIds() {
      return base && mode === 'client' && !q.loading && !q.placeholder ? new Set(loaded.map(opts.rowId)) : null;
    },
    get total() {
      if (!base) return state.partial ? (state.partial.total ?? rows.length) : null;
      if (mode === 'server') return base.total;
      return rows.length;
    },
    get loading() {
      return q.loading || q.placeholder || state.paging;
    },
    get error() {
      return q.error;
    },
    get mode() {
      return mode;
    },
    get hasMore() {
      return mode === 'server' && cursor !== null;
    },
    get updatedAt() {
      return q.updatedAt;
    },
    get sort() {
      return sort;
    },
    get text() {
      return text;
    },
    byId: (id) => loaded.find((r) => opts.rowId(r) === id),
    loadMore,
    refresh: () => q.refresh(),
    patch(id, changes) {
      const apply = (list: R[]) => patchRows(list, opts.rowId, id, changes);
      const before = loaded.find((r) => opts.rowId(r) === id);
      if (!before) return () => {};
      const undoBase = mapRows(apply);
      const extra = state.more;
      if (extra) state.more = { ...extra, rows: apply(extra.rows) };
      return () => {
        undoBase();
        const current = state.more;
        if (current) state.more = { ...current, rows: current.rows.map((r) => (opts.rowId(r) === id ? before : r)) };
      };
    },
    remove(ids) {
      const drop = (list: R[]) => dropRows(list, opts.rowId, ids);
      const undoBase = mapRows(drop);
      const extra = state.more;
      const previous = extra?.rows;
      if (extra) state.more = { ...extra, rows: drop(extra.rows) };
      return () => {
        undoBase();
        const current = state.more;
        if (current && previous) state.more = { ...current, rows: previous };
      };
    },
  };
}

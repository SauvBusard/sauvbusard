import { api } from '../api';
import { useQuery } from '../data';
import type { ListEntity } from './filters';
import { buildListQuery, chooseMode, listKey, pageQuery, serverSortParam, type ListMode } from './list';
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
    loaded: [] as R[],
    apiTotal: null as number | null,
    mode: 'client' as ListMode,
    cursor: null as string | null,
    paging: false,
    streaming: false,
  });

  const params = $derived(currentParams());
  const sort = $derived(parseSort(params.get('tri')));
  const text = $derived(params.get('q') ?? '');
  const query = $derived(buildListQuery(opts.kind, params, opts.extra?.()));
  const serverSort = $derived(serverSortParam(sort, opts.columns));
  let lastMode: ListMode = 'client';

  async function fetchPage(signal: AbortSignal, cursor: string | null, first: boolean, sortParam: string | null): Promise<Page> {
    return api<Page>(path, { query: pageQuery(query, cursor, sortParam, first), signal });
  }

  const q = useQuery<true>(
    () => listKey(opts.kind, query, null),
    async (signal) => {
      const sortParam = lastMode === 'server' ? serverSort : null;
      state.loaded = [];
      state.cursor = null;
      state.apiTotal = null;
      state.streaming = true;
      try {
        let cursor: string | null = null;
        let first = true;
        let mode: ListMode | null = null;
        const acc: R[] = [];
        for (;;) {
          const page: Page = await fetchPage(signal, cursor, first, sortParam);
          if (first) state.apiTotal = typeof page.total === 'number' ? page.total : null;
          for (const raw of page.items) acc.push(opts.normalize(raw));
          cursor = page.next_cursor;
          mode = chooseMode(state.apiTotal, acc.length, cursor !== null);
          first = false;
          state.loaded = [...acc];
          if (mode === 'server' || cursor === null) break;
        }
        if (cursor === null && state.apiTotal === null) state.apiTotal = acc.length;
        state.mode = mode ?? 'client';
        lastMode = state.mode;
        state.cursor = state.mode === 'server' ? cursor : null;
        return true;
      } finally {
        state.streaming = false;
      }
    },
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
    if (state.mode === 'server') void q.refresh();
  });

  const visible = $derived(
    state.loaded.filter((r) => !opts.clientFilter || opts.clientFilter(r)),
  );
  const rows = $derived.by(() => {
    if (state.mode === 'server') return filterRows(visible, opts.columns, opts.visibleKeys?.() ?? opts.columns.map((c) => c.key), text);
    const filtered = filterRows(visible, opts.columns, opts.visibleKeys?.() ?? opts.columns.map((c) => c.key), text);
    return sortRows(filtered, opts.columns, sort);
  });

  function loadMore(): void {
    if (state.mode !== 'server' || !state.cursor || state.paging) return;
    const controller = new AbortController();
    state.paging = true;
    fetchPage(controller.signal, state.cursor, false, serverSort)
      .then((page) => {
        state.loaded = [...state.loaded, ...page.items.map((raw) => opts.normalize(raw))];
        state.cursor = page.next_cursor;
      })
      .catch(() => {})
      .finally(() => {
        state.paging = false;
      });
  }

  return {
    get rows() {
      return rows;
    },
    get total() {
      if (state.mode === 'server') return state.apiTotal;
      if (state.streaming) return state.apiTotal ?? rows.length;
      return rows.length;
    },
    get loading() {
      return q.loading || state.paging;
    },
    get error() {
      return q.error;
    },
    get mode() {
      return state.mode;
    },
    get hasMore() {
      return state.mode === 'server' && state.cursor !== null;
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
    byId: (id) => state.loaded.find((r) => opts.rowId(r) === id),
    loadMore,
    refresh: () => q.refresh(),
    patch(id, changes) {
      const index = state.loaded.findIndex((r) => opts.rowId(r) === id);
      const before = state.loaded[index];
      if (index < 0 || before === undefined) return () => {};
      state.loaded[index] = { ...before, ...changes };
      return () => {
        const at = state.loaded.findIndex((r) => opts.rowId(r) === id);
        if (at >= 0) state.loaded[at] = before;
      };
    },
    remove(ids) {
      const set = new Set(ids);
      const snapshot = [...state.loaded];
      state.loaded = state.loaded.filter((r) => !set.has(opts.rowId(r)));
      return () => {
        const present = new Set(state.loaded.map(opts.rowId));
        const restored = snapshot.filter((r) => set.has(opts.rowId(r)) || present.has(opts.rowId(r)));
        state.loaded = restored;
      };
    },
  };
}

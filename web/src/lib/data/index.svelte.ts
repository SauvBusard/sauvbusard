import type { ApiError } from '../api';

export type Collection = 'observations' | 'nests' | 'nest_visits' | 'nest_chicks' | 'photos' | 'videos' | 'media' | 'users' | 'trash' | 'me' | 'views' | 'admin';

export interface QueryState<T> {
  readonly data: T | undefined;
  readonly error: ApiError | Error | null;
  readonly loading: boolean;
  readonly updatedAt: number | null;
  refresh(): Promise<void>;
}

const registry = new Map<string, Set<() => Promise<void>>>();

function collectionOf(key: string): string {
  return key.split(/[?/:]/).find(Boolean) ?? key;
}

export function useQuery<T>(key: () => string | null, fetcher: (signal: AbortSignal) => Promise<T>): QueryState<T> {
  const state = $state({ data: undefined as T | undefined, error: null as ApiError | Error | null, loading: false, updatedAt: null as number | null });
  let controller: AbortController | null = null;

  async function run(): Promise<void> {
    const k = key();
    if (k === null) return;
    controller?.abort();
    controller = new AbortController();
    state.loading = true;
    try {
      state.data = await fetcher(controller.signal);
      state.error = null;
      state.updatedAt = Date.now();
    } catch (e) {
      if (e instanceof DOMException && e.name === 'AbortError') return;
      state.error = e as Error;
    } finally {
      state.loading = false;
    }
  }

  $effect(() => {
    const k = key();
    if (k === null) return;
    const bucket = registry.get(collectionOf(k)) ?? new Set();
    registry.set(collectionOf(k), bucket);
    bucket.add(run);
    void run();
    return () => {
      bucket.delete(run);
      controller?.abort();
    };
  });

  return {
    get data() {
      return state.data;
    },
    get error() {
      return state.error;
    },
    get loading() {
      return state.loading;
    },
    get updatedAt() {
      return state.updatedAt;
    },
    refresh: run,
  };
}

export async function invalidate(collection: Collection | string): Promise<void> {
  await Promise.all([...(registry.get(collection) ?? [])].map((run) => run()));
}

export type BatchOp = 'create' | 'update' | 'delete' | 'restore' | 'purge' | 'transition';

export interface BatchOperation {
  op: BatchOp;
  type: 'observation' | 'nest' | 'nest_visit' | 'nest_chick' | 'photo' | 'video';
  id: string;
  if_match?: string;
  changes?: Record<string, unknown>;
  to_status?: string;
  note?: string | null;
}

export type BatchStatus = 'applied' | 'stale' | 'forbidden' | 'invalid' | 'not_found';

export interface BatchResult {
  index: number;
  id: string;
  status: BatchStatus;
  error?: { code: string; detail?: string };
  record?: Record<string, unknown>;
}

export interface MutateOptions {
  undo?: BatchOperation[] | ((results: BatchResult[]) => BatchOperation[]);
  label?: string;
  optimistic?: () => () => void;
}

export async function mutate(operations: BatchOperation[], options: MutateOptions = {}): Promise<BatchResult[]> {
  const rollback = options.optimistic?.();
  try {
    const { api } = await import('../api');
    const response = await api<{ results: BatchResult[] }>('/batch', { method: 'POST', body: { operations } });
    const collections = new Set(operations.map((o) => `${o.type}s`));
    await Promise.all([...collections].map((c) => invalidate(c)));
    return response.results;
  } catch (e) {
    rollback?.();
    throw e;
  }
}

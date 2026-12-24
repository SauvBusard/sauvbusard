import { ApiError, api } from '../api';
import { problemMessage, session } from '../session/index.svelte';
import { toast } from '../ui/toasts.svelte';
import { shownData } from '../table/listState';
import { QueryCache, type Fetcher } from './cache';
import { Mutator, type BatchOperation, type BatchResult, type Conflict, type MutateOptions, type UndoEntry } from './mutations';

export { queryKey, collectionOf, FRESH_MS } from './cache';
export {
  BATCH_LIMIT,
  BATCH_WINDOW_MS,
  conflictRows,
  describeFailure,
  inverseOf,
  type BatchOperation,
  type BatchResult,
  type BatchStatus,
  type Conflict,
  type ConflictRow,
  type MutateOptions,
  type UndoEntry,
  type UndoSpec,
} from './mutations';

export type Collection =
  | 'observations'
  | 'nests'
  | 'nest_visits'
  | 'nest_chicks'
  | 'photos'
  | 'videos'
  | 'media'
  | 'users'
  | 'trash'
  | 'me'
  | 'views'
  | 'admin';

export interface QueryState<T> {
  readonly data: T | undefined;
  readonly error: ApiError | Error | null;
  readonly loading: boolean;
  readonly refreshing: boolean;
  readonly stale: boolean;
  readonly updatedAt: number | null;
  readonly placeholder: boolean;
  refresh(): Promise<void>;
}

export interface QueryOptions {
  keepPrevious?: boolean;
}

const TRANSIENT_STATUS = [0, 502, 503, 504];

export const cache = new QueryCache({
  now: () => Date.now(),
  isTransient: (e) => e instanceof ApiError && TRANSIENT_STATUS.includes(e.status) && (typeof navigator === 'undefined' || navigator.onLine !== false),
});

export function useQuery<T>(key: () => string | null, fetcher: Fetcher<T>, options: QueryOptions = {}): QueryState<T> {
  const tick = $state({ n: 0 });
  let previous: T | undefined;
  const current = () => {
    const data = snapshot()?.data;
    if (data !== undefined) previous = data;
    return data;
  };
  const snapshot = () => {
    void tick.n;
    const k = key();
    return k === null ? undefined : cache.peek<T>(k);
  };

  $effect(() => {
    const k = key();
    if (k === null) return;
    return cache.subscribe(k, fetcher as Fetcher, () => {
      tick.n++;
    });
  });

  return {
    get data() {
      const data = current();
      return shownData(data, previous, !!options.keepPrevious);
    },
    get placeholder() {
      return current() === undefined && !!options.keepPrevious && previous !== undefined;
    },
    get error() {
      return snapshot()?.error ?? null;
    },
    get loading() {
      return snapshot()?.fetching ?? false;
    },
    get refreshing() {
      const s = snapshot();
      return !!s && s.fetching && (s.data !== undefined || (!!options.keepPrevious && previous !== undefined));
    },
    get stale() {
      return snapshot()?.stale ?? false;
    },
    get updatedAt() {
      return snapshot()?.updatedAt ?? null;
    },
    refresh() {
      const k = key();
      return k === null ? Promise.resolve() : cache.fetch(k, fetcher as Fetcher, { force: true });
    },
  };
}

export function invalidate(collection: Collection | string): Promise<void> {
  return cache.invalidate(collection);
}

export function patchQueries<T>(collection: Collection | string, update: (data: T, key: string) => T | undefined): () => void {
  return cache.patch(collection, update);
}

export const dataState = $state({ conflicts: [] as Conflict[], undo: [] as UndoEntry[] });

const mutator = new Mutator({
  send: async (operations) => (await api<{ results: BatchResult[] }>('/batch', { method: 'POST', body: { operations } })).results,
  invalidate: (collection) => cache.invalidate(collection),
  schedule: (fn, ms) => setTimeout(fn, ms),
  isOnline: () => typeof navigator === 'undefined' || navigator.onLine !== false,
  offlineError: () => new ApiError(0, null),
  notifySuccess: (label, undo) => {
    toast(label, { tone: 'success', undo: undo ?? undefined });
  },
  notifyFailure: (message) => {
    toast(message, { tone: 'error' });
  },
  onChange: () => {
    dataState.conflicts = [...mutator.conflicts];
    dataState.undo = [...mutator.undoStack];
  },
});

export function mutate(operations: BatchOperation[], options: MutateOptions = {}): Promise<BatchResult[]> {
  installUndoShortcut();
  return mutator.mutate(operations, options).catch((error) => {
    toast(problemMessage(error), { tone: 'error' });
    throw error;
  });
}

export function undoLast(): Promise<boolean> {
  return mutator.undo();
}

export function reportStale(input: Parameters<Mutator['reportStale']>[0]): void {
  mutator.reportStale(input);
}

export function resetData(): void {
  cache.clear();
  mutator.reset();
}

let shortcutInstalled = false;

function editable(target: EventTarget | null): boolean {
  const el = target as HTMLElement | null;
  if (!el || typeof el.closest !== 'function') return false;
  return el.closest('input, textarea, select, [contenteditable=""], [contenteditable="true"]') !== null;
}

function installUndoShortcut(): void {
  if (shortcutInstalled || typeof document === 'undefined') return;
  shortcutInstalled = true;
  document.addEventListener('keydown', (event) => {
    if (event.defaultPrevented || event.shiftKey || event.altKey || !(event.ctrlKey || event.metaKey) || event.key.toLowerCase() !== 'z') return;
    if (editable(event.target) || mutator.undoStack.length === 0) return;
    event.preventDefault();
    void mutator.undo();
  });
}

if (typeof document !== 'undefined') {
  document.addEventListener('visibilitychange', () => {
    if (document.visibilityState === 'visible') void cache.revalidateActive();
  });
  window.addEventListener('online', () => void cache.revalidateActive());
  let lastUser: string | null | undefined;
  $effect.root(() => {
    $effect(() => {
      const id = session.me?.id ?? null;
      if (lastUser !== undefined && id !== lastUser) resetData();
      lastUser = id;
    });
  });
}

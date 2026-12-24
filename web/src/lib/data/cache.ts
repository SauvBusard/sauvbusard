export const FRESH_MS = 30_000;

export type Fetcher<T = unknown> = (signal: AbortSignal) => Promise<T>;

export interface EntrySnapshot<T = unknown> {
  data: T | undefined;
  error: Error | null;
  updatedAt: number | null;
  fetching: boolean;
  stale: boolean;
}

interface Entry {
  key: string;
  data: unknown;
  has: boolean;
  error: Error | null;
  updatedAt: number | null;
  generation: number;
  inflight: Promise<void> | null;
  fetcher: Fetcher | null;
  listeners: Set<() => void>;
  retries: number;
  retryTimer: unknown;
}

export interface CacheDeps {
  now: () => number;
  freshMs?: number;
  isTransient?: (error: unknown) => boolean;
  retryDelaysMs?: number[];
  setTimer?: (fn: () => void, ms: number) => unknown;
  clearTimer?: (handle: unknown) => void;
}

export const RETRY_DELAYS_MS = [2_000, 4_000, 8_000, 16_000, 30_000, 30_000];

export function collectionOf(key: string): string {
  return key.split(/[?/:]/).find(Boolean) ?? key;
}

export function queryKey(path: string, query?: Record<string, unknown>): string {
  const parts: string[] = [];
  for (const [k, v] of Object.entries(query ?? {}).sort(([a], [b]) => (a < b ? -1 : a > b ? 1 : 0))) {
    if (v === null || v === undefined || v === '') continue;
    parts.push(`${encodeURIComponent(k)}=${encodeURIComponent(Array.isArray(v) ? v.join(',') : String(v))}`);
  }
  return parts.length ? `${path}?${parts.join('&')}` : path;
}

const isAbort = (e: unknown) => e instanceof DOMException && e.name === 'AbortError';

export class QueryCache {
  private readonly entries = new Map<string, Entry>();
  private readonly controller = { current: new AbortController() };
  private readonly freshMs: number;

  constructor(private readonly deps: CacheDeps) {
    this.freshMs = deps.freshMs ?? FRESH_MS;
  }

  private cancelRetry(entry: Entry): void {
    if (entry.retryTimer === null) return;
    (this.deps.clearTimer ?? ((h) => clearTimeout(h as ReturnType<typeof setTimeout>)))(entry.retryTimer);
    entry.retryTimer = null;
  }

  private scheduleRetry(entry: Entry, run: Fetcher): void {
    const delays = this.deps.retryDelaysMs ?? RETRY_DELAYS_MS;
    if (entry.retryTimer !== null || entry.retries >= delays.length) return;
    const delay = delays[entry.retries]!;
    entry.retries++;
    entry.retryTimer = (this.deps.setTimer ?? ((fn, ms) => setTimeout(fn, ms)))(() => {
      entry.retryTimer = null;
      if (entry.listeners.size > 0 && entry.inflight === null) void this.fetch(entry.key, run, { force: true });
    }, delay);
  }

  private entry(key: string): Entry {
    let entry = this.entries.get(key);
    if (!entry) {
      entry = { key, data: undefined, has: false, error: null, updatedAt: null, generation: 0, inflight: null, fetcher: null, listeners: new Set(), retries: 0, retryTimer: null };
      this.entries.set(key, entry);
    }
    return entry;
  }

  private isStale(entry: Entry): boolean {
    return entry.updatedAt === null || this.deps.now() - entry.updatedAt >= this.freshMs;
  }

  peek<T>(key: string): EntrySnapshot<T> | undefined {
    const entry = this.entries.get(key);
    if (!entry) return undefined;
    return {
      data: entry.has ? (entry.data as T) : undefined,
      error: entry.error,
      updatedAt: entry.updatedAt,
      fetching: entry.inflight !== null,
      stale: this.isStale(entry),
    };
  }

  private notify(entry: Entry): void {
    for (const listener of [...entry.listeners]) listener();
  }

  subscribe(key: string, fetcher: Fetcher, listener: () => void): () => void {
    const entry = this.entry(key);
    entry.fetcher = fetcher;
    entry.listeners.add(listener);
    if (this.isStale(entry)) void this.fetch(key, fetcher);
    return () => {
      entry.listeners.delete(listener);
    };
  }

  fetch(key: string, fetcher?: Fetcher, options: { force?: boolean } = {}): Promise<void> {
    const entry = this.entry(key);
    const run = fetcher ?? entry.fetcher;
    if (!run) return Promise.resolve();
    entry.fetcher = run;
    if (!options.force && !this.isStale(entry)) return entry.inflight ?? Promise.resolve();
    if (entry.inflight) return entry.inflight;
    this.cancelRetry(entry);
    const generation = entry.generation;
    const signal = this.controller.current.signal;
    let settled = false;
    let task: Promise<void> | null = null;
    task = (async () => {
      try {
        const data = await run(signal);
        if (entry.generation !== generation) return;
        entry.data = data;
        entry.has = true;
        entry.error = null;
        entry.updatedAt = this.deps.now();
        entry.retries = 0;
      } catch (e) {
        if (isAbort(e)) return;
        if (entry.generation !== generation) return;
        entry.error = e instanceof Error ? e : new Error(String(e));
        if (this.deps.isTransient?.(e)) this.scheduleRetry(entry, run);
      } finally {
        settled = true;
        if (entry.inflight === task) entry.inflight = null;
        const outdated = entry.generation !== generation;
        if (outdated && entry.inflight === null && entry.listeners.size > 0) void this.fetch(key, run, { force: true });
        this.notify(entry);
      }
    })();
    if (!settled) {
      entry.inflight = task;
      this.notify(entry);
    }
    return task;
  }

  invalidate(collection: string): Promise<void> {
    const pending: Promise<void>[] = [];
    for (const entry of this.entries.values()) {
      if (collectionOf(entry.key) !== collection) continue;
      entry.generation++;
      entry.updatedAt = null;
      if (entry.listeners.size > 0 && entry.fetcher) {
        entry.inflight = null;
        pending.push(this.fetch(entry.key, entry.fetcher, { force: true }));
      }
    }
    return Promise.all(pending).then(() => undefined);
  }

  revalidateActive(): Promise<void> {
    const pending: Promise<void>[] = [];
    for (const entry of this.entries.values()) {
      if (entry.listeners.size > 0 && entry.fetcher && this.isStale(entry)) pending.push(this.fetch(entry.key, entry.fetcher));
    }
    return Promise.all(pending).then(() => undefined);
  }

  patch<T>(collection: string, update: (data: T, key: string) => T | undefined): () => void {
    const undo: (() => void)[] = [];
    for (const entry of this.entries.values()) {
      if (collectionOf(entry.key) !== collection || !entry.has) continue;
      const next = update(entry.data as T, entry.key);
      if (next === undefined) continue;
      const previous = entry.data;
      entry.data = next;
      this.notify(entry);
      undo.push(() => {
        if (entry.data === next) {
          entry.data = previous;
          this.notify(entry);
        }
      });
    }
    return () => undo.forEach((fn) => fn());
  }

  clear(): void {
    this.controller.current.abort();
    this.controller.current = new AbortController();
    for (const entry of this.entries.values()) {
      this.cancelRetry(entry);
      entry.retries = 0;
      entry.generation++;
      entry.inflight = null;
      entry.data = undefined;
      entry.has = false;
      entry.error = null;
      entry.updatedAt = null;
      this.notify(entry);
    }
    for (const [key, entry] of this.entries) if (entry.listeners.size === 0) this.entries.delete(key);
  }
}

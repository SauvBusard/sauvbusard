import { describe, expect, it, vi } from 'vitest';
import { FRESH_MS, QueryCache, collectionOf, queryKey } from './cache';

function rig() {
  let clock = 0;
  const cache = new QueryCache({ now: () => clock });
  return { cache, tick: (ms: number) => (clock += ms) };
}

const flush = () => new Promise((r) => setTimeout(r, 0));

describe('keys', () => {
  it('builds canonical keys and collections', () => {
    expect(queryKey('/observations', { b: 2, a: 'x', e: '', n: null, l: ['p', 'q'] })).toBe('/observations?a=x&b=2&l=p%2Cq');
    expect(queryKey('/me')).toBe('/me');
    expect(collectionOf('/observations?a=1')).toBe('observations');
    expect(collectionOf('nests/abc')).toBe('nests');
  });
});

describe('QueryCache', () => {
  it('fetches on first subscription and serves the cached value without refetching while fresh', async () => {
    const { cache, tick } = rig();
    const fetcher = vi.fn(async () => ['a']);
    const off = cache.subscribe('/observations', fetcher, () => {});
    await flush();
    expect(cache.peek('/observations')?.data).toEqual(['a']);
    off();
    tick(FRESH_MS - 1);
    cache.subscribe('/observations', fetcher, () => {});
    await flush();
    expect(fetcher).toHaveBeenCalledTimes(1);
  });

  it('serves stale data immediately and revalidates in the background after 30 s', async () => {
    const { cache, tick } = rig();
    let n = 0;
    const fetcher = async () => ++n;
    cache.subscribe('/nests', fetcher, () => {});
    await flush();
    tick(FRESH_MS);
    const seen: (number | undefined)[] = [];
    cache.subscribe('/nests', fetcher, () => seen.push(cache.peek<number>('/nests')?.data));
    expect(cache.peek<number>('/nests')?.data).toBe(1);
    expect(cache.peek('/nests')?.stale).toBe(true);
    await flush();
    expect(cache.peek<number>('/nests')?.data).toBe(2);
    expect(seen.at(-1)).toBe(2);
  });

  it('dedupes concurrent fetches of the same key', async () => {
    const { cache } = rig();
    const fetcher = vi.fn(async () => 1);
    await Promise.all([cache.fetch('/a', fetcher), cache.fetch('/a', fetcher), cache.fetch('/a', fetcher, { force: true })]);
    expect(fetcher).toHaveBeenCalledTimes(1);
  });

  it('keeps the previous data and exposes the error when a revalidation fails', async () => {
    const { cache, tick } = rig();
    let fail = false;
    const fetcher = async () => {
      if (fail) throw new Error('boom');
      return 'ok';
    };
    await cache.fetch('/a', fetcher);
    tick(FRESH_MS);
    fail = true;
    await cache.fetch('/a', fetcher);
    const snap = cache.peek<string>('/a')!;
    expect(snap.data).toBe('ok');
    expect(snap.error?.message).toBe('boom');
  });

  it('invalidate refetches active entries of the collection only, and marks inactive ones stale', async () => {
    const { cache } = rig();
    const nests = vi.fn(async () => 'n');
    const obs = vi.fn(async () => 'o');
    const inactive = vi.fn(async () => 'i');
    cache.subscribe('/nests?a=1', nests, () => {});
    cache.subscribe('/observations', obs, () => {});
    await cache.fetch('/nests?a=2', inactive);
    await flush();
    await cache.invalidate('nests');
    expect(nests).toHaveBeenCalledTimes(2);
    expect(obs).toHaveBeenCalledTimes(1);
    expect(inactive).toHaveBeenCalledTimes(1);
    expect(cache.peek('/nests?a=2')?.stale).toBe(true);
    await cache.fetch('/nests?a=2');
    expect(inactive).toHaveBeenCalledTimes(2);
  });

  it('discards the result of a fetch that was invalidated while in flight', async () => {
    const { cache } = rig();
    const releases: ((v: string) => void)[] = [];
    const fetcher = () => new Promise<string>((resolve) => releases.push(resolve));
    cache.subscribe('/nests', fetcher, () => {});
    void cache.invalidate('nests');
    expect(releases).toHaveLength(2);
    releases[0]!('old');
    await flush();
    expect(cache.peek('/nests')?.data).toBeUndefined();
    releases[1]!('new');
    await flush();
    expect(cache.peek('/nests')?.data).toBe('new');
  });

  it('never polls: no timers are scheduled by the cache', async () => {
    vi.useFakeTimers();
    try {
      const { cache } = rig();
      const fetcher = vi.fn(async () => 1);
      cache.subscribe('/a', fetcher, () => {});
      await vi.advanceTimersByTimeAsync(10 * 60_000);
      expect(fetcher).toHaveBeenCalledTimes(1);
      expect(vi.getTimerCount()).toBe(0);
    } finally {
      vi.useRealTimers();
    }
  });

  it('revalidateActive refetches only stale active entries', async () => {
    const { cache, tick } = rig();
    const a = vi.fn(async () => 'a');
    const b = vi.fn(async () => 'b');
    cache.subscribe('/a', a, () => {});
    await flush();
    tick(FRESH_MS);
    cache.subscribe('/b', b, () => {});
    await flush();
    await cache.revalidateActive();
    expect(a).toHaveBeenCalledTimes(2);
    expect(b).toHaveBeenCalledTimes(1);
  });

  it('patch updates cached data optimistically and rolls back', async () => {
    const { cache } = rig();
    await cache.fetch('/observations?p=1', async () => [{ id: 1, n: 'a' }, { id: 2, n: 'b' }]);
    const heard = vi.fn();
    cache.subscribe('/observations?p=1', async () => [], heard);
    const rollback = cache.patch<{ id: number; n: string }[]>('observations', (rows) => rows.filter((r) => r.id !== 1));
    expect(cache.peek('/observations?p=1')?.data).toEqual([{ id: 2, n: 'b' }]);
    expect(heard).toHaveBeenCalled();
    rollback();
    expect(cache.peek<unknown[]>('/observations?p=1')?.data).toHaveLength(2);
  });

  it('clear drops data and ignores in-flight results', async () => {
    const { cache } = rig();
    let release!: (v: string) => void;
    const pending = cache.fetch('/me', () => new Promise<string>((r) => (release = r)));
    cache.clear();
    release('late');
    await pending;
    expect(cache.peek('/me')?.data).toBeUndefined();
  });
});

describe('QueryCache transient retries', () => {
  function retryRig(delays = [10, 20]) {
    const timers: { fn: () => void; ms: number; cleared: boolean }[] = [];
    const cache = new QueryCache({
      now: () => 0,
      isTransient: (e) => e instanceof Error && e.message === 'transient',
      retryDelaysMs: delays,
      setTimer: (fn, ms) => {
        const t = { fn, ms, cleared: false };
        timers.push(t);
        return t;
      },
      clearTimer: (h) => {
        (h as { cleared: boolean }).cleared = true;
      },
    });
    const fire = () => {
      const t = timers.find((x) => !x.cleared);
      if (t) {
        t.cleared = true;
        t.fn();
      }
    };
    return { cache, timers, fire };
  }

  it('retries a transient failure with backoff, keeps the stale data, and recovers', async () => {
    const { cache, timers, fire } = retryRig();
    let calls = 0;
    const fetcher = async () => {
      if (++calls < 3) throw new Error('transient');
      return 'ok';
    };
    cache.subscribe('/nests', fetcher, () => {});
    await flush();
    expect(cache.peek('/nests')?.error?.message).toBe('transient');
    expect(timers.map((t) => t.ms)).toEqual([10]);
    fire();
    await flush();
    expect(timers.map((t) => t.ms)).toEqual([10, 20]);
    fire();
    await flush();
    expect(cache.peek('/nests')).toMatchObject({ data: 'ok', error: null });
    expect(timers).toHaveLength(2);
  });

  it('gives up after the last delay and never retries a permanent error', async () => {
    const { cache, timers, fire } = retryRig([10]);
    const fetcher = vi.fn(async () => {
      throw new Error('transient');
    });
    cache.subscribe('/a', fetcher, () => {});
    await flush();
    fire();
    await flush();
    expect(fetcher).toHaveBeenCalledTimes(2);
    expect(timers).toHaveLength(1);
    const permanent = vi.fn(async () => {
      throw new Error('boom');
    });
    cache.subscribe('/b', permanent, () => {});
    await flush();
    expect(timers).toHaveLength(1);
  });

  it('does not retry once nobody listens, and clear() cancels pending retries', async () => {
    const { cache, timers, fire } = retryRig();
    const fetcher = vi.fn(async () => {
      throw new Error('transient');
    });
    const off = cache.subscribe('/a', fetcher, () => {});
    await flush();
    off();
    fire();
    await flush();
    expect(fetcher).toHaveBeenCalledTimes(1);
    cache.subscribe('/c', fetcher, () => {});
    await flush();
    cache.clear();
    expect(timers.filter((t) => !t.cleared)).toHaveLength(0);
  });
});

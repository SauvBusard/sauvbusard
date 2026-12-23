import { describe, expect, it } from 'vitest';
import { firstVisible, pathOf, routeMatches, selectorsOf, waitForTarget, type TargetHost } from './targets';

describe('résolution des cibles', () => {
  it('traduit un testid en sélecteur et garde les sélecteurs CSS', () => {
    expect(selectorsOf('sidebar.toggle')).toEqual(['[data-testid="sidebar.toggle"]']);
    expect(selectorsOf(['[data-testid^="grid.row."]', 'ws.table'])).toEqual(['[data-testid^="grid.row."]', '[data-testid="ws.table"]']);
  });

  it('prend le premier élément visible dans l’ordre des repli', () => {
    const dom: Record<string, { id: string; shown: boolean }[]> = { a: [{ id: 'a1', shown: false }], b: [{ id: 'b1', shown: true }] };
    expect(firstVisible(['a', 'b'], (s) => dom[s] ?? [], (e) => e.shown)?.id).toBe('b1');
    expect(firstVisible(['a'], (s) => dom[s] ?? [], (e) => e.shown)).toBeNull();
  });

  it('compare les routes avec jokers et sans la requête', () => {
    expect(routeMatches('/nids/*', '/nids/abc')).toBe(true);
    expect(routeMatches('/nids/*', '/nids')).toBe(false);
    expect(routeMatches('/carte?x=1', '/carte')).toBe(true);
    expect(pathOf('/sql?q=1')).toBe('/sql');
  });
});

function fakeHost(state: { found: string | null; settled: boolean }) {
  let notify = () => {};
  let timer: (() => void) | null = null;
  let watching = false;
  const host: TargetHost<string> = {
    find: () => state.found,
    settled: () => state.settled,
    watch: (n) => {
      notify = n;
      watching = true;
      return () => (watching = false);
    },
    later: (fn) => {
      timer = fn;
      return () => (timer = null);
    },
  };
  return { host, mutate: () => notify(), fire: () => timer?.(), watching: () => watching, hasTimer: () => timer !== null };
}

describe('attente d’une cible', () => {
  it('résout tout de suite si la cible est là', async () => {
    const f = fakeHost({ found: 'x', settled: false });
    expect(await waitForTarget(f.host).promise).toBe('x');
    expect(f.watching()).toBe(false);
  });

  it('attend une mutation du DOM, sans minuterie comme attente', async () => {
    const state = { found: null as string | null, settled: false };
    const f = fakeHost(state);
    const wait = waitForTarget(f.host);
    expect(f.watching()).toBe(true);
    state.found = 'later';
    f.mutate();
    expect(await wait.promise).toBe('later');
    expect(f.watching()).toBe(false);
    expect(f.hasTimer()).toBe(false);
  });

  it('abandonne proprement une cible absente une fois la page prête', async () => {
    const state = { found: null as string | null, settled: false };
    const f = fakeHost(state);
    const wait = waitForTarget(f.host);
    state.settled = true;
    f.mutate();
    expect(await wait.promise).toBeNull();
  });

  it('garde-fou et annulation', async () => {
    const f = fakeHost({ found: null, settled: false });
    const wait = waitForTarget(f.host);
    f.fire();
    expect(await wait.promise).toBeNull();
    const g = fakeHost({ found: null, settled: false });
    const w2 = waitForTarget(g.host);
    w2.cancel();
    expect(await w2.promise).toBeNull();
  });
});

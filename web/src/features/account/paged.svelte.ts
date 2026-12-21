import { api } from '../../lib/api';

interface Page<T> {
  items: T[];
  next_cursor: string | null;
}

export function createPaged<T>(path: string, limit = 50) {
  const state = $state({ items: [] as T[], cursor: null as string | null, loading: false, loaded: false, error: null as Error | null });
  let generation = 0;

  async function fetchPage(cursor: string | null, append: boolean): Promise<void> {
    const mine = ++generation;
    state.loading = true;
    try {
      const page = await api<Page<T>>(path, { query: { limit, cursor } });
      if (mine !== generation) return;
      state.items = append ? [...state.items, ...page.items] : page.items;
      state.cursor = page.next_cursor;
      state.error = null;
      state.loaded = true;
    } catch (e) {
      if (mine !== generation) return;
      state.error = e as Error;
    } finally {
      if (mine === generation) state.loading = false;
    }
  }

  return {
    state,
    reload: () => fetchPage(null, false),
    more: () => (state.cursor ? fetchPage(state.cursor, true) : Promise.resolve()),
    remove(predicate: (item: T) => boolean) {
      state.items = state.items.filter((i) => !predicate(i));
    },
  };
}
